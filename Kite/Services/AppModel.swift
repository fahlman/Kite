import SwiftUI
import Observation
import OSLog
import ServiceManagement
import KiteCore
import KiteEngine

@MainActor @Observable
final class AppModel {
    var configuration = Configuration()
    var status = UpdateStatus()
    var tokenPresent = false
    var isSaving = false
    var errorMessage: LocalizedStringResource?
    var tokenTestMessage: LocalizedStringResource?
    var registration: SMAppService.Status = .notRegistered
    /// Why Kite couldn't read its settings or status, until it can.
    private var readProblem: LocalizedStringResource?
    /// Why the last check couldn't run or the helper didn't answer, until a check or an answer comes.
    /// Reading the saved settings again doesn't end it.
    private var checkProblem: LocalizedStringResource?
    /// The helper's last answer, or nil if it hasn't answered since it was last asked.
    private var helperReply: HelperReply?
    /// The saved settings are loaded, so they can be shown and changed.
    private(set) var ready = false
    private var starting = false
    private var checksRunning = 0
    private var testingToken = false
    private var tokenTest: Task<Void, any Error>?
    private let network = NetworkObserver()
    private var store: SharedStore?
    private var coordinator: UpdateCoordinator?
    private var scheduler: CheckScheduler?
    private var lifecycle: [NotificationCenter.ObservationToken] = []
    private let helper = HelperRegistration()

    /// A check or a token test is running.
    var isChecking: Bool { checksRunning > 0 || testingToken }
    /// The helper runs the checks, whether or not Kite is open.
    var helperChecks: Bool {
        CheckOwner(requested: configuration.backgroundUpdatesRequested, status: registration) == .helper
    }
    private var problem: LocalizedStringResource? { readProblem ?? checkProblem }
    private var helperIsSilent: Bool { helperChecks && helperReply == nil }
    var isHistorical: Bool { helperIsSilent || status.isHistorical(for: configuration) }
    var summary: LocalizedStringResource {
        switch StatusLine(isChecking: isChecking, problem: problem, needsSetup: needsSetup, helperIsSilent: helperIsSilent,
                          status: status, configuration: configuration) {
        case .checking: "Checking your connection…"
        case .problem(let problem): problem
        case .needsRecord: "Ready to set up"
        case .needsToken: DDNSError.missingToken.message
        case .held(let reason): reason.message
        case .waiting: "Waiting for a fresh check"
        case .result: status.summary.message
        }
    }
    var menuBarIcon: Image { isChecking ? Image(systemName: "arrow.triangle.2.circlepath") : .appSymbol }
    /// No token or no record is saved yet, so checks can't run.
    var needsSetup: Bool { ready && (!tokenPresent || configuration.records.isEmpty) }
    /// What runs the checks, for Settings.
    var helperMessage: LocalizedStringResource {
        if helperChecks {
            guard let helperReply else { return problem ?? "Waiting for a fresh check" }
            return helperReply.credentialAvailable ? "Background helper is responding and can read the saved token."
                : "Background helper is responding. Its token is unavailable."
        }
        if helperRefused { return "macOS couldn’t turn on background updates. Updates run while Kite is open." }
        return registration == .requiresApproval
            ? "Allow Kite in Login Items. Updates currently run only while this app is open."
            : "Updates run while Kite is open."
    }
    /// The settings ask for background updates, but macOS wouldn't register the helper.
    var helperRefused: Bool {
        configuration.backgroundUpdatesRequested && registration != .enabled && registration != .requiresApproval
    }

    func start() async {
        guard !ready, !starting else { return }
        starting = true
        defer { starting = false }
        do {
            let store = try await Task.detached { try SharedStore.live() }.value
            self.store = store
            let coordinator = UpdateCoordinator(store: store, network: network, role: .app) { [helper] in
                // The helper goes by the saved settings too, so exactly one of them checks.
                let requested = (try? store.configuration())?.backgroundUpdatesRequested ?? false
                return CheckOwner(requested: requested, status: await helper.status) == .app
            }
            self.coordinator = coordinator
            scheduler = CheckScheduler(
                check: { [weak self] manual, fresh in
                    guard let self else { throw CancellationError() }
                    return try await self.performCheck(manual: manual, fresh: fresh, coordinator: coordinator)
                },
                delay: { [weak self] outcome in
                    guard let self else { return CheckScheduler.pendingRetry }
                    self.registration = self.helper.status
                    let wait = CheckScheduler.appDelay(after: outcome, helperEnabled: self.helperChecks)
                    // The helper checks newly saved settings by itself, so look for that result soon.
                    let coming = self.helperChecks && self.helperReply != nil && self.status.awaitsCheck(of: self.configuration)
                    return coming ? min(wait, 5) : wait
                },
                cancelPass: { await coordinator.cancel() })
            try await load()
            await settleHelper(store)
            ready = true; readProblem = nil; errorMessage = nil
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
        } catch {
            // The panel shows the problem, and Settings, which stays disabled, says it in an alert.
            readProblem = DDNSError(error).message; errorMessage = readProblem
        }
    }
    private func load() async throws {
        guard let store else { throw DDNSError.storage }
        let (config, status, token) = try await Task.detached {
            (try store.configuration(), try store.status(), CredentialStore().isSaved)
        }.value
        configuration = config; self.status = status; tokenPresent = token
        registration = helper.status
    }
    /// Finishes what a launch can find undone: an update brought a new helper, which macOS must
    /// register again, or Kite quit during a save, before it changed the registration.
    private func settleHelper(_ store: SharedStore) async {
        let requested = configuration.backgroundUpdatesRequested
        // A save that's already running settles it too.
        guard !isSaving, helper.change(requested: requested) != .none else { return }
        // Settings and Check Now wait, as they do during a save.
        isSaving = true
        defer { isSaving = false; registration = helper.status }
        do {
            let lock = try await holdChecks(store)
            defer { withExtendedLifetime(lock) {} }
            try await helper.settle(requested: requested)
        } catch { logUnsettledHelper(error) }
    }
    /// A registration that macOS wouldn't change stops neither a launch nor a save. Whatever is
    /// registered stays, Settings says what runs the checks, and the next save or launch tries again.
    private func logUnsettledHelper(_ error: any Error) {
        let failure = error as NSError
        Logger(subsystem: AppIdentity.app, category: "Helper")
            .error("Registration not settled: error \(failure.domain, privacy: .public) \(failure.code)")
    }
    /// Stops both processes' passes and a token test, and takes the run lock, so neither checks
    /// until the caller lets go of it.
    private func holdChecks(_ store: SharedStore) async throws -> RunLock {
        tokenTest?.cancel()
        await coordinator?.cancel()
        if helper.status == .enabled { _ = try? await HelperClient.send(HelperRequest(.cancel)) }
        return try await Task.detached {
            // A bounded wait lets an acknowledged cancellation release the lock.
            for _ in 0..<50 {
                do { return try store.lock() }
                catch DDNSError.busy { try await Task.sleep(for: .milliseconds(100)) }
            }
            throw DDNSError.busy
        }.value
    }
    func refresh() async {
        guard ready else { return }
        do { try await load(); readProblem = nil } catch {
            helperReply = nil; readProblem = DDNSError(error).message
            return
        }
        guard helperChecks else { helperReply = nil; return }
        do {
            let reply = try await HelperClient.send(HelperRequest(.status))
            if let problem = reply.problem { throw problem }
            helperReply = reply; checkProblem = nil
            if reply.revision == configuration.revision, let status = reply.status { self.status = status }
        } catch {
            // Closing the window that asked stops the request; that isn't a failure.
            if error is CancellationError || Task.isCancelled { return }
            helperReply = nil; checkProblem = DDNSError(error).message
        }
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
            registration = helper.status
            if helperChecks {
                let reply = try await HelperClient.send(HelperRequest(manual ? .check : .status, revision: configuration.revision))
                try Task.checkCancellation()
                if let problem = reply.problem { throw problem }
                // Another copy of Kite changed the settings, or this one couldn't read them before.
                if reply.revision != configuration.revision || readProblem != nil {
                    try await load(); readProblem = nil
                    try Task.checkCancellation()
                }
                guard reply.accepted else { throw DDNSError.busy }
                // Nil after a check that's still running, so the earlier result doesn't pass for its answer.
                helperReply = try await manual ? waitForCheck(after: reply) : reply
                checkProblem = nil
                if let saved = helperReply?.status { status = saved }
                return .delegated
            }
            helperReply = nil
            let result = try await coordinator.check(manual: manual, freshContext: fresh)
            try Task.checkCancellation()
            status = result.status; readProblem = nil; checkProblem = nil
            return .checked(result)
        } catch {
            // Coalescing a newer network/lifecycle trigger deliberately cancels
            // the old request; it is not an actionable failure for the user, and
            // a failure that comes after it is out of date.
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            helperReply = nil; checkProblem = DDNSError(error).message
            throw error
        }
    }
    /// The helper answers a request for a check before that check runs. This asks for its status
    /// each second until the check has ended, for up to 20 seconds, so Check Now shows a result
    /// like one the app got itself (fahlman/Kite#30). For a longer check it returns nil, and the
    /// result shows at the next look.
    private func waitForCheck(after first: HelperReply) async throws -> HelperReply? {
        var latest = first
        for _ in 0..<20 {
            // During a server's wait, no check runs.
            if let until = latest.status?.cooldownUntil, until > Date() { return latest }
            if latest.status?.isFinishedCheck(after: first.status, of: configuration) == true { return latest }
            try await Task.sleep(for: .seconds(1))
            latest = try await HelperClient.send(HelperRequest(.status))
            if let problem = latest.problem { throw problem }
        }
        return nil
    }
    /// Saves, or says in an alert why it couldn't. Returns whether it worked, so the screen can keep
    /// what was typed if it didn't.
    @discardableResult
    func save(_ draft: Configuration, token: String? = nil, removeToken: Bool = false) async -> Bool {
        do { try await trySaving(draft, token: token, removeToken: removeToken); return true }
        catch { errorMessage = DDNSError(error).message; return false }
    }
    /// Saves, or throws why it couldn't.
    func trySaving(_ draft: Configuration, token: String? = nil, removeToken: Bool = false) async throws {
        // Until they load, the draft isn't an edit of the saved settings.
        guard ready, let store, !isSaving else { throw DDNSError.busy }
        // Stopping checks here keeps a pending network change; the check after
        // the save is still fresh, even if the save fails.
        isSaving = true; scheduler?.stop()
        defer { isSaving = false; scheduler?.schedule(after: 1) }
        // It described the token and records before this save.
        tokenTestMessage = nil
        do {
            var updated = try draft.validated(); updated.revision = UUID()
            try await apply(updated, token: token, removeToken: removeToken, to: store)
            try await load()
            // The settings are saved by now, and the helper reads them before each check anyway. If
            // it doesn't answer, the refresh says so.
            if helperChecks { _ = try? await HelperClient.send(HelperRequest(.reload, revision: configuration.revision)) }
            await refresh()
        } catch {
            try? await load()
            throw error
        }
    }
    /// Saves the settings and token, then matches the helper to them, all with checks stopped.
    private func apply(_ configuration: Configuration, token: String?, removeToken: Bool, to store: SharedStore) async throws {
        let lock = try await holdChecks(store)
        defer { withExtendedLifetime(lock) {} }
        try await Task.detached {
            // Revision first: if Keychain subsequently fails, the saved revision
            // still invalidates old observations. We reload actual state below.
            try store.replaceConfiguration(with: configuration)
            if let token { try CredentialStore().replace(token) }
            if removeToken { try CredentialStore().remove() }
        }.value
        // Both are saved by now, so this can't fail the save.
        do { try await helper.settle(requested: configuration.backgroundUpdatesRequested) }
        catch { logUnsettledHelper(error) }
    }
    func testToken() async {
        guard let store, !isChecking, !isSaving else { return }
        // Reading the records tests user and account API tokens alike. Cloudflare's own token
        // test needs a different address for each kind (fahlman/Kite#9).
        guard !configuration.records.isEmpty else {
            tokenTestMessage = "Add a DNS record first. Kite tests the token by reading your records."
            return
        }
        // Like a save, the test holds the lock, so checks wait until it ends.
        testingToken = true; scheduler?.stop()
        defer { testingToken = false; tokenTest = nil; scheduler?.schedule(after: 1) }
        let test = Task.detached {
            let lock = try store.lock(); defer { withExtendedLifetime(lock) {} }
            let config = try store.configuration()
            let status = try store.status()
            if let cooldown = status.cooldownUntil, cooldown > Date() { throw DDNSError.rateLimited(cooldown) }
            let client = CloudflareClient(token: try CredentialStore().read())
            let context = PassContext()
            do {
                for record in config.records { try await client.checkRecordAccess(record, context: context) }
            } catch {
                if case .rateLimited(let until) = error as? DDNSError {
                    var saved = status; saved.cooldownUntil = until; try store.save(saved)
                }
                throw error
            }
        }
        tokenTest = test
        let result: LocalizedStringResource
        do {
            try await test.value
            result = "Token is active. Configured records are readable. DNS editing permission has not been tested; no DNS was changed."
        } catch { result = DDNSError(error).message }
        // A save stops the test, whose result would be about the token and records before it.
        tokenTestMessage = test.isCancelled ? nil : result
    }
    /// The network in use now, or nil if Kite can't tell, after an alert that says why.
    func identifyNetwork() async -> NetworkBinding? {
        do { return try await network.currentBinding(types: Set(configuration.records.map(\.type))) }
        catch { errorMessage = DDNSError(error).message; return nil }
    }
    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
}
