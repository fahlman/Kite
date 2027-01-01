import Foundation
import Testing
import KiteCore
import KiteEngine

/// How Kite changes its settings and token. The engine's tests cover saving the settings.
@Suite struct SettingsChangeTests {
    private static func record(_ name: String, _ type: RecordType = .A) -> RecordConfiguration {
        var record = RecordConfiguration()
        record.zoneID = String(repeating: "a", count: 32); record.name = name; record.type = type
        return record
    }

    @Test func aNewRecordIsAddedAndAnEditedOneStaysInPlace() throws {
        let first = Self.record("a.example.com"), second = Self.record("b.example.com")
        let settings = try Configuration().saving(first).saving(second)
        #expect(settings.records.map(\.name) == ["a.example.com", "b.example.com"])
        var edited = first; edited.name = "c.example.com"
        #expect(try settings.saving(edited).records.map(\.name) == ["c.example.com", "b.example.com"])
    }

    /// It's refused before Keychain is asked for anything.
    @Test(arguments: ["", "two words", "line\nbreak", String(repeating: "a", count: 4097)])
    func aTokenThatCannotBeOneIsRefused(token: String) {
        #expect(throws: DDNSError.invalidConfiguration(.tokenFormat)) { try CredentialStore().replace(token) }
    }

    /// The record sheet shows these reasons and stays open.
    @Test func aRecordThatCannotBeSavedIsRefused() throws {
        let settings = try Configuration().saving(Self.record("a.example.com"))
        #expect(throws: DDNSError.invalidConfiguration(.duplicateRecord)) {
            try settings.saving(Self.record("A.example.com."))
        }
        #expect(throws: DDNSError.invalidConfiguration(.fullDNSName)) { try settings.saving(Self.record("a")) }
        #expect(try settings.saving(Self.record("a.example.com", .AAAA)).records.count == 2)
    }
}
