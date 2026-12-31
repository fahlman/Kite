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

    /// Kite loads its settings and status together, so it shows no settings when only the status
    /// can't be read. Good settings must survive that too.
    @Test(arguments: [UpdateStatus.currentSchema + 1, nil])
    func goodSettingsAreKeptWhenTheStatusCannotBeRead(schema: Int?) throws {
        let store = try Self.makeStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var settings = Configuration(); settings.updateIntervalSeconds = 600
        try store.save(settings)
        var newer = UpdateStatus()
        if let schema { newer.schemaVersion = schema }
        let status = schema == nil ? Data("not a status".utf8) : try PropertyListEncoder().encode(newer)
        try status.write(to: store.directory.appending(path: "Status.plist"))
        #expect(throws: schema == nil ? DDNSError.storage : .unsupportedSchema) {
            try store.replaceConfiguration(with: Configuration())
        }
        #expect(try store.configuration() == settings)
    }
}
