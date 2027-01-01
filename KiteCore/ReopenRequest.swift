import CoreServices
import Foundation

/// Tells Kite's own request to come forward from a person who opens Kite again.
///
/// Kite asks macOS to open it, because that brings it in front of the other apps. macOS then
/// reports the same thing as after a click on the Dock icon: that the running app was opened
/// again. So Kite's own request carries a label, in the Apple event that macOS passes on.
/// Going by the time of the request instead would lose a click made right after it.
public enum ReopenRequest {
    /// The parameter of the event that holds the label, `KtOw`.
    private static let label: AEKeyword = 0x4B74_4F77

    /// What macOS sends a running app that's opened again, with Kite's label in it.
    public static func own() -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(boolean: true), forKeyword: label)
        return event
    }

    /// Whether to show the person the new version of Kite: when one waits, and they opened Kite
    /// again themselves.
    /// - Parameter event: the event that's being handled. One without the label is a person's.
    public static func showsNewVersion(waiting: Bool, event: NSAppleEventDescriptor?) -> Bool {
        waiting && event?.paramDescriptor(forKeyword: label) == nil
    }
}
