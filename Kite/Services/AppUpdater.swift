import Foundation
import OSLog
import Sparkle
import KiteCore

/// Updates installed copies of Kite, through Sparkle and its standard windows (fahlman/Kite#16).
/// It's off until `Config/Kite.xcconfig` names a feed and a key, and then Sparkle isn't started.
@MainActor
final class AppUpdater {
    private let controller: SPUStandardUpdaterController?

    init() {
        guard AppUpdateSettings.areComplete(in: Bundle.main.infoDictionary ?? [:]) else { controller = nil; return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        // Letting the controller start the updater would show its own alert after a failure, about
        // something the person can't fix.
        do { try controller.updater.start() } catch {
            let failure = error as NSError
            Logger(subsystem: AppIdentity.app, category: "AppUpdater")
                .error("Sparkle didn't start: error \(failure.domain, privacy: .public) \(failure.code)")
        }
    }
}
