import Foundation

/// Kite's rule for when it may look for new versions of itself.
///
/// Sparkle reads the feed address and the public key from the app's Info.plist, where
/// `Config/Kite.xcconfig` puts them. It would start without either: with no key it accepts any
/// update signed by the same developer, and with no feed each check fails. So Kite starts it only
/// when both are there.
public enum AppUpdateSettings {
    /// Whether an Info.plist names an HTTPS feed and holds an Ed25519 public key.
    public static func areComplete(in info: [String: Any]) -> Bool {
        guard let address = info["SUFeedURL"] as? String, let feed = URL(string: address),
              feed.scheme == "https", feed.host()?.isEmpty == false,
              let key = info["SUPublicEDKey"] as? String else { return false }
        return Data(base64Encoded: key)?.count == 32
    }
}
