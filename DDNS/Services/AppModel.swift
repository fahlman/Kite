import SwiftUI
import Observation
import ServiceManagement
import DDNSCore

@MainActor @Observable
final class AppModel {
    var configuration = Configuration()
    var status = UpdateStatus()
    var tokenPresent = false
    var isChecking = false
    var isSaving = false
    var errorMessage: LocalizedStringResource?
    var tokenTestMessage: LocalizedStringResource?
    var helperMessage: LocalizedStringResource = "Updates run while Aerostat is open."
    var registration: SMAppService.Status = .notRegistered
    private(set) var helperResponding = false
    var currentNetwork: NetworkBinding?
    private(set) var ready = false
    private var starting = false
    private let network = NetworkObserver()
    private var store: SharedStore?
    private var coordinator: UpdateCoordinator?
    private var scheduled: Task<Void, Never>?
    private var lifecycle: [NotificationCenter.ObservationToken] = []
    private let service = SMAppService.agent(plistName: AppIdentity.agentPlist)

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
    /// Circling arrows while a check runs, the app's own symbol otherwise.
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
            coordinator = UpdateCoordinator(store: store, network: network, role: .app) {
                await MainActor.run { SMAppService.agent(plistName: AppIdentity.agentPlist).status != .enabled }
            }
            try await load()
            ready = true
            await network.start { [weak self] in await self?.networkChanged() }
            let center = NSWorkspace.shared.notificationCenter
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.WillSleepMessage.self) { [weak self] _ in
                guard let self else { return }; self.scheduled?.cancel()
                Task { await self.network.setSleeping(true); await self.coordinator?.cancel() }
            })
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.DidWakeMessage.self) { [weak self] _ in
                guard let self else { return }; Task { await self.network.setSleeping(false) }
            })
            schedule(after: 1)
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
    func check(manual: Bool = true, freshContext: Bool = false) async {
        guard ready, !isSaving, !isChecking else { return }
        isChecking = true
        defer { isChecking = false; scheduleNext() }
        do {
            registration = service.status
            if registration == .enabled {
                let reply = try await HelperClient.send(HelperRequest(manual ? .check : .status, revision: configuration.revision))
                guard reply.accepted else { throw DDNSError.networkChanged }
                helperResponding = true
                helperMessage = reply.credentialAvailable ? "Background helper is responding and can read the saved token." : "Background helper is responding. Its token is unavailable."
                if let saved = reply.status { status = saved }
            } else if let coordinator {
                helperResponding = false
                helperMessage = registration == .requiresApproval ? "Allow Aerostat in Login Items. Updates currently run only while this app is open." : "Updates run while Aerostat is open."
                status = try await coordinator.check(manual: manual, freshContext: freshContext)
            }
        } catch is CancellationError {
            // Coalescing a newer network/lifecycle trigger deliberately cancels
            // the old request; it is not an actionable failure for the user.
        } catch {
            if registration == .enabled { helperResponding = false }
            if manual { errorMessage = DDNSError(error).message }
            else { helperMessage = DDNSError(error).message }
        }
    }
    private func scheduleNext() {
        // The UI's timer only refreshes health when the helper owns scheduling.
        let next = service.status == .enabled ? 30 : status.scheduledDelay(configuration: configuration)
        schedule(after: next)
    }
    private func schedule(after seconds: Double, freshContext: Bool = false) {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(seconds / 10, 2))) }
            catch { return }
            await self?.check(manual: false, freshContext: freshContext)
        }
    }
    private func networkChanged() async {
        await coordinator?.cancel()
        guard !isSaving else { return }
        schedule(after: 1, freshContext: true)
    }
    func save(_ draft: Configuration, token: String? = nil, removeToken: Bool = false) async {
        guard let store, !isSaving else { return }
        isSaving = true; scheduled?.cancel()
        defer { isSaving = false; schedule(after: 1) }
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
        isChecking = true; defer { isChecking = false }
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
