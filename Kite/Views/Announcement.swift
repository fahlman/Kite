import Accessibility
import Foundation

/// Has VoiceOver say a result that appears somewhere other than the control that asked for it.
/// VoiceOver reads an alert by itself, but not text that appears in a window.
@MainActor func announce(_ message: LocalizedStringResource) {
    AccessibilityNotification.Announcement(String(localized: message)).post()
}
