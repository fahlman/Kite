import Foundation
import Testing
import KiteCore
import KiteEngine

/// What the Updates tab holds until Save Changes.
@Suite struct UpdateEditsTests {
    private static let network = NetworkBinding(kind: .wifi, interface: "en0", routerHardwareAddress: "00:00:5e:00:53:01")

    private static func settings() -> Configuration {
        var settings = Configuration()
        settings.updateIntervalSeconds = 86400; settings.backgroundUpdatesRequested = true
        settings.networkPolicy = .designated(network); settings.dryRun = true
        return settings
    }

    @Test func untouchedEditsChangeNothing() {
        for settings in [Configuration(), Self.settings()] {
            #expect(UpdateEdits(settings).applied(to: settings) == settings)
        }
    }

    /// Someone can edit this tab, add a record on another, then come back and save.
    @Test func savingKeepsARecordSavedMeanwhile() throws {
        var edits = UpdateEdits(Configuration())
        edits.interval = "600"; edits.backgroundUpdatesRequested = true; edits.dryRun = true
        edits.restrictsNetwork = true; edits.network = Self.network
        var record = RecordConfiguration()
        record.zoneID = String(repeating: "a", count: 32); record.name = "a.example.com"
        let current = try Configuration().saving(record)
        var expected = current
        expected.updateIntervalSeconds = 600; expected.backgroundUpdatesRequested = true; expected.dryRun = true
        expected.networkPolicy = .designated(Self.network)
        #expect(edits.applied(to: current) == expected)
    }

    /// The window drops unsaved edits only when the saved ones differ, so these must not.
    @Test func aSavedRecordOrANewRevisionIsNoEditHere() {
        var other = Self.settings()
        other.revision = UUID(); other.records = [RecordConfiguration()]
        #expect(UpdateEdits(other) == UpdateEdits(Self.settings()))
    }

    @Test func aNetworkMustBeChosenAndCanBeGivenUp() {
        var edits = UpdateEdits(Configuration())
        edits.restrictsNetwork = true
        #expect(edits.applied(to: Configuration()) == nil)
        let settings = Self.settings()
        edits = UpdateEdits(settings)
        edits.restrictsNetwork = false
        #expect(edits.applied(to: settings)?.networkPolicy == .followCurrent)
        edits.restrictsNetwork = true
        #expect(edits.applied(to: settings) == settings)
    }

    /// The save refuses it and names the limits, instead of keeping the old number without a word.
    @Test func anIntervalThatIsNoNumberIsRefused() throws {
        var edits = UpdateEdits(Configuration())
        edits.interval = "soon"
        let settings = try #require(edits.applied(to: Configuration()))
        #expect(throws: DDNSError.invalidConfiguration(.limits)) { try settings.validated() }
    }
}
