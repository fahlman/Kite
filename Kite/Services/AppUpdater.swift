import Foundation
import Observation
import OSLog
import Sparkle
import KiteCore

/// Updates installed copies of Kite, through Sparkle and its standard windows (fahlman/Kite#16).
/// It's off until `AppUpdateSettings` finds all it needs. While it's off, Sparkle isn't started,
/// and the panel shows nothing about new versions.
@MainActor @Observable
final class AppUpdater: NSObject {
    /// Whether Kite can look for new versions of itself.
    private(set) var isOn = false
    /// Whether a click can do anything now. It can't while Sparkle checks or downloads by itself.
    private(set) var canCheck = false
    /// Whether Sparkle has a new version waiting for the person's answer.
    private(set) var hasNewVersion = false
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    override init() {
        super.init()
        guard AppUpdateSettings.areComplete(in: Bundle.main.infoDictionary ?? [:]) else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
        // Letting the controller start the updater would show its own alert after a failure, about
        // something the person can't fix.
        do { try controller.updater.start() } catch {
            let failure = error as NSError
            Logger(subsystem: AppIdentity.app, category: "AppUpdater")
                .error("Sparkle didn't start: error \(failure.domain, privacy: .public) \(failure.code)")
            return
        }
        self.controller = controller
        isOn = true
        // Sparkle changes this property on the main thread only.
        observation = controller.updater.observe(\.canCheckForUpdates, options: .initial) { [weak self] updater, _ in
            MainActor.assumeIsolated { self?.canCheck = updater.canCheckForUpdates }
        }
    }

    /// Looks for a new version and says what it finds, or shows the one that's waiting.
    func check() {
        controller?.updater.checkForUpdates()
        Task { await OwnBundle.comeForward() }
    }
}

/// A new version that the daily check finds is announced in the panel. Left to itself, Sparkle
/// would open its window at once, and an app with no Dock icon opens it behind the others.
///
/// Sparkle calls these on the main thread, where its windows are.
extension AppUpdater: @MainActor SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        hasNewVersion = true
    }

    /// The person installed, skipped or put off the new version.
    func standardUserDriverWillFinishUpdateSession() {
        hasNewVersion = false
    }
}
