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
        let status = self.status(.allMatch)
        #expect(!status.isHistorical(for: configuration, now: checked))
        #expect(!status.isHistorical(for: configuration, now: checked + interval + 60))
        #expect(status.isHistorical(for: configuration, now: checked + interval + 61))
    }

    @Test func aResultOfOtherSettingsOrNoCheckIsHistorical() {
        var other = self.status(.allMatch); other.configurationRevision = UUID()
        #expect(other.isHistorical(for: configuration, now: checked))
        var never = self.status(.gettingStarted); never.lastCheck = nil
        #expect(never.isHistorical(for: configuration, now: checked))
    }

    /// A check that's part way through has the earlier check's summary, such as "all match".
    @Test func anUnfinishedCheckIsHistorical() {
        var configuration = self.configuration
        configuration.records = (0..<3).map { index in
            var record = RecordConfiguration(); record.enabled = index < 2
            return record
        }
        var status = self.status(.allMatch)
        status.outcomes = [RecordOutcome(id: configuration.records[0].id, result: .unchanged)]
        #expect(status.isHistorical(for: configuration, now: checked))
        status.outcomes.append(RecordOutcome(id: configuration.records[1].id, result: .unchanged))
        #expect(!status.isHistorical(for: configuration, now: checked))
    }

    /// The app looks again soon only while a result is on its way.
    @Test func aCheckIsAwaitedUntilItEndsUnlessSomethingHoldsItBack() {
        #expect(!status(.allMatch).awaitsCheck(of: configuration, now: checked))
        // Overdue isn't on its way: the helper may not be running.
        #expect(!status(.allMatch).awaitsCheck(of: configuration, now: checked + 86_400))
        var saved = status(.allMatch); saved.configurationRevision = UUID()
        #expect(saved.awaitsCheck(of: configuration, now: checked))
        saved.cooldownUntil = checked + 60
        #expect(!saved.awaitsCheck(of: configuration, now: checked))
    }

    /// The engine doesn't check again until an edit or a manual check, so a day later this is still
    /// what the person needs to know.
    @Test(arguments: [DDNSError.authentication, .missingToken, .keychain(-25308)])
    func aCredentialProblemStaysTheReason(problem: DDNSError) {
        var status = self.status(.stopped(problem)); status.blockedRevision = configuration.revision
        #expect(status.holdReason(for: configuration, now: checked + 86_400) == problem)
        // Saved settings or a new token get a new revision, and with it a check.
        status.blockedRevision = UUID()
        #expect(status.holdReason(for: configuration, now: checked) == nil)
    }

    /// Whatever the last result was: a token test can be asked to wait too, and so can other settings.
    @Test func aServicesWaitIsTheReasonUntilItEnds() {
        let until = checked + 3_600
        var status = self.status(.allMatch); status.cooldownUntil = until; status.configurationRevision = UUID()
        #expect(status.holdReason(for: configuration, now: until - 1) == .rateLimited(until))
        #expect(status.holdReason(for: configuration, now: until) == nil)
    }

    @Test func aProblemOnlyThePersonCanEndComesFirst() {
        var status = self.status(.stopped(.authentication)); status.blockedRevision = configuration.revision
        status.cooldownUntil = checked + 3_600
        #expect(status.holdReason(for: configuration, now: checked) == .authentication)
    }

    @Test(arguments: [UpdateStatus.Summary.allMatch, .stopped(.timeout), .needAttention(failed: 1, of: 2)])
    func otherwiseChecksGoOn(summary: UpdateStatus.Summary) {
        #expect(self.status(summary).holdReason(for: configuration, now: checked) == nil)
    }
}
