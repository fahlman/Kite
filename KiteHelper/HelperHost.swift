import Foundation
import AppKit
import ServiceManagement
import XPC
import OSLog
import KiteCore
import KiteEngine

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
    private let coordinator: UpdateCoordinator
    private var listener: XPCListener?
    private var scheduled: Task<Void, Never>?
    private var lifecycle: [NotificationCenter.ObservationToken] = []

    init() throws {
        let store = try SharedStore.live(); self.store = store
        coordinator = UpdateCoordinator(store: store, network: network, role: .helper) {
            // SMAppService resolves jobs relative to the calling main bundle; this
            // nested helper is not the registering app. launchd owns its authorized
            // lifetime. KiteEngine also checks the saved background preference
            // under the run lock. Directly opening the helper must not schedule work.
            ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == AppIdentity.helper
        }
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
            await network.start { [weak self] in await self?.networkChanged() }
            let center = NSWorkspace.shared.notificationCenter
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.WillSleepMessage.self) { [weak self] _ in
                guard let self else { return }; self.scheduled?.cancel()
                Task { await self.network.setSleeping(true); await self.coordinator.cancel() }
            })
            lifecycle.append(center.addObserver(of: NSWorkspace.shared, for: NSWorkspace.DidWakeMessage.self) { [weak self] _ in
                guard let self else { return }; Task { await self.network.setSleeping(false) }
            })
            schedule(after: 1)
        } catch {
            Logger(subsystem: AppIdentity.app, category: "Helper").error("Authenticated listener could not start.")
        }
    }
    private func handle(_ command: HelperRequest.Command) async {
        switch command {
        case .status: break
        case .cancel: scheduled?.cancel(); await coordinator.cancel(); schedule(after: 5)
        case .reload: await coordinator.cancel(); schedule(after: 1)
        case .check: await check(manual: true)
        }
    }
    private func check(manual: Bool = false, freshContext: Bool = false) async {
        do {
            let status = try await coordinator.check(manual: manual, freshContext: freshContext)
            let configuration = try store.configuration()
            schedule(after: max(5, status.scheduledDelay(configuration: configuration)))
        } catch { schedule(after: 30) }
    }
    private func schedule(after seconds: Double, freshContext: Bool = false) {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(seconds / 10, 2))) }
            catch { return }
            await self?.check(freshContext: freshContext)
        }
    }
    private func networkChanged() async {
        await coordinator.cancel(); schedule(after: 1, freshContext: true)
    }
}
