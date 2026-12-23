import Foundation
import LocalAuthentication
import Security
import KiteEngine

/// Kite's Cloudflare token, in a Keychain item that the app and helper share.
public struct CredentialStore: Sendable {
    public init() {}
    /// Whether a token is saved, even if Keychain won't hand it over now, as while it's locked.
    /// It asks for no data, so nothing decrypts the token.
    public var isSaved: Bool { SecItemCopyMatching(lookup as CFDictionary, nil) != errSecItemNotFound }
    public func read() throws -> String {
        var query = lookup
        query[kSecReturnData] = true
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
            throw DDNSError.invalidConfiguration(.tokenFormat)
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
    /// Finds the token without ever asking the person for anything.
    private var lookup: [CFString: Any] {
        let context = LAContext()
        context.interactionNotAllowed = true
        return base.merging([kSecMatchLimit: kSecMatchLimitOne, kSecUseAuthenticationContext: context]) { $1 }
    }
    private var base: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: AppIdentity.app + ".Cloudflare",
         kSecAttrAccount: "api-token", kSecAttrAccessGroup: AppIdentity.keychain,
         kSecUseDataProtectionKeychain: true, kSecAttrSynchronizable: false]
    }
}
