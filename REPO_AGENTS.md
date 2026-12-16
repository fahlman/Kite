# Aerostat (macOS DDNS client) — Project Profile

## Status and owning documents

Implementation is in progress on `codex/native-app` in the isolated Codex
checkout. Repository: https://github.com/fahlman/DDNS; work item #1.
A tracked Xcode project now contains the app, static shared core, helper, and
Swift Testing target. Distribution and independent review remain pending.

- Read `AGENTS.md` for the installed shared development rules and their linked
  workflow guides. `CLAUDE.md` points to that same entry point.
- Read `CLOUDFLARE_DDNS_PLAN.md` for the product scope and requirements.
- This profile records the current plan and shared requirements. Unresolved
  design choices below are pending decisions, not approved implementation.
- Ryan's requests approved bootstrap and implementation. Current ownership,
  evidence and handoff are recorded in [fahlman/DDNS#1](https://github.com/fahlman/DDNS/issues/1).

## Purpose, scope, and identity

Build an MIT-licensed Cloudflare Dynamic DNS updater in Swift,
presented as a native SwiftUI menu bar app. An optional per-user background
helper performs scheduled updates while the UI app is closed.

- Public product name: **Aerostat**, chosen by Ryan on 2026-12-04
  ([fahlman/DDNS#3](https://github.com/fahlman/DDNS/issues/3)). The app is built
  as `Aerostat.app` and shows that name everywhere users see it. The private
  repository, Xcode project, targets, modules, scheme, bundle identifier and the
  identifiers derived from it keep the name `DDNS`. Ryan earlier rejected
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
- Approved source repository: **`fahlman/DDNS`**, created during bootstrap.
  Keep source/history there. A separate public download repository for packaged
  apps and public release material was proposed to keep downloads reachable
  while source access was restricted. Ryan will decide whether downloads need a
  separate repository and, if so, its name; the proposal was
  `fahlman/DDNS-Releases`.
- Approved app bundle identifier: **`com.fahlsing.DDNS`**. The display name does
  not need to match it. Keep this technical identity stable across branding
  changes; internal Xcode project, module, target, and scheme names may also be
  independent of the display name.
- Approved distribution channels: both GitHub Releases and the Mac App Store.
- Approved pricing: **free through both channels**, including all planned
  features. Do not add purchases, subscriptions, paid tiers, or trial/payment
  flows to the planned app.
- Approved signing owner/team: **Ryan Fahlsing (`PUT2KYMV2W`)**. Set
  `DEVELOPMENT_TEAM = PUT2KYMV2W` for development and both distribution channels.
- Derive helper, App Group, Keychain, and Mach-service identifiers from the
  approved app identity and team during bootstrap. The plan selects an App Group
  container and shared Keychain access; verify exact entitlements and access in
  the signed prototype. Development profiles for both executable identities are registered and verified.
  Both distribution signing configurations still require acceptance.
  Use App Sandbox with minimal capabilities in both builds. The Mac App Store
  build cannot resolve a capability problem by disabling its sandbox; bring any
  demonstrated design constraint back to Ryan.
- Approved licensing choice: the **MIT License**, in `LICENSE` with the line
  "Copyright (c) 2026 Ryan Fahlsing". Ryan chose it on 2026-12-13
  ([fahlman/Kite#20](https://github.com/fahlman/Kite/issues/20)), replacing his
  earlier choice of no open-source license. Making the repository public follows
  the separate steps in that issue. The app stays free to download and use.
- No third-party dependencies have been selected.

The plan records the naming review, the rejected names, and supporting sources.
Aerostat is an independent product name: describe Cloudflare compatibility
factually, with appropriate attribution, and give the app an original icon. The
menu bar and the panel's header show a kite: a custom symbol in
`DDNS/Assets.xcassets`, made from Apple's custom-symbol template, which Ryan chose
on 2026-12-14 (fahlman/Kite#6). While a check runs, the menu bar shows circling
arrows instead.
The name does not reopen the approved `com.fahlsing.DDNS` bundle identifier or
`fahlman/DDNS` source destination. If Ryan chooses a separate download
repository, confirm its name before creating it. The name's informal checks are in
fahlman/DDNS#3; it is not cleared until the official USPTO search is run and the
name is reserved in App Store Connect, both before public release.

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
- Keep the shared core macOS-specific and independent of SwiftUI/lifecycle.
  Do not introduce portability layers or a generic provider framework.

The product plan owns detailed behavior, defaults, and acceptance criteria;
update it and this profile together when a scoped decision changes them.

## Platform and toolchain

Use the latest stable macOS release, including point and patch updates, as the
minimum deployment target. The current minimum is macOS 27.2.1, on Apple Silicon
(`arm64`) only. Apply it to the app, helper, shared core, and test targets. Build
the app with a tracked `.xcodeproj`; a standalone Swift package may hold shared
logic and tests, but must not replace the app's Xcode project. Build with the
Swift compiler that comes with the recorded Xcode (see the compiler exception
below) in Swift 6 language mode. Use APIs available at the recorded
minimum directly; do not add older-OS compatibility branches, availability
fallbacks, or back-deployment shims. Do not use beta APIs.

Baseline verified on 2026-11-30:

| Setting | Required baseline / observed value |
| --- | --- |
| Xcode | 27.2, build `27B52` installed |
| Swift compiler | Apple Swift 6.4.2 (`swiftlang-6.4.2.1.9`), the compiler bundled with Xcode 27.2; no separate toolchain is selected |
| Swift language mode | Swift 6; enforced in project settings |
| macOS SDK | 27.2 installed |
| Minimum deployment target | macOS 27.2.1, the latest stable release verified on 2026-11-30; enforced in project settings |
| Architectures | `arm64` only; enforced in project settings |

The inspection host runs macOS 27.2.1 (`26B131`) on `arm64`. Installed software
is not proof that the app builds or works. Read `Docs/VALIDATION.md` for the
exact committed builds, tests and native checks that actually ran.

Apple's [Xcode requirements](https://developer.apple.com/xcode/system-requirements)
list Xcode 27.2 with the macOS 27.2 SDK; the newer listed 27.3 release is a beta.
Apple's [release list](https://support.apple.com/en-us/100100) identifies macOS
27.2.1 as the current stable macOS release at this inspection.

**Compiler exception.** DDNS builds with the Swift compiler that comes with the
recorded Xcode, Apple Swift 6.4.2 with Xcode 27.2, and not with a newer Swift.org
toolchain, even though the shared rules ask for the newest Swift release.
Swift.org's [package installer page](https://www.swift.org/install/macos/package_installer/)
says App Store submissions must be built with the Swift that ships inside Xcode,
and the Mac App Store is an approved channel. Ryan decided this on 2026-12-05
([fahlman/DDNS#2](https://github.com/fahlman/DDNS/pull/2#issuecomment-7433981067)).
Don't select a toolchain with `-toolchain` or `TOOLCHAINS`; a compiler upgrade
comes with a newer stable Xcode.

Recheck the latest stable releases when implementation begins and during planned
toolchain upgrades. Update the minimum to that verified stable macOS release;
do not retain an older support floor. Record the compiler, language mode, SDK,
and minimum deployment target separately. The macOS 27.2 SDK and macOS 27.2.1
minimum are distinct settings, not a requirement for an unshipped 27.2.1 SDK.

## Architecture and ownership

Bootstrap approved by Ryan's “build!” on 2026-11-30. Product name: Aerostat,
built as `Aerostat.app` by the `DDNS` target, whose module name stays `DDNS`;
repository `fahlman/DDNS`; tracked project `DDNS.xcodeproj`;
targets/modules `DDNS`, `DDNSCore`, `DDNSHelper`, and `DDNSCoreTests`, plus
the test-only command-line tool `DDNSTestLockHolder`, which the lock test
launches as a second process and which is never shipped.
No third-party runtime or build dependencies are selected. Shared data lives
in the FileManager-resolved App Group's Application Support directory. Derive
the Mac App Group as `PUT2KYMV2W.com.fahlsing.DDNS.shared`, shared Keychain
group `PUT2KYMV2W.com.fahlsing.DDNS`, helper identifier
`com.fahlsing.DDNS.Helper`, and Mach service
`PUT2KYMV2W.com.fahlsing.DDNS.shared.helper`. Development-signed shared access and authenticated IPC were verified; release
signing and cross-channel replacement remain pending.
Both executable targets use App Sandbox, outgoing network access, the App
Group, and shared Keychain access. Neither requests location access: the
designated-network match doesn't use the Wi-Fi name, which macOS shows only to
a process with Location permission, and the helper can't get that permission.
No separate download repository has been created.

Module responsibilities:

| Component | Owns | Allowed dependencies |
| --- | --- | --- |
| Shared core | Non-secret configuration validation, credential access, IP discovery, Cloudflare requests, record matching/comparison/update decisions, pass coordination, check scheduling rules shared by both executables (`CheckScheduler`, including the pending network-change rule), cross-process locking, sanitized diagnostics as typed reasons (never user-facing sentences) | Appropriate system frameworks and injected services; no SwiftUI or app/helper lifecycle ownership |
| Menu bar app | SwiftUI menu and Settings UI, presentation state, the localized words for the core's typed reasons (`DDNS/Services/Messages.swift`), user actions, configuration/credential edits, app lifecycle, Open at Login, starting and stopping local-mode checks, helper registration/status controls | Shared core and required macOS UI/Service Management/XPC APIs |
| Background helper | Non-UI per-user lifecycle, authenticated XPC endpoint, and starting and stopping scheduled/manual checks in background mode | Shared core and required macOS service APIs; no dependency on the app UI |

Both executables use the same core update rules. Neither owns a second copy of
those rules. The shared core must not depend on either executable. Follow the
plan's single-scheduler modes, shared property-list ownership, and narrow XPC
contract. A Darwin file lock protects passes and configuration/credential edits
across both processes. Registration, runtime health, and DNS outcomes are
separate state; an enabled service alone is not evidence that it is running.

`Status.plist` is schema version 2, which saves typed reasons; version 1, from
development builds before fahlman/DDNS#2's fixes, saved English sentences.
A file from an older version keeps only its scheduling guards: a server
cooldown, a credential or settings block, and the due date of the settings it
last checked, which every check must honor. Its sentences aren't read, and the
next check replaces them. A newer version's file is kept and not read, as the
plan requires.

Use SwiftUI scenes and native controls first, including `MenuBarExtra` and a
dedicated Settings scene. Aerostat is one menu-bar-only app, as SwiftGuard is
([fahlman/DDNS#4](https://github.com/fahlman/DDNS/issues/4)): a launch shows only
the menu bar item, and Settings opens from the panel, never by itself at launch
or from an earlier session. Keep any necessary AppKit bridge narrow and document
the missing SwiftUI capability. Provide keyboard operation, accessibility,
light/dark appearance, and localization support in applicable features.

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
LaunchAgent still uses SMAppService. The public display name, Aerostat, doesn't
need to match these identifiers.

One decision remains in the plan: whether downloads need a separate public
repository (proposed `fahlman/DDNS-Releases`). It is independent of approved
app identity `com.fahlsing.DDNS` and source destination `fahlman/DDNS`.

The plan now defines native persistence, scheduler ownership and transitions,
runtime-health reporting, bounded retries and intervals, both network policies
with follow-current as the default, family-specific plain-text IP discovery,
Cloudflare matching/update behavior, acceptance checks, and implementation
milestones. The first implementation milestone after
bootstrap is a signed app/helper proof of registration, XPC authentication,
shared storage, unattended Keychain access, and native network recognition with
its permissions. Verify the actual API update payload and platform behavior
during implementation; a plan is not test evidence.

Use one codebase and the same DDNS features for both distribution channels.
Validate each channel's signing/provisioning, helper lifecycle, shared storage,
and Keychain access, including replacement between channels. Direct downloads
use Developer ID signing, hardened runtime, and notarization, with public GitHub
releases. Ryan will decide whether those releases live in a separate download
repository. Mac App Store
builds use store signing/submission and store-delivered updates. Exact release
commands remain pending distribution acceptance and publication approval.

## Choosing checks

Checks match the change (Ryan, 2026-12-16, applying `AGENTS.md` section 4).
For each change, run the smallest check that would catch a mistake in it, once,
on the clean committed head. Reuse a valid result for the same commit, settings
and dependencies; a later commit that changes only `Docs/VALIDATION.md` or other
documents outside the app keeps it. Codex reviews statically. Each report says
what ran, and what was left out that would otherwise have run.

- **Documents only** (this file, the plan, the README, `Docs/VALIDATION.md`):
  read the changed text and check its links. No build.
- **The fast check**, for a change that alters no UI or behavior, such as build
  settings, the toolchain, the minimum macOS or a refactor: one clean build and
  the unit tests, with the **Build** and **Tests** commands below, in a new
  derived-data folder. Nothing else: no launch, repeats, fault patches or
  on-screen checks. Until [fahlman/Kite#22](https://github.com/fahlman/Kite/issues/22)
  lands, add `-sdk macosx27.3` to both commands: the project names the macOS
  27.2 SDK, which Xcode 27.3 doesn't include. Record `xcodebuild -version`,
  `swift --version` and `sw_vers` with the result.
- **More than the fast check**, only where the change touches what a check
  guards:
  - *A Help page's text:* the fast check, then read the page inside the built
    app.
  - *How Help opens* (a Help button, the book's identity or its registration):
    the fast check, then one Help click from each place the change touches, on
    a build whose book macOS hasn't indexed yet, so the first click is a real
    first click.
  - *The panel, Settings, windows, shortcuts, appearance or VoiceOver:* the
    fast check, then one look at what changed in the app from **Build and
    launch**, and Ryan's on-screen check where the look or behavior is his to
    accept.
  - *The helper, XPC, Service Management, the Keychain or shared storage:* the
    fast check, then the native scenario the change affects, recorded in
    `Docs/VALIDATION.md`, following the helper note below.
  - *Fault patches* (a temporary break that shows a test catches it): only for
    a change to a test or to the behavior it guards. One run per guard, never
    committed.
  - *Repeats:* only for a timing-sensitive change, to show a race is gone. Say
    how many and why.
  - *The String Catalog export:* only after user-visible text changes.

**Light and hands-off.** A light check shows nothing on screen and times
nothing: builds, unit tests, the String Catalog export, and reading files in a
built app. A hands-off check needs the Mac to itself: anything that launches
Kite or uses the screen, including Help clicks and Ryan's on-screen checks, and
anything timed or repeated. Check the shared reservation list before either
kind (see below). A hands-off check also needs its own reservation, and one that
needs Ryan is booked with him.

## Build, test, and release commands

Run from the task checkout with Xcode 27.2 selected (`xcode-select`), using its
bundled Swift. No packages or third-party dependencies are used; there is no
dependency resolution file to track. Shared scheme: DDNS.

- Build: `xcodebuild -project DDNS.xcodeproj -scheme DDNS -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates build`
- Build and launch: `./script/build_and_run.swift --verify` (Codex Run uses the
  same Swift script without `--verify`; `--debug`, `--logs` and `--telemetry`
  are described at the top of the script).
- Tests: `xcodebuild -project DDNS.xcodeproj -scheme DDNS -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates test`
  (Swift Testing, hostless test bundle; the test target also builds
  `DDNSTestLockHolder`).
- String Catalog sync: `xcodebuild -exportLocalizations -project DDNS.xcodeproj -scheme DDNS -localizationPath <scratch folder> -exportLanguage en -derivedDataPath .build/DerivedData`.
  Command-line builds don't add new strings to `DDNS/Localizable.xcstrings`;
  this export does, in Xcode's format. Run it after changing user-visible text,
  commit the catalog, and discard the exported `.xcloc`.
- Before rebuilding a changed helper, turn background updates off in Settings and
  save, so Service Management unregisters the old embedded service. Re-enable it
  after launching the new build. Release upgrade/relocation behavior is not yet accepted.
- Native helper/UI acceptance: inspect the signed running app and use its Settings;
  record each actual scenario in `Docs/VALIDATION.md` and issue #1.
- Automated GitHub checks: none yet. No runner with the required macOS 27.2.1,
  Xcode 27.2 and its Swift 6.4.2, and development signing has been configured. Local
  commands are required; do not pretend an older hosted image covers this baseline.
- Release: no publication process or release is approved. Signing for both
  distribution channels, notarization and Store submission still require acceptance.

Before builds/tests, reread the shared reservation list and inspect automatic
queues. Record every attempt and exact revision in issue #1 and/or
`Docs/VALIDATION.md`. Each section there names the evidence home for its attempts.
AppKit is used only for workspace lifecycle, app termination, bringing Aerostat
forward when the panel opens Settings (`DDNS/Services/OwnBundle.swift`), and
permission integration that SwiftUI does not expose. No Dock icon is intentional.
