import AppKit
import UserNotifications

/// Tells the person that Kite found a new version of itself, without interrupting them: until they
/// answer, Kite has a Dock icon with a badge, and one notification says why. Ryan chose this for
/// every app of his that otherwise lives only in the menu bar (AgentGuidelines#85), following
/// Sparkle's guide (https://sparkle-project.org/documentation/gentle-reminders).
///
/// The Dock icon is AppKit's, because SwiftUI can't show, hide or badge one.
@MainActor
final class NewVersionNotice {
    private nonisolated static let notification = "NewVersion"

    /// Whether Kite found a new version by itself, and the person hasn't answered yet.
    private(set) var isShown = false
    /// Whether they've looked at it, so it needs no notification.
    private var wasSeen = false
    private var asking: Task<Void, Never>?

    /// Shows the Dock icon at once, and the rest as soon as the person has answered macOS.
    func show(version: String) {
        isShown = true
        wasSeen = false
        NSApplication.shared.setActivationPolicy(.regular)
        asking?.cancel()
        asking = Task {
            await Self.askToNotify()
            guard !Task.isCancelled else { return }
            NSApplication.shared.dockTile.badgeLabel = "1"
            guard !wasSeen else { return }
            await Self.notify(version: version)
        }
    }

    /// Also puts Kite back in the menu bar only.
    func remove() {
        guard isShown else { return }
        isShown = false
        asking?.cancel()
        removeNotification()
        NSApplication.shared.dockTile.badgeLabel = nil
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func removeNotification() {
        wasSeen = true
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notification])
    }

    /// Waits for the person's answer. macOS asks them only the first time. The badge needs this
    /// permission too, and the Dock icon doesn't.
    nonisolated static func askToNotify() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge])
    }

    /// Does nothing without the person's permission.
    private nonisolated static func notify(version: String) async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "A new version of Kite is available")
        content.body = String(localized: "Click to choose when to install version \(version).")
        // The same identifier each time, so a later version replaces an unread notification.
        let request = UNNotificationRequest(identifier: notification, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// Whether the person clicked the notification, and didn't close it.
    nonisolated static func wasOpened(by response: UNNotificationResponse) -> Bool {
        response.notification.request.identifier == notification
            && response.actionIdentifier == UNNotificationDefaultActionIdentifier
    }
}
