import Foundation
import Testing
import KiteCore
import KiteEngine

/// When the app shows the result of a check it asked the helper for.
@Suite struct HelperCheckTests {
    private let configuration: Configuration
    private let earlier: UpdateStatus

    init() {
        configuration = Configuration()
        earlier = Self.status(of: configuration)
    }

    /// What the engine saves when a check of these settings ends.
    private static func status(of configuration: Configuration) -> UpdateStatus {
        var status = UpdateStatus()
        status.runID = UUID(); status.configurationRevision = configuration.revision
        return status
    }

    @Test func aNewCheckHasFinished() {
        let latest = Self.status(of: configuration)
        #expect(latest.isFinishedCheck(after: earlier, of: configuration))
        #expect(latest.isFinishedCheck(after: nil, of: configuration))
    }

    @Test func theEarlierCheckIsNotTheNewOne() {
        #expect(!earlier.isFinishedCheck(after: earlier, of: configuration))
        #expect(!UpdateStatus().isFinishedCheck(after: nil, of: configuration))
    }

    /// Until it ends, a check adds only the records it changed to the earlier check's result.
    @Test func aCheckPartWayThroughHasNotFinished() {
        var running = earlier
        running.outcomes = [RecordOutcome(id: UUID(), result: .unchanged)]; running.lastUpdate = Date()
        #expect(!running.isFinishedCheck(after: earlier, of: configuration))
    }

    @Test func aCheckOfOtherSettingsDoesNotCount() {
        var latest = Self.status(of: configuration); latest.configurationRevision = UUID()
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
