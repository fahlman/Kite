import Foundation
import Testing
import KiteCore

/// How Kite's app is set up to update itself through Sparkle.
@Suite struct AppUpdateTests {
    /// 32 zero bytes: the size of an Ed25519 key, but nobody's key.
    private static let key = Data(count: 32).base64EncodedString()
    private static let feed = "https://example.com/appcast.xml"

    @Test func aFeedAKeyAndTheInstallerTurnUpdatesOn() {
        #expect(AppUpdateSettings.areComplete(in: Self.info(["SUFeedURL": Self.feed, "SUPublicEDKey": Self.key])))
    }

    /// Kite would offer an update and then fail to install it.
    @Test(arguments: [false, nil] as [Bool?])
    func withoutTheInstallerTheyStayOff(installer: Bool?) {
        let complete = ["SUFeedURL": Self.feed, "SUPublicEDKey": Self.key]
        #expect(!AppUpdateSettings.areComplete(in: Self.info(complete, installer: installer)))
    }

    /// The empty settings leave "https://" and no key in the Info.plist.
    @Test(arguments: [
        ["SUFeedURL": "https://", "SUPublicEDKey": ""],
        ["SUFeedURL": "https://", "SUPublicEDKey": Self.key],
        ["SUFeedURL": Self.feed, "SUPublicEDKey": ""],
        ["SUFeedURL": Self.feed],
        ["SUPublicEDKey": Self.key],
        ["SUFeedURL": "http://example.com/appcast.xml", "SUPublicEDKey": Self.key],
        ["SUFeedURL": Self.feed, "SUPublicEDKey": "not a key"],
        ["SUFeedURL": Self.feed, "SUPublicEDKey": Data(count: 31).base64EncodedString()],
        [:],
    ] as [[String: String]])
    func anythingLessKeepsThemOff(info: [String: String]) {
        #expect(!AppUpdateSettings.areComplete(in: Self.info(info)))
    }

    private static func info(_ values: [String: String], installer: Bool? = true) -> [String: Any] {
        var info: [String: Any] = values
        info["SUEnableInstallerLauncherService"] = installer
        return info
    }

    /// Kite looks for new versions by itself only after a yes, and never installs one unasked.
    @Test func newVersionsAreNeitherLookedForNorInstalledUnasked() throws {
        let info = try ConfigFolder.propertyList("Kite-Info.plist")
        // Any value here, true or false, would answer Sparkle's question for the person.
        #expect(!info.keys.contains("SUEnableAutomaticChecks"))
        #expect(info["SUAllowsAutomaticUpdates"] as? Bool == false)
        // A day is Sparkle's own interval, so a setting here would be a different one.
        #expect(!info.keys.contains("SUScheduledCheckInterval"))
    }

    /// The feed is on a website, so installed copies use it only if it's signed with Kite's key and
    /// names Kite. Sparkle doesn't start if it must check the feed but not each download first.
    @Test func onlyKitesOwnSignedFeedAndDownloadsCount() throws {
        let info = try ConfigFolder.propertyList("Kite-Info.plist")
        for key in ["SURequireSignedFeed", "SURequireFeedBundleIdentifier", "SUVerifyUpdateBeforeExtraction"] {
            #expect(info[key] as? Bool == true, "\(key)")
        }
        #expect(info["SUAllowsPackageUpdates"] as? Bool == false)
    }

    /// A sandboxed app can't replace itself. Sparkle's launcher service does that, and the app
    /// reaches its installer through two service names made from the app's identifier.
    @Test func theSandboxLetsSparkleInstall() throws {
        let info = try ConfigFolder.propertyList("Kite-Info.plist")
        #expect(info["SUEnableInstallerLauncherService"] as? Bool == true)
        let entitlements = try ConfigFolder.propertyList("Kite.entitlements")
        let services = entitlements["com.apple.security.temporary-exception.mach-lookup.global-name"] as? [String]
        #expect(services == [AppIdentity.app + "-spks", AppIdentity.app + "-spki"])
    }

    /// The app compares its own build number to know whether the helper changed, so both must
    /// take theirs from the one setting, which no target may override.
    @Test func theHelperHasTheAppsBuildNumber() throws {
        for file in ["Kite-Info.plist", "KiteHelper-Info.plist"] {
            let info = try ConfigFolder.propertyList(file)
            #expect(info["CFBundleVersion"] as? String == "$(CURRENT_PROJECT_VERSION)")
        }
        let project = ConfigFolder.url.deletingLastPathComponent().appending(path: "Kite.xcodeproj/project.pbxproj")
        #expect(try !String(contentsOf: project, encoding: .utf8).contains("CURRENT_PROJECT_VERSION"))
    }
}
