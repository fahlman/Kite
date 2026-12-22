import AppKit
import UserNotifications

/// Tells the person that Kite found a new version of itself, without interrupting them: until they
/// answer, Kite has a Dock icon with a badge, and one notification says why. Ryan chose this for
/// every app of his that otherwise lives only in the menu bar (AgentGuidelines#85), following
/// Sparkle's guide (https://sparkle-project.org/documentation/gentle-reminders).
///
/// The Dock icon is AppKit's, because SwiftUI can't show, hide or badge one.
enum NewVersionNotice {
    private static let notification = "NewVersion"

    @MainActor static func show(version: String) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.dockTile.badgeLabel = "1"
        let content = UNMutableNotificationContent()
        content.title = String(localized: "A new version of Kite is available")
        content.body = String(localized: "Click to choose when to install version \(version).")
        // The same identifier each time, so a later version replaces an unread notification.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notification, content: content, trigger: nil))
    }

    /// Also puts Kite back in the menu bar only.
    @MainActor static func remove() {
        removeNotification()
        NSApplication.shared.dockTile.badgeLabel = nil
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    static func removeNotification() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notification])
    }

    /// macOS asks the person only the first time. The badge needs this permission too, and the
    /// Dock icon doesn't.
    static func askToNotify() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge]) { _, _ in }
    }

    /// Whether the person clicked the notification, and didn't close it.
    static func wasOpened(by response: UNNotificationResponse) -> Bool {
        response.notification.request.identifier == notification
            && response.actionIdentifier == UNNotificationDefaultActionIdentifier
    }
}
