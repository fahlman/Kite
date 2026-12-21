import Foundation
import LocalAuthentication
import Security
import KiteEngine

/// Kite's Cloudflare token, in a Keychain item that the app and helper share.
public struct CredentialStore: Sendable {
    public init() {}
    /// Whether a token is saved, even if Keychain won't hand it over now, as while it's locked.
    public var isSaved: Bool {
        do { _ = try read(); return true }
        catch DDNSError.missingToken { return false }
        catch { return true }
    }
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
    private var base: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: AppIdentity.app + ".Cloudflare",
         kSecAttrAccount: "api-token", kSecAttrAccessGroup: AppIdentity.keychain,
         kSecUseDataProtectionKeychain: true, kSecAttrSynchronizable: false]
    }
}
