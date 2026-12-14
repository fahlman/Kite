import Foundation
import Testing
import KiteCore

/// Kite's launch agent and entitlements repeat `AppIdentity`'s values. If a
/// rename changes one but not the others, the helper can't register or accept
/// the app's connection, or the two processes lose their shared settings and
/// token.
@Suite struct AppIdentityTests {
    private static let config = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Config", directoryHint: .isDirectory)

    private func propertyList(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.config.appending(path: name))
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func launchAgentMatches() throws {
        let agent = try propertyList(AppIdentity.agentPlist)
        #expect(agent["Label"] as? String == AppIdentity.helper)
        #expect(agent["AssociatedBundleIdentifiers"] as? [String] == [AppIdentity.app])
        #expect((agent["MachServices"] as? [String: Bool]) == [AppIdentity.service: true])
    }

    @Test(arguments: ["Kite.entitlements", "KiteHelper.entitlements"])
    func entitlementsMatch(file: String) throws {
        let entitlements = try propertyList(file)
        #expect(entitlements["com.apple.security.application-groups"] as? [String] == [AppIdentity.group])
        #expect(entitlements["keychain-access-groups"] as? [String] == [AppIdentity.keychain])
    }
}
