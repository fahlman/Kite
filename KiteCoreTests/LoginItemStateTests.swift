import Foundation
import ServiceManagement
import Testing
import KiteCore

/// What macOS's answers say about Open at Login.
@Suite struct LoginItemStateTests {
    private let nothingToTurnOff = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorJobNotFound))
    private let refusal = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorInternalFailure))

    /// macOS says "not found" for an app that was never set to open at login.
    @Test func theSwitchFollowsMacOS() {
        #expect(LoginItemState(.enabled) == .on)
        #expect(LoginItemState(.requiresApproval) == .needsApproval)
        #expect(LoginItemState(.notRegistered) == .off)
        #expect(LoginItemState(.notFound) == .off)
    }

    /// macOS can answer with an error when Kite already opens at login.
    @Test func turningItOnIsJudgedByWhatFollows() {
        for answer in [nil, refusal] {
            #expect(LoginItemState.confirms(true, status: .enabled, answer: answer))
            #expect(LoginItemState.confirms(true, status: .requiresApproval, answer: answer))
            #expect(!LoginItemState.confirms(true, status: .notRegistered, answer: answer))
            #expect(!LoginItemState.confirms(true, status: .notFound, answer: answer))
        }
    }

    @Test func turningItOffIsJudgedByWhatFollows() {
        for answer in [nil, refusal] {
            #expect(LoginItemState.confirms(false, status: .notRegistered, answer: answer))
            #expect(!LoginItemState.confirms(false, status: .enabled, answer: answer))
            #expect(!LoginItemState.confirms(false, status: .requiresApproval, answer: answer))
        }
    }

    /// It could also mean that macOS failed and lost the login item.
    @Test func notFoundAfterTurningItOffNeedsMacOSToAgree() {
        #expect(LoginItemState.confirms(false, status: .notFound, answer: nil))
        #expect(LoginItemState.confirms(false, status: .notFound, answer: nothingToTurnOff))
        #expect(!LoginItemState.confirms(false, status: .notFound, answer: refusal))
        // The same code from another part of macOS means something else.
        let elsewhere = NSError(domain: NSCocoaErrorDomain, code: nothingToTurnOff.code)
        #expect(!LoginItemState.confirms(false, status: .notFound, answer: elsewhere))
    }
}
