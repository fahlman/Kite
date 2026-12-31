import ServiceManagement
import Testing
import KiteCore

/// When Kite registers its background helper, and when it leaves it alone.
@Suite struct HelperRegistrationChangeTests {
    private func change(requested: Bool, _ status: SMAppService.Status, registeredBuild: String? = "2") -> HelperRegistrationChange {
        HelperRegistrationChange(requested: requested, status: status, registeredBuild: registeredBuild, build: "2")
    }

    @Test func thisVersionsHelperStays() {
        #expect(change(requested: true, .enabled) == .none)
    }

    /// After an update, or if no version recorded registering the helper. A build number that
    /// went down, as when someone puts an earlier version back, counts too.
    @Test(arguments: ["1", "3", nil])
    func anotherVersionsHelperIsRenewed(registeredBuild: String?) {
        #expect(change(requested: true, .enabled, registeredBuild: registeredBuild) == .renew)
    }

    /// Whatever build registered it before, such as when a renewal was interrupted halfway.
    @Test(arguments: [SMAppService.Status.notRegistered, .notFound], ["1", "2", nil])
    func aMissingHelperIsRegistered(status: SMAppService.Status, registeredBuild: String?) {
        #expect(change(requested: true, status, registeredBuild: registeredBuild) == .register)
    }

    /// Someone turned Kite off in Login Items, so registering again would only fail or nag.
    @Test(arguments: ["1", "2", nil])
    func aRefusedHelperIsLeftAlone(registeredBuild: String?) {
        #expect(change(requested: true, .requiresApproval, registeredBuild: registeredBuild) == .none)
    }

    /// Exactly one of them checks. The helper refuses when the settings don't ask for it.
    @Test(arguments: [SMAppService.Status.notRegistered, .enabled, .requiresApproval, .notFound])
    func theAppChecksUnlessTheHelperBothMayAndShould(status: SMAppService.Status) {
        #expect(CheckOwner(requested: true, status: status) == (status == .enabled ? .helper : .app))
        #expect(CheckOwner(requested: false, status: status) == .app)
    }

    @Test func theHelperGoesWhenNotRequested() {
        #expect(change(requested: false, .enabled) == .unregister)
        #expect(change(requested: false, .enabled, registeredBuild: "1") == .unregister)
        #expect(change(requested: false, .requiresApproval) == .unregister)
        #expect(change(requested: false, .notRegistered) == .none)
        #expect(change(requested: false, .notFound) == .none)
    }
}
