import Foundation
import Observation
import OSLog
import ServiceManagement
import KiteCore

/// Whether Kite opens at login. macOS keeps the setting as `SMAppService.mainApp`'s
/// status, separately from the background helper's registration, and Kite stores no
/// copy: someone can change it in System Settings too, so the screen that shows it calls
/// `refresh()`. Adapted from SwiftGuard's login item (fahlman/Kite#4).
@MainActor @Observable
final class LoginItem {
    /// What macOS said when last asked: at launch, after each change and at each `refresh()`.
    private(set) var state: LoginItemState
    /// macOS didn't confirm the last change asked for. The next change or `refresh()` clears it.
    private(set) var changeFailed = false
    /// A change is under way. Another isn't started until it ends, so the switch is disabled.
    private(set) var isChanging = false
    private let logger = Logger(subsystem: AppIdentity.app, category: "LoginItem")

    init() { state = LoginItemState(SMAppService.mainApp.status) }

    func refresh() {
        guard !isChanging else { return }
        changeFailed = false
        state = LoginItemState(SMAppService.mainApp.status)
    }

    func setOpensAtLogin(_ opens: Bool) async {
        guard !isChanging else { return }
        isChanging = true
        changeFailed = false
        defer { isChanging = false }
        let answer: NSError?
        do {
            if opens { try await Self.register() } else { try await Self.unregister() }
            answer = nil
        } catch { answer = error as NSError }
        let status = SMAppService.mainApp.status
        state = LoginItemState(status)
        guard !LoginItemState.confirms(opens, status: status, answer: answer) else { return }
        changeFailed = true
        let domain = answer?.domain ?? "none", code = answer?.code ?? 0
        logger.error("Open at Login \(opens ? "on" : "off", privacy: .public) not confirmed: status \(status.rawValue), error \(domain, privacy: .public) \(code)")
    }

    // Registering and unregistering wait for macOS, so they run off the main actor.
    @concurrent private nonisolated static func register() async throws {
        try SMAppService.mainApp.register()
    }

    @concurrent private nonisolated static func unregister() async throws {
        try await SMAppService.mainApp.unregister()
    }
}
