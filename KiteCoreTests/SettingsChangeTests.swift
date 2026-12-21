import Foundation
import Testing
import KiteCore
import KiteEngine

/// How Kite changes its saved settings.
@Suite struct SettingsChangeTests {
    /// A store in a new temporary folder.
    private static func makeStore() throws -> SharedStore {
        try SharedStore(directory: .temporaryDirectory.appending(path: "KiteCoreTests-\(UUID().uuidString)"))
    }

    private static func record(_ name: String, _ type: RecordType = .A) -> RecordConfiguration {
        var record = RecordConfiguration()
        record.zoneID = String(repeating: "a", count: 32); record.name = name; record.type = type
        return record
    }

    @Test func settingsReplaceTheOnesThatWereSaved() throws {
        let store = try Self.makeStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var settings = Configuration()
        try store.replaceConfiguration(with: settings)
        settings.updateIntervalSeconds = 600
        try store.replaceConfiguration(with: settings)
        #expect(try store.configuration() == settings)
    }

    /// Settings from a newer version of Kite, and a file that isn't settings at all.
    @Test(arguments: [2, nil])
    func settingsThatCannotBeReadAreKept(schema: Int?) throws {
        let store = try Self.makeStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = store.directory.appending(path: "Configuration.plist")
        var newer = Configuration()
        if let schema { newer.schemaVersion = schema }
        let saved = schema == nil ? Data("not settings".utf8) : try PropertyListEncoder().encode(newer)
        try saved.write(to: file)
        #expect(throws: schema == nil ? DDNSError.storage : .unsupportedSchema) {
            try store.replaceConfiguration(with: Configuration())
        }
        #expect(try Data(contentsOf: file) == saved)
    }

    @Test func aNewRecordIsAddedAndAnEditedOneStaysInPlace() throws {
        let first = Self.record("a.example.com"), second = Self.record("b.example.com")
        let settings = try Configuration().saving(first).saving(second)
        #expect(settings.records.map(\.name) == ["a.example.com", "b.example.com"])
        var edited = first; edited.name = "c.example.com"
        #expect(try settings.saving(edited).records.map(\.name) == ["c.example.com", "b.example.com"])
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
