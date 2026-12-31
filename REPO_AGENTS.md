# Kite (macOS DDNS client) — Project Profile

## Status and owning documents

Implementation is in progress in the PR stack tracked by work item #1.
Repository: https://github.com/fahlman/Kite. The Kite rename is on
`codex/kite-rename`, stacked on `claude/panel-and-help` (PR #12).
A tracked Xcode project now contains the app, the static `KiteCore` library,
the helper, and a Swift Testing target. The engine they share is the KiteEngine
package ([fahlman/KiteEngine](https://github.com/fahlman/KiteEngine)), which
moved out of `KiteCore` in [fahlman/Kite#14](https://github.com/fahlman/Kite/issues/14).
Distribution and independent review remain pending.

- Read `AGENTS.md` for the installed shared development rules and their linked
  workflow guides. `CLAUDE.md` points to that same entry point.
- Read `PLAN.md` for the product scope and requirements.
- This profile records the current plan and shared requirements. Unresolved
  design choices below are pending decisions, not approved implementation.
- Ryan's requests approved bootstrap and implementation. Current ownership,
  evidence and handoff are recorded in [fahlman/Kite#1](https://github.com/fahlman/Kite/issues/1).

## Purpose, scope, and identity

Build an MIT-licensed Cloudflare Dynamic DNS updater in Swift,
presented as a native SwiftUI menu bar app. An optional per-user background
helper performs scheduled updates while the UI app is closed.

- Public product name: **Kite**, chosen by Ryan on 2026-12-09
  ([fahlman/Kite#3](https://github.com/fahlman/Kite/issues/3)). The app is built
  as `Kite.app` and shows that name everywhere users see it. Ryan also requested
  the local and remote repository and everything in Xcode be renamed to Kite.
  This supersedes Aerostat. The existing bundle identifier and derived service,
  storage and Keychain identities remain stable. Ryan earlier rejected
  **Tether** because of the existing TetherDNS Cloudflare DDNS project, and
  **DynaLink** as too common.
- Product type: Mac app with shared business logic and a non-UI helper.
- Support Cloudflare only and explicitly configured, existing A/AAAA records.
- Approved network modes: **Follow current connection** is the default;
  **Designated network only** is an optional user-selected restriction. Both
  continue to track changing public addresses through the Mac's connection.
- Record creation, record deletion, a CLI, other providers, Intel builds, and
  support for macOS versions below the recorded minimum are outside the
  first-release scope.
- Approved source repository: **`fahlman/Kite`**, created during bootstrap as
  `fahlman/DDNS` and renamed on 2026-12-09. The primary local checkout is
  `/Users/ryan/Developer/Kite`.
  Keep source, history and downloads there. On 2026-12-21 Ryan chose its own
  Releases page for downloads, so there's no separate download repository
  ([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16), question 2).
- Approved app bundle identifier: **`com.fahlsing.DDNS`**. The display name does
  not need to match it. Keep this technical identity stable across branding
  changes; internal Xcode project, module, target, and scheme names may also be
  independent of the display name.
- Approved distribution channel: **GitHub Releases only**. On 2026-12-13 Ryan
  was asked whether Kite was still meant for the Mac App Store too, and he
  answered "GitHub only". Installed copies are to update through Sparkle
  ([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)).
- Approved pricing: **free**, including all planned features. Do not add
  purchases, subscriptions, paid tiers, or trial/payment flows to the planned
  app.
- Approved signing owner/team: **Ryan Fahlsing (`PUT2KYMV2W`)**. Set
  `DEVELOPMENT_TEAM = PUT2KYMV2W` for development and distribution.
- Derive helper, App Group, Keychain, and Mach-service identifiers from the
  approved app identity and team during bootstrap. The plan selects an App Group
  container and shared Keychain access; verify exact entitlements and access in
  the signed prototype. Development profiles for both executable identities are registered and verified.
  The Developer ID distribution signing configuration still requires acceptance.
  Use App Sandbox with minimal capabilities. Don't resolve a capability problem
  by disabling the sandbox; bring any demonstrated design constraint back to
  Ryan.
- Approved licensing choice: the **MIT License**, in `LICENSE` with the line
  "Copyright (c) 2026 Ryan Fahlsing". Ryan chose it on 2026-12-13
  ([fahlman/Kite#20](https://github.com/fahlman/Kite/issues/20)), replacing his
  earlier choice of no open-source license. Making the repository public follows
  the separate steps in that issue. The app stays free to download and use.
- Kite has one third-party dependency, Sparkle, which updates installed copies
  (see **App updates** below). Its other package, KiteEngine, is Ryan's own (see
  Architecture and ownership).

The plan records the naming review, the rejected names, and supporting sources.
Kite is an independent product name: describe Cloudflare compatibility
factually, with appropriate attribution, and give the app an original icon. The
menu bar and the panel's header show a kite: a custom symbol in
`Kite/Assets.xcassets`, made from Apple's custom-symbol template, which Ryan chose
on 2026-12-14 (fahlman/Kite#6). While a check runs, the menu bar shows circling
arrows instead. The app icon, which Finder, Login Items and Sparkle's windows
show, is `Kite/Kite.icon`, an Icon Composer document that both app
configurations select: a white kite on a blue sky, darker in the dark style. It's
the recommended one of three options on
[fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7930123000),
and Ryan can still change it; he judges it in a real build before a release.
The name does not change the approved `com.fahlsing.DDNS` bundle identifier.
Issue fahlman/Kite#3 records the naming decisions; its earlier
Aerostat checks do not establish availability of Kite. The official name search
remains before-public-release work.

## Native macOS requirements

Ryan explicitly requires macOS first and only, taking full advantage of native
features and APIs, and rejects JSON for app configuration. Apply these choices:

- Use modern stable Swift and macOS capabilities by default where they do not
  weaken the app. Assess correctness, reliability, security, accessibility,
  performance, and maintainability; document concrete drawbacks when choosing
  an alternative.
- Use SwiftUI scenes, Observation, native controls, keyboard/accessibility
  support, semantic appearance, and String Catalogs.
- Store ordinary UI preferences in `UserDefaults` / `@AppStorage`.
- Store shared structured configuration and status in versioned binary property
  lists through `PropertyListEncoder` / `PropertyListDecoder`. Use atomic writes
  in an App Group container located by `FileManager`, with the app as the only
  configuration writer. Derive IP family from record type.
- Keep tokens in Keychain. Cloudflare's JSON wire protocol belongs only to the
  API transport; do not introduce JSON/TOML configuration or persistence files.
- Use `SMAppService.agent(plistName:)` for the embedded per-user helper and Swift
  XPC with `XPCPeerRequirement` matching the team and expected signing identifier.
- Use `SMAppService.mainApp` for Open at Login. It registers the app itself,
  separately from the helper, and macOS keeps the setting.
- Use Foundation networking, Network framework change monitoring, typed
  `NSWorkspace` lifecycle messages, Unified Logging, and native testing tools.
- Keep KiteEngine and `KiteCore` macOS-specific and independent of SwiftUI and of
  when each process starts and stops. Do not introduce portability layers or a
  generic provider framework.

The product plan owns detailed behavior, defaults, and acceptance criteria;
update it and this profile together when a scoped decision changes them.

## Platform and toolchain

Use the latest stable macOS release, including point and patch updates, as the
minimum deployment target. The current minimum is macOS 27.3, on Apple Silicon
(`arm64`) only. Apply it to the app, helper, `KiteCore`, and test targets, and to
the KiteEngine package. Build the app with a tracked `.xcodeproj`; the standalone
KiteEngine package holds the shared engine and its tests, but must not replace
the app's Xcode project. Build with the
Swift compiler that comes with the recorded Xcode (see **Compiler** below) in
Swift 6 language mode. Use APIs available at the recorded
minimum directly; do not add older-OS compatibility branches, availability
fallbacks, or back-deployment shims. Do not use beta APIs.

Baseline verified on 2026-12-16:

| Setting | Required baseline / observed value |
| --- | --- |
| Xcode | 27.3, build `27C47` installed |
| Swift compiler | Apple Swift 6.4.4 (`swiftlang-6.4.4.3.6`), the compiler bundled with Xcode 27.3; no separate toolchain is selected |
| Swift language mode | Swift 6; enforced in project settings |
| macOS SDK | 27.3, the one in Xcode 27.3; the project names no SDK version (see **SDK** below) |
| Minimum deployment target | macOS 27.3, the latest stable release verified on 2026-12-16; enforced in project settings |
| Architectures | `arm64` only; enforced in project settings |

The inspection host runs macOS 27.3 (`26C62`) on `arm64`. Installed software
is not proof that the app builds or works. Read `Docs/VALIDATION.md` for the
exact committed builds, tests and native checks that actually ran.

Apple's [release list](https://developer.apple.com/news/releases/) shows Xcode
27.3 (`27C47`) and macOS 27.3 (`26C62`), both released on 2026-12-14, as the
newest final releases; the newer macOS 27.4 is a beta. Apple's
[Xcode requirements](https://developer.apple.com/xcode/system-requirements) list
Xcode 27.3 with the macOS 27.3 SDK, and Apple's
[security releases](https://support.apple.com/en-us/100100) name macOS 27.3 as
the latest macOS. Swift.org's [install page](https://www.swift.org/install/macos/)
offers Swift 6.4.4, the release Xcode 27.3 bundles.

**Compiler.** Kite builds with the Swift compiler that comes with the recorded
Xcode, Apple Swift 6.4.4 with Xcode 27.3, as the shared rules in `AGENTS.md`
(section 1) require for a project that builds a Mac app. Don't select a
toolchain with `-toolchain` or `TOOLCHAINS`; a compiler upgrade comes with a
newer stable Xcode.

**SDK.** The project sets `SDKROOT = macosx`, Xcode's default, which names no
version: each Xcode includes one macOS SDK, so the recorded Xcode decides it. A
versioned setting needs an SDK override on every build once a newer Xcode
replaces that SDK, as Xcode 27.3 did on 2026-12-15
([fahlman/Kite#22](https://github.com/fahlman/Kite/issues/22)).

Recheck the latest stable releases when implementation begins and during planned
toolchain upgrades. Update the minimum to that verified stable macOS release;
do not retain an older support floor. Record the compiler, language mode, SDK,
and minimum deployment target separately. The SDK and the minimum are distinct
settings: a point release such as macOS 27.2.1 can be the minimum without an SDK
of its own.

## Architecture and ownership

Bootstrap approved by Ryan's “build!” on 2026-11-30. Product name: Kite,
built as `Kite.app` by the `Kite` target and module;
repository `fahlman/Kite`; tracked project `Kite.xcodeproj`;
targets/modules `Kite`, `KiteCore`, `KiteHelper`, and `KiteCoreTests`. The
engine is the `KiteEngine` module from the public package `fahlman/KiteEngine`
(primary checkout `/Users/ryan/Developer/KiteEngine`), which the project pins to
an exact commit. Ryan split it out on 2026-12-09 so other Mac apps can use the
engine without Kite's menu bar design. Its own tests, including the
cross-process lock test, run in that repository.
The app target also links Sparkle, the one third-party dependency (see **App
updates** below); the helper and `KiteCore` don't. Shared data lives
in the FileManager-resolved App Group's Application Support directory. Derive
the Mac App Group as `PUT2KYMV2W.com.fahlsing.DDNS.shared`, shared Keychain
group `PUT2KYMV2W.com.fahlsing.DDNS`, helper identifier
`com.fahlsing.DDNS.Helper`, and Mach service
`PUT2KYMV2W.com.fahlsing.DDNS.shared.helper`. Development-signed shared access and authenticated IPC were verified; release
signing remains pending. The existing
`Library/Application Support/DDNS` directory inside the App Group is retained
so a name change does not discard configuration or status. The Help Book's
identifier also remains `com.fahlsing.DDNS.help`.
Both executable targets use App Sandbox, outgoing network access, the App
Group, and shared Keychain access. Neither requests location access: the
designated-network match doesn't use the Wi-Fi name, which macOS shows only to
a process with Location permission, and the helper can't get that permission.

Module responsibilities:

| Component | Owns | Allowed dependencies |
| --- | --- | --- |
| KiteEngine (package) | Non-secret configuration validation, IP discovery, Cloudflare requests, record matching/comparison/update decisions, pass coordination, the network policy, check scheduling rules shared by both executables (`CheckScheduler`, including the pending network-change rule), cross-process locking, saved settings and status in a folder its host chooses, sanitized diagnostics as typed reasons (never user-facing sentences) | Apple system frameworks and injected services only; no SwiftUI, app/helper lifecycle, or Kite identity, App Group, Keychain or XPC |
| `KiteCore` | Kite's identities (`AppIdentity`), the Keychain token (`CredentialStore`), its test (`testToken`), the App Group folder (`SharedStore.live()`), Kite's engine setup (token source and log subsystem), how changed settings replace saved ones (`replaceConfiguration(with:)`, never over settings it can't read), the helper's XPC messages, which requests it accepts and when a check asked of it has finished, which process runs the checks (`CheckOwner`), how the Mac's sleep, wake and network changes reach them (`CheckTriggers`), what a saved result may still say as it ages (`isHistorical(for:now:)`, `holdReason(for:now:)`), and the rules of the app that its tests need to reach: when to change the helper's registration (`HelperRegistrationChange`), when it may update itself (`AppUpdateSettings`), whether a person opened it again (`ReopenRequest`), what its one-line status says first (`StatusLine`), what macOS's answers mean for Open at Login (`LoginItemState`), what number someone typed (`Int(typed:locale:)`), what the Updates tab holds until it's saved (`UpdateEdits`) and which page of Kite Help each button opens (`HelpPage`) | KiteEngine and required macOS Security/XPC APIs, Service Management's status type, and AppKit's sleep and wake messages; no SwiftUI, and each executable decides when it starts and stops |
| Menu bar app | SwiftUI menu and Settings UI, Kite Help (`Kite/Kite.help`), presentation state, the localized words for the engine's typed reasons (`Kite/Services/Messages.swift`), user actions, configuration/credential edits, app lifecycle, Open at Login, starting and stopping local-mode checks, helper registration/status controls (`HelperRegistration`), updating itself (`AppUpdater`) | `KiteCore`, KiteEngine, Sparkle and required macOS UI/Service Management/XPC APIs |
| Background helper | Non-UI per-user lifecycle, authenticated XPC endpoint, and starting and stopping scheduled/manual checks in background mode | `KiteCore`, KiteEngine and required macOS service APIs; no dependency on the app UI |

Both executables use KiteEngine's update rules, set up through `KiteCore`.
Neither owns a second copy of those rules. KiteEngine and `KiteCore` must not
depend on either executable, and KiteEngine must not depend on `KiteCore`.
Change KiteEngine's behavior or saved formats together with `PLAN.md` and this
profile, and move Kite's pin to the reviewed result in its own Kite PR. Follow the
plan's single-scheduler modes, shared property-list ownership, and narrow XPC
contract. A Darwin file lock protects passes and configuration/credential edits
across both processes. Registration, runtime health, and DNS outcomes are
separate state; an enabled service alone is not evidence that it is running.

`Status.plist` is schema version 2, which saves typed reasons; version 1, from
development builds before fahlman/Kite#2's fixes, saved English sentences.
A file from an older version keeps only its scheduling guards: a server
cooldown, a credential or settings block, and the due date of the settings it
last checked, which every check must honor. Its sentences aren't read, and the
next check replaces them. A newer version's file is kept and not read, as the
plan requires. The same goes for `Configuration.plist`: while Kite can't read
its settings or status, the panel says why, Settings is disabled, and nothing is saved
over them ([fahlman/Kite#27](https://github.com/fahlman/Kite/issues/27)).

**The helper after an update.** Replacing the app replaces the helper inside
it, and macOS may not start the new helper until it's registered again
(`SMAppService.h`). So the app records the build number that last registered
the helper. At launch, if that isn't its own, it stops the checks, unregisters
the old helper, which ends it, and registers the new one. A launch also
registers a requested helper that's missing, or removes one that's no longer
requested, as when Kite quit during a save. It leaves a helper alone that
someone turned off in Login Items. So launching any copy of Kite can change the
registration that all copies share. Until Kite opens after an update, the old
helper keeps running, and after a restart macOS may start none.

A helper that can't start its XPC listener exits, and launchd starts it again,
at most every 30 seconds (`ThrottleInterval` in
`Config/com.fahlsing.DDNS.Helper.plist`).

**App updates.** Installed copies update through
[Sparkle](https://sparkle-project.org), which the shared rules require for an
app released on GitHub ([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)).

- The project pins 2.11.1 by its commit, `7653e0fd5fedeac1951de8059ca891396f8b808c`.
  That's also the oldest version Kite accepts. 2.11.0 closed a way out of the
  sandbox ([GHSA-rw5q-p75w-q253](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-rw5q-p75w-q253)),
  and 2.11.1 fixed memory errors in applying partial updates
  ([GHSA-gp69-q8j4-86h7](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-gp69-q8j4-86h7)).
  Sparkle is under the MIT License, with parts under similar ones. The app
  carries them in `Kite/Licenses/Sparkle License.txt`; replace that file when
  the pin moves.
- It's off. `AppUpdater` starts Sparkle only when `Config/Kite.xcconfig` gives
  both a feed address and a public key, and `Config/Kite-Info.plist` turns on
  Sparkle's launcher service. The key isn't there yet: Ryan approved it on
  2026-12-21, to be made once this feature is ready
  ([how](Docs/Releasing.md#kites-update-key)). Both are set for Release builds
  only, so a development copy never updates itself. While it's off, Kite shows
  nothing about new versions.
- The feed's address is `https://ryan.fahlsing.com/updates/kite/appcast.xml`,
  Ryan's choice of 2026-12-21 (#16, question 3). Never change it after the first
  release: installed copies keep asking there. The downloads it lists are on
  this repository's Releases page.
- Once it's on, the panel has **Check for Updates…** between **Settings…** and
  **Quit Kite**. Ryan chose the same words for every app that uses Sparkle on
  2026-12-21, although "updates" elsewhere in Kite are DNS updates. So keep the
  row apart from **Check Now,** and keep its help tag, which says it's about Kite
  itself.
- Sparkle asks once, the second time Kite opens, whether to look for new
  versions automatically. That's also Ryan's choice for every app that uses
  Sparkle, so leave `SUEnableAutomaticChecks` out: any value would answer for
  the person. After a yes, Kite looks once a day. After a no, only the menu
  command looks. **Check for updates automatically,** in Settings ▸ Updates next
  to Open at Login, changes the answer later. Its second line says it's about
  Kite itself. Ryan chose that switch for every app too.
- **When Kite finds a new version by itself,** it shows a Dock icon with a badge
  and sends one notification. A click on either opens Sparkle's window in front.
  The Dock icon stays until the person installs the version, puts it off or
  skips it. Ryan chose this on 2026-12-21 for every app of his that lives only in
  the menu bar, because a notice inside the menu is easy to miss.
  - It's the one exception to Kite having no Dock icon. `NewVersionNotice` owns
    how it looks, following
    [Sparkle's guide](https://sparkle-project.org/documentation/gentle-reminders).
  - Kite never opens Sparkle's window unasked. By itself, Sparkle would open it
    behind the other apps, or in front of them in the first seconds after Kite
    opens, such as at login.
  - SwiftUI doesn't report a click on the Dock icon, so `AppUpdater` is also the
    app's delegate. macOS reports Kite's own request to come forward the same
    way (`OwnBundle`), so that request carries a label in its Apple event
    (`ReopenRequest`), and a reopen without the label counts as a click.
  - Kite asks to send notifications only after a yes to automatic checks. The
    badge needs that permission too, and the Dock icon doesn't.
  - Someone who chooses **Check for Updates…** gets the window at once, with no
    Dock icon, badge or notification.
- These follow the shared rules'
  [One Sparkle standard](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/dependencies-and-releases.md#one-sparkle-standard).
- Every install is the person's choice (`SUAllowsAutomaticUpdates` is off).
- **Network access:** Kite looks for updates and downloads them itself, with the
  outgoing network access it already had for DNS updates
  (`com.apple.security.network.client` in `Config/Kite.entitlements`). So
  Sparkle's downloader service stays off. Ryan approved network access for
  updates on 2026-12-21, for every app that uses Sparkle.
- **Installing:** a sandboxed app can't replace itself, so Sparkle does it
  outside the sandbox. That takes its launcher service
  (`SUEnableInstallerLauncherService`), and two sandbox exceptions that let Kite
  reach Sparkle's installer, `com.fahlsing.DDNS-spks` and `-spki`
  ([Sparkle's guide](https://sparkle-project.org/documentation/sandboxing/)).
  Ryan approved Sparkle's update helper for his sandboxed apps on 2026-12-21, a
  separate answer from the one on network access. It covers these three settings
  and no other sandbox exception. Without them Sparkle would download an update
  and then fail to install it.
- Sparkle checks an update's signature before it unpacks it
  (`SUVerifyUpdateBeforeExtraction`), and refuses installer packages
  (`SUAllowsPackageUpdates`), which Kite never ships.
- The feed itself has to be signed with Kite's update key and name Kite
  (`SURequireSignedFeed` and `SURequireFeedBundleIdentifier`), so a change to the
  website alone can't alter what installed copies are told. That's stricter than
  the shared standard, which leaves it to each app.
  - Sparkle has one limit to that, on purpose. A copy that has found only wrongly
    signed feeds for 20 days reads one anyway, without its notes and links. The
    update itself still has to be signed with Kite's key or, as a disk image, with
    Ryan's Developer ID. Kite ships ZIPs, so that limit alone doesn't help if the
    key is lost ([Kite's update key](Docs/Releasing.md#kites-update-key)). Kite
    keeps the default (`SUSignedFeedFailureExpirationInterval`).

Use SwiftUI scenes and native controls first, including `MenuBarExtra` and a
dedicated Settings scene. Kite is one menu-bar-only app, as SwiftGuard is
([fahlman/Kite#4](https://github.com/fahlman/Kite/issues/4)): a launch shows only
the menu bar item, and Settings opens from the panel, never by itself at launch
or from an earlier session. Kite has a Dock icon only while a new version of
itself waits for an answer (**App updates** above). The panel follows
SwiftGuard's layout: a header with Help, the status and records, then commands
in menu-style rows with their shortcuts
([fahlman/Kite#11](https://github.com/fahlman/Kite/issues/11)). Keep any
necessary AppKit bridge narrow and document the missing SwiftUI capability.
Provide keyboard operation, accessibility, light/dark appearance, and
localization support in applicable features. A result that appears as text in a
window also goes to `announce(_:)` (`Kite/Views/Announcement.swift`), so
VoiceOver says it. So does a save that worked. Alerts speak for themselves. A
field for a number holds text, read when it's saved, because one bound to the
number keeps the old number when the text isn't one, and drops decimals, without
a word.

Settings holds settings and status. Explanations, including privacy, belong in
Kite Help, an Apple Help Book that Tips shows. The panel, each Settings tab
and the record sheet have a Help button that opens the matching page, through
`AppHelp` in `Kite/Services/AppHelp.swift`. `HelpPage` in `KiteCore` names the
pages, and a test checks that they exist. The pages link to `privacy.html`. Link
to Cloudflare's guides instead of repeating their steps, which change with
Cloudflare's screens (fahlman/Kite#8).

- The book lives in `Kite/Kite.help`. Xcode copies it whole into the app's
  Resources, and `CFBundleHelpBookFolder` and `CFBundleHelpBookName` in
  `Config/Kite-Info.plist` name it. macOS indexes local Help Books itself, so
  there is no bundled index or build phase. Pages share `Shared/help.css`.
- When pages change, raise `CFBundleVersion` and `CFBundleShortVersionString` in
  `Kite/Kite.help/Contents/Info.plist`.
- The Kite rename uses development app/helper version `0.1.1` (build `2`), set
  once for both in `Config/Kite.xcconfig`. The app version change gives Tips a
  new cache entry instead of showing the earlier Aerostat pages under the stable
  book ID.
- The app registers the book at launch. helpd then indexes it in the background
  (about 20 seconds in fahlman/Kite#11's runs), and until then an anchor lookup
  finds nothing. So Help buttons open pages by path with `AHGotoPage`, from
  Carbon's Help framework, rather than by anchor with SwiftUI's
  `HelpLink(anchor:)` (Codex-12-F1 on fahlman/Kite#12).
- helpd copies the book into Tips' cache, one copy per app ID, book ID and
  app version, and Tips keeps showing that copy. Users get a fresh copy with
  each new app version. On a development Mac, edited pages won't appear under
  the same app version. To see them, move
  `com.fahlsing.DDNS.com.fahlsing.DDNS.help*<app version>.help` out of
  `~/Library/Group Containers/group.com.apple.helpviewer.content/Library/Caches`,
  run `hiutil -P` (it quits Tips; its exit 5 "Defaults not cleared" is
  expected), raise the book's version, rebuild, and open the topic again after
  about 20 seconds. Until then Tips shows "The selected content is currently
  unavailable".

## Required behavior and safeguards

- Update only enabled records explicitly configured by the user. Never create
  or delete DNS records. Require exactly one matching existing record.
- Validate configuration and discovered IP addresses, including address
  family. Discovery failure must never produce an empty or invalid DNS update.
- Skip writes when the existing record content already matches. Preserve
  properties the updater does not own, including TTL, proxy state, comments,
  and tags; prefer supported partial updates.
- Provide dry-run behavior in both the UI and the shared update core.
- Persist the selected network policy in the shared configuration and enforce it
  for app/helper, scheduled, and manual checks. In designated-network mode, pause
  with a reason when the network does not match or its identity is unavailable.
  Revalidate before writes/retries, discard observations on context changes,
  and resume with fresh discovery while respecting shared cooldowns.
- Match a designated network independently of its changing public IP. Prove the
  native matching criteria, Wi-Fi/Ethernet and VPN/path transitions, permissions,
  and app-closed helper behavior in the signed prototype. The default follow
  mode must not require permissions needed only for network identity matching.
- First-release addresses come from the Mac's current internet egress over normal
  system routing, which may include a VPN/proxy exit. The app does not bypass a
  VPN or claim these observations identify another device's IPv6 address.
- Store API tokens only in Keychain. Never put secrets in settings, logs, IPC,
  process arguments, environment variables, or launch-agent property lists.
  Keychain failures must stop affected work safely without plaintext fallback.
- Prevent overlapping manual and scheduled passes within a process and between
  app/helper processes. Handle invalid input, network/API failures, sleep/wake,
  retries, and rate limits safely with bounded work.
- Make the helper optional, user-scoped, and controlled by supported Service
  Management APIs. Do not install a system daemon or require administrator
  privileges. Disabling background updates must stop and unregister it.
- Keep credential removal and record-configuration removal explicit and
  confirmable. Closing Settings must not quit the menu bar app.
- Describe when updates can run accurately. Do not promise updates while both
  executables are stopped, the user is logged out, or the Mac is shut down.
- Validate the app, helper, Keychain access, registration, and relevant lifecycle
  behavior on the recorded minimum macOS release before release. Earlier OS
  releases are outside the acceptance matrix.

## Remaining product and release decisions

Bootstrap followed `creating-a-project.md`. The tracked project, source repository,
and signed development identities now exist. The helper is an embedded background-only
app wrapper so it can carry the profile required for shared Keychain access; its
LaunchAgent still uses SMAppService. The public display name, Kite, doesn't
need to match these identifiers.

Ryan chose where downloads live, the first version number and the signing
certificate on 2026-12-21 (`Docs/Releasing.md`). What's still his is in
[the release plan](https://github.com/fahlman/Kite/issues/16#issuecomment-7795519471).

The plan now defines native persistence, scheduler ownership and transitions,
runtime-health reporting, bounded retries and intervals, both network policies
with follow-current as the default, family-specific plain-text IP discovery,
Cloudflare matching/update behavior, acceptance checks, and implementation
milestones. The first implementation milestone after
bootstrap is a signed app/helper proof of registration, XPC authentication,
shared storage, unattended Keychain access, and native network recognition with
its permissions. Verify the actual API update payload and platform behavior
during implementation; a plan is not test evidence.

Kite has one distribution build, released through GitHub. Validate its
signing/provisioning, helper lifecycle, shared storage, and Keychain access.
It uses Developer ID signing, hardened runtime, and notarization, with public
releases on this repository's own page. Installed copies will update through
Sparkle, tracked in
[fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16). The packaging and
publishing commands are in `Docs/Releasing.md`. Each release waits for
distribution acceptance and Ryan's approval.

## Choosing the checks

Ryan asked on 2026-12-16 for testing in proportion to each change
([fahlman/AgentGuidelines#45](https://github.com/fahlman/AgentGuidelines/issues/45)).
That's section 4 of `AGENTS.md` applied here, in three steps:

1. Run every check that this file or another maintained document requires for
   the change or its stage, including checks required only in certain cases,
   such as an issue's acceptance steps or a release's checks.
2. Then add only the checks that could catch what the change might break,
   directly or indirectly. A build setting can stop Kite from launching, or the
   helper from reaching its App Group or Keychain item, while every unit test
   passes.
3. Choose the smallest set of the checks below that covers those risks, and run
   each once, on the clean committed head.

A change to the app's, the engine's or the helper's behavior comes with tests
that check the new behavior and would fail without it, even when none of the
extra checks below fits. The author names the checks in the PR, with what was
left out and why. The reviewer reads the change and its recorded results rather
than rerunning them, and can require more with a finding that names what the
change could break that those checks miss.

| Change | Checks |
| --- | --- |
| Documents only, such as this file, the plan, the README or `Docs/VALIDATION.md` | The documentation check |
| A new Xcode, SDK or minimum macOS, with no other change | The fast check |
| Settings that reach how Kite is signed, identified or launched, or what the helper can reach, such as entitlements, identifiers, the App Group or `Info.plist` keys | The fast check, plus the native scenario the setting could break |
| App, engine or helper code | The fast check, plus each extra check below that guards what the change touches |

**The documentation check** builds and runs nothing. Read the change as GitHub
renders it, and check that each command, path, name, version and link it gives
exists and matches the code.

**The fast check** is one clean build and the unit tests: the **Build** and
**Tests** commands below, in a fresh worktree or with a new `-derivedDataPath`
folder, so nothing comes from an earlier build. Give both commands the same
folder, and open any app for that change from it too, or an older build can
answer instead. Record `xcodebuild -version`, `swift --version` and `sw_vers`
with the result.

**Extra checks.** Run each one only when the change touches what it guards.

- *A Help page's text:* read the page inside the built app.
- *How Help opens* (a Help button, the book's identity or its registration):
  one Help click from each place the change touches, on a build whose book
  macOS hasn't indexed yet, so the first click is a real first click.
- *The panel, Settings, windows, shortcuts, appearance or VoiceOver:* one look
  at what changed in the app from **Build and launch**, and Ryan's on-screen
  check where the look or behavior is his to accept.
- *The helper, XPC, Service Management, the Keychain or shared storage:* the
  native scenario the change affects, recorded in `Docs/VALIDATION.md`,
  following the helper notes under the commands below.
- *Fault patches:* for a change that fixes a bug or adds or changes a rule the
  tests guard. For each such rule, apply a temporary patch that breaks it, run
  the tests, and confirm from the log that the guarding tests fail on their
  assertions because of the fault. Then revert the patch, confirm the tree is
  clean, and never commit it.
- *Repeats:* for a change to timing or concurrency, to show a race is gone. Say
  how many runs and why.
- *The String Catalog export:* after user-visible text changes.

**Reusing a result.** Keep each result under the commit it ran on, and reuse it
for the same commit, settings and dependencies instead of running it again. A
later head that only adds validation records needs no new run. For a later head
that changes other documents, check its diff and links, cite the earlier run,
and say why its commands, settings and coverage still apply. When those
documents require a check that the earlier run didn't cover, that check stays
unverified until it runs.

**Light and hands-off.** A light check shows nothing on screen and times
nothing: builds, unit tests, the String Catalog export, and reading files in a
built app. A hands-off check needs the Mac to itself: anything that launches
Kite or uses the screen, including Help clicks and Ryan's on-screen checks, and
anything timed or repeated. Check the
[shared reservation list](https://github.com/fahlman/AgentGuidelines/issues/22)
before either kind. A light check waits until no reservation there is active. A
hands-off check also needs its own reservation, and one that needs Ryan is
booked with him.

## Build, test, and release commands

Run from the task checkout with Xcode 27.3 selected (`xcode-select`), using its
bundled Swift. Shared scheme: Kite.

Kite's two packages, KiteEngine and Sparkle, are each pinned in
`Kite.xcodeproj` to an exact commit (`kind = revision`), never a branch, version
range or local path. Xcode fetches them from the public `fahlman/KiteEngine` and
`sparkle-project/Sparkle` repositories. Sparkle's package names a prebuilt
framework on its GitHub release and that file's checksum, which Xcode checks.
The pins are the record: `Package.resolved` is ignored, as in SwiftGuard.
Kite's `main` pins only a reviewed commit on KiteEngine's `main`. When a change
moves that pin, also run KiteEngine's `swift test` at the pinned commit (see its
`REPO_AGENTS.md`) and record both results.

- Build: `xcodebuild -project Kite.xcodeproj -scheme Kite -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates build`
- Build and launch: `./Scripts/build-and-run.swift --verify` (`--debug`, `--logs`
  and `--telemetry` are described at the top of the script). Codex Run uses the
  same script without `--verify`, through `script/build_and_run.swift`. That
  file only passes on to the script, because Codex generates the Run action
  (`.codex/environments/environment.toml`) with the old path.
- Tests: `xcodebuild -project Kite.xcodeproj -scheme Kite -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates test`
  (Swift Testing, hostless test bundle). It checks that Kite's identities match
  its launch agent and entitlements, and the rules for registering the helper
  and for updating the app; the engine's tests run in KiteEngine.
- String Catalog sync: `xcodebuild -exportLocalizations -project Kite.xcodeproj -scheme Kite -localizationPath <scratch folder> -exportLanguage en -derivedDataPath .build/DerivedData`.
  Command-line builds don't add new strings to `Kite/Localizable.xcstrings`;
  this export does, in Xcode's format. Run it after changing user-visible text,
  commit the catalog, and discard the exported `.xcloc`.
- Before rebuilding a changed helper under the same build number, turn background
  updates off in Settings and save, so Service Management unregisters the old
  embedded service. Re-enable it after launching the new build. With a new build
  number, the launch registers the new helper itself. Release upgrade/relocation
  behavior is not yet accepted.
- Before the first native check of `Kite.app` on a Mac that has run
  `Aerostat.app`, make sure nothing of Aerostat's is still registered. The two
  share their identifiers, so a registration Aerostat left could answer in
  Kite's place. Delete no copy of Aerostat: that needs Ryan's explicit OK for
  that copy.
  1. If Aerostat is still there, open its Settings ▸ Updates. Turn off **Open at
     Login**, which applies at once. Turn off **Keep updating when Aerostat is
     closed** and click **Save Changes**; only the save unregisters the helper.
  2. Go on once that tab says "Updates run while Aerostat is open." Then quit
     Aerostat.
  3. Whether or not Aerostat was there, run
     `launchctl print gui/$UID/com.fahlsing.DDNS.Helper`. It must answer "Could
     not find service". System Settings ▸ General ▸ Login Items must show no
     Aerostat either.
  4. If step 2 or 3 shows anything else, the native check isn't clean. Leave
     everything in place, record what you saw in issue #1 and ask Ryan.
- Native helper/UI acceptance: inspect the signed running app and use its Settings;
  record each actual scenario in `Docs/VALIDATION.md` and issue #1.
- Automated GitHub checks: none yet. No runner with the required macOS 27.3,
  Xcode 27.3 and its Swift 6.4.4, and development signing has been configured. Local
  commands are required; do not pretend an older hosted image covers this baseline.
- Release package:
  `./Scripts/package-release.swift --identity <certificate-SHA-1> --app-profile <UUID> --helper-profile <UUID> --notarize <keychain-profile>`.
  - It archives the Release app from a new clone of the commit, and exports it
    with the Developer ID certificate and the two profiles Ryan approved. It
    then notarizes and staples it, and writes the ZIP, its `.sha256` and the
    commit in `dist/releases/Kite-X.Y.Z-macOS-arm64/`.
  - It publishes nothing.
  - It refuses a build that couldn't update itself, for want of a feed address
    or a key. The key is still missing.
  - `Docs/Releasing.md` says what it checks and what it needs from Ryan.
  - It signs with the certificate Ryan has now, his choice of 2026-12-21, which
    expires on 2027-02-01. The first run waits for the two profiles (#16's
    question 9) and the notarization login. It needs a Mac time booked with the
    manager.
  - On 2026-12-21 Ryan approved signing and notarizing his apps without asking
    him each time. That covers no new certificate, profile or credential, and
    only he types a password. No real run has tested either yet.
  - No publication process or release is approved.

Before builds/tests, reread the shared reservation list and inspect automatic
queues. Record every attempt and exact revision in issue #1 and/or
`Docs/VALIDATION.md`. Each section there names the evidence home for its attempts.
AppKit is used only for the Mac's sleep and wake (`CheckTriggers`), app
termination, bringing Kite forward when the panel opens Settings
(`Kite/Services/OwnBundle.swift`),
registering Kite Help at launch (`NSHelpManager`; SwiftUI can't register a
book), showing Kite in the Dock while a new version waits
(`Kite/Services/NewVersionNotice.swift`; SwiftUI can't show, hide or badge a Dock
icon, or report a click on it, so `AppUpdater` is the app's delegate), and
permission integration that SwiftUI does not expose. Help pages open
by path with Carbon's `AHGotoPage` (`Kite/Services/AppHelp.swift`), since
SwiftUI and AppKit open Help only by anchor. Having no Dock icon the rest of the
time is intentional.

### Release paths and the hold switch

As of 2026-12-21, nothing publishes a Kite release on its own. The repository
has no GitHub workflow, and no release has been published.

**The release hold** is any open issue in this repository with both the `release`
and `hold` labels. To set it, add both to an issue that says why and what ends
it. To end it, take `hold` off that issue. It stops every path here
([AgentGuidelines#56](https://github.com/fahlman/AgentGuidelines/pull/56)):

- **A tag or a release on GitHub.** `Scripts/publish-release.swift github` reads
  the hold before each write, and stops if one is set or it can't tell. A person
  with write access could also make either by hand, which no switch stops.
  Agents never do that.
- **The update feed on ryan.fahlsing.com.** Publishing a change to it there
  offers the version it lists to every installed copy, so it needs the same
  approval as the release. No script reads the hold for that change yet, so
  whoever merges it reads the hold first.

A hold that's only written down binds every path too.

### Release tags

Kite's release tags are annotated `X.Y.Z` tags with no `v`, such as `0.1.1`, like
KiteEngine's. There are none yet.

GitHub keeps a published version where it is: the ruleset "Protect release tags"
covers every tag (`~ALL`) and lets nobody delete, move or force-update one. It
has no exclusions and no bypass, and it doesn't stop a new tag. Ryan approved it
on 2026-12-21, and it's been on since that day. So a tag made by mistake can't be
taken back: check the commit before pushing one.

### Tools and where they live

The commands in this file and in `Docs/Releasing.md` need these tools. Steps
marked Ryan's need his password, sign-in or keys, and agents never do them for
him.

- **Xcode 27.3,** at `/Applications/Xcode.app` and selected with
  `xcode-select`.
  - It provides the macOS 27.3 SDK and `xcodebuild`, `swift`, `lldb` and `git`
    (Apple Git), and for releases `notarytool`, `stapler`, `lipo` and
    `dwarfdump`. The commands and scripts start them through the `/usr/bin`
    commands or `xcrun`, which pass to the selected Xcode.
  - To recover: reinstall Xcode 27.3 from Apple, then run
    `sudo xcode-select -s /Applications/Xcode.app` (Ryan's).
- **macOS:** `log`, `sw_vers`, `hiutil`, `env`, `xcode-select` and `xcrun`, all
  in `/usr/bin`, and `launchctl` in `/bin`. For releases, also `codesign`,
  `security`, `ditto`, `unzip` and `curl` in `/usr/bin`, and `spctl` in
  `/usr/sbin`.
  - There's nothing to install.
  - If one is missing or broken, stop and tell Ryan, since repairing macOS is
    his.
- **`gh`,** GitHub's command-line tool, at `/opt/local/bin/gh` from MacPorts,
  signed in to an account that can publish here. The publish script uses it.
  - To recover: `sudo port install gh`, then `gh auth login` (both Ryan's).
- **Sparkle's `generate_appcast`** comes with the Sparkle version Kite pins. The
  publish script has Xcode download it, so there's nothing to install.
- **Ryan's login keychain** holds the signing identities and keys for team
  `PUT2KYMV2W`: the Apple Development identity that Debug builds sign with,
  and the Developer ID Application identity for releases. Once he sets it up,
  it also holds the notarytool profile. Xcode's Accounts settings hold the
  account that `-allowProvisioningUpdates` uses, and Xcode's
  `~/Library/Developer/Xcode/UserData/Provisioning Profiles` holds the two
  Developer ID provisioning profiles for releases, once he makes them.
  - Only Ryan recovers them. He gets the certificates back through Xcode's
    Accounts settings or the Apple Developer website, the provisioning
    profiles from that website, and the notarytool profile with
    `xcrun notarytool store-credentials`.
  - Agents use them only through the commands here, and never create, export
    or regenerate them.
