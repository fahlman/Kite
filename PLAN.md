# Kite (macOS DDNS client) — Plan

This plan owns what Kite does and why: its behavior, safety rules, native design,
distribution, and the decisions left. [REPO_AGENTS.md](REPO_AGENTS.md), the
project profile, owns the toolchain, commands, checks, module ownership, tools,
release paths, and the rules for agents. State each fact in one of the two, and
link to it from the other.

Implementation and signed development checks are in progress.
[Docs/VALIDATION.md](Docs/VALIDATION.md) records actual evidence and separates it
from remaining release acceptance.

## Goal and scope

Kite is a Cloudflare Dynamic DNS updater: a native SwiftUI macOS menu bar app with
an optional per-user background helper that can perform scheduled updates while
the UI app is closed.

The first release updates explicitly configured, existing A and AAAA records.
It never creates or deletes DNS records. A CLI, other DNS providers, other
platforms, Intel builds, macOS versions below the recorded minimum, and a generic
provider/plugin framework are outside this release.

Ryan selected two user-selectable network modes: **Follow current connection**
is the default; **Designated network only** is optional. Both track changing
public addresses. The optional restriction controls where updates may run,
without pinning a network to its current public IP address.

## Name and identity

- **Kite** is the name everywhere people see it, and the app is `Kite.app`. Ryan
  chose it on 2026-12-09 ([fahlman/Kite#3](https://github.com/fahlman/Kite/issues/3)),
  replacing Aerostat, his choice of 2026-12-04. He also asked for the local and
  remote repository and everything in Xcode to be renamed.
  - He rejected **Tether**, because the existing
    [TetherDNS](https://github.com/riiixch/TetherDNS) project already manages
    Cloudflare DNS records and automates DDNS updates, and **DynaLink**, as too
    common.
  - He confirmed the name on 2026-12-22, before the first public release.
- **Cloudflare's name:** its
  [trademark guidelines](https://www.cloudflare.com/trademark/) prohibit
  incorporating its trademarks into third-party product names and permit factual
  references to its services using wording such as "for Cloudflare," subject to
  their usage and attribution rules (reviewed 2026-11-30). Apple's
  [App Review Guidelines, section 5.2.1](https://developer.apple.com/app-store/review/guidelines/#intellectual-property)
  also address third-party trademarks and misleading names. So Kite has an
  independent name and an original icon, and describes Cloudflare compatibility
  factually, with appropriate attribution.
- **The bundle identifier is `com.fahlsing.DDNS`.** It doesn't match the name and
  doesn't need to. Keep it, and everything derived from it, stable if the name
  ever changes, so a new name doesn't reset anyone's data or identity. The display
  name, repository name, and internal project and target names are independent
  choices.

  | What | Identifier |
  | --- | --- |
  | Helper | `com.fahlsing.DDNS.Helper` |
  | App Group | `PUT2KYMV2W.com.fahlsing.DDNS.shared` |
  | Shared Keychain group | `PUT2KYMV2W.com.fahlsing.DDNS` |
  | Mach service | `PUT2KYMV2W.com.fahlsing.DDNS.shared.helper` |
  | Help Book | `com.fahlsing.DDNS.help` |

  Settings and status also stay in `Library/Application Support/DDNS` inside the
  App Group.
- **The signing team** for development and distribution is **Ryan Fahlsing
  (`PUT2KYMV2W`)**. The Xcode project sets `DEVELOPMENT_TEAM = PUT2KYMV2W` for both
  executables.
- **The menu bar and the panel's header show a kite,** a custom symbol in
  `Kite/Assets.xcassets`, made from Apple's custom-symbol template. Ryan chose it on
  2026-12-14 ([fahlman/Kite#6](https://github.com/fahlman/Kite/issues/6)), in place
  of the SF Symbol `balloon`. While a check runs, the menu bar shows circling arrows
  instead.
- **The app icon,** which Finder, Login Items and Sparkle's windows show, is
  `Kite/Kite.icon`, an Icon Composer document that both app configurations select: a
  white kite on a blue sky, darker in the dark style. It's the recommended one of
  [three options](https://github.com/fahlman/Kite/issues/16#issuecomment-7930123000),
  and Ryan can still change it. He judges it in a real build before a release.

## macOS first and only

Ryan requires macOS first and only, taking full advantage of native features and
APIs. Use modern stable Swift features and native macOS capabilities by default
where they do not weaken the app. Assess correctness, reliability, security,
accessibility, performance, and maintainability; document a concrete drawback
when choosing an alternative. Build around the platform's scenes, preferences,
security, service management, process communication, networking, accessibility,
and diagnostics. Do not add portability layers or substitute a web interface
for native UI.

- The compiler, SDK, minimum macOS and Xcode project are in the profile's
  [Toolchain](REPO_AGENTS.md#toolchain).
- Use Apple frameworks first. The one third-party dependency is the Sparkle
  updater for installed copies ([App updates](#app-updates)).
- Prefer current Swift APIs and Swift concurrency. Keep slow work off the main
  actor, propagate cancellation, and make state ownership explicit.
- Use native system controls, materials, SF Symbols, semantic colors, keyboard
  navigation, VoiceOver labels, and String Catalogs. Let macOS provide its
  appearance and behavior, including system glass where standard controls use it.
- Use AppKit for specific macOS capabilities SwiftUI does not expose, such as
  workspace lifecycle notifications. Keep those adapters small and documented.

| Concern | Native implementation |
| --- | --- |
| Menu bar and settings | SwiftUI `MenuBarExtra` and `Settings`, the `openSettings` action, Observation |
| Ordinary UI preferences | `UserDefaults` with `@AppStorage` where appropriate |
| Shared structured configuration and last results | Binary property lists through Foundation `PropertyListEncoder` / `PropertyListDecoder` |
| Shared files | An App Group container located through `FileManager` |
| Credentials | Security framework and macOS Keychain |
| Background execution | Embedded LaunchAgent registered with `SMAppService.agent(plistName:)` |
| Open at login | The app itself registered with `SMAppService.mainApp` |
| Local app/helper messages | Swift `XPCSession`, `XPCListener`, and `XPCPeerRequirement` |
| HTTPS requests | Foundation `URLSession`, async APIs, system TLS and trust evaluation |
| Network changes and address parsing | Network framework, including `NWPathMonitor` and IP address types |
| Sleep/wake | Typed `NSWorkspace` sleep/wake messages on its notification center |
| Cross-process exclusion | A kernel-managed Darwin advisory file lock |
| Diagnostics and tests | Unified Logging (`Logger`), Swift Testing, and XCTest for native UI tests |

App-owned settings, configuration, and diagnostics do not use JSON or TOML.
Cloudflare's required JSON HTTP payloads remain confined to its API transport;
they are not the app's persistence format. Property lists support the structured
Swift model directly through Foundation's [property-list encoder](https://developer.apple.com/documentation/foundation/propertylistencoder).

## Safety and correctness requirements

1. Update only enabled records explicitly configured by the user.
2. Never create or delete DNS records.
3. Require exactly one match for the configured zone, exact name, and type. Zero,
   multiple, incomplete, or inconsistent matches must not produce a write.
4. Validate configuration and addresses before use. Discovery failure never
   means an empty IP, and an address must match the record's family.
5. Compare parsed addresses, not their textual spelling. Skip unchanged records.
6. Dry-run, in the UI and in the shared update core, follows the same discovery
   and comparison path but sends no DNS mutation and never reports a successful
   DNS update.
7. Preserve every record property the updater does not own, including proxy
   state, TTL, comments, tags, and provider settings.
8. Store tokens only in Keychain. Never put them in configuration, IPC, logs,
   command arguments, environment variables, or LaunchAgent property lists.
9. Serialize update passes across the app and helper. An in-process actor alone
   does not satisfy cross-process exclusion.
10. Serialize configuration and credential changes against update passes. A
    completed removal or disable action must prevent subsequent writes for the
    removed/disabled configuration. Already-submitted HTTP requests cannot be
    recalled; show completion only after the transition has settled.
11. Invalidate discovered addresses after sleep or a relevant network change.
    Do not write a previously observed address after its network context changes.
12. Bound request duration, retries, and whole-pass duration. Honor rate limits
    across manual checks, scheduled checks, and both executables.
13. Handle each record and address family independently when safe. A failed IPv6
    lookup leaves AAAA unchanged and need not block a valid IPv4 update. Report
    partial failure explicitly; invalid shared configuration prevents the pass.
14. Treat registration, runtime health, and successful DNS work as separate facts.
15. Do not promise work while the Mac is asleep or shut down, the user is logged
    out, or both executables are stopped. Do not keep the Mac awake for DDNS.
16. Apply the selected network policy to scheduled and manual passes in both
    executables. In designated-network mode, an absent or unidentifiable network
    pauses updates; never silently switch to following any connection.

## Architecture

Use a shared macOS core with distinct app and helper executable targets. The
core has no SwiftUI or executable lifecycle dependency; it may use macOS system
frameworks. Both executables use identical update, validation, and retry rules.
The shared core has two parts. The KiteEngine package holds the update rules
and works without Kite, so other Mac apps can use it. Kite's `KiteCore` library
adds Kite's identities, Keychain item, App Group folder and helper messages.

The profile's [Modules](REPO_AGENTS.md#modules) says what each module owns and what
it may depend on. Within the core, these are the parts:

| Component | Responsibility |
| --- | --- |
| `ConfigurationStore` | Decode, validate, version, and atomically persist non-secret configuration; the app is the only configuration writer |
| `CredentialStore` | Access the shared Keychain item; the app adds/replaces/removes it, and the active executor reads it |
| `IPDiscovery` | Fetch, validate, and associate observations with address family and network context |
| `CloudflareClient` | Typed authenticated API requests, response validation, and transport error handling |
| `DNSRecordUpdater` | Exact matching, address comparison, and the smallest supported partial update |
| `UpdateCoordinator` | One bounded pass with network-policy eligibility, per-record outcomes, cancellation, and shared scheduling/retry policy |
| `RunLock` | Shared exclusion for a pass or a configuration/credential mutation |
| `StatusStore` | Atomic sanitized last results, timestamps, and scheduling/rate-limit state; only the executor holding the lock writes pass state |

Keep interfaces small. Inject HTTP transport, credentials, a clock, discovery,
and logging where needed for meaningful tests. Do not build a general scheduler,
service framework, or duplicate updater implementation for the helper.

In the code, `SharedStore` owns configuration and status persistence, and
`CloudflareClient` owns exact matching and content updates. They do not need
separate wrapper types.

## Native persistence

### Preferences, configuration, and status

Use `UserDefaults` / `@AppStorage` for ordinary UI preferences. They are not a
cross-process lock or a transactional coordination channel. Apple documents
that defaults are persisted asynchronously; do not base update ownership on a
sequence of independent defaults writes. [UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults)

Use a small, versioned binary `Configuration.plist` for the shared update
configuration and a separate `Status.plist` for sanitized results and run state.
Encode/decode with Foundation's property-list APIs and Swift `Codable` models.
The app owns configuration writes; both processes read the authoritative file.
Results are derived state, never a second configuration store.

- Locate the approved App Group container through `FileManager`; do not construct
  a user's Library/container path manually. Use its Application Support area for
  the two property lists and the dedicated lock file.
- Derive the exact App Group and Keychain identifiers from approved app identity
  `com.fahlsing.DDNS` under team `PUT2KYMV2W`, independently of the display name.
  Prove container access from both signed executables; a returned URL alone does
  not prove authorization.
- Use atomic file replacement, user-scoped access, schema validation, and an
  explicit schema version. Reject unsupported newer versions without overwriting
  them. Preserve an invalid configuration for recovery and stop affected work.
- Serialize config/credential mutations with `RunLock`, off the main actor. Ask
  the active executor to cancel and wait for it to release the lock before
  committing a change; if that fails, report that the change was not applied.
- Keychain and property-list writes are separate operations. Define recovery for
  a partially completed credential change, reread the actual saved state, and
  report it accurately instead of claiming a transaction across both stores.
- Notify the helper through XPC after a successful save. Reload configuration
  after acquiring the lock on every pass, so correctness does not depend on a
  notification arriving. Do not run a configuration polling loop.
- Keep local UI state, saved results, and configuration separate. No settings or
  credentials sync through iCloud in the first release.

[App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups)
provide native shared storage and IPC support. Resolve their directory with
[FileManager](https://developer.apple.com/documentation/foundation/filemanager/containerurl(forsecurityapplicationgroupidentifier:)).

### Files from other versions

`Status.plist` is schema version 2, which saves typed reasons. Version 1, from
development builds before fahlman/Kite#2's fixes, saved English sentences.

- **An older status file** keeps only its times, which every check must honor: a
  server cooldown, and the due date of the settings it last checked. Its sentences
  aren't read, and the next check replaces them. A credential or settings block
  isn't kept, because the reason for it was one of those sentences.
- **A newer version's file** is kept and not read. The same goes for
  `Configuration.plist`.
- **While Kite can't read its settings or status,** the panel says why, and nothing
  is saved over them ([fahlman/Kite#27](https://github.com/fahlman/Kite/issues/27)).
  If that happens at launch, Settings is disabled until Kite can read them.

### Configuration model

This is the persisted model, not a user-edited configuration language:

| Field | Meaning |
| --- | --- |
| `schemaVersion` | Configuration format version, initially 1 |
| `revision` | New revision identifier for every accepted configuration or credential change |
| `updateIntervalSeconds` | Default 300; permitted range 60 through 86400 |
| `backgroundUpdatesRequested` | User's preference, initially false; actual authorization comes from Service Management |
| `networkPolicy` | Typed policy: follow the current connection by default, or restrict updates to a user-designated network with a saved binding |
| `dryRun` | Whether checks preview changes without writing DNS; initially false |
| `records` | Array of explicit record configurations, at most 100 |
| Record `id` | Stable local identifier for UI and result association |
| Record `zoneID` | Cloudflare zone identifier |
| Record `name` | Validated, normalized exact DNS name |
| Record `type` | A or AAAA; the IP family is derived from this field |
| Record `enabled` | Whether this record participates in checks |

Do not persist a second `ipFamily` value. Reject duplicate configurations for
the same zone/name/type. A fresh installation has no enabled records and makes
no DNS writes. The first-release policy is an app-wide setting for the configured
records. Designated-network mode requires a valid saved network binding; an
incomplete binding prevents updates in that mode. Persist this setting in the
shared property list so app and helper enforce the same policy. Policy/binding
changes use the existing configuration revision and cancellation/locking path.

`Status.plist` records configuration revision, run identifier, per-record
outcomes, last check, last successful check, last actual update, observations
with timestamps, next due check, network-policy eligibility and pause reason,
and any shared server-imposed cooldown. UI status must identify stale results or
results for an older configuration.

## Menu bar app and Settings

Use a compact window-style `MenuBarExtra` and a separate SwiftUI `Settings`
scene. Menu-bar-only/no-Dock behavior is deliberate, except while a new version
of Kite waits for an answer ([App updates](#app-updates)). Keep the popover
focused on status and actions; put complete record details and diagnostics in
Settings.

The panel follows SwiftGuard's layout
([fahlman/Kite#11](https://github.com/fahlman/Kite/issues/11)): a header with
the app's name and a Help button, the status and records, then commands in
menu-style rows that show their shortcuts. Times are whole minutes, hours or
days that stay current while the panel is open, never a seconds counter.

Kite is one menu-bar-only app, as SwiftGuard is
([fahlman/Kite#4](https://github.com/fahlman/Kite/issues/4)). A launch shows only
the menu bar item: Settings never opens by itself, at launch or from an earlier
session's windows. The panel opens it, and until a token and a record are saved
the panel shows only its status line, and its first command is **Set Up…** in
place of **Check Now**. A window opened from
the panel comes to the front. SwiftUI can't bring an app with no Dock icon in
front of the app being used, so after opening Settings the panel asks macOS to
open Kite's own bundle, as SwiftGuard does. If someone hides the menu bar
item in System Settings ▸ Menu Bar, opening Kite again shows no window, so
that setting is the way back; fahlman/Kite#4 records this known cost of the
design.

**Open at Login** registers the app itself with `SMAppService.mainApp`,
separately from the background helper. macOS keeps the setting: the switch shows
what macOS reports, including a registration waiting for approval in Login
Items, and takes effect at once.

Show unconfigured, checking, up-to-date, preview, partial failure, paused, and
error states as appropriate. Include last check and actual update times,
configured names/types, current observed addresses with freshness, **Check Now**,
**Settings…**, and **Quit Kite**. Never turn a stale success into an unqualified
up-to-date claim. While checks are held, by a problem with the token or by a
service's wait, keep giving that reason however old the last result is. Use text
and accessible symbols as well as color.

Settings holds settings and status. Explanations, including privacy, live in
Kite Help, an Apple Help Book that Tips shows. The panel, each Settings tab
and the record sheet have a Help button that opens the matching page
([fahlman/Kite#11](https://github.com/fahlman/Kite/issues/11)). How the book is
built and shown is in [Docs/HelpBook.md](Docs/HelpBook.md).

Settings contains:

- **Cloudflare:** add, replace, test, and explicitly confirm removal of a token.
  Help explains zone-scoped DNS editing permissions and what a test does and
  doesn't show. It says what the token needs in Kite's own words and links
  to Cloudflare's guide for the steps, instead of repeating Cloudflare's
  screens, which change ([fahlman/Kite#8](https://github.com/fahlman/Kite/issues/8)).
- **DNS records:** zone ID, exact name, A/AAAA, and enabled state; validate before
  saving and confirm removal of a configuration. This never deletes DNS.
- **General:** Open at Login, interval, background updates, registration/approval
  state, runtime health, the effective execution mode, and dry run. Include **Follow
  current connection** (default) and **Designated network only**, with network
  selection when the latter is chosen. Show why updates are paused and when they
  can resume. Offer native System Settings routing when macOS approval is
  required.
- **Diagnostics:** bounded recent sanitized outcomes and errors, last successful
  check, last actual update, and retry/cooldown state.
- **Updates:** new versions of Kite, once [app updates](#app-updates) are on. It's
  the last tab, and the same page in every app that uses Sparkle. So nothing about
  DNS updates goes there, and no other tab is called Updates.

Help, not Settings, explains address discovery and routing limits. An arbitrary
endpoint editor is outside the initial UI scope.

Closing Settings leaves the app running. Quit clearly communicates whether
background updates remain available. Do not ask for notification permission or
introduce extra OS integrations unless a defined feature needs them.

### Appearance and languages

Ryan decided both for all his apps on 2026-12-21.

- **Appearance:** Kite follows the Mac's light or dark appearance, Kite Help
  included, and offers no setting of its own.
- **Languages:** the app, Kite Help and notifications come in the twelve languages
  that the profile lists ([Languages](REPO_AGENTS.md#languages)). macOS picks one
  from the Mac's language settings, and someone can choose another for Kite in
  System Settings, so Kite has no language setting either. Sparkle's windows come
  with Sparkle's own translations, which leave some rarer messages in English.

## App updates

Installed copies update through [Sparkle](https://sparkle-project.org), which the
shared rules require for an app released on GitHub
([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)). The profile's
[Packages](REPO_AGENTS.md#packages) records which version, and why.

**It's off until Kite has its update key.** `AppUpdater` starts Sparkle only when
`Config/Kite.xcconfig` gives both a feed address and a public key, and
`Config/Kite-Info.plist` turns on Sparkle's launcher service. The key isn't there
yet: Ryan approved it on 2026-12-21, to be made once this feature is ready
([how](Docs/Releasing.md#kites-update-key)). Both are set for Release builds only,
so a development copy never updates itself. While it's off, Kite shows nothing
about new versions.

**The feed's address** is `https://ryan.fahlsing.com/updates/kite/appcast.xml`,
Ryan's choice of 2026-12-21 (#16, question 3). Never change it after the first
release: installed copies keep asking there. The downloads it lists are on this
repository's Releases page, so each release also needs a change on his website.

These follow the shared rules'
[One Sparkle standard](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/dependencies-and-releases.md#one-sparkle-standard).

### What people see

- **The menu command.** Once updates are on, the panel has **Check for Updates…**
  between **Settings…** and **Quit Kite**. Ryan chose the same words for every app
  that uses Sparkle on 2026-12-21, although "updates" elsewhere in Kite are DNS
  updates. So keep the row apart from **Check Now.** As in every app, it has no help
  tag. Kite Help says which is which once updates are on.
- **The question.** Sparkle asks once, the second time Kite opens, whether to look
  for new versions automatically. That's also Ryan's choice for every app that uses
  Sparkle, so leave `SUEnableAutomaticChecks` out: any value would answer for the
  person. After a yes, Kite looks once a day. After a no, only the menu command
  looks.
- **The Updates page.** **Check for updates automatically,** alone on the last tab
  of Settings, changes the answer later. Its code, its place and every text about
  updates come from the shared
  [Updates page](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/updates-page.md),
  so copy them from there, in every language. Ryan approved that page for every app
  on 2026-12-24, and with it the name **General** for the tab about DNS updates.
- **The notice.** When Kite finds a new version by itself, it shows a Dock icon with
  a badge and sends one notification. A click on either opens Sparkle's window in
  front. The Dock icon stays until the person installs the version, puts it off or
  skips it. Ryan chose this on 2026-12-21 for every app of his that lives only in
  the menu bar, because a notice inside the menu is easy to miss.
  - It's the one exception to Kite having no Dock icon. `NewVersionNotice` owns how
    it looks, following
    [Sparkle's guide](https://sparkle-project.org/documentation/gentle-reminders).
  - Kite never opens Sparkle's window unasked. By itself, Sparkle would open it
    behind the other apps, or in front of them in the first seconds after Kite
    opens, such as at login.
  - SwiftUI doesn't report a click on the Dock icon, so `AppUpdater` is also the
    app's delegate. macOS reports Kite's own request to come forward the same way
    (`OwnBundle`), so that request carries a label in its Apple event
    (`ReopenRequest`), and a reopen without the label counts as a click.
  - Kite asks to send notifications only after a yes to automatic checks. The badge
    needs that permission too, and the Dock icon doesn't.
  - Someone who chooses **Check for Updates…** gets the window at once, with no Dock
    icon, badge or notification.
- **Installing** is always the person's choice (`SUAllowsAutomaticUpdates` is off).

### Safety

- **Network access:** Kite looks for updates and downloads them itself, with the
  outgoing network access it already had for DNS updates
  (`com.apple.security.network.client` in `Config/Kite.entitlements`). So Sparkle's
  downloader service stays off. Ryan approved network access for updates on
  2026-12-21, for every app that uses Sparkle.
- **Installing:** a sandboxed app can't replace itself, so Sparkle does it outside
  the sandbox. That takes its launcher service
  (`SUEnableInstallerLauncherService`), and two sandbox exceptions that let Kite
  reach Sparkle's installer, `com.fahlsing.DDNS-spks` and `-spki`
  ([Sparkle's guide](https://sparkle-project.org/documentation/sandboxing/)). Ryan
  approved Sparkle's update helper for his sandboxed apps on 2026-12-21, a separate
  answer from the one on network access. It covers these three settings and no other
  sandbox exception. Without them Sparkle would download an update and then fail to
  install it.
- **The download:** Sparkle checks an update's signature before it unpacks it
  (`SUVerifyUpdateBeforeExtraction`), and refuses installer packages
  (`SUAllowsPackageUpdates`), which Kite never ships.
- **The feed** itself has to be signed with Kite's update key and name Kite
  (`SURequireSignedFeed` and `SURequireFeedBundleIdentifier`), so a change to the
  website alone can't alter what installed copies are told. The shared standard asks
  that of every app.
  - Sparkle has one limit to that, on purpose. A copy that has found only wrongly
    signed feeds for 20 days reads one anyway, without its notes and links. The
    update itself still has to be signed with Kite's key or, as a disk image, with
    Ryan's Developer ID. Kite ships ZIPs, so that limit alone doesn't help if the
    key is lost ([Kite's update key](Docs/Releasing.md#kites-update-key)). Kite
    keeps the default (`SUSignedFeedFailureExpirationInterval`).

## Optional background helper and credentials

### Registration and lifecycle

Use an embedded per-user LaunchAgent registered by
`SMAppService.agent(plistName:)`; bundle its property list in
`Contents/Library/LaunchAgents` and use the supported bundle-relative executable
reference. The executable is in the embedded background-only
`Contents/Library/Helpers/KiteHelper.app` wrapper, with its own provisioning
profile for shared Keychain access. Do not copy jobs into Library manually, shell
out to `launchctl`, install a root daemon, or require administrator privileges or
Terminal commands from the user.

Registration is subject to system approval. The helper starts when permitted,
is registered for subsequent logins, and can work independently of the UI.
Configure system-managed launch/restart behavior and avoid tight crash loops.
Test registration, approval revocation, cancellation, and relaunch on the
recorded minimum macOS release.
[Service Management](https://developer.apple.com/documentation/servicemanagement/smappservice)

Keep these states distinct:

- Desired state: the saved user preference.
- Registration: not registered, enabled/eligible, requires approval, or not found.
- Runtime: starting, responding, busy, unreachable, or failed.
- Work: timestamped per-record outcomes, including partial failure and dry-run.

An enabled service is eligible to run; it is not proof of a live or healthy
process. Obtain runtime state through an authenticated status request and show
stored results as historical when the helper cannot be reached.

Disabling background updates must stop scheduling, settle or cancel in-flight
work, unregister the helper, and await termination before local scheduling
resumes. Use the asynchronous unregister completion when termination ordering
matters. Test app relocation, replacement, and supported removal flows; do not
claim that simply trashing an app always executes cleanup code.

**After an update.** Replacing the app replaces the helper inside it, and macOS may
not start the new helper until it's registered again (`SMAppService.h`). So the app
records the build number that last registered the helper.

- At launch, if that isn't its own, it stops the checks, unregisters the old
  helper, which ends it, and registers the new one.
- A launch also registers a requested helper that's missing, or removes one that's
  no longer requested, as when Kite quit during a save.
- It leaves a helper alone that someone turned off in Login Items.
- So launching any copy of Kite can change the registration that all copies share.
- Until Kite opens after an update, the old helper keeps running, and after a
  restart macOS may start none.

A helper that can't start its XPC listener exits, and launchd starts it again,
at most every 30 seconds (`ThrottleInterval` in
`Config/com.fahlsing.DDNS.Helper.plist`).

### Native XPC

Use Swift `XPCSession` and `XPCListener` over the helper's Mach service with
small typed messages for check requests, status, cancellation, and configuration
reload. Include request/run identifiers and configuration revision to reject
stale responses. A disconnected UI must not stop otherwise valid scheduled work.

Authenticate both endpoints using `XPCPeerRequirement` for the same developer
team **and the expected peer signing identifier**. Set requirements before
activation. Match the final service name and entitlements to the approved App
Group/signing setup and verify rejection of an unrelated client in the prototype.
No token, arbitrary file path, or arbitrary executable/request URL crosses IPC.
[Swift XPC](https://developer.apple.com/documentation/xpc/xpcsession),
[peer authentication](https://developer.apple.com/documentation/xpc/xpcpeerrequirement)

### Keychain and sandbox

Use the Security framework and an explicitly shared Keychain item/access group
for the approved app/helper pair. The same signed identity and intended access
must survive normal app upgrades. Scheduled reads must not require a password,
biometric prompt, or user-presence confirmation. If access is locked, missing,
revoked, or otherwise unavailable, stop affected work and expose recovery in the
UI; never fall back to a file or loosen access controls silently.

Both executables use App Sandbox, outgoing network access, the App Group, and
shared Keychain access, and keep to the capabilities they need. The app also has
the two exceptions that [Sparkle](#app-updates) needs. If a required feature cannot
work within the supported capabilities, report the demonstrated constraint for a
design decision. Disabling sandboxing is not a solution. Neither executable
requests location access ([why](#user-selectable-modes)).

Development profiles for both are registered and verified, and so are
development-signed shared access and authenticated IPC. The Developer ID release
configuration still needs acceptance for both. A development-signed build is not
evidence for it.

Signed acceptance must prove registration, authenticated IPC, shared plist
access, and unattended Keychain access with the UI closed. Include a locked
Keychain failure, token replacement/removal, and re-signed upgrade behavior.
No production Cloudflare token is needed for that proof.

## Scheduling, locking, and failure handling

### One active scheduler

| Effective state | Scheduler and manual checks |
| --- | --- |
| Background disabled | App schedules while running and performs manual checks through the shared core, even if macOS still has the helper registered because turning it off failed |
| Background requested and service enabled | Helper owns scheduling; app sends manual checks over XPC |
| Registration failed or awaiting approval | App may check while open, clearly labeled as local-only; it yields when Service Management makes the helper eligible |
| Service enabled but helper unreachable | App shows the problem and attempts bounded reconnection; it does not start a competing scheduler or silently repeat an uncertain request |
| Mode transition | Pause new triggers, settle the previous owner, and resume only after the authoritative state is known |

Recheck effective mode before local execution, including after approval changes.
A user can explicitly disable background updates to return to app-only mode.
Coalesce simultaneous timer, wake, network-change, and manual triggers; persist
shared due/cooldown state so ownership changes do not cause duplicate scheduled
passes. The lock protects transitions even when the two processes observe an
OS state change at slightly different times.

### Lock and bounded execution

Use a dedicated stable lock file in the shared container and Darwin `flock` for
the entire update pass, including discovery and status commit. Hold the open
file descriptor until release; the kernel releases the lock when a process
exits. Never unlink/replace the lock file during ordinary use and never infer
lock ownership from a PID file, timestamps, or a stale-file timeout.

Use an actor to serialize requests within each executor as well. Acquire the
cross-process lock without blocking the main actor, reload current configuration
and run state, and verify scheduler ownership and network-policy eligibility
before making network requests.
Configuration/credential mutations use the same exclusion mechanism.

- Default interval: five minutes, configurable from one minute to 24 hours.
- Use cancellable Swift clock-based waits with tolerance rather than busy polling.
- Check promptly on startup and wake when eligible; coalesce missed intervals
  into one check rather than replaying every elapsed timer tick.
- Use typed `NSWorkspace` sleep/wake messages and `NWPathMonitor` to invalidate
  observations and trigger a bounded check after connectivity returns. A usable
  path is a hint, not proof that an internet request will succeed.
- Reevaluate network-policy eligibility on startup, wake, relevant path or
  identity changes, configuration edits, and manual checks. Recheck it and the
  observation's network context before each DNS write and retry. On a change,
  cancel obsolete work and discard its observations. Already-submitted requests
  may have completed; reconcile uncertain outcomes only when eligible again.
- Resuming an eligible connection starts one coalesced fresh check, subject to
  the shared cooldown. Manual checks do not bypass a designated-network pause.
- Initially bound each request to 15 seconds, a pass to 120 seconds, and transient
  retries to two per operation within that pass. Use exponential backoff with
  jitter, capped at 60 seconds; report work not reached before the pass deadline.
- Honor server retry/cooldown instructions even when they exceed those local
  delays. A server's wait is capped at one day, the longest update interval.
  Persist cooldowns so manual checks or a second process cannot evade them.
- Do not retry invalid configuration or authorization failures in a tight loop.
  Surface the recovery action; a token/configuration change can trigger revalidation.
- A timeout after a DNS mutation may have an unknown outcome. Read the record
  again before deciding whether a bounded retry is necessary.

Use the system wake messages on `NSWorkspace.notificationCenter`, including
[`DidWakeMessage`](https://developer.apple.com/documentation/appkit/nsworkspace/didwakemessage),
and the Network framework's [path monitoring](https://developer.apple.com/documentation/network/nwpathmonitor).

## IP discovery and network policy

### User-selectable modes

| Mode | Behavior |
| --- | --- |
| **Follow current connection** (default) | Discover fresh public addresses through the Mac's current connection and keep configured records updated as the connection or its addresses change |
| **Designated network only** | Perform updates only when the active network context matches the user's saved network binding; otherwise leave DNS unchanged and show a paused state |

Both modes use the same discovery and update core. The restriction gates work;
it does not freeze an address or introduce a separate address source. An ISP
address change on the designated network must still trigger a normal update.
Switching modes or changing the binding invalidates prior observations.

Use supported native macOS APIs for network observation and selection. Prove the
saved matching criteria for Wi-Fi and Ethernet during the signed prototype,
including multiple active interfaces, VPN/path changes, app-closed operation,
and unavailable or revoked permissions. Public IP addresses must not serve as
the saved network identity. A connected interface alone does not prove the
discovery request uses that network; ambiguous eligibility pauses restricted
updates with a specific explanation. Network matching is an operational guard,
not proof that a network is trusted or that inbound connections will succeed.

The match uses the primary interface and its IPv4 router's MAC address, and IPv6
must use the same identified interface. It doesn't use the Wi-Fi name, because
macOS shows that only to a process with Location permission, and the background
helper can't get it (fahlman/Kite#2, Claude-F1). So Kite needs no Wi-Fi
observations and no Location access, and follow-current mode needs no permission
at all. IPv6-only, unknown and ambiguous contexts pause restricted mode.

macOS 27 shows the router's MAC address only to a process with the Network
Topology Observation capability, so the app and the helper both need it
([#50](https://github.com/fahlman/Kite/issues/50)). Until they have it, restricted
mode recognizes no network and pauses every update. The engine's part is in: it
accepts an interface that macOS lists twice, and never takes a hidden address for
a router's ([KiteEngine#43](https://github.com/fahlman/KiteEngine/issues/43)).
Successful Wi-Fi/Ethernet binding and the full transition matrix remain
unaccepted.

### Address discovery

Use `URLSessionConfiguration.ephemeral`, normal macOS trust evaluation, no
persistent request cache, and bounded HTTPS reads. Keep discovery separate from
the authenticated Cloudflare session; never attach a Cloudflare token to a
lookup service or forward it through redirects. Reject unexpected redirects for
these fixed services rather than introducing another secret-handling path.

Initial discovery endpoints are ipify's documented plain-text services:

| Family | HTTPS endpoint |
| --- | --- |
| IPv4 | `https://api.ipify.org/` |
| IPv6 | `https://api6.ipify.org/` |

Request only families needed by enabled records and reuse each valid observation
within its current pass. Bound the response size to 1 KiB, trim surrounding
whitespace, require exactly one address of the expected family, and reject
malformed, unspecified, loopback, multicast, private/link-local, scoped, and
other non-public results. Compare canonical parsed bytes, including for IPv6.
A family-specific lookup failure does not authorize reuse of a stale address.
[Endpoint documentation](https://www.ipify.org/)

These endpoints observe the request's internet egress address. They do not prove
inbound reachability or identify another LAN host's IPv6 address. VPN routing,
proxies, CGNAT, temporary IPv6 addresses, and moving between networks can change
what is observed or whether it is useful for the intended host. Explain that
boundary in Kite Help; do not claim reliable VPN detection from path-monitor data
or silently bypass a VPN.

The first release publishes the validated egress addresses observed from the
Mac's current connection. In follow-current mode, a lookup routed through a VPN
or proxy may therefore observe that service's exit address; explain this in
Kite Help. Designated-network mode additionally requires a matching network context
and pauses when that cannot be established. Neither mode silently changes or
bypasses system routing. If a record is intended for another host, do not present
this Mac's observed IPv6 address as that host's address. Any expansion to a
different address source requires separate scoping and a testable design.
Kite Help's Privacy page identifies ipify as the discovery service.

## Cloudflare API contract

Use zone-scoped API tokens with DNS editing permission. Accept user and account
API tokens alike ([fahlman/Kite#9](https://github.com/fahlman/Kite/issues/9)):
test a token by reading each configured record, because Cloudflare's own token
test needs a different address for each kind. Token testing is read-only.
The records are those saved when the test starts, not those on screen. Without
one, nothing is tested, so the test asks for a record and never reports success
([review finding](https://github.com/fahlman/Kite/pull/42#pullrequestreview-6568595983)).
Reading records must not be labeled proof of write permission. Never issue a DNS
mutation just to test a credential or run a preview.

For each enabled record:

1. Normalize the configured DNS name for exact comparison: account for ASCII
   case, trailing root dot, and Cloudflare's Punycode representation. Use system
   facilities for IDN handling and test normalization before accepting a name.
2. Query the specified zone with exact name and type filters. Follow pagination
   until uniqueness is established or a second match is found. Treat incomplete
   pagination as a failure, and independently validate returned identity fields.
3. Retain the matched record ID for this pass. If it disappears or changes
   identity, stop that record's operation; do not substitute a different record
   midway through a pass or create a replacement.
4. Compare the record's parsed content to the fresh address. Record an unchanged
   result without a mutation when equivalent; dry-run reports what would change.
5. PATCH the matched record using the smallest supported payload for content.
   Verify the precise accepted payload against the current API before shipping;
   do not assume a whole-record round trip is harmless. Tests must prove that
   TTL, proxy state, comments, tags, and other untouched settings are preserved.
6. Validate the response and resulting identity/content. Record a successful
   update only with sufficient confirmation; preserve uncertain outcomes for
   reconciliation after connection loss or timeout.

Handle HTTP and Cloudflare envelope errors, authentication failures, rate limits,
malformed responses, and timeouts explicitly. Do not log raw authorization
headers, request bodies, or unsanitized server error payloads. The local lock
does not coordinate other Cloudflare clients; do not claim an atomic transaction
against external editors where the API does not provide one.

Cloudflare documents [exact record lookup and pagination](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/list/),
[PATCH updates](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/edit/),
and [token setup and verification](https://developers.cloudflare.com/fundamentals/api/get-started/create-token/).

## Diagnostics and acceptance

Use Unified Logging with bounded, sanitized events. Persist only the small
status snapshot needed across restarts; keep UI error history bounded. Use
privacy annotations for hostnames/addresses where appropriate, never interpolate
tokens, and avoid logging complete configuration or networking payloads.

Add Swift Testing coverage for the shared rules, native integration checks for
the process boundary, and focused XCTest UI checks for actual user workflows.
Do not replace native integration evidence with mocked registration/Keychain
results. The profile has the [commands](REPO_AGENTS.md#commands), and
[what each kind of change needs](REPO_AGENTS.md#checks).

Required acceptance includes:

- No create/delete requests; dry-run and unchanged content produce no DNS writes.
- Zero/multiple records, duplicate configurations, normalization, and paginated
  lookup; preservation of properties outside the updater's ownership.
- IPv4/IPv6 parsing and textual equivalence, unavailable IPv6, malformed discovery,
  network changes during a pass, and address discovery over normal system routing.
- Follow-current as the fresh-install default, both user-selectable modes,
  designated-network matches/mismatches/unknown identity, changing public IPs on
  the same network, Wi-Fi/Ethernet and multiple-interface transitions, VPN/path
  changes, permission loss, policy edits during work, and paused/resumed updates.
  Manual and scheduled checks must enforce the same policy in app and helper.
- Shared plist schema handling, atomic saves, config revision changes, stale UI
  responses, and credential/configuration edits during in-flight work.
- Real simultaneous app/helper processes, crash-released locks, mode transitions,
  manual-check routing, and cooldowns respected by both executables.
- Partial success, malformed API replies, authorization failures, bounded retries,
  and ambiguous mutation results reconciled before retry.
- Real signed helper approval/revocation, authenticated IPC rejection, UI-closed
  operation, unattended Keychain access, and safe locked/missing-token failures.
  Include a check by the helper while the screen is locked: the shared files are
  saved with a file-protection option that may close them then.
- Sleep/wake, login, helper restart, disable/unregister, app relocation, upgrade,
  code-signing changes, and the documented removal/recovery procedure.
- Native Settings/menu behavior, keyboard control, VoiceOver, light/dark appearance,
  localization, and the minimum macOS release in the profile's
  [Toolchain](REPO_AGENTS.md#toolchain).
  Earlier OS releases are outside the acceptance matrix.

Use deterministic HTTP fixtures for ordinary tests. A live DNS acceptance check
uses only separately authorized, pre-existing test records and an appropriately
scoped token; do not mutate production records as a development check.

## Distribution

- **Channel:** GitHub Releases only. Ryan first selected both GitHub Releases and
  the Mac App Store, and on 2026-12-13 he answered "GitHub only".
- **License:** the MIT License, in `LICENSE` with the line "Copyright (c) 2026 Ryan
  Fahlsing". Ryan chose it on 2026-12-13
  ([fahlman/Kite#20](https://github.com/fahlman/Kite/issues/20)), replacing his
  earlier choice of no open-source license.
- **Price:** free, with every planned feature. Do not add purchases, subscriptions,
  paid tiers, or trial or payment flows. No StoreKit purchase flow or Game Center
  feature is planned.
- **Source and downloads:** source, history, Xcode project files and implementation
  work stay in `fahlman/Kite`. Downloads and release notes go on the same
  repository's Releases page. A separate download repository was proposed while the
  source was private, and on 2026-12-21 Ryan chose Kite's own page instead
  ([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16), question 2). GitHub
  also offers
  [the tagged source](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases)
  with each release, which is fine because the repository is public.
- **Each download** is Developer ID signed, with the hardened runtime, notarized, and
  stapled where supported
  ([Apple's requirements](https://developer.apple.com/developer-id/)). Publish
  packaged apps and public release material only. Document installation and updates
  in this repository.
- **One release build:** keep its signing and distribution settings explicit. Under
  that configuration, validate helper consent, registration, upgrades, shared
  storage, and Keychain access. Do not assume that sharing or migration works
  without that evidence. The helper stays bundled, user-scoped, and enabled only
  with the user's consent.

Choosing GitHub and free pricing publishes nothing and approves no release.
[Docs/Releasing.md](Docs/Releasing.md) says how to package and publish one.

## Implementation milestones

| Stage | Work and exit evidence |
| --- | --- |
| 0. Decisions and project bootstrap | Resolve the bootstrap decisions below; follow the shared project-creation workflow for the source repository and its MIT License, add the tracked Xcode project, test target, shared schemes, exact commands, and CI |
| 1. Signed macOS foundation | Prove helper registration/disable, authenticated Swift XPC, shared property lists, unattended Keychain access, sandbox capabilities, designated-network recognition/permissions, and UI-closed execution with a harmless test credential; validate signing/provisioning |
| 2. Update core | Implement configuration, discovery, Cloudflare operations, locking, retries, and results; pass focused fixture tests and real cross-process exclusion checks |
| 3. Native UI and lifecycle | Integrate menu bar, Settings, effective scheduling modes, wake/network events, confirmations, and diagnostics; validate real user workflows |
| 4. Distribution acceptance | Validate the signed, notarized release configuration, Sparkle updates, upgrades/removal, documented requirements and setup, and approved live test records; verify public download contents contain only release material; complete direct-download checks |

**Where they stand:** stages 0–3 have a working development implementation, with
limits recorded in [Docs/VALIDATION.md](Docs/VALIDATION.md). Native checks prove
helper registration and unregistration, same-team and signing-ID authentication, and
shared plists and Keychain access with the UI closed.

**Still open, not waived:** the network checks [above](#user-selectable-modes),
automated XCTest UI acceptance, the remaining lifecycle matrix, and stage 4. No
production token or live DNS write has been used for validation.

## Decisions still needed from Ryan

Kite's release plan, with its current decisions and holds, is
[on fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7795519471).
On 2026-12-21 Ryan approved doing the plan's work in its order
([record](https://github.com/fahlman/Kite/issues/16#issuecomment-7919866573)). That
approval doesn't answer the plan's other questions. Nor does it cover signing keys,
notarization credentials, tags, uploads or publishing: each of those needs his own
decision. On the same day he also decided these:

- signing and notarizing his apps, with what he already has, needs no asking
  each time;
- every app that uses Sparkle gets network access for updates, and his sandboxed
  apps may use Sparkle's update helper;
- each app that uses Sparkle gets one update key, made when that app's update
  feature is ready ([how Kite's is made](Docs/Releasing.md#kites-update-key));
- Kite's downloads are on this repository's own Releases page, and its first
  release is 0.1.1, after KiteEngine's 0.1.0;
- its update feed is on his website, at
  `https://ryan.fahlsing.com/updates/kite/appcast.xml`, so each release also
  needs a change there;
- GitHub keeps every version tag from being deleted or moved
  ([the rule](REPO_AGENTS.md#release-tags));
- Kite is signed with the Developer ID certificate he has now, which expires on
  2027-02-01 ([what that means](Docs/Releasing.md#what-a-release-build-needs)).

What's recorded above as his choice or approved doesn't need asking again: property
lists, native preferences, modern macOS APIs, the five-minute default, the network
modes and their default, the MIT License, free pricing, GitHub-only distribution, and
the order of work. Exact signing entitlements and native network recognition depend on
signed evidence. Adding address sources needs its own scope.
