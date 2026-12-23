import Foundation
import Testing
import KiteCore
import KiteEngine

/// When the app shows the result of a check it asked the helper for.
@Suite struct HelperCheckTests {
    private let configuration: Configuration
    private let earlier: UpdateStatus

    init() {
        var configuration = Configuration()
        // Two records that are checked, and one that's turned off.
        configuration.records = (0..<3).map { index in
            var record = RecordConfiguration(); record.enabled = index < 2
            return record
        }
        self.configuration = configuration
        earlier = Self.status(of: configuration, outcomes: 2)
    }

    private static func status(of configuration: Configuration, outcomes: Int) -> UpdateStatus {
        var status = UpdateStatus()
        status.runID = UUID(); status.configurationRevision = configuration.revision
        status.outcomes = configuration.records.prefix(outcomes).map { RecordOutcome(id: $0.id, result: .unchanged) }
        return status
    }

    @Test func aNewCheckOfEveryEnabledRecordHasFinished() {
        let latest = Self.status(of: configuration, outcomes: 2)
        #expect(latest.isFinishedCheck(after: earlier, of: configuration))
        #expect(latest.isFinishedCheck(after: nil, of: configuration))
    }

    @Test func theEarlierCheckIsNotTheNewOne() {
        #expect(!earlier.isFinishedCheck(after: earlier, of: configuration))
        #expect(!UpdateStatus().isFinishedCheck(after: nil, of: configuration))
    }

    @Test func aCheckPartWayThroughHasNotFinished() {
        #expect(!Self.status(of: configuration, outcomes: 1).isFinishedCheck(after: earlier, of: configuration))
    }

    /// The helper was already checking when it was asked, so the request joined that check.
    @Test func theCheckThatWasRunningCountsOnceItEnds() {
        var running = Self.status(of: configuration, outcomes: 1)
        let started = running
        #expect(!running.isFinishedCheck(after: started, of: configuration))
        running.outcomes.append(RecordOutcome(id: configuration.records[1].id, result: .unchanged))
        #expect(running.isFinishedCheck(after: started, of: configuration))
    }

    @Test func aCheckOfOtherSettingsDoesNotCount() {
        var latest = Self.status(of: configuration, outcomes: 2); latest.configurationRevision = UUID()
        #expect(!latest.isFinishedCheck(after: earlier, of: configuration))
    }

    @Test(arguments: [HelperRequest.Command.check, .reload])
    func theHelperActsOnlyForTheSettingsTheAppMeant(command: HelperRequest.Command) {
        #expect(HelperRequest(command, revision: configuration.revision).isAccepted(revision: configuration.revision))
        #expect(!HelperRequest(command, revision: UUID()).isAccepted(revision: configuration.revision))
        #expect(!HelperRequest(command).isAccepted(revision: configuration.revision))
        // Settings the helper can't read are nobody's.
        #expect(!HelperRequest(command).isAccepted(revision: nil))
    }

    @Test(arguments: [HelperRequest.Command.status, .cancel])
    func theHelperAlwaysAnswersAndStops(command: HelperRequest.Command) {
        #expect(HelperRequest(command).isAccepted(revision: configuration.revision))
        #expect(HelperRequest(command).isAccepted(revision: nil))
    }

    /// It answers, but it runs no checks.
    @Test func aHelperThatCannotReadTheSettingsOrStatusHasAProblem() {
        func reply(_ revision: UUID?, _ status: UpdateStatus?) -> HelperReply {
            HelperReply(id: UUID(), accepted: true, revision: revision, status: status, credentialAvailable: true)
        }
        #expect(reply(configuration.revision, earlier).problem == nil)
        #expect(reply(nil, earlier).problem == .storage)
        #expect(reply(configuration.revision, nil).problem == .storage)
    }
}
