import Foundation
import Darwin
import LocalAuthentication

public struct SharedStore: Sendable {
    public let directory: URL
    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }
    public static func live() throws -> Self {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppIdentity.group) else {
            throw DDNSError.storage
        }
        return try Self(directory: group.appending(path: "Library/Application Support/DDNS", directoryHint: .isDirectory))
    }
    public func configuration() throws -> Configuration {
        let configuration: Configuration = try read("Configuration.plist") ?? Configuration()
        return try configuration.validated()
    }
    public func status() throws -> UpdateStatus {
        let status: UpdateStatus = try read("Status.plist") ?? UpdateStatus()
        guard status.schemaVersion == 1 else { throw DDNSError.unsupportedSchema }
        return status
    }
    public func save(_ configuration: Configuration) throws { try write(configuration.validated(), "Configuration.plist") }
    public func save(_ status: UpdateStatus) throws { try write(status, "Status.plist") }
    private func read<T: Decodable>(_ name: String) throws -> T? {
        let path = directory.appending(path: name)
        do {
            let data = try Data(contentsOf: path)
            guard data.count <= 1_048_576 else { throw DDNSError.storage }
            return try PropertyListDecoder().decode(T.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        catch { throw DDNSError.storage }
    }
    private func write<T: Encodable>(_ value: T, _ name: String) throws {
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        let data = try encoder.encode(value)
        try data.write(to: directory.appending(path: name), options: [.atomic, .completeFileProtectionUnlessOpen])
    }
    public func lock() throws -> RunLock { try RunLock(url: directory.appending(path: "Run.lock")) }
}

// A fresh file descriptor per acquisition is essential: flock ownership is tied to
// the open file description, not a Swift actor or a stored process identifier.
public final class RunLock: Sendable {
    private let descriptor: Int32
    public init(url: URL) throws {
        let fd = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw DDNSError.storage }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let error = errno; close(fd)
            throw error == EWOULDBLOCK ? DDNSError.busy : DDNSError.storage
        }
        descriptor = fd
    }
    deinit { flock(descriptor, LOCK_UN); close(descriptor) }
}

public struct CredentialStore: Sendable {
    public init() {}
    public func read() throws -> String {
        var query = base
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext] = context
        var value: CFTypeRef?
        let result = SecItemCopyMatching(query as CFDictionary, &value)
        if result == errSecItemNotFound { throw DDNSError.missingToken }
        guard result == errSecSuccess, let data = value as? Data, let token = String(data: data, encoding: .utf8) else {
            throw DDNSError.keychain(result)
        }
        return token
    }
    public func replace(_ token: String) throws {
        guard (1...4096).contains(token.utf8.count), !token.contains(where: \.isWhitespace) else {
            throw DDNSError.invalidConfiguration("Paste a single API token without spaces.")
        }
        let attributes: [CFString: Any] = [kSecValueData: Data(token.utf8)]
        var result = SecItemUpdate(base as CFDictionary, attributes as CFDictionary)
        if result == errSecItemNotFound {
            var item = base
            item[kSecValueData] = Data(token.utf8)
            item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            result = SecItemAdd(item as CFDictionary, nil)
        }
        guard result == errSecSuccess else { throw DDNSError.keychain(result) }
    }
    public func remove() throws {
        let result = SecItemDelete(base as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw DDNSError.keychain(result) }
    }
    private var base: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: AppIdentity.app + ".Cloudflare",
         kSecAttrAccount: "api-token", kSecAttrAccessGroup: AppIdentity.keychain,
         kSecUseDataProtectionKeychain: true, kSecAttrSynchronizable: false]
    }
}

import Security
