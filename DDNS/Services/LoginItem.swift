import Foundation
import Observation
import OSLog
import ServiceManagement
import DDNSCore

/// Whether Aerostat opens at login. macOS keeps the setting as `SMAppService.mainApp`'s
/// status, separately from the background helper's registration, and Aerostat stores no
/// copy: someone can change it in System Settings too, so the screen that shows it calls
/// `refresh()`. Adapted from SwiftGuard's login item (fahlman/DDNS#4).
@MainActor @Observable
final class LoginItem {
    enum State: Equatable {
        case off
        case on
        /// Registered, and macOS waits for the person to allow it in Login Items.
        case needsApproval
        /// macOS reported a status this build doesn't know.
        case unavailable

        init(_ status: SMAppService.Status) {
            switch status {
            case .enabled: self = .on
            case .requiresApproval: self = .needsApproval
            // macOS documents "not found" as an error, but it also reports it for an app
            // that was never set to open at login, so it reads as off.
            case .notRegistered, .notFound: self = .off
            @unknown default: self = .unavailable
            }
        }
    }

    /// What macOS said when last asked: at launch, after each change and at each `refresh()`.
    private(set) var state: State
    /// macOS didn't confirm the last change asked for. The next change or `refresh()` clears it.
    private(set) var changeFailed = false
    /// A change is under way. Another isn't started until it ends, so the switch is disabled.
    private(set) var isChanging = false
    private let logger = Logger(subsystem: AppIdentity.app, category: "LoginItem")

    init() { state = State(SMAppService.mainApp.status) }

    func refresh() {
        guard !isChanging else { return }
        changeFailed = false
        state = State(SMAppService.mainApp.status)
    }

    func setOpensAtLogin(_ opens: Bool) async {
        guard !isChanging else { return }
        isChanging = true
        changeFailed = false
        defer { isChanging = false }
        // macOS also answers with an error when the change is already in place, so a
        // request is judged by the status that follows, not by its error alone.
        let answer: NSError?
        do {
            if opens { try await Self.register() } else { try await Self.unregister() }
            answer = nil
        } catch { answer = error as NSError }
        let status = SMAppService.mainApp.status
        state = State(status)
        guard !Self.confirms(opens, status: status, answer: answer) else { return }
        changeFailed = true
        let domain = answer?.domain ?? "none", code = answer?.code ?? 0
        logger.error("Open at Login \(opens ? "on" : "off", privacy: .public) not confirmed: status \(status.rawValue), error \(domain, privacy: .public) \(code)")
    }

    private static func confirms(_ opens: Bool, status: SMAppService.Status, answer: NSError?) -> Bool {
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

    // Registering and unregistering wait for macOS, so they run off the main actor.
    @concurrent private nonisolated static func register() async throws {
        try SMAppService.mainApp.register()
    }

    @concurrent private nonisolated static func unregister() async throws {
        try await SMAppService.mainApp.unregister()
    }
}
