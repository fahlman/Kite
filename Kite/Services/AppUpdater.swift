import AppKit
import Observation
import OSLog
import Sparkle
import UserNotifications
import KiteCore

/// Updates installed copies of Kite, through Sparkle and its standard windows (fahlman/Kite#16).
/// It's off until `AppUpdateSettings` finds all it needs. While it's off, Sparkle isn't started,
/// and Kite shows nothing about new versions.
///
/// It's also the app's delegate, only because SwiftUI doesn't report a click on the Dock icon.
@MainActor @Observable
final class AppUpdater: NSObject {
    /// Whether Kite can look for new versions of itself.
    private(set) var isOn = false
    /// Whether a click can do anything now. It can't while Sparkle checks or downloads by itself.
    private(set) var canCheck = false
    /// Whether Kite looks for new versions by itself. Sparkle keeps this setting, and asks for it
    /// once, the second time Kite opens.
    private(set) var checksAutomatically = false
    /// Whether a click still waits for Sparkle to be able to check.
    @ObservationIgnored private var clickWaits = false
    @ObservationIgnored private let notice = NewVersionNotice()
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    override init() {
        super.init()
        guard AppUpdateSettings.areComplete(in: Bundle.main.infoDictionary ?? [:]) else { return }
        // Now, because macOS wants it before Kite finishes launching: a click on the notification
        // may be what opened Kite.
        UNUserNotificationCenter.current().delegate = self
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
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
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
        observations = [
            // Sparkle changes this property on the main thread only.
            controller.updater.observe(\.canCheckForUpdates, options: .initial) { [weak self] updater, _ in
                MainActor.assumeIsolated { self?.canCheck = updater.canCheckForUpdates }
                // In a turn of its own, because Sparkle says it's ready just before it is.
                Task { @MainActor [weak self] in
                    if let self, clickWaits { check() }
                }
            },
            // This one follows Kite's saved settings, which can change on any thread.
            controller.updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let updater = self.controller?.updater else { return }
                    checksAutomatically = updater.automaticallyChecksForUpdates
                }
            },
        ]
    }

    /// Looks for a new version and says what it finds, or shows the one that's waiting.
    ///
    /// While Sparkle checks by itself it ignores this, so the click waits until it's done. That's
    /// how it is when a click on the notification is what opened Kite.
    func check() {
        guard let updater = controller?.updater else { return }
        clickWaits = !updater.canCheckForUpdates
        guard !clickWaits else { return }
        updater.checkForUpdates()
        Task { await OwnBundle.comeForward() }
    }

    func setChecksAutomatically(_ checks: Bool) {
        controller?.updater.automaticallyChecksForUpdates = checks
        checksAutomatically = checks
    }
}

extension AppUpdater: SPUUpdaterDelegate {
    /// Sparkle plans a check only for someone who said yes to automatic ones, so Kite asks to send
    /// notifications no earlier than this. Without a plan, because the first check is due at once,
    /// the notice itself asks.
    func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
        Task { await NewVersionNotice.askToNotify() }
    }
}

/// Sparkle calls these on the main thread, where its windows are.
extension AppUpdater: @MainActor SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Never, so Sparkle's window waits for a click. By itself Sparkle would open it behind the
    /// other apps, or in front of them in the first seconds after Kite opens, such as at login.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    /// Someone who asked for this check gets Sparkle's window at once, so they need no notice.
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        notice.show(version: update.displayVersionString)
    }

    /// The person is looking at Sparkle's window. The Dock icon stays until they answer it.
    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        notice.removeNotification()
    }

    /// The person installed, skipped or put off the new version, or something went wrong.
    func standardUserDriverWillFinishUpdateSession() {
        notice.remove()
    }
}

extension AppUpdater: NSApplicationDelegate {
    /// A click on the Dock icon, or opening Kite again in Finder, shows the version that waits.
    /// Otherwise, as when Kite itself asked to come forward, macOS and SwiftUI do what they always do.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        guard ReopenRequest.showsNewVersion(waiting: notice.isShown, event: event) else { return true }
        controller?.updater.checkForUpdates()
        return false
    }
}

/// macOS doesn't promise which thread it calls these on.
extension AppUpdater: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        if NewVersionNotice.wasOpened(by: response) { Task { @MainActor in check() } }
        completionHandler()
    }

    /// Without this, macOS shows no notification while one of Kite's own windows is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
