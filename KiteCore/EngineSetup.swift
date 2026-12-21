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
