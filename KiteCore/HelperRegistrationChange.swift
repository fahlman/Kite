import ServiceManagement

/// What Kite changes so that macOS runs the background helper when the settings ask for it, and
/// runs the copy inside this version of Kite.
public enum HelperRegistrationChange: Equatable, Sendable {
    case none, register, unregister
    /// Unregister the helper, then register it again.
    case renew

    /// - Parameters:
    ///   - requested: whether the settings ask for background updates.
    ///   - status: what macOS says about the helper now.
    ///   - registeredBuild: the build of Kite that last registered the helper, if known.
    ///   - build: the build of Kite that's running.
    public init(requested: Bool, status: SMAppService.Status, registeredBuild: String?, build: String) {
        switch (requested, status) {
        case (true, .enabled):
            // An update replaces the helper inside the app. macOS may not start the new one until
            // it's registered again, and the old one keeps running until then (SMAppService.h).
            self = registeredBuild == build ? .none : .renew
        case (true, .requiresApproval):
            // Someone turned Kite off in Login Items, and only they can turn it on again there.
            self = .none
        case (true, _): self = .register
        case (false, .enabled), (false, .requiresApproval): self = .unregister
        case (false, _): self = .none
        }
    }
}
