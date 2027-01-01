# Kite (macOS DDNS client) — Project Profile

This file holds what every task in Kite needs. [PLAN.md](PLAN.md) holds what Kite
does and why: its behavior, safety rules, native design, distribution, and the
decisions left. State each fact in one of the two, and link to it from the other.

## Purpose

Kite is a native macOS menu bar app that keeps existing Cloudflare A and AAAA
records pointed at the Mac's current public addresses. An optional per-user
background helper does it while the app is closed. Kite is written in Swift, for
the Mac only, and belongs to Ryan. It's in development and hasn't been released.

- **Repository:** [fahlman/Kite](https://github.com/fahlman/Kite), public, under
  the MIT License. It was created as `fahlman/DDNS` and renamed on 2026-12-09, so
  older records use that name. The primary local checkout is
  `/Users/ryan/Developer/Kite`.
- **The engine** that Kite's app and helper share is Ryan's own public package,
  [fahlman/KiteEngine](https://github.com/fahlman/KiteEngine). Its primary
  checkout is `/Users/ryan/Developer/KiteEngine`.
- **Work items** are this repository's issues.
  [fahlman/Kite#1](https://github.com/fahlman/Kite/issues/1) records current
  ownership, evidence and handoff, and
  [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16) is the release plan.
- **Ryan's approvals:** his requests approved bootstrap ("build!", 2026-11-30) and
  implementation. A design choice that the plan leaves open is a pending decision,
  not approved work.

Read these when they apply:

| Document | Read it |
| --- | --- |
| `AGENTS.md` (`CLAUDE.md` is the same) | Always: the shared rules and their workflow guides |
| [PLAN.md](PLAN.md) | Before you change or judge what Kite does |
| [Docs/VALIDATION.md](Docs/VALIDATION.md) | For the exact commits, builds, tests and native checks that ran, and their limits |
| [Docs/NativeChecks.md](Docs/NativeChecks.md) | Before you open a built copy of Kite, or rebuild a changed helper |
| [Docs/HelpBook.md](Docs/HelpBook.md) | Before you change Kite Help's pages, or how they open |
| [Docs/Releasing.md](Docs/Releasing.md) | Before any release work |

## Toolchain

Kite is written in Swift, its scripts included. Use the latest stable macOS
release, including point and patch updates, as the minimum deployment target. The
current minimum is macOS 27.3, on Apple Silicon (`arm64`) only. Apply it to the
app, helper, `KiteCore`, and test targets, and to the KiteEngine package. Build
the app with a tracked `.xcodeproj`; the standalone KiteEngine package holds the
shared engine and its tests, but must not replace the app's Xcode project. Build
with the Swift compiler that comes with the recorded Xcode (see **Compiler**
below) in Swift 6 language mode. Use APIs available at the recorded minimum
directly; do not add older-OS compatibility branches, availability fallbacks, or
back-deployment shims. Do not use beta APIs.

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

## Commands

Run from the task checkout with Xcode 27.3 selected (`xcode-select`), using its
bundled Swift. Shared scheme: Kite.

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
- Release package:
  `./Scripts/package-release.swift --identity <certificate-SHA-1> --app-profile <UUID> --helper-profile <UUID> --notarize <keychain-profile>`.
  It publishes nothing. [Docs/Releasing.md](Docs/Releasing.md) says what it
  checks, what it needs from Ryan, and when to run it.
- Publish a release: `./Scripts/publish-release.swift`, in steps with Ryan's
  approval between them. Read [Releases](#releases) and
  [Docs/Releasing.md](Docs/Releasing.md#publishing) first.

Before you rebuild a changed helper, or open a built copy of Kite, read
[Docs/NativeChecks.md](Docs/NativeChecks.md).

## Checks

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
**Tests** [commands](#commands), in a fresh worktree or with a new `-derivedDataPath`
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
  following [Docs/NativeChecks.md](Docs/NativeChecks.md).
- *Fault patches:* for a change that fixes a bug or adds or changes a rule the
  tests guard. For each such rule, apply a temporary patch that breaks it, run
  the tests, and confirm from the log that the guarding tests fail on their
  assertions because of the fault. Then revert the patch, confirm the tree is
  clean, and never commit it.
- *Repeats:* for a change to timing or concurrency, to show a race is gone. Say
  how many runs and why.
- *The String Catalog export:* after user-visible text changes. The change also
  brings the text's translations ([Languages](#languages)).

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

**Before builds and tests,** reread that list and inspect automatic queues. Record
every attempt and exact revision in issue #1 or `Docs/VALIDATION.md`. Each section
there names the evidence home for its attempts. A plan or a build isn't test
evidence: a build that succeeds doesn't show that the helper runs, that both
processes can read the token, or that DNS updates are right.

**GitHub runs no checks.** No runner has the required macOS, Xcode, Swift and
development signing, so the local commands are required. Don't pretend an older
hosted image covers this baseline.

## Modules

`Kite.xcodeproj` has the shared scheme `Kite` and the targets and modules `Kite`,
`KiteCore` (a static library), `KiteHelper` and `KiteCoreTests` (Swift Testing). It
builds `Kite.app`, which embeds `KiteHelper.app` and `Kite.help`.

| Component | Owns | Allowed dependencies |
| --- | --- | --- |
| KiteEngine (package) | Non-secret configuration validation, IP discovery, Cloudflare requests, record matching/comparison/update decisions, pass coordination, the network policy, check scheduling rules shared by both executables (`CheckScheduler`, including the pending network-change rule), cross-process locking, saved settings and status in a folder its host chooses, sanitized diagnostics as typed reasons (never user-facing sentences) | Apple system frameworks and injected services only; no SwiftUI, app/helper lifecycle, or Kite identity, App Group, Keychain or XPC |
| `KiteCore` | Kite's identities (`AppIdentity`), the Keychain token (`CredentialStore`), its test (`testToken`), the App Group folder (`SharedStore.live()`), Kite's engine setup (token source and log subsystem), the helper's XPC messages, which requests it accepts and when a check asked of it has finished, which process runs the checks (`CheckOwner`), how the Mac's sleep, wake and network changes reach them (`CheckTriggers`), what a saved result may still say as it ages (`isHistorical(for:now:)`, `holdReason(for:now:)`, `serviceWait(for:now:)`), and the rules of the app that its tests need to reach: when to change the helper's registration (`HelperRegistrationChange`), when it may update itself (`AppUpdateSettings`), whether a person opened it again (`ReopenRequest`), what its one-line status says first (`StatusLine`), what macOS's answers mean for Open at Login (`LoginItemState`), what number someone typed (`Int(typed:locale:)`), what the General tab holds until it's saved (`UpdateEdits`) and which page of Kite Help each button opens (`HelpPage`) | KiteEngine and required macOS Security/XPC APIs, Service Management's status type, and AppKit's sleep and wake messages; no SwiftUI, and each executable decides when it starts and stops |
| Menu bar app | SwiftUI menu and Settings UI, Kite Help (`Kite/Kite.help`), presentation state, the localized words for the engine's typed reasons (`Kite/Services/Messages.swift`), user actions, configuration/credential edits, app lifecycle, Open at Login, starting and stopping local-mode checks, helper registration/status controls (`HelperRegistration`), updating itself (`AppUpdater`) | `KiteCore`, KiteEngine, Sparkle and required macOS UI/Service Management/XPC APIs |
| Background helper | Non-UI per-user lifecycle, authenticated XPC endpoint, and starting and stopping scheduled/manual checks in background mode | `KiteCore`, KiteEngine and required macOS service APIs; no dependency on the app UI |

- Both executables use KiteEngine's update rules, set up through `KiteCore`.
  Neither owns a second copy of them.
- KiteEngine and `KiteCore` must not depend on either executable, and KiteEngine
  must not depend on `KiteCore`.
- Keep KiteEngine and `KiteCore` macOS-specific and independent of SwiftUI and of
  when each process starts and stops. Do not introduce portability layers or a
  generic provider framework.
- Follow the plan's [single-scheduler modes](PLAN.md#one-active-scheduler),
  [shared files](PLAN.md#preferences-configuration-and-status) and
  [narrow XPC contract](PLAN.md#native-xpc).

### Packages

Kite's two packages, KiteEngine and Sparkle, are each pinned in
`Kite.xcodeproj` to an exact commit (`kind = revision`), never a branch, version
range or local path. Xcode fetches them from the public `fahlman/KiteEngine` and
`sparkle-project/Sparkle` repositories. Sparkle's package names a prebuilt
framework on its GitHub release and that file's checksum, which Xcode checks.
The pins are the record: `Package.resolved` is ignored, as in SwiftGuard.
Kite's `main` pins only a reviewed commit on KiteEngine's `main`. When a change
moves that pin, also run KiteEngine's `swift test` at the pinned commit (see its
`REPO_AGENTS.md`) and record both results.

- **KiteEngine** holds the update rules. Ryan split it out on 2026-12-09
  ([fahlman/Kite#14](https://github.com/fahlman/Kite/issues/14)) so other Mac apps
  can use them without Kite's menu bar design. Its own tests, including the
  cross-process lock test, run in that repository. Change its behavior or saved
  formats together with the plan, and move Kite's pin to the reviewed result in
  its own Kite PR.
- **Sparkle** updates installed copies ([App updates](PLAN.md#app-updates)). It's
  the one third-party dependency, and only the app target links it.
  - The project pins 2.11.2 by its commit,
    `436ee087635f9632a2337e3f8ad0d91a6daeff65`. That's also the oldest version
    Kite accepts. 2.11.0 closed a way out of the sandbox
    ([GHSA-rw5q-p75w-q253](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-rw5q-p75w-q253)),
    2.11.1 fixed memory errors in applying partial updates
    ([GHSA-gp69-q8j4-86h7](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-gp69-q8j4-86h7)),
    and 2.11.2 closed a way to root access through apps without a team's
    signature
    ([GHSA-x8vx-9cjg-vr2f](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-x8vx-9cjg-vr2f)).
  - It's under the MIT License, with parts under similar ones. The app carries
    them in `Kite/Licenses/Sparkle License.txt`. Replace that file when the pin
    moves.

## Tools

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

## Releases

No release is approved, and none has been published. Each one waits for the plan's
[distribution acceptance](PLAN.md#implementation-milestones) and Ryan's approval of
that release. What he has approved so far, and what's still his, is in
[the plan](PLAN.md#decisions-still-needed-from-ryan).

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

## Project rules

- **Identity and data:** keep the [stable identifiers](PLAN.md#name-and-identity)
  and the `DDNS` folder in the App Group, so nobody loses their settings, token
  or background updates.
- **One version for both executables:** `MARKETING_VERSION` and
  `CURRENT_PROJECT_VERSION` are set once, in `Config/Kite.xcconfig`.
- **Sandbox:** both executables stay in App Sandbox with minimal capabilities.
  Don't solve a capability problem by disabling it; bring any design constraint
  you can demonstrate to Ryan. The only sandbox exceptions he has approved are the
  two [for Sparkle](PLAN.md#app-updates).
- **Live DNS:** never change it as a development check, except as the plan's
  [acceptance rules](PLAN.md#diagnostics-and-acceptance) allow.
- **AppKit** is used only where SwiftUI can't do the job. Keep each use small, and
  say here what's missing:
  - the Mac's sleep and wake (`KiteCore/CheckTriggers.swift`);
  - app termination;
  - bringing Kite forward when the panel opens Settings
    (`Kite/Services/OwnBundle.swift`);
  - registering Kite Help at launch (`NSHelpManager`): SwiftUI can't register a
    book. Help pages open by path with Carbon's `AHGotoPage`
    (`Kite/Services/AppHelp.swift`), since SwiftUI and AppKit open Help only by
    anchor;
  - showing Kite in the Dock while a new version waits
    (`Kite/Services/NewVersionNotice.swift`): SwiftUI can't show, hide or badge a
    Dock icon, or report a click on it, so `AppUpdater` is the app's delegate.
    Having no Dock icon the rest of the time is intentional;
  - permission integration that SwiftUI doesn't expose.
- **VoiceOver:** a result that appears as text in a window also goes to
  `announce(_:)` (`Kite/Views/Announcement.swift`), so VoiceOver says it. So does
  a save that worked. Alerts speak for themselves.
- **Number fields** hold text, read when it's saved, because a field bound to the
  number keeps the old number when the text isn't one, and drops decimals,
  without a word.

### Languages

Kite, its Help and its notifications come in the twelve languages that the
[shared rules](https://github.com/fahlman/AgentGuidelines/blob/main/guides/AGENTS.md#1-building-mac-software)
list, Ryan's choice of 2026-12-21 for all his Mac apps. The project file's
`knownRegions` holds them for Kite, and the tests hold the String Catalog and the
Help Book to it.

- **A change to user-visible text changes it in every language,** in the same
  pull request. Settle the English first, then translate it.
- **Each text's comment tells translators** where it appears and what it means
  when the words alone don't say, such as whether an "update" is of DNS or of
  Kite.
- **Use macOS's own words** in each language for what macOS names, such as Login
  Items, Keychain and Settings, and its form of address. macOS's `.loctable`
  files hold them, and `plutil` reads those.
- **Don't translate names,** such as Kite and Cloudflare. The catalog marks a
  text that is only a name with `shouldTranslate`.
- **Someone who didn't write a translation reads it** next to the English before
  it's merged. Say in `Docs/VALIDATION.md` who read it, and don't claim more: a
  reading by an agent isn't one by a native speaker.

Release notes, and the documents on GitHub, are in English only.
