import Foundation

/// Kite's rule for when it may look for new versions of itself.
///
/// Sparkle reads the feed address and the public key from the app's Info.plist, where
/// `Config/Kite.xcconfig` puts them. It would start without either: with no key it accepts any
/// update signed by the same developer, and with no feed each check fails. In a sandboxed app that
/// doesn't turn on Sparkle's launcher service, it would find and download an update and then fail
/// to install it. So Kite starts it only when all three are there.
public enum AppUpdateSettings {
    /// Whether an Info.plist names an HTTPS feed, holds an Ed25519 public key and lets Sparkle install.
    public static func areComplete(in info: [String: Any]) -> Bool {
        guard let address = info["SUFeedURL"] as? String, let feed = URL(string: address),
              feed.scheme == "https", feed.host()?.isEmpty == false,
              let key = info["SUPublicEDKey"] as? String,
              info["SUEnableInstallerLauncherService"] as? Bool == true else { return false }
        return Data(base64Encoded: key)?.count == 32
    }
}
