import Foundation
import Testing
import KiteCore

/// Reads the files in `Config/` that Kite is built with.
enum ConfigFolder {
    static let url = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Config", directoryHint: .isDirectory)

    static func propertyList(_ name: String) throws -> [String: Any] {
        try propertyList(at: url.appending(path: name))
    }

    static func propertyList(at file: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: file)
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }
}

/// Kite's launch agent and entitlements repeat `AppIdentity`'s values. If a
/// rename changes one but not the others, the helper can't register or accept
/// the app's connection, or the two processes lose their shared settings and
/// token.
@Suite struct AppIdentityTests {
    @Test func launchAgentMatches() throws {
        let agent = try ConfigFolder.propertyList(AppIdentity.agentPlist)
        #expect(agent["Label"] as? String == AppIdentity.helper)
        #expect(agent["AssociatedBundleIdentifiers"] as? [String] == [AppIdentity.app])
        #expect((agent["MachServices"] as? [String: Bool]) == [AppIdentity.service: true])
    }

    @Test(arguments: ["Kite.entitlements", "KiteHelper.entitlements"])
    func entitlementsMatch(file: String) throws {
        let entitlements = try ConfigFolder.propertyList(file)
        #expect(entitlements["com.apple.security.application-groups"] as? [String] == [AppIdentity.group])
        #expect(entitlements["keychain-access-groups"] as? [String] == [AppIdentity.keychain])
    }
}
