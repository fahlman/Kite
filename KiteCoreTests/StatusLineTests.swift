import Foundation
import Testing
import KiteCore
import KiteEngine

/// Which of the things Kite could say its one-line status says.
@Suite struct StatusLineTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let problem: LocalizedStringResource = "A problem"

    /// Everything is true at first, and then each ends in turn.
    @Test func whatStopsKiteComesBeforeTheLastResult() {
        let configuration = Configuration()
        // The last check was a day ago, and Cloudflare refused the token.
        var status = UpdateStatus()
        status.configurationRevision = configuration.revision; status.lastCheck = now - 86_400
        status.blockedRevision = configuration.revision; status.summary = .stopped(.authentication)
        func line(isChecking: Bool = false, problem: LocalizedStringResource? = nil, needsSetup: Bool = false,
                  helperIsSilent: Bool = false) -> StatusLine {
            StatusLine(isChecking: isChecking, problem: problem, needsSetup: needsSetup, helperIsSilent: helperIsSilent,
                       status: status, configuration: configuration, now: now)
        }
        #expect(line(isChecking: true, problem: problem, needsSetup: true, helperIsSilent: true) == .checking)
        #expect(line(problem: problem, needsSetup: true, helperIsSilent: true) == .problem(problem))
        #expect(line(needsSetup: true, helperIsSilent: true) == .needsRecord)
        #expect(line(helperIsSilent: true) == .held(.authentication))
        status.blockedRevision = nil; status.summary = .allMatch
        #expect(line() == .waiting)
        status.lastCheck = now
        #expect(line(helperIsSilent: true) == .waiting)
        #expect(line() == .result)
    }

    @Test func aRecordWithoutATokenNeedsTheToken() {
        var configuration = Configuration(); configuration.records = [RecordConfiguration()]
        #expect(StatusLine(isChecking: false, problem: nil, needsSetup: true, helperIsSilent: false,
                           status: UpdateStatus(), configuration: configuration, now: now) == .needsToken)
    }
}
