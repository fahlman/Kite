/// Kite's identities. The launch agent and both entitlements files in `Config/`
/// repeat them; `AppIdentityTests` checks that they still match.
public enum AppIdentity {
    public static let app = "com.fahlsing.DDNS"
    public static let helper = "com.fahlsing.DDNS.Helper"
    public static let group = "PUT2KYMV2W.com.fahlsing.DDNS.shared"
    public static let keychain = "PUT2KYMV2W.com.fahlsing.DDNS"
    public static let service = group + ".helper"
    public static let agentPlist = helper + ".plist"
}
