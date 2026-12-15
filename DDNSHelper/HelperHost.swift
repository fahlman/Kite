import Foundation
import AppKit
import ServiceManagement
import XPC
import OSLog
import DDNSCore

@main
struct HelperMain {
    @MainActor static func main() {
        do {
            let host = try HelperHost()
            Task { await host.start() }
            withExtendedLifetime(host) { RunLoop.main.run() }
        } catch {
            Logger(subsystem: AppIdentity.app, category: "Helper").error("Helper could not start.")
        }
    }
}

@MainActor
final class HelperHost {
    private let store: SharedStore
    private let network = NetworkObserver()
    private let scheduler: CheckScheduler
    private var listener: XPCListener?
    private var lifecycle: [NotificationCenter.ObservationToken] = []

    init() throws {
        let store = try SharedStore.live(); self.store = store
        let coordinator = UpdateCoordinator(store: store, network: network, role: .helper) {
            // SMAppService resolves jobs relative to the calling main bundle; this
            // nested helper is not the registering app. launchd owns its authorized
            // lifetime. The shared core also checks the saved background preference
            // under the run lock. Directly opening the helper must not schedule work.
            ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == AppIdentity.helper
        }
        scheduler = CheckScheduler(
            check: { manual, fresh in try await .checked(coordinator.check(manual: manual, freshContext: fresh)) },
            delay: { outcome in
                // A check waits for its due date. One whose configuration can't be
                // read retries soon, as a failed check does.
                guard case .checked(let result) = outcome, let configuration = try? store.configuration() else {
                    return CheckScheduler.pendingRetry
                }
                return result.status.scheduledDelay(configuration: configuration)
            },
            cancelPass: { await coordinator.cancel() },
            // Whatever a due date or a server limit says, the helper's checks
            // come at least five seconds apart.
            minimumDelay: 5)
    }
    func start() async {
        do {
            let store = self.store
            listener = try XPCListener(service: AppIdentity.service,
                requirement: .isFromSameTeam(andMatchesSigningIdentifier: AppIdentity.app)) { [weak self] request in
                request.accept { (message: HelperRequest) -> (any Encodable)? in
                    let config = try? store.configuration()
                    let accepted = message.command == .status || message.command == .cancel || message.revision == config?.revision
                    if accepted { Task { @MainActor in await self?.handle(message.command) } }
                    return HelperReply(id: message.id, accepted: accepted, revision: config?.revision,
                                       status: try? store.status(), credentialAvailable: (try? CredentialStore().read()) != nil)
                }
            }
            await network.start { [weak self] in await self?.scheduler.networkChanged() }
            let center = NSWorkspace.shared.notificationCenter
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.WillSleepMessage.self) { [weak self] _ in
                guard let self else { return }; self.scheduler.stop()
                // The observer reports sleep as a network change, which stops the running pass.
                Task { await self.network.setSleeping(true) }
            })
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.DidWakeMessage.self) { [weak self] _ in
                guard let self else { return }; Task { await self.network.setSleeping(false) }
            })
            scheduler.schedule(after: 1)
        } catch {
            Logger(subsystem: AppIdentity.app, category: "Helper").error("Authenticated listener could not start.")
        }
    }
    private func handle(_ command: HelperRequest.Command) async {
        switch command {
        case .status: break
        // The app saves next, so it gets five seconds to take the lock.
        case .cancel: await scheduler.interrupt(checkAfter: 5)
        case .reload: await scheduler.interrupt(checkAfter: 1)
        case .check: await scheduler.checkNow()
        }
    }
}
