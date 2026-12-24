# Kite

Kite is a native macOS menu bar app that keeps existing Cloudflare A and
AAAA records aligned with the Mac’s current public addresses. The repository,
Xcode project, scheme and app are named Kite; the bundle identifier remains
`com.fahlsing.DDNS` so the app keeps its existing identity and data. The app is
planned to be a free download through GitHub. This is a development build. Its
source code is licensed under the [MIT License](LICENSE).

## Build and run

Requires Apple Silicon, macOS 27.3 and Xcode 27.3, which builds with its own
Swift 6.4.4. Development signing uses team `PUT2KYMV2W`. Xcode fetches two
packages, each at the exact commit the project pins: Kite's engine, the public
KiteEngine package (`fahlman/KiteEngine`), and
[Sparkle](https://sparkle-project.org), which will update installed copies. It
stays off in development builds.

```sh
./Scripts/build-and-run.swift --verify
xcodebuild -project Kite.xcodeproj -scheme Kite -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates test
```

The Codex Run action uses the same Swift build-and-run script. You can also open
`Kite.xcodeproj` and select the shared Kite scheme.
If background updates are enabled, turn them off and save in Settings before
rebuilding a changed helper under the same build number. Re-enable them after
launching the new build.

## Set up

Kite runs in the menu bar only, with no Dock icon, and opens no window when
it starts. Click the kite in the menu bar and choose **Set Up…** to open Settings.

Settings holds settings and status. Kite Help, which opens in Tips, explains
each part, including what Kite sends and where. The Help button in the panel,
on each Settings tab and in the record sheet opens the matching page.

1. In **Cloudflare**, save a token scoped to DNS editing for your chosen zones.
   The tab's Help button opens Kite Help's token page, which links to
   Cloudflare's own guide to creating API tokens. User and account API tokens both work.
   Once a record is saved, **Test Saved Token** checks that the token can read it, without
   changing DNS; it does not prove editing permission.
2. In **DNS Records**, add the zone ID, exact name and A or AAAA type of each
   existing record you want Kite to update.
3. In **General**, choose an interval (five minutes by default). Enable **Dry run**
   to preview first. Saving an enabled record with a valid token and dry run off
   permits actual updates.
4. Optionally enable **Keep updating when Kite is closed**. macOS may require
   approval in Login Items; Settings reports registration and helper health.
5. Optionally turn on **Open at Login** in **General**, so Kite appears in the
   menu bar whenever you log in. It takes effect at once, without saving.

Kite follows the Mac's light or dark appearance and its language. It comes in
English, German, Spanish, French, Italian, Japanese, Korean, Dutch, Brazilian
Portuguese, Russian, and Simplified and Traditional Chinese.

Closing Settings leaves Kite in the menu bar. Quit explains
whether background updates stay enabled. Updates require an awake Mac and a
logged-in user. Disabling background updates unregisters the helper.

**Follow current connection** is the default and uses normal macOS routing,
including a VPN or proxy. **Designated network only** pauses unless the saved
connection and its router match. It doesn't use the Wi-Fi name, so it needs no
Location permission. Unknown or ambiguous connections fail closed. This Mac’s
observed IPv6 address does not identify another LAN device. Kite never creates
or deletes DNS records or changes TTL, proxy state, comments or tags.

## Storage and privacy

Tokens stay in the shared macOS Data Protection Keychain. Configuration and the
latest sanitized results use binary property lists in the native App Group;
UI preferences use UserDefaults. JSON is limited to Cloudflare’s HTTP protocol.
The Apple String Catalog uses Xcode’s native source format. The app contacts
Cloudflare and ipify; there is no analytics or iCloud sync.

## Validation and remaining work

See [Docs/VALIDATION.md](Docs/VALIDATION.md) for exact revisions, checks and limits.
The development helper has been observed running with the UI closed and reading
the shared test credential; an unrelated signing identity was rejected. No live
DNS write has been used as a check. Wi-Fi/Ethernet restriction transitions,
locked-Keychain recovery, sleep/login, upgrades, Developer ID signing and
notarization still require validation. No release is published.

What Kite does and why: [PLAN.md](PLAN.md).
Toolchain, commands, checks and rules for agents: [REPO_AGENTS.md](REPO_AGENTS.md).
Work item: [fahlman/Kite#1](https://github.com/fahlman/Kite/issues/1).
