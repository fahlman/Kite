import ServiceManagement

/// Which process runs the checks.
public enum CheckOwner: Equatable, Sendable {
    case app, helper

    /// The helper has them only while the settings ask for it and macOS runs it. The helper refuses
    /// to check when the settings don't ask for it, so the app may not leave the checks to one that
    /// macOS merely still has registered, as when turning it off failed: nobody would check.
    ///
    /// - Parameters:
    ///   - requested: whether the settings ask for background updates.
    ///   - status: what macOS says about the helper now.
    public init(requested: Bool, status: SMAppService.Status) {
        self = requested && status == .enabled ? .helper : .app
    }
}
