import SwiftUI
import Observation
import ServiceManagement
import DDNSCore

@MainActor @Observable
final class AppModel {
    var configuration = Configuration()
    var status = UpdateStatus()
    var tokenPresent = false
    var isSaving = false
    var errorMessage: LocalizedStringResource?
    var tokenTestMessage: LocalizedStringResource?
    var helperMessage: LocalizedStringResource = "Updates run while Aerostat is open."
    var registration: SMAppService.Status = .notRegistered
    private(set) var helperResponding = false
    var currentNetwork: NetworkBinding?
    private(set) var ready = false
    private var starting = false
    private var checksRunning = 0
    private var testingToken = false
    private let network = NetworkObserver()
    private var store: SharedStore?
    private var coordinator: UpdateCoordinator?
    private var scheduler: CheckScheduler?
    private var lifecycle: [NotificationCenter.ObservationToken] = []
    private let service = SMAppService.agent(plistName: AppIdentity.agentPlist)

    /// A check or a token test is running.
    var isChecking: Bool { checksRunning > 0 || testingToken }
    var isHistorical: Bool {
        (registration == .enabled && !helperResponding)
        || status.configurationRevision != configuration.revision || status.lastCheck == nil
        || Date().timeIntervalSince(status.lastCheck ?? .distantPast) > Double(configuration.updateIntervalSeconds + 60)
    }
    var summary: LocalizedStringResource {
        if isChecking { return "Checking your connection…" }
        if configuration.records.isEmpty { return "Ready to set up" }
        if isHistorical { return "Waiting for a fresh check" }
        return status.summary.message
    }
    var menuBarIcon: Image { isChecking ? Image(systemName: "arrow.triangle.2.circlepath") : .appSymbol }
    /// No token or no record is saved yet, so checks can't run.
    var needsSetup: Bool { !tokenPresent || configuration.records.isEmpty }

    func start() async {
        guard !ready, !starting else { return }
        starting = true
        defer { starting = false }
        do {
            let store = try await Task.detached { try SharedStore.live() }.value
            self.store = store
            let coordinator = UpdateCoordinator(store: store, network: network, role: .app) {
                await MainActor.run { SMAppService.agent(plistName: AppIdentity.agentPlist).status != .enabled }
            }
            self.coordinator = coordinator
            scheduler = CheckScheduler(
                check: { [weak self] manual, fresh in
                    guard let self else { throw CancellationError() }
                    return try await self.performCheck(manual: manual, fresh: fresh, coordinator: coordinator)
                },
                delay: { [weak self] outcome in
                    guard let self else { return CheckScheduler.pendingRetry }
                    // The status is judged against the saved settings, as the
                    // coordinator and the helper judge it. This copy's own may be
                    // older, if another copy of the app saved since, and against
                    // them the status would look out of date, so checks would come
                    // every second.
                    let configuration = (try? store.configuration()) ?? self.configuration
                    return CheckScheduler.appDelay(after: outcome, helperEnabled: self.service.status == .enabled,
                                                   status: self.status, configuration: configuration)
                },
                cancelPass: { await coordinator.cancel() })
            try await load()
            ready = true
            await network.start { [weak self] in await self?.scheduler?.networkChanged() }
            let center = NSWorkspace.shared.notificationCenter
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.WillSleepMessage.self) { [weak self] _ in
                guard let self else { return }; self.scheduler?.stop()
                // The observer reports sleep as a network change, which stops the running pass.
                Task { await self.network.setSleeping(true) }
            })
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.DidWakeMessage.self) { [weak self] _ in
                guard let self else { return }; Task { await self.network.setSleeping(false) }
            })
            scheduler?.schedule(after: 1)
        } catch { errorMessage = DDNSError(error).message }
    }
    private func load() async throws {
        guard let store else { throw DDNSError.storage }
        let (config, status, token) = try await Task.detached {
            (try store.configuration(), try store.status(), (try? CredentialStore().read()) != nil)
        }.value
        configuration = config; self.status = status; tokenPresent = token
        registration = service.status
    }
    func refresh() async {
        guard ready else { return }
        do {
            try await load()
            helperResponding = false
            if registration == .enabled {
                let response = try await HelperClient.send(HelperRequest(.status))
                helperResponding = true
                helperMessage = response.credentialAvailable ? "Background helper is responding and can read the saved token." : "Background helper is responding. Its token is unavailable."
                if response.revision == configuration.revision, let status = response.status { self.status = status }
            } else if registration == .requiresApproval {
                helperMessage = "Allow Aerostat in Login Items. Updates currently run only while this app is open."
            } else { helperMessage = "Updates run while Aerostat is open." }
        } catch { helperResponding = false; helperMessage = DDNSError(error).message }
    }
    /// Checks now, for the menu's Check Now button.
    func check() async {
        guard ready, !isSaving, !isChecking else { return }
        await scheduler?.checkNow()
    }
    /// One check for the scheduler. With background updates on, the helper runs
    /// the checks, and this only asks it to check (manual) or reads its status.
    /// When a newer request replaces the check, the scheduler cancels its task.
    /// What the check learns after that is out of date, so it shows none of it.
    private func performCheck(manual: Bool, fresh: Bool, coordinator: UpdateCoordinator) async throws -> CheckScheduler.Outcome {
        // A save or a token test holds the lock, and plans the next check when it ends.
        guard !isSaving, !testingToken else { throw DDNSError.busy }
        checksRunning += 1
        defer { checksRunning -= 1 }
        do {
            registration = service.status
            if registration == .enabled {
                let reply = try await HelperClient.send(HelperRequest(manual ? .check : .status, revision: configuration.revision))
                try Task.checkCancellation()
                guard reply.accepted else { throw DDNSError.networkChanged }
                helperResponding = true
                helperMessage = reply.credentialAvailable ? "Background helper is responding and can read the saved token." : "Background helper is responding. Its token is unavailable."
                if let saved = reply.status { status = saved }
                return .delegated
            }
            helperResponding = false
            helperMessage = registration == .requiresApproval ? "Allow Aerostat in Login Items. Updates currently run only while this app is open." : "Updates run while Aerostat is open."
            let result = try await coordinator.check(manual: manual, freshContext: fresh)
            try Task.checkCancellation()
            status = result.status
            return .checked(result)
        } catch {
            // Coalescing a newer network/lifecycle trigger deliberately cancels
            // the old request; it is not an actionable failure for the user, and
            // a failure that comes after it is out of date.
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            if registration == .enabled { helperResponding = false }
            if manual { errorMessage = DDNSError(error).message }
            else { helperMessage = DDNSError(error).message }
            throw error
        }
    }
    func save(_ draft: Configuration, token: String? = nil, removeToken: Bool = false) async {
        guard let store, !isSaving else { return }
        // Stopping checks here keeps a pending network change; the check after
        // the save is still fresh, even if the save fails.
        isSaving = true; scheduler?.stop()
        defer { isSaving = false; scheduler?.schedule(after: 1) }
        do {
            var updated = try draft.validated(); updated.revision = UUID()
            await coordinator?.cancel()
            if service.status == .enabled { _ = try? await HelperClient.send(HelperRequest(.cancel)) }
            let value = updated
            try await Task.detached {
                // A bounded wait lets an acknowledged cancellation release the lock.
                var acquired: RunLock?
                for _ in 0..<50 {
                    do { acquired = try store.lock(); break }
                    catch DDNSError.busy { try await Task.sleep(for: .milliseconds(100)) }
                }
                guard let acquired else { throw DDNSError.busy }
                defer { withExtendedLifetime(acquired) {} }
                // Revision first: if Keychain subsequently fails, the saved revision
                // still invalidates old observations. We reload actual state below.
                try store.save(value)
                if let token { try CredentialStore().replace(token) }
                if removeToken { try CredentialStore().remove() }
            }.value
            if updated.backgroundUpdatesRequested {
                if service.status != .enabled && service.status != .requiresApproval { try service.register() }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try await service.unregister()
            }
            try await load()
            if service.status == .enabled { _ = try await HelperClient.send(HelperRequest(.reload, revision: configuration.revision)) }
            await refresh()
        } catch {
            errorMessage = DDNSError(error).message
            try? await load()
        }
    }
    func testToken() async {
        guard let store, !isChecking, !isSaving else { return }
        // Like a save, the test holds the lock, so checks wait until it ends.
        testingToken = true; scheduler?.stop()
        defer { testingToken = false; scheduler?.schedule(after: 1) }
        do {
            try await Task.detached {
                let lock = try store.lock(); defer { withExtendedLifetime(lock) {} }
                let config = try store.configuration()
                let status = try store.status()
                if let cooldown = status.cooldownUntil, cooldown > Date() { throw DDNSError.rateLimited(cooldown) }
                let client = CloudflareClient(token: try CredentialStore().read())
                let context = PassContext()
                do {
                    try await client.verifyToken(context: context)
                    for record in config.records { try await client.checkRecordAccess(record, context: context) }
                } catch {
                    if case .rateLimited(let until) = error as? DDNSError {
                        var saved = status; saved.cooldownUntil = until; try store.save(saved)
                    }
                    throw error
                }
            }.value
            tokenTestMessage = "Token is active. Configured records are readable. DNS editing permission has not been tested; no DNS was changed."
        } catch { tokenTestMessage = DDNSError(error).message }
    }
    func identifyNetwork() async {
        do { currentNetwork = try await network.currentBinding(types: Set(configuration.records.map(\.type))) }
        catch { currentNetwork = nil; errorMessage = DDNSError(error).message }
    }
    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
}
