import Foundation
import OSLog
import KiteEngine

// How Kite sets up KiteEngine: settings and status live in Kite's App Group, the
// token in Kite's Keychain item, and the engine logs under Kite's subsystem.

extension SharedStore {
    /// The folder that Kite's app and helper share.
    public static func live() throws -> Self {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppIdentity.group) else {
            throw DDNSError.storage
        }
        return try Self(directory: group.appending(path: "Library/Application Support/DDNS", directoryHint: .isDirectory))
    }

    /// Saves changed settings over the ones that are there. It reads the saved settings and
    /// status first, so it never replaces settings that Kite couldn't show, such as a newer
    /// version's (fahlman/Kite#27). The caller holds the run lock.
    public func replaceConfiguration(with configuration: Configuration) throws {
        _ = try self.configuration()
        _ = try status()
        try save(configuration)
    }
}

extension Configuration {
    /// These settings with a record added, or put in place of the one it was edited from. Throws
    /// if they couldn't be saved, for example because another record has the same name and type.
    public func saving(_ record: RecordConfiguration) throws -> Self {
        var result = self
        if let index = records.firstIndex(where: { $0.id == record.id }) { result.records[index] = record }
        else { result.records.append(record) }
        return try result.validated()
    }
}

extension UpdateCoordinator.Dependencies {
    /// Reads the token from Kite's Keychain item.
    public static let live = Self(token: { try CredentialStore().read() })
}

extension UpdateCoordinator {
    /// Kite's coordinator, in the app or the helper.
    public init(store: SharedStore, network: any NetworkEligibility, role: ExecutorRole,
                ownership: @escaping @Sendable () async -> Bool) {
        self.init(store: store, network: network, role: role, dependencies: .live,
                  logger: Logger(subsystem: AppIdentity.app, category: "Updates"), ownership: ownership)
    }
}
