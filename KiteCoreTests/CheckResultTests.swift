import Foundation
import Testing
import KiteCore
import KiteEngine

/// What Kite says about a saved result as it ages.
@Suite struct CheckResultTests {
    private let configuration = Configuration()
    private let checked = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var interval: Double { Double(configuration.updateIntervalSeconds) }

    private func status(_ summary: UpdateStatus.Summary) -> UpdateStatus {
        var status = UpdateStatus()
        status.configurationRevision = configuration.revision; status.lastCheck = checked; status.summary = summary
        return status
    }

    /// A success may not stand as the state now once a check is overdue.
    @Test func aResultIsHistoricalOnceACheckIsOverdue() {
        let status = status(.allMatch)
        #expect(!status.isHistorical(for: configuration, now: checked))
        #expect(!status.isHistorical(for: configuration, now: checked + interval + 60))
        #expect(status.isHistorical(for: configuration, now: checked + interval + 61))
    }

    @Test func aResultOfOtherSettingsOrNoCheckIsHistorical() {
        var other = status(.allMatch); other.configurationRevision = UUID()
        #expect(other.isHistorical(for: configuration, now: checked))
        var never = status(.gettingStarted); never.lastCheck = nil
        #expect(never.isHistorical(for: configuration, now: checked))
    }

    /// The engine doesn't check again until an edit or a manual check, so a day later this is still
    /// what the person needs to know.
    @Test(arguments: [DDNSError.authentication, .missingToken, .keychain])
    func aCredentialProblemStaysTheReason(problem: DDNSError) {
        var status = status(.stopped(problem)); status.blockedRevision = configuration.revision
        #expect(status.holdReason(for: configuration, now: checked + 86_400) == problem)
        // Saved settings or a new token get a new revision, and with it a check.
        status.blockedRevision = UUID()
        #expect(status.holdReason(for: configuration, now: checked) == nil)
    }

    /// Whatever the last result was: a token test can be asked to wait too, and so can other settings.
    @Test func aServicesWaitIsTheReasonUntilItEnds() {
        let until = checked + 3_600
        var status = status(.allMatch); status.cooldownUntil = until; status.configurationRevision = UUID()
        #expect(status.holdReason(for: configuration, now: until - 1) == .rateLimited(until))
        #expect(status.holdReason(for: configuration, now: until) == nil)
    }

    @Test func aProblemOnlyThePersonCanEndComesFirst() {
        var status = status(.stopped(.authentication)); status.blockedRevision = configuration.revision
        status.cooldownUntil = checked + 3_600
        #expect(status.holdReason(for: configuration, now: checked) == .authentication)
    }

    @Test(arguments: [UpdateStatus.Summary.allMatch, .stopped(.timeout), .needAttention(failed: 1, of: 2)])
    func otherwiseChecksGoOn(summary: UpdateStatus.Summary) {
        #expect(status(summary).holdReason(for: configuration, now: checked) == nil)
    }
}
