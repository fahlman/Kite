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

    /// Both lists are complete, so a lost sandbox or an added exception fails here. The packaging script can't notice
    /// either one: it compares the signed app with these same files.
    @Test(arguments: [
        ("Kite.entitlements", ["com.apple.security.temporary-exception.mach-lookup.global-name"]),
        ("KiteHelper.entitlements", []),
    ] as [(String, [String])])
    func entitlementsMatch(file: String, itsOwn: [String]) throws {
        let entitlements = try ConfigFolder.propertyList(file)
        #expect(entitlements.keys.sorted() == (itsOwn + [
            "com.apple.security.app-sandbox", "com.apple.security.application-groups",
            "com.apple.security.network.client", "keychain-access-groups",
        ]).sorted())
        #expect(entitlements["com.apple.security.app-sandbox"] as? Bool == true)
        #expect(entitlements["com.apple.security.network.client"] as? Bool == true)
        #expect(entitlements["com.apple.security.application-groups"] as? [String] == [AppIdentity.group])
        #expect(entitlements["keychain-access-groups"] as? [String] == [AppIdentity.keychain])
    }
}
