import AppKit
import KiteEngine

/// Brings the Mac's sleep, wake and network changes to one process's checks. The app and the
/// helper each have one, so a change means the same to the checks whichever of them runs them.
@MainActor
public final class CheckTriggers {
    private let network: NetworkObserver
    private let scheduler: CheckScheduler
    private let workspace: NotificationCenter
    private var observations: [NotificationCenter.ObservationToken] = []

    /// - Parameter workspace: where the Mac's sleep and wake are announced. Tests use their own.
    public init(network: NetworkObserver, scheduler: CheckScheduler,
                workspace: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.network = network; self.scheduler = scheduler; self.workspace = workspace
    }

    /// From now on, a new check follows each change, and stops the one that's running. The observer
    /// reports the connection it finds first as a change too, so that plans the first check. Call it
    /// once, when the process is ready to check.
    public func start() async {
        await network.start { [weak self] in await self?.scheduler.networkChanged() }
        observations = [
            workspace.addObserver(of: NSWorkspace.shared, for: NSWorkspace.WillSleepMessage.self) { [weak self] _ in
                guard let self else { return }
                // The observer reports sleep and wake as changes too, and refuses checks in between.
                Task { await self.network.setSleeping(true) }
            },
            workspace.addObserver(of: NSWorkspace.shared, for: NSWorkspace.DidWakeMessage.self) { [weak self] _ in
                guard let self else { return }
                Task { await self.network.setSleeping(false) }
            },
        ]
    }
}
