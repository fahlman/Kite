import Foundation
import ServiceManagement

/// Whether Kite opens at login, as macOS's status for it says.
public enum LoginItemState: Equatable, Sendable {
    case off
    case on
    /// Registered, and macOS waits for the person to allow it in Login Items.
    case needsApproval
    /// macOS reported a status this build doesn't know.
    case unavailable

    public init(_ status: SMAppService.Status) {
        switch status {
        case .enabled: self = .on
        case .requiresApproval: self = .needsApproval
        // macOS documents "not found" as an error, but it also reports it for an app
        // that was never set to open at login, so it reads as off.
        case .notRegistered, .notFound: self = .off
        @unknown default: self = .unavailable
        }
    }

    /// Whether macOS did what was asked. It also answers with an error when the change is already
    /// in place, so a request is judged by the status that follows, not by its error alone.
    /// - Parameters:
    ///   - opens: what was asked: to open at login, or not to.
    ///   - status: what macOS says since.
    ///   - answer: the error macOS answered the request with, if any.
    public static func confirms(_ opens: Bool, status: SMAppService.Status, answer: NSError?) -> Bool {
        switch (opens, status) {
        case (true, .enabled), (true, .requiresApproval), (false, .notRegistered):
            true
        case (false, .notFound):
            // After a turn-off, "not found" proves nothing by itself: macOS may have failed
            // and lost the login item. It counts only if macOS took the request, or said
            // there was nothing to turn off.
            answer == nil || (answer?.domain == SMAppServiceErrorDomain && answer?.code == kSMErrorJobNotFound)
        default:
            false
        }
    }
}
