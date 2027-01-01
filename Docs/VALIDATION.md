# Implementation validation

Work item: fahlman/DDNS#1. Owner: Codex, session
01a22f65-80a1-7e70-bce5-46bdf9bd99b6. Evidence home:
`/Users/ryan/.codex-agent-work/evidence/DDNS/1/`.

Baseline: Xcode 27.2 (27B52) with its bundled Apple Swift 6.4.2
(`swiftlang-6.4.2.1.9`), Swift 6 language mode, macOS 27.2 SDK, deployment
minimum macOS 27.2.1, arm64. Ryan chose Xcode's own compiler on 2026-12-05
([fahlman/DDNS#2](https://github.com/fahlman/DDNS/pull/2#issuecomment-7433981067)),
because App Store submissions must be built with it. The attempts below through
commit `fbd16e8` used Swift.org stable Swift 6.4.3 (`org.swift.643202611191a`),
which the build scripts selected then; Apple/Xcode and Swift release pages were
rechecked on 2026-11-30.

No live DNS writes are authorized as validation. Signing, sandbox, helper,
Keychain and native UI outcomes must be listed separately from fixture tests.
App Store and notarized distribution acceptance remains pending.
Correction, 2026-12-13: Ryan chose GitHub-only distribution, so App Store
acceptance no longer applies. Developer ID signing, notarization and Sparkle
updates ([fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)) remain
pending.

Build, test and native check attempts are appended below and recorded on the
work item before handoff. Generated output stays in the checkout's `.build/`.
No active reservation remained among all 32 comments on AgentGuidelines#22 at
bootstrap. Codex's automation was paused, EuchreKitBots' active/pending queues
were empty, and no running measurement worker was observed.

## Attempts

- Project construction: the first temporary generator stopped before writing
  the project because its helper parameter collided with a `name` field.
  Corrected the generator; `plutil -lint DDNS.xcodeproj/project.pbxproj` passed.
  No compiler or product validation ran in that attempt.
- Build 01: commit `2d98986`, documented Debug build command, exit 65 before
  compilation. No development provisioning profile existed for the new app ID.
  Xcode requires `-allowProvisioningUpdates` to perform the approved automatic
  development signing setup. Added that flag to maintained commands.
  Raw log: `build-01.log` in the evidence home.
- Build 02: commit `5e0e40c`, same Debug command with provisioning updates,
  exit 65. Provisioning succeeded, core/helper compiled; app compilation found
  an actor-isolated empty Location delegate callback. Made the callback
  nonisolated (it accesses no state), and replaced the deprecated Keychain
  no-prompt option with `LAContext.interactionNotAllowed`. Raw: `build-02.log`.
- Test 01: commit `2954983`, `./script/test.sh`, exit 65 in test compilation.
  Swift Testing rejects nested `#require` macro expansion. Split unwrapping and
  decoding into separate statements. No tests executed. Raw: `test-01.log`.
- Test 02: commit `5b9121e`, `./script/test.sh`, exit 65. App/helper build and
  development signing succeeded; 11 of 12 tests passed (one parameterized test
  has two cases). IDNA test exposed use of a percent-encoded rather than IDNA
  host. Switched to Foundation `URLComponents.encodedHost`. Cross-process lock
  exclusion and release after SIGKILL passed. Raw: `test-02.log`.
  Xcode also reported a non-product logarchive collection permission error.
- Test 03: commit `782cb08`, `./script/test.sh`, exit 0. All 12 tests in four
  suites passed, including both cases of the dry-run/unchanged test. Raw:
  `test-03.log`; result bundle retained under the checkout's `.build/DerivedData`.
- Launch 01: same commit, `./script/build_and_run.sh --verify`, exit 0. Normal
  Debug build succeeded and the app remained running. Strict deep signature
  verification passed; normal-build entitlements include sandbox, outbound
  networking, intended App Group/Keychain and optional Location access, without
  Xcode test-only temporary exceptions. Shared Status.plist and stable lock
  were created. CUA could not attach to the windowless menu-only app (two
  timeouts); UI behavior not yet verified. Added native Settings scene launch
  presentation for discoverable setup/reopening. Raw: `launch-01.log`.
- Launch/UI 02: commit `6e86c9b`, build/run script exit 0. Native Settings opened
  and its tabs, fields and controls were accessible. Saved a harmless, invalid
  test credential in Keychain with no records configured and no token-test/API
  action. Background registration succeeded but launchd reported helper spawn
  failure (`OS_REASON_EXEC`). The XPC timeout exposed a continuation that never
  resumed after session cancellation; fixed with an exactly-once Mutex waiter.
  App sample: `app-stall.sample.txt`. Helper execution is not yet proven.
- Launch 03: commit `d6d562b`, build/run script, exit 65 before launch. Added an
  explicit optional result type to the Mutex closure; Swift inferred a
  nonoptional result from its first return. Raw: `launch-03.log`.
- Launch 04: commit `6c59522`, build/run exit 0. Timeout now returns and Settings
  recovers. Disabled background updates through Settings; read-only launchd
  inspection confirms the job was unregistered. Direct helper launch exited
  137 before Swift startup. Its restricted shared-Keychain entitlement needs a
  provisioning profile, which a bare executable cannot carry. Changed only the
  helper packaging to an embedded background-only app wrapper with its own
  profile, retaining SMAppService LaunchAgent registration and the sandbox.
  This follows [Apple DTS](https://developer.apple.com/forums/thread/836816)
  and [Service Management guidance](https://developer.apple.com/forums/thread/802443).
  Raw: `launch-04.log`. No live API requests or DNS writes occurred.
- Launch/UI 05: commit `b769837`, build/run exit 0. The separately provisioned
  sandboxed helper starts under SMAppService, answers authenticated Swift XPC,
  and reads the shared Keychain token without prompting. Settings visibly
  reported both health and credential availability. The nested helper's
  SMAppService status query was relative to its own bundle, incorrectly gating
  its scheduler. Use launchd-managed lifetime for the helper's eligibility;
  the app remains the Service Management registration owner, and the core
  rechecks the saved preference under flock. Direct helper launches do not
  schedule. Disabled/unregistered the helper through the app before changing it.
  Ryan explicitly authorized completing checks/restarting DDNS after using the
  UI. During his UI use a read-only token test showed the expected authentication
  rejection; no DNS records are configured and no DNS writes occurred.
- Launch/UI 06: commit `3f9efae`, build/run exit 0. With interval 60 and no
  records, quit the UI through its native application menu. The UI process was
  absent while helper PID 29625 remained alive and wrote newer run IDs/check
  timestamps. A native test probe linked to this core obtained a status response
  with `credentialAvailable=true` while the UI was closed. The same probe signed
  with the same team but a different signing ID was rejected; changing only its
  signing ID to the expected app ID succeeded. This proves the peer requirement,
  not a shipped CLI. Source and observations: `NativeProbe.swift` and
  `native-helper-06.txt` in the evidence home; build log `launch-06.log`.
  Cleanup signing first failed because codesign's display output was not XML;
  the probe did not run. Correctly encoded existing app entitlements/profile then
  allowed exact-match removal of only the owned invalid fixture. Reopened UI
  showed No token saved; restored interval 300, background off and follow-current.
  Read-only launchd inspection confirmed the service was absent after disabling.
  Optional Use Current Network showed an ambiguous-connection pause; no binding
  was saved and no Location permission was requested.
- Final source review found and fixed blocked-check polling against an expired
  due date, duplicate concurrent startup, and stale success presentation when
  the helper is unreachable. The shared scheduling calculation now respects
  longer cooldowns and is tested. Native application-menu Quit now explicitly
  describes background continuation. Added missing-record fixtures, including
  zero-page empty results. URLSession ownership now invalidates its session on
  release. Corrected routing-message sockaddr alignment to 32 bits, as shown by
  [Apple's native routing reader](https://github.com/apple-oss-distributions/network_cmds/blob/main/rtsol.tproj/if.c).
  These changes require the final build/test below.

- Test 04: clean commit `04f40736ec3c69a14c2a2f18bade4544422977a0`,
  `./script/test.sh`, exit 0. All 14 Swift Testing tests in four suites passed;
  dry-run/unchanged and empty-record pagination each include two parameter cases.
  Covers the added blocked-schedule/cooldown regression and no-write empty lookup.
  Raw: `test-04.log`; `.xcresult` retained under `.build/DerivedData/Logs/Test/`.
- Launch/UI 07: same clean commit, `./script/build_and_run.sh --verify`, exit 0.
  Normal Debug signing and process check passed after the test build. Strict deep
  signature verification passed. Inspected both executable entitlements: intended
  sandbox, outbound network, App Group/shared Keychain, development identity and
  get-task-allow only; optional Location belongs to the UI app. No Xcode test-only
  temporary exceptions remained. Native Settings opened, and application-menu
  Quit visibly changes between “Quit DDNS and Stop Updates” and “Quit DDNS; Keep
  Background On”. Re-enabled the rebuilt helper and received a health response;
  its token is correctly unavailable after fixture removal. Raw: `launch-07.log`.
  Xcode warnings were limited to skipped AppIntents extraction (no such feature)
  and not stripping the already signed embedded helper during copy.
  Final UI-closed scheduler check passed: with the UI process absent, the helper
  advanced from run ID `F090AFB7-E556-4657-98C8-CCC63FE6E643` at 04:53:03 UTC to
  `16ACCB29-7FC1-4729-8480-EB7AAA58FCA3` at 04:54:05 UTC, matching the saved revision.
  The bounded observer waited for the state change rather than assuming a sleep
  proved work. Evidence: `helper-schedule-07.log`. Restored interval 300, follow
  current, no token/records and background disabled; confirmed service absent.
  DDNS was reopened on its Cloudflare setup screen for Ryan.

The test probe was never installed or registered with LaunchServices. Its owned
scratch executable/wrapper and signing inputs were removed after validation;
probe source and observations remain in the evidence home. The active checkout
and `.build/DerivedData` remain protected for delivery and review. No older DDNS
worktree exists. The task checkout is attached to this chat; its native Run
configuration points at the verified build/run script.

## Review fixes

Work item: Claude's required findings Claude-F1 to Claude-F6 from the review of
[fahlman/DDNS#2](https://github.com/fahlman/DDNS/pull/2). Ryan approved Claude
taking them over on 2026-12-07 while Codex is away. Owner: Claude. Branch
`claude/native-app-fixes`, from `fbd16e8`. Evidence home:
`/Users/ryan/.claude-agent-work/evidence/DDNS/2/fixes/`.

Every attempt below ran on 2026-12-07 with Xcode 27.2 (27B52) and its own Apple
Swift 6.4.2, Swift 6 language mode, the macOS 27.2 SDK, minimum macOS 27.2.1,
arm64. From Test 02 on, tests used the command in `REPO_AGENTS.md`. No token,
Cloudflare request or DNS write was involved. Background updates stayed off and
no DDNS helper job was registered. AgentGuidelines#22 was read at 22:20, 22:27,
22:34, 22:55 and 23:05 UTC. No reservation was active; the newest entry was the
2026-12-06 release of `claude-sge-rr9-measure-1`. No other test or measurement
job was seen running.

- Test 01: commit `990fe90` (Claude-F2), `./script/test.sh`, exit 0. 14 tests
  in four suites passed. Raw: `test-01.log`.
- Test 02: commit `60a7900` (Claude-F3), exit 0, 14 tests in four suites. The
  lock test now runs the Swift `DDNSTestLockHolder` tool; nothing runs Python.
  Raw: `test-02.log`.
- Test 03: commit `434b0aa` (Claude-F6), exit 0, 14 tests in four suites. No
  test covers the order of path updates: tests can't create an `NWPath`, so the
  order rests on the single consumer task. Raw: `test-03.log`.
- Test 04: commit `4095da5` (Claude-F1), exit 0, 15 tests in four suites,
  including the new designated-network test. The app and helper from this test
  build have no Location entitlement or usage text and link neither CoreWLAN nor
  CoreLocation. Raw: `test-04.log`, `entitlements-04.txt`.
- Test 05: commit `4095da5` with the uncommitted Claude-F5 changes
  (`test-05.patch`), exit 0, 29 tests in six suites. Replaced by Test 06.
- Test 06: commit `99a2909` (Claude-F5), exit 0, 29 tests in six suites.
  Raw: `test-06.log`.
- Mutation 01: commit `99a2909` with `mutation-01.patch`, which aligned router
  sockaddrs to 64 bits and dropped the status save after each confirmed write.
  Exit 65 with exactly the two expected failures,
  `addressesAfterALinkAddressUse32BitAlignment` and
  `eachConfirmedWriteIsSavedBeforeTheNextRecord`. The patch was reverted. Raw:
  `mutation-01.log`.
- Test 07: commit `99a2909` with the uncommitted Claude-F4 code
  (`test-07.patch`), before the String Catalog sync, exit 0, 30 tests in six
  suites. Replaced by Test 08.
- Export 01: the String Catalog export with `-derivedDataPath` but no
  `-scheme`, exit 64; Xcode needs a scheme with a derived data path. Raw:
  `export-01.log`.
- Export 02: the same export with `-scheme DDNS`, exit 0. Xcode synced
  `DDNS/Localizable.xcstrings` in its own format; `REPO_AGENTS.md` records the
  command. Raw: `export-02.log`.
- Test 08: clean commit `e6e2f4e` (Claude-F4), exit 0, 30 tests in six suites.
  The 137 strings the compiler extracted from the app match the catalog's 137
  exactly. Raw: `test-08.log`, `catalog-08.txt`.
- Launch 09: same clean commit, `./script/build_and_run.swift --verify`,
  22:55:58 to 22:56:06 UTC, exit 0. The Debug build succeeded and the app stayed
  running. The plain build's entitlements are the sandbox, outbound network,
  App Group, shared Keychain and get-task-allow, with no Location access and no
  test-only exceptions. The shared `Status.plist` was version 1, with an English
  summary. The app read it as empty, checked at 22:56:02 UTC (no records, so no
  network check or request) and saved version 2 with the typed getting-started
  summary. The only warning was the known one about not stripping the signed
  helper. Raw: `launch-09.log`, `entitlements-09.txt`,
  `status-before-launch-09.txt`, `status-after-launch-09.txt`.
- The unified log was not read: the sandbox refused `/usr/bin/log`
  (`log-launch-09.txt`).
- Native UI was not checked. The computer-use tool couldn't find the
  menu-bar-only build, which runs from `.build/DerivedData` and isn't
  installed, so no access request reached Ryan. The Settings screens that
  Claude-F1 and Claude-F4 changed have not been seen on screen. The app was
  quit at 22:59 UTC.
- Test 10: commit `1ec5ee7`, which after Launch 09 changes only a code comment
  and documentation, exit 0, 30 tests in six suites. The only warnings were the
  known App Intents notice and the unstripped signed helper. Raw:
  `test-10.log`.

Still open from these fixes: "Use Current Network" has not yet chosen a network
on this Mac without the Wi-Fi name; only the router lookup and saving a binding
are tested. This Mac's shared `Status.plist` is now version 2, which a build
from `fbd16e8` fails to read, with a storage error. To run such a build here,
remove `Status.plist` first; it holds no settings, and the next check rebuilds
it.

Codex's review of `bd9ab60` on 2026-12-08 found Codex-F1: a version 1 status
file read as no status, so a cooldown, credential block or due date it held was
lost. Commit `513b008` keeps those fields and drops only the file's sentences.
These attempts ran on 2026-12-08 with the same toolchain on macOS 27.2.1.
AgentGuidelines#22 had no active reservation; its newest entry was the 14:18
UTC release of `claude-173-clocks-2`. No token, Cloudflare request or DNS write
was involved: the tests use fake services.

- Test F1-dev: the uncommitted fix on `bd9ab60`, exit 0, 31 tests in six
  suites, including the new `olderStatusKeepsItsSchedulingGuards` with four
  cases. Raw: `codex-f1-test-dev.log`.
- Test F1-unfixed: the same tree with `SharedStore.swift` put back to
  `bd9ab60`, exit 65. The new test failed for the cooldown, block and due-date
  cases and passed with no guard, so it catches the bug. The fixed file was
  restored and compared afterwards. Raw: `codex-f1-test-unfixed.log`.
- Build and test F1: commit `513b008`, clean, the recorded build and test
  commands, both exit 0; 31 tests in six suites passed. The only warning was the
  unstripped signed helper. Raw: `codex-f1-build.log`, `codex-f1-test.log`.

## Aerostat rename

Work item: [fahlman/DDNS#3](https://github.com/fahlman/DDNS/issues/3), the public
name Aerostat and the `balloon` menu bar icon. Owner: Claude. Branch
`claude/aerostat-name`, stacked on `claude/native-app-fixes` at `bd9ab60`.
Evidence home: `/Users/ryan/.claude-agent-work/evidence/DDNS/3/`.

Every attempt below ran on 2026-12-07 with the toolchain listed under "Review
fixes". No token, Cloudflare request or DNS write was involved, and background
updates stayed off. AgentGuidelines#22 had no active reservation at 23:15 or
23:16 UTC, and no other test or measurement job was running.

- Export R1: `bd9ab60` with the uncommitted rename (`export-r1.patch`), the
  String Catalog sync command, exit 0. Xcode added the 13 new strings and
  dropped five replaced strings that held no values. It kept the other eight
  replaced strings, marked stale, because they held English values; they were
  then removed, keeping Xcode's file layout byte for byte. Raw: `export-r1.log`.
- Test R2: commit `ae2ae68`, exit 0, 30 tests in six suites. The 137 strings the
  compiler extracted from the app match the catalog's 137, with none stale and
  none containing "DDNS". The build makes `Aerostat.app`: executable, bundle
  name and display name Aerostat, bundle identifier `com.fahlsing.DDNS`, module
  `DDNS`, with `DDNSHelper.app` and its launch agent inside. Raw: `test-r2.log`,
  `catalog-r2.txt`, `bundle-r2.txt`.
- Launch R3: same commit, `./script/build_and_run.swift --verify`, 23:17:07 to
  23:17:15 UTC, exit 0. Aerostat stayed running from `Aerostat.app`. Strict deep
  signature verification passed, and the signing identifier, team and
  entitlements are unchanged. The app ran its scheduled check at 23:17:11 UTC
  against the same shared storage and saved its status. The app was quit at
  23:17 UTC. Raw: `launch-r3.log`, `signing-r3.txt`,
  `status-before-launch-r3.txt`, `status-after-launch-r3.txt`.
- Native UI was not checked, for the reason given under "Review fixes": the
  computer-use tool can't find the menu-bar-only build. Nobody has seen the menu
  bar item, its accessibility label, the menu header or the Settings window
  title on screen. Login Items wasn't checked either, because background updates
  stayed off.

## Kite menu bar icon

Work item: [fahlman/Kite#3](https://github.com/fahlman/Kite/issues/3), the app's
icon. Ryan chose a kite over the balloon on 2026-12-14; the question and his
answer are recorded on
[#6](https://github.com/fahlman/Kite/pull/6#issuecomment-7719188229) and
[#3](https://github.com/fahlman/Kite/issues/3#issuecomment-7719188634). Owner:
Claude. Branch `claude/aerostat-name`; #7, #10 and #19 merge it. Evidence home:
`/Users/ryan/.claude-agent-work/evidence/Kite/6/icons/`.

Every attempt below ran between 22:03 UTC on 2026-12-14 and 01:00 UTC on
2026-12-15 with Xcode 27.2 (27B52), its bundled Swift 6.4.2, the macOS 27.2 SDK
and minimum macOS 27.2.1, on macOS 27.2.1, arm64. Each ran in a time the manager
gave and was reserved on fahlman/AgentGuidelines#22, with nothing else active.
Nothing was launched, and no token, Cloudflare request or DNS write was involved.

- Pictures P1 and P2: `icon_choices.swift` drew the kite as a custom symbol from
  Apple's custom-symbol template (Template v.4.0, from SF Symbols 27.0), compiled
  it with `actool` for a 27.2 minimum without warnings, and drew four choices in
  light and dark menu
  bars at the menu bar's 13 points: the kite, the balloon, and the SF Symbols
  `wind` and `paperplane`. P1 ran 22:03:41 to 22:03:44 UTC. P2, 22:04:29 to
  22:04:30 UTC, widened the kite and thickened its lines to match the balloon.
  Ryan picked from P2's picture. Reservation `claude-kite-6-icons-1`. Raw:
  `icon_choices.swift`, `kite.svg`, `kite-run-1.svg`, `icon-choices-run-1.png`,
  `icon-choices.png`, `run-1.txt`, `run-2.txt`, `compile-1.log`,
  `compile-2.log`, `actool.log`.
- Test K1: the build and test commands in this profile at `58edbfe` (#6),
  `da3696a` (#7), `4263a5a` (#10) and `9e07fb7` (#19), 00:55:03 to 00:55:27 UTC,
  all exit 0. #6, #7 and #10 ran 31 tests in six suites, and #19 ran 52 in seven.
  Each built app's `Assets.car` holds the kite (15 entries in `assetutil
  --info`). The asset catalog compiler warned once in each build: "The minimum
  deployment target is set to 27.2.1, but the platform only knows how to compile
  for macOS 27.2." That follows from the deliberate minimum above, which is newer
  than the SDK, and the compiled catalog is complete. Reservation
  `claude-kite-6-icons-2`. Raw: `run-icon-heads-r1.sh`, `build-<PR>-r1.log`,
  `test-<PR>-r1.log`, `env-heads-r1.txt`, `runs-heads.txt`.
- Test K2: after `80c31b3` named the symbol through the asset name Xcode
  generates, so a missing symbol fails the build, and `4066d86` trimmed two
  comments, the same checks ran at `4066d86` (#6), `4b89eb7` (#7), `f326700`
  (#10) and `894e042` (#19), 00:59:19 to 00:59:38 UTC, all exit 0 with the same
  test counts and the kite in each `Assets.car`. At each head, the strings the
  compiler extracted match the String Catalog: 137, 144, 145 and 145, none stale
  and none missing either way. The builds were incremental, so the catalog
  wasn't recompiled and the warning above didn't repeat. Reservation
  `claude-kite-6-icons-3`. Raw: `run-icon-heads.sh`, `build-<PR>-r2.log`,
  `test-<PR>-r2.log`, `extracted-<PR>-r2.txt`, `catalog-<PR>-r2.txt`,
  `env-heads-r2.txt`, `runs-heads.txt`.
- Not checked on screen: nobody has seen the kite in the real menu bar or
  panel. P2's picture draws the compiled symbol at the menu bar's size, but it
  isn't the menu bar itself.

## Launch and open at login

Work item: [fahlman/DDNS#4](https://github.com/fahlman/DDNS/issues/4), Aerostat as
one menu-bar-only app, as SwiftGuard is. Owner: Claude. Branch
`claude/launch-and-login`, stacked on `claude/aerostat-name` at `2d8ac22`.
Evidence home: `/Users/ryan/.claude-agent-work/evidence/DDNS/4/`.

Every attempt below ran on 2026-12-07 with the toolchain listed under "Review
fixes". No token, Cloudflare request or DNS write was involved, background
updates stayed off, and Open at Login was never turned on. AgentGuidelines#22
had no active reservation at 23:23, 23:31 or 23:33 UTC, and no other test or
measurement job was running.

- Export L1: `2d8ac22` with the uncommitted change (`export-l1.patch`), the
  String Catalog sync command, exit 0, with no compiler warnings. Xcode added
  the seven new strings, and none became stale. Raw: `export-l1.log`.
- Test L2: commit `1aefc9c`, exit 0, 30 tests in six suites, no compiler
  warnings. The catalog's 144 strings match the 144 the compiler extracted, with
  none stale. The extracted strings come from the L1 build, whose Swift changes
  are byte for byte those of `2d8ac22..1aefc9c`. Raw: `test-l2.log`,
  `catalog-l2.txt`.
- Launch L3: same commit, `./script/build_and_run.swift --verify`, 23:34:22 to
  23:34:30 UTC, exit 0. The signature verifies, and the app's and helper's
  entitlements match the rename's build. The app ran its scheduled check at
  23:34:26 UTC and saved its status. At 23:34:30 and 23:35:12 UTC the window
  server listed no windows for the app, so no Settings window opened at launch.
  The app was quit at 23:35:13 UTC. Raw: `launch-l3.log`, `signing-l3.txt`,
  `windows-l3.txt`, `status-before-launch-l3.txt`, `status-after-launch-l3.txt`.
- Baseline B1: the base commit, `2d8ac22`, built and launched the same way from
  the rename's checkout, 23:35:21 to 23:35:29 UTC, exit 0. One second later the
  window server listed a normal-level 577 × 548 window centered on the screen,
  where Settings opens, and two others. So the listing does see a window opened
  at launch. The app was quit at 23:35:30 UTC. Raw: `launch-b1.log`,
  `windows-b1.txt`.
- The windows were listed with `windows.swift`, kept in the evidence folder. It
  reads the window server's list for one process and prints only each window's
  level, size and position: no titles and no pixels. Without Screen Recording
  permission the list doesn't say whether a window is on screen, and on this
  macOS a menu bar item isn't a window its app owns. So L3 shows that no window
  opened, not that the menu bar item appeared.
- Not checked on screen: the computer-use tool can't find the menu-bar-only
  build, and this build opens no window it could reach. Nobody has seen the menu
  bar item, the panel's **Set Up…** button, the Open at Login switch or its
  approval message, Login Items in System Settings, or a login with Open at
  Login on. Whether Settings opened from the panel comes in front of other apps
  is unchecked too, so the `NSWorkspace.openApplication` call that SwiftGuard
  needed isn't added: the design adds it only if the problem shows.
- `LoginItem` has no automated tests, because the app has no test target.
  SwiftGuard's tests cover the original it was adapted from, not this copy.

On 2026-12-08 Ryan asked Claude to try the on-screen checks itself ("Go ahead
and try it yourself"). These attempts used the same toolchain. AgentGuidelines#22
had no active reservation at 14:26 UTC; another session's EuchreKitBots
experiment test was running, without a reservation. No token, Cloudflare
request or DNS write was involved, and Open at Login stayed off.

- Build S1: commit `024f4ff`, the build command from `script/build_and_run.swift`
  without its launch, 14:26:39 to 14:26:41 UTC, exit 0. The only warning is the
  usual one about not stripping the signed helper. Raw: `build-s1.log`,
  `build-s1.meta`.
- Install S1: S1's app copied with `ditto` to `~/Applications/Aerostat.app` at
  14:26:54 UTC, as Ryan approved. The signature verifies, and the entitlements
  match the build's. Raw: `install-s1.txt`.
- Launch S2: `open ~/Applications/Aerostat.app` at 14:28:05 UTC. At 14:28:12 and
  14:34:01 UTC the window server listed no windows for the app, as in L3. The
  app was stopped with SIGTERM at 14:34:55 UTC. Raw: `launch-s2.meta`,
  `windows-s2.txt`.
- Screen S2: no on-screen check ran, because the computer-use tool never offered
  the app, installed or running, so access couldn't be requested. Its list of
  installed apps also lacks SwiftGuard, installed in `/Applications` on
  2026-12-06, so it looks like an older snapshot. Six other builds with the same
  bundle ID were registered with Launch Services. Removing their registrations,
  Claude's four from 14:29:06 UTC and the two in Codex's worktrees from
  14:31:48 UTC, didn't help. All six were registered again at 14:32:17 UTC, and
  no file in any worktree changed. Raw: `screen-s2.md`, `lsregister-s2.txt`.

## Network-change fix

Work item: [fahlman/Kite#18](https://github.com/fahlman/Kite/issues/18), a
network change whose fresh check could be dropped or replaced by an ordinary
one. Owner: Claude, "Kite developer" session. Branch `claude/network-change`,
from `66674ac`. Evidence home: `/Users/ryan/.claude-agent-work/evidence/Kite/18/`.

These attempts ran on 2026-12-13 from 21:08 to 21:12 UTC, using:
- Xcode 27.2 (27B52) with its own Apple Swift 6.4.2, in Swift 6 language mode;
- the macOS 27.2 SDK, with a minimum of macOS 27.2.1, arm64, on macOS 27.2.1;
- the build and test commands in `REPO_AGENTS.md`.

The manager session granted the time, booked as `claude-kite-18-build-1` on
AgentGuidelines#22, which had no other active reservation. No token, Cloudflare
request or DNS write was involved. Nothing was launched, installed or registered.

- Build 01: commit `91f4193`, exit 65. At `CheckScheduler.swift:82`, the manual
  check's task produced `Void?` through optional chaining. Raw: `build-01.log`.
- Build 02-dev: the fix, uncommitted, on `91f4193`. Exit 0. Raw:
  `build-02-dev.log`.
- Build 03 and Test 03: clean commit `78e927a`, both exit 0. 40 tests in seven
  suites passed, including the 9 new `CheckSchedulerTests` (12 cases). The only
  warnings were the known App Intents notice and the unstripped signed helper.
  Raw: `build-03.log`, `test-03.log`.
- Mutation A: `78e927a` with `mutation-A.patch`, which lets a cancelled check
  plan what comes next. Exit 65. Only these failed:
  - `cancelledCheckDoesNotReplaceTheNewerPlan`, all three cases;
  - `manualCheckReplacesTheRunningOne`.

  The patch was reverted. Raw: `mutation-A.log`.
- Mutation B: `78e927a` with `mutation-B.patch`, which settles the change after
  any result, as the app and helper effectively did before the fix. Exit 65.
  These failed:
  - `changeDuringSaveIsCheckedFreshAfterIt`;
  - `failedFreshCheckRetriesFresh`, both cases;
  - `manualCheckReplacesTheRunningOne`;
  - `cooldownKeepsTheChangePendingUntilItEnds`;
  - `delegatedCheckLeavesTheChangePending`.

  The patch was reverted. Raw: `mutation-B.log`.
- Mutation A's failure showed the stray wait one step later than a test comment
  said. Commit `456c75e` corrects only that comment.
- Build 04 and Test 04: clean commit `456c75e`, both exit 0. 40 tests in seven
  suites passed, with the same two known warnings. Raw: `build-04.log`,
  `test-04.log`.
- Repeat 05: the same commit, with the test command limited to
  `-only-testing:DDNSCoreTests/CheckSchedulerTests` and run with
  `-test-iterations 50`. Exit 0. All 50 repetitions passed (250 parameterized
  cases), with no issues. Raw: `repeat-05.log`.

Not covered: a real network change, sleep or wake, a running app or helper, and
the app's and helper's own wiring, which have no unit tests.

## Network-change review fixes

Work item: Codex's review 6322323263 of `35a3da5` on
[fahlman/Kite#19](https://github.com/fahlman/Kite/pull/19), with required
findings Codex-F1 to F4 and the optional Codex-O1. Same owner, branch and
evidence home as the section above.

These attempts ran on 2026-12-14 from 06:41 to 06:48 UTC, with the same
toolchain, SDK, minimum macOS and commands as above. The manager session granted
the time, booked as `claude-kite-19-review-1` on AgentGuidelines#22, which had no
other active reservation. No token, Cloudflare request or DNS write was involved.
Nothing was launched, installed or registered.

Seven patches each put back one fault the review found. Each patch's first line
names its finding:
- C (F1): a skipped or interrupted check settles the pending change.
- D (F2): an interruption plans its check even after a newer request.
- E (F2): a replaced wake or queued check still starts its check.
- F (F3): a joined request always shares the joined pass's result.
- G (F4): no back-off between server limits.
- H (F4): the host's minimum wait isn't applied.
- I (F2): the coordinator starts a pass for an already-cancelled caller.

`run-19-checks.sh` ran each clean-commit round: build, test, each patch applied,
tested and reverted to a clean tree, then a repeat. Times and exit codes are in
`runs-19-review.txt`.

- Build 06-dev and Test 06-dev: the fixes, uncommitted, on `35a3da5`. Both exit
  0. 46 tests in seven suites passed. Raw: `build-06-dev.log`, `test-06-dev.log`.
- Build 07 and Test 07: clean commit `3ddbaaf`, both exit 0. 46 tests in seven
  suites passed. The only warning was the unstripped signed helper. Raw:
  `build-07.log`, `test-07.log`, `build-07-env.txt`.
- Mutations on `3ddbaaf`: C, D, F, G, H and I exit 65, failing the same tests as
  in the second round below. E exit 0: every test passed, so
  `replacedWakeStartsNoCheck` missed the check a replaced wake started. The woken
  task ran on after the newer plan's wait began, where its stray check looked like
  the planned one. Raw: `mutation-C.log` to `mutation-I.log`.
- Repeat 08: `3ddbaaf`, with the test command limited to
  `-only-testing:DDNSCoreTests/CheckSchedulerTests` and
  `-only-testing:DDNSCoreTests/UpdateCoordinatorTests`, and run with
  `-test-iterations 50`. Exit 0. All 50 repetitions of the 26 tests passed (950
  parameterized cases), with no issues. Raw: `repeat-08.log`.
- Test 08-dev: the test harness's wait resumes through a checked continuation,
  uncommitted on `3ddbaaf`. Exit 0. With patch E it still passed. Raw:
  `test-08-dev.log`, `mutation-E-dev.log`.
- Test 08b-dev: the harness also records when a wait that had ended returns in a
  task cancelled since, and the test waits for that before the save ends. Exit 0.
  With patch E, exit 65, and only `replacedWakeStartsNoCheck` failed. Raw:
  `test-08b-dev.log`, `mutation-E-dev-2.log`.
- Commit `43ae7c7` holds that test change.
- Build 09 and Test 09: clean commit `43ae7c7`, both exit 0. 46 tests in seven
  suites passed, with the same two known warnings. Raw: `build-09.log`,
  `test-09.log`, `build-09-env.txt`.
- Mutations on `43ae7c7`: all seven exit 65. Only these failed:
  - C: `checkWithoutAPassHereLeavesTheChangePending` (skipped case),
    `unfinishedFreshCheckRetriesFresh` (interrupted case) and
    `checksThatComeBackAreFresh` (both cases);
  - D: `newerRequestPlansWhicheverCancellationEndsFirst` and
    `stopDuringCancellationHolds`;
  - E: `replacedWakeStartsNoCheck`;
  - F: `manualCheckThatJoinsASkippedPassStillRuns` (credential-block case);
  - G and H: `repeatedLimitsBackOff`;
  - I: `cancelledCallerStartsNoPass`.

  Raw: `mutation-C-2.log` to `mutation-I-2.log`.
- Repeat 10: `43ae7c7`, with the same limited command and 50 iterations. Exit 0.
  All 50 repetitions of the 26 tests passed (950 parameterized cases), with no
  issues. Raw: `repeat-10.log`.

Not covered: the same as the section above.

## Network-change second review fixes

Work item: Codex's review 6325964233 of `31a234e` on
[fahlman/Kite#19](https://github.com/fahlman/Kite/pull/19), with the required
findings Codex-F4 and Codex-F1 and the optional Codex-O2. Same owner, branch and
evidence home as the sections above.

These attempts ran on 2026-12-14 from 07:22 to 07:23 UTC, with the same
toolchain, SDK, minimum macOS and commands as above. The manager session granted
the time, booked as `claude-kite-19-review-2` on AgentGuidelines#22, which had
no other active reservation. No token, Cloudflare request or DNS write was
involved. Nothing was launched, installed or registered.

Four new patches each put back one fault this review found. Each patch's first
line names its finding:
- J (F4): reading a saved limit again counts as a new limit.
- K (F4): reading a saved limit again restarts its retry delay.
- L (F1): the app's wait follows only the registration it reads after its
  check, as before this fix.
- M (O2): a pass that ran out of time counts as completed.

The first round's patches ran again on this code. D, E, F, H and I applied
unchanged. C-new and G-new carry C's and G's faults onto the new scheduler
code.

`run-19-round3.sh` ran the round on clean commit `ef20fc2`. It built and
tested, applied, tested and reverted each patch to a clean tree, then ran a
repeat. Times and exit codes are in `runs-19-round3.txt`.

- Build 12 and Test 12: clean commit `ef20fc2`, both exit 0. 50 tests in seven
  suites passed. The only warnings were the two known ones: the App Intents
  metadata notice and the unstripped signed helper. Raw: `build-12.log`,
  `test-12.log`, `build-12-env.txt`.
- Mutations on `ef20fc2`: all eleven exit 65, each with no compile error. Only
  these failed:
  - J: `rereadingALimitKeepsItsRetryTime` and `savedLimitIsRetriedWhenItEnds`
    (14 issues);
  - K: `rereadingALimitKeepsItsRetryTime` (2 issues);
  - L: `checksHandedBackToTheAppComeSoon`, both cases (2 issues);
  - M: `passResultFollowsHowThePassEnded` (1 issue);
  - C-new: `checkWithoutAPassHereLeavesTheChangePending` (both cases),
    `unfinishedFreshCheckRetriesFresh` (interrupted case),
    `checksThatComeBackAreFresh` (both cases) and
    `checksHandedBackToTheAppComeSoon` (both cases) (20 issues);
  - D: `newerRequestPlansWhicheverCancellationEndsFirst` and
    `stopDuringCancellationHolds` (3 issues);
  - E: `replacedWakeStartsNoCheck` (2 issues);
  - F: `manualCheckThatJoinsASkippedPassStillRuns`, credential-block case (3
    issues);
  - G-new: `repeatedLimitsBackOff` and `rereadingALimitKeepsItsRetryTime` (8
    issues);
  - H: `repeatedLimitsBackOff` (2 issues);
  - I: `cancelledCallerStartsNoPass` (3 issues).

  Raw: `mutation-J-r3.log` to `mutation-I-r3.log`.
- Repeat 13: `ef20fc2`, with Repeat 10's limited command and 50 iterations.
  Exit 0. All 50 repetitions of the 30 tests passed (1,050 parameterized cases),
  with no issues. Raw: `repeat-13.log`.

Not covered: the same as the sections above, and no real approval change.

## Network-change third review fix

Work item: Codex's review 6339259806 of `daf79bc` on
[fahlman/Kite#19](https://github.com/fahlman/Kite/pull/19), with the rest of the
required finding Codex-F4 and the optional Codex-O3. Same owner, branch and
evidence home as the sections above.

Commit `5b21a31` holds the fix. Commit `f4359bc` then merges #10's head
`448a37d`, so #19 merges after #6, #7 and #10. It resolves conflicts in the app
model's wording, the module table and this file, which keeps both branches'
sections.

These attempts ran on 2026-12-14 from 21:18 to 21:19 UTC, with the same
toolchain, SDK, minimum macOS and commands as above. The manager session granted
the time, booked as `claude-kite-19-review-3` on AgentGuidelines#22 once the
reservation before it was released. No token, Cloudflare request or DNS write was
involved. Nothing was launched, installed or registered.

Three new patches each put back one way the fix could fail. Each patch's first
line names its finding:
- N (F4): a wait that replaces another ignores the pending change's retry time.
- O (F4): a check that finds another process has the checks keeps the retry
  time, so asking for status and checking back wait for it.
- P (F4): reading a saved limit doesn't hold later checks.

J4, K4 and C4 carry J's, K's and C's faults onto the new code. L, M, D, E, F,
G-new, H and I applied unchanged.

`run-19-round4.sh` ran the round on clean commit `f4359bc`. It built and
tested, applied, tested and reverted each patch to a clean tree, then ran a
repeat. Times and exit codes are in `runs-19-round4.txt`.

- Build 14 and Test 14: clean commit `f4359bc`, both exit 0. The build compiled
  the merged app, including #7's login item. 52 tests in seven suites passed.
  The only warnings were the two known ones: the App Intents metadata notice and
  the unstripped signed helper. Raw: `build-14.log`, `test-14.log`,
  `build-14-env.txt`.
- Mutations on `f4359bc`: all fourteen exit 65, each with no compile error. Only
  these failed:
  - N: `retryTimeHoldsEveryAutomaticCheck`, `savedLimitIsRetriedWhenItEnds` and
    `repeatedLimitsHoldPathChangesAndSaves` (18 issues);
  - O: `checksThatFindAnotherOwnerAreNotHeld`, both cases (4 issues);
  - P: `retryTimeHoldsEveryAutomaticCheck` and `savedLimitIsRetriedWhenItEnds`
    (12 issues);
  - J4: `retryTimeHoldsEveryAutomaticCheck` (7 issues);
  - K4: `retryTimeHoldsEveryAutomaticCheck` (1 issue);
  - C4: `checkWithoutAPassHereLeavesTheChangePending` (both cases),
    `unfinishedFreshCheckRetriesFresh` (interrupted case),
    `checksThatComeBackAreFresh` (both cases) and
    `checksHandedBackToTheAppComeSoon` (both cases) (20 issues);
  - L: `checksHandedBackToTheAppComeSoon`, both cases (2 issues);
  - M: `passResultFollowsHowThePassEnded` (1 issue);
  - D: `newerRequestPlansWhicheverCancellationEndsFirst` and
    `stopDuringCancellationHolds` (3 issues);
  - E: `replacedWakeStartsNoCheck` (2 issues);
  - F: `manualCheckThatJoinsASkippedPassStillRuns`, credential-block case (3
    issues);
  - G-new: `repeatedLimitsBackOff`, `retryTimeHoldsEveryAutomaticCheck` and
    `repeatedLimitsHoldPathChangesAndSaves` (14 issues);
  - H: `repeatedLimitsBackOff` and `repeatedLimitsHoldPathChangesAndSaves` (3
    issues);
  - I: `cancelledCallerStartsNoPass` (3 issues).

  Raw: `mutation-N-r4.log` to `mutation-I-r4.log`.
- Repeat 15: `f4359bc`, with Repeat 13's limited command and 50 iterations.
  Exit 0. All 50 repetitions of the 32 tests passed (1,150 parameterized cases),
  with no issues. Raw: `repeat-15.log`.

Not covered: the same as the sections above, and no real approval change. Each
process keeps its retry time in memory. So when the checks move between the app
and the helper, the process taking over waits for the server's saved limit, but
not for the other process's longer back-off.

## Network-change fourth review fix

Work item: Codex's reviews 6342503685 (Codex-F5) and 6342529928 (Codex-F6) of
`83c5e28` on [fahlman/Kite#19](https://github.com/fahlman/Kite/pull/19).
Codex-F5: a check that failed went by the status the app showed, so after a save
it could wait for the old settings' due date or retry every second. Codex-F6: a
check that a saved server limit held back after a save waited for the old
settings' due date instead of the limit's end, and the helper could wake every
five seconds while it didn't have the checks. Same owner and branch as the
sections above. Evidence: `/Users/ryan/.claude-agent-work/evidence/Kite/18/f5/`
for the first design and `/Users/ryan/.claude-agent-work/evidence/Kite/18/f5-f6/`
for the second.

Both rounds ran on 2026-12-15 in the manager's window for the kite round from #6
onward, with the same toolchain, SDK, minimum macOS and commands as above. No
token, Cloudflare request or DNS write was involved. Nothing was launched,
installed or registered. Each run script built and tested a clean commit, then
applied, tested and reverted each deliberate bug, and ended on a clean tree.

First design, commit `7d4df37`, booked as `claude-kite-19-f5-1`, from 01:14:09 to
01:14:25 UTC. The scheduler retried any failed check after `pendingRetry`, and,
with no network change pending, a check that a saved limit held back waited for
the limit's end. `run-f5.sh` ran it:
- Build T1 and Test T1: both exit 0. 53 tests in seven suites passed. The only
  warnings were the two known ones, the App Intents metadata notice and the
  unstripped signed helper. (Corrected after Codex's review 6342780986: this line
  first said there were none.) Raw: `build-t1.log`, `test-t1.log`, `env.txt`.
- Mutation A, the scheduler from `894e042`: exit 65, 12 issues, in
  `failedOrdinaryCheckRetriesSoon` and all four cases of
  `checksAfterASaveDontWaitForTheOldSchedule`. Raw: `test-ma.log`,
  `mutation-a.diff`.
- Mutation B, no wait for a saved limit's end: exit 65, 1 issue, in the
  cooling-down case. Raw: `test-mb.log`, `mutation-b.diff`.

Codex's F6 review asked for another design: a status's due date counts only for
the settings it was checked against, and each host's delay rule, not the
scheduler, decides what a failed check waits. Commit `9e60580` replaces the first
design with it and puts the scheduler and its tests back as they were at
`894e042`. The helper's rule moves into `CheckScheduler.helperDelay`, so the tests
run both hosts' real rules. The app judges the status against the saved settings,
as the helper does, since another copy of the app may have saved newer ones than
this copy shows.

Second design, commit `9e60580`, booked as `claude-kite-19-f5f6-1`, from 01:25:56
to 01:26:14 UTC. `run-f5f6.sh` ran it:
- Build T1 and Test T1: both exit 0. 56 tests in seven suites passed. The only
  warnings were the two known ones: the App Intents metadata notice and the
  unstripped signed helper. Raw: `build-t1.log`, `test-t1.log`, `env.txt`.
- Mutation a, the due-date rule from `c5d68cb`: exit 65, 7 issues:
  `dueDateCountsOnlyForItsOwnSettings` (4); both saved cases of
  `limitHeldCheckAfterASaveWaitsOnlyForTheLimit`, whose wait after the
  limit-held check wasn't 540 seconds (2); and the cooling-down case of
  `checksAfterASaveDontWaitForTheOldSchedule` (1). Raw: `test-ma.log`,
  `mutation-a.diff`.
- Mutation b, no retry rule for the app's failed check: exit 65, 11 issues, all
  in `checksAfterASaveDontWaitForTheOldSchedule`, whose failed checks didn't
  retry after 30 seconds in any of the four cases. Raw: `test-mb.log`,
  `mutation-b.diff`.
- Mutation c, no interval wait while the helper doesn't have the checks: exit 65,
  2 issues, both in `helperWithoutTheChecksWaitsQuietlyUntilReloaded`, whose
  checks didn't come an interval apart. Raw: `test-mc.log`, `mutation-c.diff`.

Not covered: the same as the sections above. No test runs the app model's
reading of the saved settings, since the app target has no tests; the shared
rules it calls are tested with the saved settings. Two copies of the app weren't
run at once.

## Network-change fifth review fix

Work item: Codex's review 6342780986 of `d24b607` on
[fahlman/Kite#19](https://github.com/fahlman/Kite/pull/19). Codex-F7: with no
settings saved, each read of them makes up a new revision, so a new
installation's checks came every second until its first save. The rest of
Codex-F6: when the app's second read of the settings failed, its fallback to its
own older copy brought back that copy's due date. Same owner and branch as the
sections above. Evidence: `/Users/ryan/.claude-agent-work/evidence/Kite/18/f6-f7/`.

Commit `3369ab9` replaces the second read. Each check's result now carries the
configuration the coordinator read under the lock, and both delay rules judge the
status against it, so neither host reads the settings again for its delay.
Test-only constructors keep `CheckSchedulerTests.swift` unchanged. Before it,
`190ad2b` merged #7's README fix through #10, changing only `README.md`.

This round ran on 2026-12-15 from 01:43:30 to 01:43:53 UTC, booked as
`claude-kite-19-f7-1` in the manager's window for the kite round from #6 onward,
with the same toolchain, SDK, minimum macOS and commands as above. No token,
Cloudflare request or DNS write was involved. Nothing was launched, installed or
registered. `run-f6f7.sh` built and tested clean commit `3369ab9`, then applied,
tested and reverted each deliberate bug, and ended on a clean tree:
- Build T1 and Test T1: both exit 0. 58 tests in seven suites passed, the 56 from
  `9e60580` plus `newInstallationChecksAnIntervalApartUntilItsFirstSave` and
  `checksJudgeTheSettingsTheyRead`. The only warnings were the two known ones.
  Raw: `build-t1.log`, `test-t1.log`, `env.txt`.
- Mutation a, the due-date rule from `c5d68cb`: exit 65, 8 issues:
  `dueDateCountsOnlyForItsOwnSettings` (4); both saved cases of
  `limitHeldCheckAfterASaveWaitsOnlyForTheLimit` (2); the cooling-down case of
  `checksAfterASaveDontWaitForTheOldSchedule` (1); and
  `checksJudgeTheSettingsTheyRead`, whose first wait wasn't the limit's end (1).
  Raw: `test-ma.log`, `mutation-a.diff`.
- Mutation b, a failed app check retries every second: exit 65, 10 issues: all
  four cases of `checksAfterASaveDontWaitForTheOldSchedule` (8), and
  `checksJudgeTheSettingsTheyRead` while the settings couldn't be read (2). Raw:
  `test-mb.log`, `mutation-b.diff`.
- Mutation c, no interval wait while the helper doesn't have the checks: exit 65,
  2 issues, in `helperWithoutTheChecksWaitsQuietlyUntilReloaded`. Raw:
  `test-mc.log`, `mutation-c.diff`.
- Mutation d, a new installation's check judged by a second read of the
  settings: exit 65, 2 issues, in
  `newInstallationChecksAnIntervalApartUntilItsFirstSave`, whose checks didn't
  come an interval apart. Raw: `test-md.log`, `mutation-d.diff`.

Neither this round nor the one before ran repeats. The 14 fault runs and 50
repetitions in the third review fix's section belong to `f4359bc`.

Not covered: the same as the sections above. The app's and the helper's calls to
the shared rules were compiled, not run.

## Network-change helper failure test

Work item: a gap in the fifth review fix's tests that KiteEngine developer
found while porting it, relayed by the coordinator on 2026-12-15. No test
reached the helper's rule after a failed check, so its retry after
`pendingRetry` was untested: a helper that waited an interval after a failure
would have passed every test. Same owner and branch as the sections above.
Evidence: `/Users/ryan/.claude-agent-work/evidence/Kite/18/helper-failure/`.

Commit `e4287e5` changes only the tests. `checksJudgeTheSettingsTheyRead` now
runs under the app's and the helper's rules, as
`limitHeldCheckAfterASaveWaitsOnlyForTheLimit` does. Under the helper, settings
B ask for background updates, the app's request to reload brings each prompt
check, and the scheduler's minimum is 5 seconds. The waits are the app's: the
limit's end, 30 seconds twice while B can't be read, with no request, then B's
interval after its pass, and B's due date on a later prompt check.

The new-installation test stays under the app's rule. A helper with no saved
settings never has the checks: default settings ask for no background updates,
and the coordinator turns such a helper away before any pass or write, so it
waits an interval, as `helperWithoutTheChecksWaitsQuietlyUntilReloaded`
covers. The held-lock test also stays under the app's rule, since a held lock
reaches the same branch, a check that threw, that unreadable settings now reach
under the helper's.

This round ran on 2026-12-15 from 01:52:25 to 01:52:52 UTC, booked as
`claude-kite-19-helper-1` in the same window as the fifth fix's round, with the
same toolchain, SDK, minimum macOS and commands. No token, Cloudflare request or
DNS write was involved. Nothing was launched, installed or registered.
`run-helper.sh`, `run-f6f7.sh` with a fifth deliberate bug, built and tested
clean commit `e4287e5`, then applied, tested and reverted each deliberate bug,
and ended on a clean tree:
- Build T1 and Test T1: both exit 0. 58 tests in seven suites passed. The only
  warnings were the two known ones. Raw: `build-t1.log`, `test-t1.log`,
  `env.txt`.
- Mutations a to d, as in the fifth fix's round: each exit 65, with 9, 10, 2
  and 2 issues. Each failed the same tests as before, and a also failed the
  helper's case of `checksJudgeTheSettingsTheyRead`, whose first wait wasn't
  the limit's end. Raw: `test-ma.log` to `test-md.log` and their
  `mutation-*.diff` files.
- Mutation e, a helper check that failed waits an interval instead of
  `pendingRetry`: exit 65, 2 issues, both in the helper's case of
  `checksJudgeTheSettingsTheyRead`, while B couldn't be read. Raw:
  `test-me.log`, `mutation-e.diff`.

No repeats ran. Not covered: the same as the sections above.

## Panel and Help

Work item: [fahlman/DDNS#11](https://github.com/fahlman/DDNS/issues/11), the
panel in SwiftGuard's layout and the explanations moved into Aerostat Help.
Owner: Claude. Branch `claude/panel-and-help`, stacked on `claude/token-help` at
`e77d415`. Evidence home: `/Users/ryan/.claude-agent-work/evidence/DDNS/11/`.

Every attempt below ran from 23:53 UTC on 2026-12-08 to 00:29 UTC on 2026-12-09
with the toolchain listed under "Review fixes". AgentGuidelines#22 had no active
reservation at 00:15, 00:27 or 00:28 UTC. Its only ACTIVE line without a matching
RELEASED line, `codex-release-reference-build-1`, was released on 2026-11-19
without backticks. No other build, test or measurement job was running. No token,
Cloudflare request or DNS write was involved. The app itself never ran: each Help
check registered a built app's book from a separate tool, `open_help.swift` or
`open_help_after.swift` (kept in the evidence folder), which calls `NSHelpManager`
as `HelpLink` does, and read the result from Tips' window.

Probes, on uncommitted trees of `e77d415` with a two-page probe book:

- Builds P1 to P7, exit 0 each. Xcode copies `DDNS/Aerostat.help` whole into
  the app's Resources and copies edited pages again, and the signed app verifies
  with `codesign --deep --strict`. Raw: `build-p1` to `build-p7`.
- Probes A1 to F2. An anchor opened right after a book's first registration
  showed Tips' home page (A1). Once helpd had indexed the book, the anchor showed
  its page (A2, C1, D2). After each of three `hiutil -P` purges (B1, C2, C3, each
  exit 5, "Defaults not cleared"), Tips showed "The selected content is currently
  unavailable" (B1, B2, C2, C3). E2 was inconclusive. From E3 on, Tips showed an
  earlier version of the privacy page: under a new book ID (E3), after Tips was
  quit (E4), after the book's versions rose (E5), and from a copy of the app at a
  new path (F1). F2 showed "unavailable". Raw: `probe-*`, `purge-*`. Results
  for A1 to E3 were added to their records afterwards, from the session's notes.

The real book, built from the uncommitted tree before commit `69ed080`:

- Build 1, 00:15:45 UTC, exit 0, no compiler warnings. It compiled every changed
  Swift file and copied the book. Raw: `build-1`.
- Help 1 to 3, after Builds 1 to 3 (the book's `CFBundleVersion` 1, then 5,
  then `CFBundleShortVersionString` 2): "unavailable" each time. The cause:
  helpd copies each book into
  `~/Library/Group Containers/group.com.apple.helpviewer.content/Library/Caches/`,
  one copy per app ID, book ID and app version, and Tips shows that copy.
  Aerostat's copy still held the two probe pages, and raising the book's versions
  didn't replace it. Tips probably found the probes' anchor in that copy in E3
  to F1, too.
- Cleanup 1 moved Aerostat's two cached copies and helpd's two indexes for them
  to the session's scratch folder, without deleting them. Help 4, Help 5 and 6
  (the app copied to a new path: helpd copied the six real pages into Tips' cache
  but built no index), Restart 1 (`killall helpd`; launchd restarts it on demand)
  and Help 7 all showed "unavailable".
- Purge D1 (`hiutil -P`, exit 5) quit Tips and removed
  `~/Library/Caches/com.apple.helpd`, leaving Tips' copies. Help 8, 5 seconds
  after registering: "unavailable". During Build 4 (the book's `CFBundleVersion`
  6), about 24 seconds after Help 8 registered the book, helpd built its index.
  Help 9 to 14 then opened each anchor's page in dark appearance:
  `aerostat-privacy`, `aerostat-cloudflare`, `aerostat-records`,
  `aerostat-updates` (scrolled to its heading), `aerostat-diagnostics` and
  `aerostat-help`.
- Help 14 showed "choose Set Up…." with a doubled period. Four sentences were
  reworded: no ellipsis where text names a command, and "click Aerostat in the
  menu bar and choose Check Now" instead of "in the menu". Then Cleanup 2, Purge
  D2 (exit 5) and Build 5 (the book's versions 7). In Help 15 and 16, Tips' new
  copy held the fixed text, but Tips showed "unavailable" until helpd's index
  appeared, about 21 seconds after registration. Help 17 then showed the fixed
  title page.

String Catalog and tests:

- Export 1: `e77d415` with the uncommitted change (`export-1.patch` for tracked
  files; `export-1.status` lists the untracked Help Book), the String Catalog
  sync command, exit 0. Xcode added "Aerostat Help" and dropped four removed
  strings that held no values. It kept eight removed strings, marked stale,
  because they held English values. `remove_stale.swift`, kept in the evidence
  folder, removed those eight and left the rest of Xcode's layout byte for byte.
  Raw: `export-1.log`, `remove-stale-1.txt`, `catalog-1.txt`.
- Commit `69ed080` holds Build 5's Swift sources and Help Book, the cleaned
  catalog, and one reworded comment in `DDNSApp.swift`.
- Test 1: commit `69ed080` on a clean tree, 00:28:47 to 00:28:52 UTC, exit 0, 30
  tests in six suites. The only warning is the usual one about not stripping the
  signed helper. The catalog's 134 strings match the 134 the compiler extracted,
  with none stale and none containing "DDNS". Raw: `test-1.log`, `test-1.meta`,
  `catalog-2.txt`.

Effects on this Mac: the five purges each quit Tips and cleared helpd's caches for
every book; helpd rebuilds them. `com.apple.help`'s list of registered books still
names the probe book IDs and the scratch paths, because the purge can't clear it.
The moved cache folders are in the session's scratch folder.

Launch and install, on 2026-12-09. These waited for the Mac's reservation for live
Tetris games, `claude-endless-live-20261209-1`, which was released at 18:02:46 UTC:

- Mac check 1, 18:04:26 UTC: AgentGuidelines#22 had no active reservation, and no
  build, test or game was running. Ryan's copy of `e77d415` had already ended. It
  was running at 16:41:44 UTC; there is no crash report for it, and the system log
  names no exit. Raw: `mac-check-1.txt`.
- Launch 1: commit `6a84a24` on a clean tree, `./script/build_and_run.swift
  --verify`, 18:05:48 to 18:05:56 UTC, exit 0. The build's only warning is the
  usual one about not stripping the signed helper. The app was still running 5
  seconds after opening, with no window, and was then stopped. Raw: `launch-1.log`,
  `launch-1.meta`, `windows-launch-1.txt`.
- Install 1, 18:06:28 UTC: Launch 1's build copied over install S4's copy in
  `~/Applications`, as Ryan approved. First the old copy was checked to be install
  S4's and to hold no file the new build lacks. The installed copy verifies with
  `codesign --deep --strict`, and its files, entitlements, Help Book and executable
  match the build. Raw: `install-1.txt`.
- Launch 2: `open ~/Applications/Aerostat.app` at 18:06:28 UTC, exit 0. It opened no
  window, checked at once and 14 seconds later, and it registered its Help Book
  from `~/Applications`. It stays running for Ryan's check. Raw: `launch-2.meta`,
  `windows-launch-2.txt`, `windows-launch-2b.txt`.
- Help 18 to 20 opened anchors of the installed copy with `open_help.swift`. Help
  18, 15 seconds after Launch 2 registered the book: Tips started but opened no
  window. helpd's index for the book was missing at 18:06:46 UTC and present at
  18:07:44 UTC. Help 19, at 18:07:44 UTC: Tips opened the Cloudflare page. Help 20:
  Tips moved to the title page. Raw: `help-18` to `help-20`.

Not checked yet: the panel and its keyboard shortcuts, Settings without the removed
text, where each Help button sits, each Help button clicked in the running app,
light appearance and VoiceOver. Ryan's on-screen check of Install 1's copy covers
these.

Corrections and later records, added on 2026-12-14. The lines they correct stay
as written:

- Mac check 1 says the system log names no exit for Ryan's stopped copy. Nobody
  read that log. The command was zsh's own `log`, not `/usr/bin/log`, and its
  error was thrown away. A later `/usr/bin/log show` couldn't open the log store
  from the session's sandbox ("Operation not permitted", exit 77), so how that
  copy exited is unknown
  ([#12 comment](https://github.com/fahlman/Kite/pull/12#issuecomment-7659852719)).
  Raw: `log-exit-1.txt` and `log-exit-2.txt` in
  `~/.claude-agent-work/evidence/Kite/12/`.
- The moved cache folders aren't in the session's scratch folder any more. On
  2026-12-12 at 22:55 UTC they moved to `helpcache-moved` and
  `helpcache-moved-2` in `~/.claude-agent-work/evidence/DDNS/11/`. The SHA-256
  of all 19 files was the same before and after
  ([#12 comment](https://github.com/fahlman/Kite/pull/12#issuecomment-7661520502)).
  The list is `helpcache-move.txt` in the same folder.
- Launch and open at login: Ryan's results for checks 1, 2, 4 and 5 on `024f4ff`
  are on [#7](https://github.com/fahlman/Kite/pull/7#issuecomment-7571347600).
  Check 3 failed there. With `1a4a0ce`'s fix, on Install 1's copy on 2026-12-12,
  Settings opened from the panel came forward
  ([record](https://github.com/fahlman/Kite/issues/1#issuecomment-7662146691)).

## Codex's Help clicks on 2026-12-12

Work item: [fahlman/Kite#12](https://github.com/fahlman/Kite/pull/12), recorded
here on 2026-12-16 from Codex's
[record on fahlman/Kite#1](https://github.com/fahlman/Kite/issues/1#issuecomment-7662146691).
Codex used Install 1's copy at `6a84a24`, built with Xcode 27.2, Swift 6.4.2 and
the 27.2 SDK on macOS 27.2.1, from 18:28 to 18:39 Eastern, after macOS had
indexed the book. Aerostat had no records and background updates were off.
Evidence: Codex's `~/.codex-agent-work/evidence/Kite/7/foreground-20261212.md`
and `postcheck.txt`.

- In dark appearance, the Cloudflare tab's Help button showed **Connect
  Cloudflare** in Tips. Its link opened Cloudflare's guide to creating an API
  token in Safari.
- The DNS Records and Updates tabs' buttons showed **Choose DNS records** and
  **How updates work**. The blank record sheet's button showed **Choose DNS
  records** again.
- Not verified: the Diagnostics tab's button, after a Computer Use session
  error; the panel's Help button; keyboard shortcuts; light appearance; and
  VoiceOver. Codex's first attempt to reach the menu bar item through Computer
  Use was inconclusive.
- Nothing was saved, registered or purged, no token was tested, and no DNS
  record changed.

These clicks used the anchor-based Help buttons that `039bd27` later replaced.

## Panel and Help after the kite merge

Work item: [fahlman/Kite#12](https://github.com/fahlman/Kite/pull/12), after
Codex's [review](https://github.com/fahlman/Kite/pull/12#pullrequestreview-6339328085)
of `b39080c`. Same owner and branch as Panel and Help above. Evidence:
`~/.claude-agent-work/evidence/Kite/12/kite-merge/`.

- `c3bed85`, for Codex-12-F2: the Updates page says Aerostat publishes the
  addresses that internet services see when this Mac connects to them, that a
  VPN or proxy can own them, and that Aerostat can't tell whether anyone can
  reach this Mac at them.
- `63e269b` adds the corrections Codex asked for to the section above.
- `6096fb0` merges `codex/native-app` at `0de57b7`: #6 (the kite), #7, #10 and
  #19. Three files conflicted. The panel keeps this work's header, since the
  base's only change there swapped the balloon in the header this work had
  replaced. `REPO_AGENTS.md` keeps both sides' module rows, and this file keeps
  every section of both.
- `3d31948`: Help's start page says to click the kite in the menu bar, as the
  README does, and `REPO_AGENTS.md` says only the menu bar shows the kite. The
  book's version goes from 7 to 8, since pages changed.

Toolchain: since 2026-12-15 02:05 UTC this Mac has Xcode 27.3 (`27C47`) with
Apple Swift 6.4.4 (`swiftlang-6.4.4.3.6`) and only the macOS 27.3 SDK, and it
runs macOS 27.3 (`26C62`). The project still names the `macosx27.2` SDK and a
macOS 27.2.1 minimum, unchanged until
[fahlman/Kite#22](https://github.com/fahlman/Kite/issues/22).

Run `claude-kite-12-kite-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7758859971),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7758868348))
on `3d3194859c60496fe73f36248fd6c4af883fc2d5`, clean and committed, by
`run-kite-merge.sh` on 2026-12-16. Both commands are the recorded ones with
`-sdk macosx27.3` added and a new derived-data folder,
`.build/DerivedData-27.3`:

- **Build 1:** 04:08:30–04:08:39 UTC, exit 0. It compiled every source (47
  Swift compile steps) against `MacOSX27.3.sdk` for macOS 27.2.1. Warnings: only
  the known App Intents notices and the helper's "not stripping binary because
  it is signed". Raw: `build-1.log`, `env.txt`.
- **Test 1:** 04:08:39–04:08:44 UTC, exit 0: 58 tests in 7 suites passed. Raw:
  `test-1.log`.
- **Packaged Help:** in the built `Aerostat.app`, the book's version is 8 and
  the app's minimum is macOS 27.2.1. The Updates page has `c3bed85`'s wording,
  the start page says to click the kite, no page mentions a balloon, and
  `codesign --verify --deep --strict` passed. Raw: `packaged.txt`.
- **Index:** `hiutil -I corespotlight -Caf` over the built book's `en.lproj`
  wrote a 4,725-byte index into the evidence folder, exit 0, with no warnings
  at `-vv`. This shows only that the pages index cleanly, for Codex-12-F1's
  probe. Raw: `hiutil.log`, `Aerostat.cshelpindex`.

Nothing was launched or installed, nothing was on screen, and no token,
Cloudflare request or DNS write was involved. Both commands' Launch Services
step registered the built `Aerostat.app` and `DDNSHelper.app`, as every Xcode
build of the app does. A correction to the network-change sections: their
"Nothing was launched, installed or registered" means nothing was registered
with Service Management. Their builds registered the built apps with Launch
Services in the same way.

Still open: Codex-12-F1, a reliable first Help request, and Codex-12-A1, the
panel's ⌘Q, which both need checks on screen. Not covered here: anything on
screen, the other limits above, and Developer ID builds.

## Help's first click (Codex-12-F1)

Work item: [fahlman/Kite#12](https://github.com/fahlman/Kite/pull/12), for
Codex-12-F1 in Codex's
[review](https://github.com/fahlman/Kite/pull/12#pullrequestreview-6339328085).
Same owner and branch as above. Evidence:
`~/.claude-agent-work/evidence/Kite/12/f1-fix/`.

`039bd27` makes `AppHelp` the owner of Help. It registers the book at launch
and logs a refused registration instead of dropping the result. Each Help
button opens its page by path with Carbon's `AHGotoPage`, not by anchor. The
SDK's `AppleHelp.h` says anchor lookups fail until the book has been indexed,
which macOS does about 20 seconds after a book is first registered. Loading a
page by path doesn't need the index. The buttons stay SwiftUI's `HelpLink`,
with an action. The fix was chosen from Apple's documentation, without the
probe sweep planned for it.

Run `claude-kite-12-f1fix-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759253977),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759262415))
on `039bd271f8d413a859abc9b5b79a3f7e762d9ce7`, clean and committed, by
`run-f1-fix.sh` on 2026-12-16. It used Xcode 27.3 (`27C47`), Apple Swift 6.4.4
and macOS 27.3 (`26C62`). Both commands are the recorded ones with
`-sdk macosx27.3` added and a new derived-data folder, `.build/DerivedData-f1`:

- **Build 1:** 04:29:35–04:29:45 UTC, exit 0, 49 Swift compile steps,
  including `AppHelp.swift`. The built app's code links `Carbon.framework` and
  imports `AHGotoPage`. Warnings: only the known App Intents notices and the
  helper's "not stripping binary because it is signed". Raw: `build-1.log`,
  `env.txt`, `linked.txt`.
- **Test 1:** 04:29:45–04:29:51 UTC, exit 0: 58 tests in 7 suites passed. No
  test opens Help. Raw: `test-1.log`.

Nothing was launched or installed, no Help opened, and nothing was on screen.
Both commands' Launch Services step registered the built apps.

Not covered here: whether a first click now lands on its page. That needs the
on-screen check booked with Ryan for 2026-12-16 at 7 PM Eastern, on a build
whose book macOS hasn't indexed yet.

## The panel header's kite (Codex-12-F3)

Work item: [fahlman/Kite#12](https://github.com/fahlman/Kite/pull/12), for
Codex-12-F3 and the optional wording in Codex's
[re-review](https://github.com/fahlman/Kite/pull/12#pullrequestreview-6364799000)
of `944de50`. Same owner and branch as above. Evidence:
`~/.claude-agent-work/evidence/Kite/12/f3/`.

- `054b06d` puts the kite back beside "Aerostat" in the panel's header, hidden
  from VoiceOver, which reads the name. It restores `REPO_AGENTS.md`'s "The menu
  bar and the panel's header show a kite". Ryan chose the kite on 2026-12-14,
  answering which icon Kite should show "in the menu bar and at the top of its
  panel" (fahlman/Kite#6).
- Correction to "Panel and Help after the kite merge" above: `6096fb0` didn't
  only keep this work's header. It dropped the kite that Ryan's choice put
  there, and `3d31948` then narrowed `REPO_AGENTS.md` to the menu bar. Both went
  against his choice until `054b06d`.
- `980a852` takes Codex's suggested wording on the Updates page: each device
  usually has its own IPv6 address, "and Aerostat can't identify another
  device's". The old sentence said the published address "isn't another
  device's", which a proxy on the network can make untrue. The book's version
  goes from 8 to 9.

Run `claude-kite-12-f3-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759395204),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759403171))
on `980a85243ce3fa61ad426401209ad71a9f5ab69f`, clean and committed, by
`run-f3.sh` on 2026-12-16. It used the same toolchain, commands and override as
the run above, with a new derived-data folder, `.build/DerivedData-f3`:

- **Build 1:** 04:37:09–04:37:18 UTC, exit 0, 49 Swift compile steps. Warnings:
  only the known App Intents notices and the helper's "not stripping binary
  because it is signed". Raw: `build-1.log`, `env.txt`.
- **Test 1:** 04:37:18–04:37:23 UTC, exit 0: 58 tests in 7 suites passed. Raw:
  `test-1.log`.
- **Packaged Help:** inside the built app the book's version is 9, and the
  Updates page has the new sentence and not the old one. All six pages match the
  source, none mentions a balloon, and the signature verifies. Raw:
  `packaged.txt`.

Nothing was launched or installed, and nothing was on screen. Both commands'
Launch Services step registered the built apps.

Not covered here: how the header looks, with the kite beside the name in light
and dark, and how VoiceOver reads it. The on-screen check on 2026-12-16 opens
the panel. That only the menu bar switches to arrows during a check rests on
the code: the header always shows `Image.appSymbol`, and only the menu bar's
`menuBarIcon` changes while a check runs. Seeing it needs a check with the panel
open, which needs a saved token and record and could change live DNS, so the
on-screen check won't start one.

## Help, Quit and the header on screen (2026-12-17)

Work item: [fahlman/Kite#12](https://github.com/fahlman/Kite/pull/12), for
Codex-12-F1, Codex-12-A1 and the on-screen part of Codex-12-F3 in Codex's
[re-review](https://github.com/fahlman/Kite/pull/12#pullrequestreview-6364990782)
of `ad0dfb8`. Same owner and branch as above. Evidence:
`~/.claude-agent-work/evidence/Kite/12/screen-1216/`. The timeline is
`observations-1217.md`, with corrections at its end, and the state lines are in
`runs.txt`.

Run `claude-kite-12-screen-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7793284487),
[started](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7826473619),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7826911047))
held the Mac from 01:05:51 to 01:29:33 UTC on 2026-12-18, which was 8:05 to
8:29 PM Eastern on 2026-12-17. Ryan was at the Mac, in dark appearance.

- **Build:** `prepare.sh ad0dfb87d9915357afedd799d82811bed3fba3f3 f1w`, in a
  separate worktree that was clean at that commit. Its one test-only change,
  not committed, set both the app's `CFBundleHelpBookName` and the book's
  `CFBundleIdentifier` to `com.fahlsing.DDNS.help.f1w`, so macOS had never
  indexed the book (`diff-f1w.patch`, `status-f1w.txt`). The **Build** command
  with `-sdk macosx27.3` and a new derived-data folder,
  `.build/DerivedData-f1w`, ran 01:07:27–01:07:37 UTC, exit 0, on Xcode 27.3
  (`27C47`), Apple Swift 6.4.4 and macOS 27.3 (`26C62`). In the built copy the
  two names matched, the start page said to click the kite, and the signature
  verified. Raw: `build-f1w.log`, `env-f1w.txt`, `runs.txt`.
- **Launch:** the copy in `.build/f1w` started at 01:08:04 UTC as process
  11266. No helper process ran.
- **Who clicked:** the screen tools couldn't reach the test copy. Asked for it,
  they answered that `com.fahlsing.DDNS` "doesn't match any installed or
  running application", because they don't list a menu-bar-only app. So Ryan
  did every click in Aerostat. Claude watched Tips, the only app granted, and
  `state.sh` recorded whether helpd had indexed the book, whether Tips had its
  copy, and which processes ran.

Results:

- **Codex-12-F1, the first click.** Tips' copy of the book was put in place at
  01:09:23 UTC, 79 seconds after launch and before any Help click
  (`tips-copy-times.txt`). Ryan clicked the header's Help once, between
  01:10:29 and 01:10:45 UTC. Tips opened the start page, "To get started, click
  the kite in the menu bar and choose Set Up.", from this head's book
  (`f1w-1-first-click-tips.jpg`). helpd had no index for the book before the
  click or at 01:10:47 UTC. It built one at 01:15:46 UTC. So the first click
  landed on its page before indexing.
- **The Settings tabs' Help**, one click each: Cloudflare opened "Connect
  Cloudflare", DNS Records "Choose DNS records" and Updates "How updates work"
  (`f1w-2` to `f1w-4`). Ryan answered at 01:15:49, 01:16:11 and 01:16:35 UTC.
  Diagnostics' first click, answered at 01:16:54 UTC, wasn't seen: Tips wasn't
  running at 01:16:59 UTC, and Ryan said he had closed it. Clicked again, it
  opened "Check what happened" (`f1w-5-diagnostics-help.jpg`).
- **How long Tips took that second time isn't known.** Ryan's "Tips opened"
  came at 01:22:25 UTC, but no Tips process ran at 01:22:29 UTC. Tips started at
  01:22:51 UTC, 46 seconds after a new helpd started at 01:22:05 UTC. His click
  came after 01:17:56 UTC; exactly when isn't known.
- **The Add Record sheet's Help** was clicked between 01:23:17 and 01:23:44
  UTC, while Tips was open on "Check what happened". The page hadn't changed at
  01:23:58 UTC, the last look. Asked to click it once more, Ryan wrote "the help
  screen opened". By then that Tips had quit. A new one, started at 01:26:41
  UTC, showed "Choose DNS records", the page the sheet shares with the DNS
  Records tab (`f1w-6-sheet-help-second.jpg`, byte for byte the same picture as
  `f1w-3`). Whether the sheet's Help moves a Tips window that's already open on
  another page isn't settled.
- **Codex-12-F3.** Asked whether a small kite sits right beside "Aerostat" in
  the panel's header, Ryan answered "Kite beside the name". There's no picture
  of the panel and no accessibility read, since the screen tools couldn't reach
  the test copy. VoiceOver wasn't tried.
- **Codex-12-A1.** Ryan was asked to click the panel's Quit Aerostat, say which
  message the "Quit Aerostat?" dialog showed, and then click Cancel. He didn't
  choose a message; he wrote "it all worked." The same process, 11266, was
  still running at 01:28:56 UTC. The code shows "Updates stop until you open
  Aerostat again." unless background updates are on; which message appeared
  wasn't recorded. ⌘Q with the panel open wasn't tried.
- **Ryan's own look** at the panel, Settings and the Help pages didn't happen:
  at 01:29 UTC he wrote "I'm done."

Afterwards, at 01:29:20 UTC, the test copy was stopped with `SIGTERM`, not
through its own Quit. The worktree's two plists were put back, leaving it clean
at `ad0dfb8`. Nothing was installed. Ryan was asked to change and save nothing,
and no update check, token or DNS change was asked for. Tips was left open.

Not covered here: VoiceOver and light appearance; which Quit message appeared;
⌘Q with the panel open; a Help click in the first seconds after launch, before
Tips has its copy; whether the sheet's Help moves an open Tips; how long Help
takes when Tips isn't running; and Ryan's look.

Corrections, added on 2026-12-18. The lines they correct stay as written:

- "Help's first click (Codex-12-F1)" says the built app's code links
  `Carbon.framework` and imports `AHGotoPage`, and cites `linked.txt`. That
  file doesn't show it. In Debug builds the app's code is in
  `Aerostat.debug.dylib`, and `linked.txt` read only the `Aerostat` launcher
  that loads it. `linked-dylib.txt`, in the same folder, read that library from
  run `claude-kite-12-f1fix-1`'s build at 04:51:35 UTC on 2026-12-16, without
  rebuilding. The library links `Carbon.framework` and imports `_AHGotoPage`;
  its SHA-256 was
  `3b1f767ad95a94d63ff1410bd856e1080e54eef9cdb5db63f6b9c16ac3df4302`. Codex
  confirmed both with `otool -L` and `nm -um` (Codex-12-O2).
- That section and "The panel header's kite (Codex-12-F3)" name an on-screen
  check on 2026-12-16. It didn't run that day: the Mac was asleep at the booked
  time, and a later go arrived after its window had ended. It ran on
  2026-12-17 at 8:05 PM Eastern, as recorded above.

## Open acceptance

The development checks above do not cover Developer ID/notarized builds, Sparkle
updates, relocation/upgrades, login, sleep/wake, approval revocation,
locked-Keychain failure/recovery, successful Wi-Fi/Ethernet designated binding
or its full transition matrix. Native controls and English String
Catalogs are present; full VoiceOver, appearance/localization and automated
XCTest UI acceptance remain pending. No current-baseline CI runner is configured.
Live Cloudflare updates require separately authorized existing test records and
a scoped token. No such DNS mutations ran.

The final shared-Mac check found no active reservation and empty automatic
StrengthExam queues; Codex's Tetris automation remained paused. A separate
EuchreKitBots #558 quality-only worker was running. Its owner explicitly records
that grades do not depend on time and that it gives way to app tests; no timing
or performance claim is made for this app's builds/tests, and that worker was
not changed or stopped.

## Kite repository and Xcode rename — 2026-12-09

Ryan chose Kite and explicitly requested renaming the local and remote repository
and everything in Xcode. Scope and ownership are recorded in
[fahlman/Kite#3](https://github.com/fahlman/Kite/issues/3#issuecomment-7567873614).
Codex session `01a22f65-80a1-7e70-bce5-46bdf9bd99b6` owns `codex/kite-rename` in
`/Users/ryan/.codex/worktrees/kite-rename/Kite`, based on PR #12 at
`387b8ae2d0d57603355b83e3d2a47d6cd34580ea`. Product checks below ran on clean,
committed `f62dea3437998dd8619693e4a9d18da8c9fd406d`. The following commit only
adds this record. No packages or dependencies changed.

The primary checkout still contains the bootstrap profile, so the current
profile and commands came from the established owning source in PR #12, amended
for Ryan's rename. AGENTS.md and CLAUDE.md are tracked links to the installed
shared master at `/Users/ryan/Developer/AgentGuidelines/guides/AGENTS.md`, master
revision `d9eddbf3ce7ab174ec02c32d13b67ea095b9962f`.

Environment: Xcode 27.2 (27B52), bundled Apple Swift 6.4.2
(`swiftlang-6.4.2.1.9`), Swift 6 language mode, macOS SDK 27.2, deployment/host
macOS 27.2.1, arm64; signing team PUT2KYMV2W. AgentGuidelines#22 was read and
rechecked before the export and test run. All reservations had explicit releases;
StrengthExam's active/pending directories were empty, and the Tetris acceptance
automation was paused. An unrelated unreserved swift-test process was left alone.
These are correctness checks, with no performance claims. The background helper
was not registered, so there was no live helper to unregister before rebuilding.

Raw evidence: `/Users/ryan/.codex-agent-work/evidence/Kite/3/`.

| Attempt | Source | Command / result | Evidence |
| --- | --- | --- | --- |
| Export K1 | Base `387b8ae` plus the uncommitted rename subsequently committed as `f62dea3` | `xcodebuild -exportLocalizations -project Kite.xcodeproj -scheme Kite -localizationPath .build/Kite-Localization -exportLanguage en -derivedDataPath .build/DerivedData`; exit 0. String Catalog synced; exported scratch removed afterward. | `export-01.log` |
| Test K2 | Clean `f62dea3` | `xcodebuild -project Kite.xcodeproj -scheme Kite -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/DerivedData -allowProvisioningUpdates test`; exit 0. Signed app/helper built, 30 tests in 6 suites passed, including the renamed child-process lock helper. | `test-01.log`; result bundle below |
| Project K3 | Clean `f62dea3` | `xcodebuild -list -project Kite.xcodeproj`; exit 0. Five Kite-named targets, shared Kite scheme, Debug and Release configurations. | `project-list.log` |
| Bundle K4 | K2's build | `codesign --verify --deep --strict --verbose=2 .build/DerivedData/Build/Products/Debug/Kite.app`; exit 0. `codesign -d --entitlements :-` extracted both app/helper entitlements. `xcrun swift -swift-version 6 /tmp/kite-bundle-check-01a22f65.swift`; exit 0. Checked app/helper names, stable bundle and Mach-service IDs, executable launch-agent path, stable sandbox/team/App Group/Keychain entitlements, and all six packaged Kite Help anchors. | `signature-01.log`, `app-entitlements.plist`, `helper-entitlements.plist`, `bundle-01.log`; probe retained as `bundle-check.swift` |

K2's result bundle is in the owned checkout:
`.build/DerivedData/Logs/Test/Test-Kite-2026.12.09_17-31-19--0500.xcresult`.
The only build warnings were the existing AppIntents metadata notices and the
signed helper not being stripped. No Swift compiler warnings occurred. Source
plist/project lint and `git diff --check` passed. Both source entitlement files
are byte-identical to the base despite their new filenames. The app and helper
are version 0.1.1 (build 2); the Help Book is version 8, providing a new Tips cache
entry for Kite while keeping the existing Help Book ID.

Repository operations, separately from source validation:

- GitHub repository `fahlman/DDNS` renamed to `fahlman/Kite` with
  `gh api --method PATCH repos/fahlman/DDNS -f name=Kite`. Readback confirmed the
  same repository ID `1478785374`, private visibility and unchanged default branch
  `main`. The previous URL redirects to Kite.
- Primary local folder moved to `/Users/ryan/Developer/Kite`; origin now uses
  `https://github.com/fahlman/Kite.git`. `git worktree repair` updated the nine
  linked worktree back-pointers. Every pre-existing checkout retained its exact
  head, branch and clean source status. No existing source or evidence was
  removed; agent-owned historical paths under DDNS remain valid.
- Current plan/profile/README, build runner, project, targets, modules, products,
  source paths, localized app text and Help anchors use Kite. Earlier validation
  sections retain their original names, commands, commits and evidence paths.

Limits: this rename check did not launch or install the new app, change login or
background settings, exercise Tips' live cache, perform a DNS request/write,
merge a PR or publish a release. The existing Aerostat development app was left
running. Native acceptance and dependency reviews in the earlier PR stack remain
separate. Claude is next to review this rename's exact pushed head. Existing
Codex implementation/review checkouts remain protected by their open PRs.

**Restack — 2026-12-21.** `b6f8d68` merges #12's restacked head `b0e2853` into
this branch at `a1864ee`, in the order recorded on
[fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7921675366).
Its 16 conflicts, and how the merge was checked, are in the
[restack note](https://github.com/fahlman/Kite/pull/13#issuecomment-7921197442).

Run `claude-kite-13-restack-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921122728),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921163215))
on `b6f8d687c648fca405d7156d61ac4a30a7b335c1`, clean and committed, was the
fast check on 2026-12-21. It used Xcode 27.3 (`27C47`), Apple Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), and the recorded commands
with `-sdk macosx27.3`, as the profile's note for building before #23 says, in
a new derived-data folder. Evidence:
`~/.claude-agent-work/evidence/Kite/13/restack-1221/`.

- **Build:** 17:42:04–17:42:14 UTC, exit 0, against `MacOSX27.3.sdk`. No
  compiler warnings. The only notices were the known App Intents ones and the
  helper's "not stripping binary because it is signed".
- **Tests:** 17:42:14–17:42:20 UTC, exit 0: 58 tests in 7 suites passed.
- **Help pages:** the built app's book is version 10. Its pages are identical
  to the committed ones, and none says "Aerostat".
- **String Catalog export:** 17:42:20–17:42:25 UTC, exit 0, with 138 strings,
  none naming Aerostat.

Nothing was installed or launched. As every Xcode build does, the build
registered the built apps with Launch Services. Later commits on this branch
add the tool record to `REPO_AGENTS.md`. They change documents only, so they
got documentation checks, recorded on #13.

## Engine split into KiteEngine — 2026-12-09

Ryan asked to "Plan and execute the split" and chose the name KiteEngine. The
plan, decisions and ownership are in
[fahlman/Kite#14](https://github.com/fahlman/Kite/issues/14). Claude session
`0b4fb934-4cc6-4dba-a63d-59fc075b7162` owns `claude/engine-split` in
`/Users/ryan/.claude-agent-work/worktrees/Kite/engine-split`, based on PR #13 at
`23200655c2e9b5ecd8247c0709bd737f4c23fe26`. The final checks below ran on a fresh
clone of `1581627f5d3f5d79a5ff2d4a08801827ea950af7`, and the following commit
only adds this record. Kite depends on KiteEngine at the exact commit
`9bbc9ca337abaeb29080f0342eda954b0a54d49f`, the head of
[fahlman/KiteEngine#2](https://github.com/fahlman/KiteEngine/pull/2).

**Environment:**
- Xcode 27.2 (27B52) with its bundled Apple Swift 6.4.2 (`swiftlang-6.4.2.1.9`),
  Swift 6 language mode, macOS SDK 27.2.
- macOS 27.2.1 as both deployment target and host, arm64, `TOOLCHAINS` unset.
- Signing team PUT2KYMV2W.

**Shared Mac and scope:**
- All 79 comments on AgentGuidelines#22 were read before the first build, and
  the list was checked again before the final run. No reservation was active.
- These are correctness checks, with no performance claims.
- No helper was registered or unregistered. Nothing was installed or launched.

Times are UTC on 2026-12-10. Raw evidence is in
`/Users/ryan/.claude-agent-work/evidence/Kite/14/` for Kite and
`/Users/ryan/.claude-agent-work/evidence/KiteEngine/1/` for KiteEngine.

| Attempt | Source | Command / result | Evidence |
| --- | --- | --- | --- |
| Build S1 | Uncommitted split on `2320065`, pinned to `9bbc9ca` | Build command; exit 0, 00:06:11–00:06:22. KiteEngine resolved from GitHub at `9bbc9ca`. | `dev-build.log` |
| Test S2 | Same tree | Test command; exit 0, 00:07:23–00:07:26. `AppIdentityTests` passed: 2 tests, 3 cases, in 1 suite. | `dev-test.log` |
| Mutation S3 | Same tree, with `AppIdentity.group` temporarily set to a wrong value, then restored | Test command; exit 65 with 3 issues, as intended: the launch agent's Mach service and both entitlements files no longer matched. | `mutation-test.log` |
| Build S4 | Fresh clone of `1581627` | Build command; exit 0, 00:09:48–00:09:59. KiteEngine resolved at `9bbc9ca`. | `final-build.log`, `final-environment.txt` |
| Test S5 | Same clone | Test command; exit 0, 00:09:59–00:10:02. 2 tests in 1 suite passed. | `final-test.log` |
| Bundle S6 | S4's build | `nm -m` finds exactly one `UpdateCoordinator` type descriptor in `Kite.debug.dylib` and one in `KiteHelper`. `libKiteCore.a` also has a `KiteEngine.o` member, which Xcode adds because the static library depends on the package. Each executable still contains the engine once. `codesign --verify --deep --strict` on `Kite.app` exited 0. | `final-linkage-and-signature.txt` |
| Engine E1 | Fresh clone of KiteEngine at `9bbc9ca` | `swift test` starting with no build output, then `swift build`; both exit 0. 30 tests in 6 suites passed. They are the tests that ran in `KiteCoreTests` before the split, including the cross-process lock test. | KiteEngine's `final-swift-test.log` and `final-swift-build.log` |

The only build warnings were the existing AppIntents metadata notices and the
signed helper not being stripped. There were no Swift compiler warnings.
`git diff --check` and `plutil -lint` on the project file passed.

**Limits:**
- No String Catalog export ran, because no user-visible text changed.
- This check didn't launch or install the app, register the helper, read
  existing saved settings, or make any Cloudflare request.
- That saved settings and status keep their format is reasoned, not tested
  against files from an installed copy: the property-list encoding records
  property and case names, not module names.
- No Release-configuration build ran.
- Merging needs Codex's approval and Ryan's, after KiteEngine#2 merges and the
  pin moves to its merged commit.

**Restack and KiteEngine pin — 2026-12-21.** In the order recorded on
[fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7921675366):

- `8632568` merges #13's restacked head `b6f8d68`. It moves the pin from
  `cb41916` to `6bb4ab8`, fahlman/KiteEngine#8's merge, which carries #19's
  check scheduling. The conflicts and how they were resolved are in the
  [restack note](https://github.com/fahlman/Kite/pull/15#issuecomment-7921517411).
- `6e9bfef` says in `PLAN.md` that KiteEngine is public (Codex-15-F2).

Run `claude-kite-15-restack-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921469644),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921506914))
on `6e9bfefb316eb50f87d8a76d1b9f7a3d32beacb5`, clean and committed, was the
fast check on 2026-12-21. It used Xcode 27.3 (`27C47`), Apple Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), and the recorded commands
with `-sdk macosx27.3`, as the profile's note for building before #23 says, in
a new derived-data folder. Evidence:
`~/.claude-agent-work/evidence/Kite/15/restack-1221/`.

- **Build:** 17:53:35–17:53:45 UTC, exit 0. KiteEngine resolved at `6bb4ab8`.
  No compiler warnings. The only notices were the known App Intents ones and
  the helper's "not stripping binary because it is signed".
- **Tests:** 17:53:45–17:53:49 UTC, exit 0: 2 tests in 1 suite passed.
- **String Catalog export:** 17:53:49–17:53:55 UTC, exit 0, with the same 138
  strings as #13's head.

**KiteEngine's `swift test` at the pin.** `REPO_AGENTS.md` asks for it when a
change moves the pin. KiteEngine's session ran it at `6bb4ab8` itself on
2026-12-21, in run `claude-kiteengine-13-pins-2`, 18:17:24–18:17:42 UTC. Both
`swift build` and `swift test` exited 0, and 58 tests in 8 suites passed. It
used Xcode 27.3 (`27C47`), Apple Swift 6.4.4 and macOS 27.3 (`26C62`)
([record](https://github.com/fahlman/KiteEngine/issues/13#issuecomment-7922135916)).

## Xcode 27.3 upgrade — 2026-12-16

Work item: [fahlman/Kite#22](https://github.com/fahlman/Kite/issues/22), in
[fahlman/Kite#23](https://github.com/fahlman/Kite/pull/23). Owner: Claude.
Branch: `claude/xcode-27-3`, on #17's `claude/github-only`. Evidence:
`~/.claude-agent-work/evidence/Kite/22/`.

`e7b7725` sets `SDKROOT = macosx` and a macOS 27.3 minimum in both
project-level configurations, and records the new baseline. The release check
on 2026-12-16: Apple's release list shows Xcode 27.3 (`27C47`) and macOS 27.3
(`26C62`), both from 2026-12-14, as the newest final releases. Swift.org's
newest release is 6.4.4, the Swift that Xcode 27.3 bundles.

Run `claude-kite-22-build-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759066062),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7759075007))
on `e7b7725f8de39d6e84f846ca96f0d70afc5755e0`, clean and committed, by
`run-22.sh` on 2026-12-16. It used Xcode 27.3 (`27C47`), Apple Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`). Both commands are the
recorded ones, with no `-sdk` override, in the new worktree's first
derived-data folder:

- **Build 1:** 04:19:23–04:19:36 UTC, exit 0. It ran 48 Swift compile steps
  against `MacOSX27.3.sdk`. Kite, KiteCore and KiteHelper built for macOS
  27.3, and the pinned KiteEngine (`cb41916`) for its own minimum, 27.2.1.
  The built `Kite.app` names macOS 27.3 as its minimum. Warnings: only the
  known App Intents notices and the helper's "not stripping binary because it
  is signed". Raw: `build-1.log`, `env.txt`, `resolved.txt`.
- **Test 1:** 04:19:36–04:19:40 UTC, exit 0: 2 tests in 1 suite passed. Raw:
  `test-1.log`.

Following Ryan's rule that testing matches the change, nothing else ran: no
launch, no on-screen check and no repeats. Nothing was installed, and no
token, Cloudflare request or DNS write was involved. Both commands' Launch
Services step registered the built apps, as every Xcode build does.

Not covered: the window behavior `OwnBundle.swift` works around, seen on
macOS 27.2.1 and not rechecked on 27.3. Also not covered: the KiteEngine pin's
move to its own 27.3 upgrade, which waits for fahlman/KiteEngine#10.

**Restack and KiteEngine pin — 2026-12-21.** The restack put this branch on
#17's restacked head and moved the pin, in the order recorded on
[fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7921675366):

- `baba6d1` merges `claude/github-only` at `7722f91`, with no conflicts. It
  brings in #12's panel and Help work, #13's rename, and #15's engine split
  with its pin at `6bb4ab8`.
- `5466ac0` removes the profile's note for building before this upgrade.
- `80b0992` moves the KiteEngine pin to `ac1fec3`, KiteEngine's `main`. It
  carries fahlman/KiteEngine#10's move to Xcode 27.3 and a macOS 27.3 minimum,
  so it covers the pin move the note above left for later.
- `c26fc11` records where the build and test tools live
  (fahlman/AgentGuidelines#58).

Run `claude-kite-23-restack-1`
([booked](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921733881),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7921757805))
on `c26fc11110ffb2b369f4fdac865dbe835d5484e5`, clean and committed, was the
fast check on 2026-12-21. It used Xcode 27.3 (`27C47`), Apple Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), and the recorded commands
with no `-sdk` override, in a new derived-data folder. Evidence:
`~/.claude-agent-work/evidence/Kite/22/restack-1221/`.

- **Build:** 18:03:37–18:03:49 UTC, exit 0, against `MacOSX27.3.sdk`.
  KiteEngine resolved at `ac1fec3`. Kite, its helper and KiteEngine built for
  macOS 27.3, and the built `Kite.app` names macOS 27.3 as its minimum. No
  compiler warnings. The only notices were the known App Intents ones and the
  helper's "not stripping binary because it is signed".
- **Tests:** 18:03:49–18:03:52 UTC, exit 0: 2 tests in 1 suite passed.
- **String Catalog export:** 18:03:52–18:03:59 UTC, exit 0, with the same 138
  strings as #13's head.

Nothing was installed or launched. As every Xcode build does, the build
registered the built apps with Launch Services. KiteEngine's `swift test` at
`ac1fec3` didn't run here. Its sources, tests and manifest are those of
fahlman/KiteEngine#10's head `f0e68e9`, where it passed 58 tests in 8 suites
under Xcode 27.3. KiteEngine's pre-tag run (fahlman/KiteEngine#13) runs it
again on the tag commit.

**KiteEngine's `swift test` at the pin.** `REPO_AGENTS.md` asks for it when a
change moves the pin. KiteEngine's session ran it at `ac1fec3` itself on
2026-12-21, in run `claude-kiteengine-13-pins-2`, 18:17:24–18:17:42 UTC. Both
`swift build` and `swift test` exited 0, and 58 tests in 8 suites passed. It
used Xcode 27.3 (`27C47`), Apple Swift 6.4.4 and macOS 27.3 (`26C62`)
([record](https://github.com/fahlman/KiteEngine/issues/13#issuecomment-7922135916)).

## Findings of the review of #2 — 2026-12-22

Work item: [fahlman/Kite#2](https://github.com/fahlman/Kite/pull/2)'s
independent review, fahlman/Kite#27 (Claude-F16) and fahlman/Kite#9
(Claude-F8). Owner: Claude. Branch: `claude/native-app-review`, on #23's
`claude/xcode-27-3`. Evidence:
`~/.claude-agent-work/evidence/Kite/2/native-app-review/`.

- `9afb89c` saves through `SharedStore.replaceConfiguration(with:)`, which
  refuses to replace settings or a status it can't read, and keeps Settings
  disabled until the saved settings load.
- `155bbef` tests a saved token by reading the saved records, so account API
  tokens pass too.
- `506aa3c` says in Kite Help that the test needs a saved record.

Everything ran on `506aa3c7f053c8342f1dd432b2421be2e5848844`, clean and
committed, with Xcode 27.3 (`27C47`), Apple Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`).

- **Fast check,** run `claude-kite-16-sparkle-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950294633),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950313505)), in a new derived-data
  folder. Build 12:10:00–12:10:13 UTC, exit 0, with no compiler warnings.
  Tests 12:10:13–12:10:16 UTC, exit 0: 5 tests in 2 suites passed.
- **Fault patch,** run `claude-kite-rest-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7951104488),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7951236047)), 12:36:49–12:36:54 UTC.
  Without the two reads in `replaceConfiguration(with:)`,
  `settingsThatCannotBeReadAreKept` and
  `goodSettingsAreKeptWhenTheStatusCannotBeRead` failed on their expectations,
  8 issues in all. The tree was clean again afterwards.
- **Help page:** the built app's `cloudflare.html` is the source page, and its
  text was read there.
- **String Catalog export,** in `claude-kite-rest-1` too, on
  `claude/app-audit-fixes` at `79755f1`, which contains this branch: exit 0, and
  the exported texts match its catalog. This branch's one new text is among
  them. So are all its others, except two that the upper branch rewords.

**The KiteEngine pin, 2026-12-23.** `62b95ee` moves it from `ac1fec3` to
`cf24256b51b0e652d201c6f29d5aee515603ad9d`, which has KiteEngine#31 (Claude-F15),
KiteEngine#32 (Claude-F7) and KiteEngine#33. I read all three changes first: no public
name or type changes. Evidence: `~/.claude-agent-work/evidence/Kite/16/pin-1223/`.

- **Fast check** on `62b95ee985d5a54db2542d1419ded1c45ff01d39`, clean and
  committed, with the same tools, in a new derived-data folder: run
  `claude-kite-pin-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7992466354),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7992517570)).
  Build 12:25:26–12:25:42 UTC, exit 0, with no compiler
  warnings. Tests 12:25:42–12:25:46 UTC, exit 0: 5 tests in 2 suites passed.
- **KiteEngine's `swift test` at the pin:** its session ran it on 2026-12-22,
  12:50:23 UTC, on `96cc2fd`, a local merge whose files are exactly those of
  `cf24256` (tree `fbd714a48d9271868621136171d41bb72d9c298c`), with Xcode 27.3,
  Apple Swift 6.4.4 and macOS 27.3. `swift build` and `swift test` exited 0, and
  63 tests in 8 suites passed. Log:
  `~/.claude-agent-work/evidence/KiteEngine/audit-2026-12-21/run-pin-1.log`.

Not run: Settings with settings it can't load, on screen, and a real account
API token. No test covers the token test itself, because it needs Cloudflare
and the Keychain.

## Packaging script — 2026-12-22

Work item: [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16), in
[fahlman/Kite#26](https://github.com/fahlman/Kite/pull/26). Owner: Claude.
Branch: `claude/release-script`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/release-script/focused-3/`.

Run `claude-kite-16-sparkle-1`
([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950294633),
[released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950313505)), 12:09:59–12:10:10 UTC, on
`6597f7998e2b0749a124d2cb7b115932ad0fd278`, clean and committed, with Xcode
27.3 (`27C47`), Apple Swift 6.4.4 and macOS 27.3 (`26C62`): **61 of 61 focused
checks passed.** They type-check the script and run its own functions, copied
line for line, with made-up input:

- the command line, 23 forms of it. The script itself ran only with arguments it
  refuses, and with `--help`;
- the approved certificate, the two profiles and the export's settings (Codex's
  C1);
- the clone it builds from, which leaves ignored and later files out (F1);
- the finished files, which appear together or not at all and never replace
  anything (C2);
- the renamed scripts and the pass-through in `script/`.

The app's code is the branch below, whose build and tests are in the section
above.

**Still unverified:** a real export, signing, notarization and stapling. The
script has never run with valid arguments. That waits for the two profiles, a
notarization login and a booked session.

## App updates with Sparkle — 2026-12-22

Work item: [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16).
Owner: Claude. Branch: `claude/sparkle-updates`, on `claude/release-script`.
Evidence: `~/.claude-agent-work/evidence/Kite/16/sparkle/`.

Everything ran on `fbc63dc90d1a2d0fd8d3aff12de77f26f4220ec4`, clean and
committed, with Xcode 27.3 (`27C47`), Apple Swift 6.4.4 and macOS 27.3
(`26C62`), Sparkle 2.11.0 at `bef2743` and KiteEngine at `ac1fec3`.

- **Fast check,** run `claude-kite-16-sparkle-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950294633),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7950313505)), in a new derived-data
  folder. Build 12:10:16–12:10:29 UTC, exit 0, with no compiler warnings.
  Tests 12:10:29–12:10:32 UTC, exit 0: 16 tests in 4 suites passed.
- **Fault patches,** run `claude-kite-rest-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7951104488),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7951236047)), 12:36:54–12:36:59 UTC.
  Seven faults, in when Kite may update itself, its entitlements and build
  number, and when the helper is registered again. Ten tests failed on their
  expectations, 23 issues in all, and the tree was clean again afterwards.
- **Packaging script,** on the same head with the Debug app above. In
  `claude-kite-rest-1`, 73 of 75 focused checks passed. Both failures were the
  checklist's: it expected another message for an unsigned file, which the
  script did refuse, and it read a ZIP's list with `grep -q`, which stops at
  the match, so `unzip` sometimes ends with SIGPIPE (2 of 360 tries). The
  release files were right, and the checklist is corrected.
- **String Catalog export,** in `claude-kite-rest-1` too, on
  `claude/app-audit-fixes` at `79755f1`, which contains this branch: exit 0, and
  the exported texts match its catalog. This branch's six new texts are among
  them.

**Sparkle 2.11.1 and KiteEngine `cf24256`, 2026-12-23,** on
`8090a16ad9859bf6a457db30c9bfb13f506865ff`, clean and committed, with the same
tools. Evidence: `~/.claude-agent-work/evidence/Kite/16/pin-1223/`.

- **Fast check,** run `claude-kite-pin-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7992466354),
  [released](https://github.com/fahlman/AgentGuidelines/issues/22#issuecomment-7992517570)),
  in a new derived-data folder. Build 12:25:26–12:25:42 UTC, exit 0, with
  no compiler warnings. Tests 12:25:42–12:25:46 UTC, exit 0: 16 tests in 4 suites
  passed. The built app carries Sparkle 2.11.1.
- **Packaging script,** in the same run and with that app: all 75 focused checks
  passed. The script finds the four programs inside Sparkle 2.11.1's framework,
  and refuses their development signatures, as it should.
- **By reading 2.11.0 to 2.11.1:** nothing changed in how Sparkle checks an update,
  a disk image or the feed's 20 days, so `Docs/Releasing.md`'s way out for a lost
  key still holds. The license file is identical.

**Unverified:** Kite wasn't launched. The update row, the switch, the Dock icon,
the notification and Sparkle's own windows can't be seen until an update key
exists. A real update and the helper's renewal after one need a signed release.

## Fixes from the audit — 2026-12-22

Work items: fahlman/Kite#27 to fahlman/Kite#34. Owner: Claude. Branch:
`claude/app-audit-fixes`, on `claude/sparkle-updates`. Evidence:
`~/.claude-agent-work/evidence/Kite/audit-1221/`. Same tools as above.

| Run | Head | Result |
| --- | --- | --- |
| `run-1`, `claude-kite-16-sparkle-1` | `79755f1` | Clean build with no compiler warnings, 49 tests in 10 suites passed |
| `faults-1`, `claude-kite-rest-1` | `79755f1` | 12 faults: 22 tests failed on their expectations, 42 issues |
| `checks-1`, `claude-kite-rest-1` | `79755f1` | String Catalog export matches the catalog's 145 texts. #32's plural forms read right in the built app. The interval's field passed |
| `run-2`, 12:40:12–12:40:29 UTC | `73ee893` | Clean build. 1 of 54 tests failed, a mistake in the new test: it compared two settings with different revisions |
| `run-3`, 12:40:48–12:40:53 UTC | `1e75488` | 54 tests in 11 suites passed |
| `faults-edits-1`, 12:40:53–12:40:57 UTC | `1e75488` | 2 faults: 3 tests of `UpdateEdits` failed on their expectations, 5 issues |
| `run-4`, `claude-kite-retest-1` | `abe2f12` | 54 tests in 11 suites passed, in a build folder that already held an older build |
| `run-5`, `claude-kite-clean-1` | `abe2f12` | Clean build with no compiler warnings, 54 tests in 11 suites passed |
| `claude-kite-pin-1`, 2026-12-23 | `e10062f` | With KiteEngine `cf24256` and Sparkle 2.11.1: clean build with no compiler warnings, 54 tests in 11 suites passed |

`run-4` was meant to use a new folder, so `run-5` repeats it as the clean build
that `REPO_AGENTS.md` asks for.

`run-3` and `faults-edits-1` ended 16 seconds after the RELEASED entry of
`claude-kite-rest-1`. No other run was active then, and the next entry corrects it.

**Tabs.** `interval/tab-switch.swift` hosts Settings' tab layout in a window
that's never shown. First it didn't compile as a loose script. Built as a
program, it dropped an unsaved change when another tab was opened. With the
change kept by the window, as `73ee893` does, `tab-switch-fixed.swift` kept it.

**Interval field.** The old field saved "600" typed just before Command-S, so
the first reason given for this fix was wrong. It kept 300 for an empty field
and for "abc", and saved "600.5" as 600. The new field refuses all three.

**Unverified:** Kite wasn't launched, so nothing here was seen on screen or
heard with VoiceOver, and the helper's part wasn't tried on a Mac.

## App icon — 2026-12-22

Work item: [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16).
Owner: Claude. Branch: `claude/app-icon`, on `claude/app-audit-fixes`.
Evidence: `~/.claude-agent-work/evidence/Kite/16/icon/`. Same tools as above.

- **`8afc493`,** run `claude-kite-rest-1`: a clean Debug build with no compiler
  warnings, exit 0; 49 tests in 10 suites passed; and a Release build with
  development signing, exit 0. The Release app names the icon `Kite`, holds
  `Kite.icns` and has it in its asset catalog; the branch below's app names
  none. The Release app's signature verifies. The programs inside Sparkle's
  framework still have the ad hoc signatures they came with, which only the
  release export replaces.
- **`ce01df3`,** run `claude-kite-clean-1`: a clean build with no compiler
  warnings, exit 0, and 54 tests in 11 suites passed.
- **`7e39885`,** run `claude-kite-pin-1` on 2026-12-23, with KiteEngine `cf24256` and
  Sparkle 2.11.1: a clean build with no compiler warnings, exit 0, and
  54 tests in 11 suites passed.

**Unverified:** nobody has seen the icon in Finder, Login Items or the Dock.

## Publishing script — 2026-12-22

Work item: [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16).
Owner: Claude. Branch: `claude/publish-script`, on `claude/app-icon`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/publish-script/`. Same tools as above.

- **`f510367`,** run `claude-kite-rest-1`: a clean build with no compiler
  warnings, exit 0, and 50 tests in 10 suites passed. All 103 checks of
  `publish-release.swift` passed. They run its own steps with stand-ins for
  GitHub, the website and the update key. 79 of 80 packaging checks passed; the
  one failure was the checklist's wrong message for an unsigned file.
- **`48ccee5`,** run `claude-kite-clean-1`: a clean build with no compiler
  warnings, exit 0, and 55 tests in 11 suites passed. All 80 packaging
  checks passed in `claude-kite-retest-1`, with the checklist corrected.
- **`300753e`,** run `claude-kite-pin-1` on 2026-12-23, with KiteEngine `cf24256` and
  Sparkle 2.11.1: a clean build with no compiler warnings, exit 0, and
  55 tests in 11 suites passed. All 75
  packaging checks passed. The five for debug symbols need a Release build and
  weren't run again; Sparkle's version doesn't affect them.

**Unverified:** every step for real. Nothing was published, no update key
exists, and Sparkle's tool hasn't made a real feed for Kite.

## One owner for sleep, wake and network changes — 2026-12-22

Work item: fahlman/Kite#36. Owner: Claude. Branch: `claude/check-triggers`, on
`claude/publish-script`. Evidence: `~/.claude-agent-work/evidence/Kite/36/`.
Same tools as above.

- **`abbfa65`,** run `claude-kite-rest-1`: a clean build with no compiler
  warnings, exit 0, and 51 tests in 11 suites passed. With one fault, sleep and
  wake no longer reaching the checks,
  `checksStayOffTheNetworkDuringSleepAndStartFreshAfterIt` failed when its
  one-minute limit ended, and the tree was clean again afterwards.
- **`8bd2cc2`,** run `claude-kite-clean-1`: a clean build with no compiler
  warnings, exit 0, and 56 tests in 12 suites passed.
- **`212276f`,** run `claude-kite-pin-1` on 2026-12-23, with KiteEngine `cf24256` and
  Sparkle 2.11.1: a clean build with no compiler warnings, exit 0, and
  56 tests in 12 suites passed.

**Unverified:** a real sleep and wake of the Mac. The test sends macOS's own
announcements to the real network observer.

## Twelve languages — 2026-12-22

Work item: fahlman/Kite#38. Owner: Claude. Branch: `claude/localization`, on
`claude/one-home`. Evidence: `~/.claude-agent-work/evidence/Kite/localization/`.
The first compile is in `~/.claude-agent-work/evidence/Kite/16/compile/run-1/`.
Same tools as above.

- **`971937c`,** runs `claude-kite-compile-1` and `claude-kite-rest-1`: two
  clean builds with no compiler warnings, exit 0, and 59 tests in 12 suites
  passed both times. The built app gives its texts, their plural forms and its
  Help book's name in every language. The String Catalog export matches the
  catalog's 145 texts. With 12 mistakes put into the catalog and the Help pages, 9 tests
  failed on their expectations, 16 issues, and caught all 12. The tree was clean again
  afterwards.
- **`3fc1163`,** run `claude-kite-clean-1`: a clean build with no compiler
  warnings, exit 0, and 64 tests in 13 suites passed. The built app
  has its texts in all twelve languages and no other. `claude-kite-retest-1`
  failed that check on an empty `sv` folder, which a fault that added Swedish
  had left in the build folder it reused.
- **`d89feb5`,** run `claude-kite-pin-1` on 2026-12-23, with KiteEngine `cf24256` and
  Sparkle 2.11.1: a clean build with no compiler warnings, exit 0, and
  64 tests in 13 suites passed. The
  built app has its texts in all twelve languages and no other.

**Unverified:** no translated screen has been seen, and no native speaker has
read the translations. Release notes and documents on GitHub stay in English,
and Sparkle leaves a few of its own messages in English.

## Two rules left to KiteEngine — 2026-12-23

Work items: fahlman/Kite#16 and fahlman/Kite#50. Owner: Claude. Branch:
`claude/engine-fixes`, on `claude/localization`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/next-pin/`.

The pin moves from `cf24256` to KiteEngine
`bd64d250d05ad95003cacb0f859d58b71ad6b5f8`. I read every change to its sources
first: no public interface or saved format changed. KiteEngine's own fast check
at this code passed with 79 tests
([KiteEngine#45](https://github.com/fahlman/KiteEngine/pull/45)), on `d1690ad`.
Its `Sources`, `Tests` and `Package.swift` are the same Git trees as
`bd64d25`'s.

- **Fast check,** run `claude-kite-next-pin-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8004564826),
  [released](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8004587740)),
  on `4ca3b3b1082957d7c3bcd9611164671667fbbcfb`, clean and committed, in a new
  derived-data folder, with Xcode 27.3 (`27C47`), Swift 6.4.4
  (`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`). The build ended at 18:45:55
  UTC, exit 0, with no compiler warnings. The tests ended at 18:45:59 UTC, exit
  0: 59 tests in 13 suites passed.
- **Fault patch,** in the same run, 18:46:11 to 18:46:15 UTC. It broke when a
  check counts as finished, when one is still awaited, and when a result is out
  of date. Five tests failed on their expectations, five issues in all:
  `theEarlierCheckIsNotTheNewOne`, `aCheckPartWayThroughHasNotFinished`,
  `aCheckOfOtherSettingsDoesNotCount`,
  `aCheckIsAwaitedUntilItEndsUnlessSomethingHoldsItBack` and
  `aResultOfOtherSettingsOrNoCheckIsHistorical`. The tree was clean again
  afterwards.

**Unverified:** Kite wasn't launched. A save, a check by the helper and a clock
that was set back haven't been tried in the running app. **Designated network
only** still pauses every update, because Kite doesn't have the capability in
fahlman/Kite#50 yet.

## Release profiles and claimed capabilities — 2026-12-23

Work item: fahlman/Kite#50. Owner: Claude. Branch: `claude/network-capability`,
on `claude/engine-fixes`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/next-pin/`. Same tools and run as above.

- **Packaging script,** on `6510c72986466885618f6f2efc3c243a62f60767`, clean and
  committed, with the Debug app of `4ca3b3b`, whose app sources are the same: all
  78 focused checks passed. Three are new, on made-up profiles. One that lacks a
  capability its bundle claims is refused, with what to do about it. One that
  allows it is accepted, and so is one that allows a capability nothing claims.
  The five for debug symbols need a Release build and weren't run again; this
  change doesn't reach them.
- **Entitlements:** neither `Config/*.entitlements` file claims the capability.
  The run checked that before it built anything.

**Unverified:** a real Developer ID profile, since none exists yet. The script
wasn't run with valid arguments, and nothing was signed, exported or notarized.

## One rule for every wait — 2026-12-30

Work item: fahlman/Kite#16. Owner: Claude. Branch: `claude/engine-update`, on
`claude/network-capability`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/engine-next/`.

The pin moves from `bd64d25` to KiteEngine
`a839a7375f4e8d708d583453b39c31d5c3bcebfd`, which holds fahlman/KiteEngine#46 to
fahlman/KiteEngine#56. I read every change to its sources first. The branch was pushed on
December 24, before it had been built; this is its first run.

- **Fast check,** run `claude-kite-dec30-engine-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8239898888),
  [released](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8239924780)),
  on `0154bae370fd14030b23f86816b310c28bbcc4db`, clean and committed, in a new
  derived-data folder, with Xcode 27.3 (`27C47`), Swift 6.4.4
  (`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`). The build ended at 00:55:59
  UTC on December 31, exit 0, with no compiler warnings. The tests ended at
  00:56:05 UTC, exit 0: 60 tests in 13 suites passed.
- **Fault patch,** in the same run, 00:56:06 to 00:56:24 UTC. It took the saved
  date of a wait as it is, and gave a problem as the reason even when it holds
  nothing back. Four tests failed on their expectations, seven issues in all:
  `aCredentialProblemStaysTheReason`, `aServicesWaitIsTheReasonUntilItEnds`,
  `aWaitThatALaterClockSavedDoesNotCount` and `otherwiseChecksGoOn`. The tree was
  clean again afterwards.
- **KiteEngine's own fast check,** in the same run, in a fresh clone at the pinned
  commit. The build ended at 00:56:33 UTC, exit 0, with no warnings. `swift test`
  ended at 00:56:42 UTC, exit 0: 110 tests in 15 suites passed.

**Unverified:** Kite wasn't launched. A server's wait, a token test during one and
a clock that was set back haven't been tried in the running app.

## The token test reads the saved records — 2026-12-31

Work item: Codex-42-F1 on fahlman/Kite#42. Owner: Claude. Branch:
`claude/native-app-review`, and every branch above it. Evidence:
`~/.claude-agent-work/evidence/Kite/16/token-test/`.

**The finding:** "Test Saved Token" looked at the records on screen, then read the
saved ones. With the last record removed by another copy of Kite, it read no
record and still reported an active token. `3897c59` and `3d0e222` move the test to
`testToken` in `KiteCore/TokenTest.swift`, which goes by the saved records and
says when there is none. Its four new tests, `TokenTestTests`, use stand-ins for
Cloudflare and the Keychain. They replace the note above that no test covers it.

Everything ran on clean, committed heads, with Xcode 27.3 (`27C47`), Swift 6.4.4
(`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), each in a new derived-data
folder.

- **First run, failed:** `claude-kite-dec31-updates-page-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249246473),
  [released](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249261028)),
  08:48:14 to 08:48:48 UTC, on `3d0e222`. The build passed. Of 9 tests, 6 failed
  with `DDNSError.storage`, older ones among them: they couldn't read back the
  files they had just saved. The run stopped there. The display had been off since
  10:31 PM Eastern, so the screen was probably locked. KiteEngine saves these files
  with the option `completeFileProtectionUnlessOpen`, which can close them then.
  Kite's own shared files are saved the same way.
- **Second run, passed:** `claude-kite-dec31-updates-page-2`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249318811),
  [released](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249426731)),
  08:51 to 08:56 UTC, with the Mac unlocked and nothing changed in the code. No
  build had a compiler warning, and every test passed:

| Branch | Commit | Tests |
| --- | --- | --- |
| `claude/native-app-review` | `3d0e222` | 9 in 3 suites |
| `claude/sparkle-updates` | `d82a9ae` | 20 in 5 suites |
| `claude/app-audit-fixes` | `5916367` | 58 in 12 suites |
| `claude/app-icon` | `0d8a230` | 58 in 12 suites |
| `claude/publish-script` | `69d8cd3` | 59 in 12 suites |
| `claude/check-triggers` | `ea2659e` | 60 in 13 suites |
| `claude/localization` | `896efe6` | 68 in 14 suites |
| `claude/engine-fixes` | `6fda794` | 63 in 14 suites |
| `claude/engine-update` | `54ab688` | 65 in 14 suites |
| `claude/updates-page` | `beb0e31` | 65 in 14 suites |

- **Without a run of their own,** because their app and tests are the same files:
  `claude/reservation-list` and `claude/release-script` as
  `claude/native-app-review`, `claude/one-home` as `claude/check-triggers`, and
  `claude/network-capability` as `claude/engine-fixes`.
- **Fault patch** on `3d0e222`, in the second run, 08:52:09 to 08:52:26 UTC. It
  took out the stop without a saved record, read only the first record, and didn't
  save Cloudflare's wait. All four tests of `TokenTestTests` failed on their
  expectations, seven issues in all. The tree was clean again afterwards.

**Unverified:** Kite wasn't launched, and no real token or DNS record was used.

**On `claude/engine-update`,** the token test asks `UpdateStatus` how long to wait,
as the checks do, so a wait saved while the clock was ahead doesn't stop it.
`aWaitThatALaterClockSavedDoesNotStopTheTest` covers that. A second fault patch, in
the same run on `54ab688`, 08:55:33 to 08:55:51 UTC, put the plain date comparison
back: that test failed, one issue, and the tree was clean again afterwards.

## The Updates page every app with Sparkle has — 2026-12-31

Work item: fahlman/Kite#16. Owner: Claude. Branch: `claude/updates-page`, on
`claude/engine-update`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/updates-page/`.

`1e6b822` gives Settings a last tab, Updates, with one switch, and calls the tab
about DNS updates General. Everything ran on
`beb0e3141069c5b229a39d1775172da2dab9a26b`, clean and committed, with Xcode 27.3
(`27C47`), Swift 6.4.4 (`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), as the last
part of run `claude-kite-dec31-updates-page-2`
([active](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249318811),
[released](https://github.com/fahlman/AgentGuidelines/issues/101#issuecomment-8249426731)).

- **Fast check,** in a new derived-data folder. The build ended at 08:56:11 UTC,
  exit 0, with no compiler warnings. The tests ended at 08:56:17 UTC, exit 0: 65
  tests in 14 suites passed.
- **Fault patch,** 08:56:17 to 08:56:34 UTC. The tab's old name was put back in the
  English `privacy.html` and the German `updates.html`. `helpUsesTheAppsWords`
  failed for both, two issues, and the tree was clean again afterwards.
- **String Catalog export,** 08:56:34 to 08:56:46 UTC, exit 0. It lists the catalog's
  145 texts, one of them with its four plural parts besides, and changed nothing in
  the checkout.
- **Help:** every page in the built app is the checkout's, and the Help Book's
  version there is 16.

**Unverified:** Kite wasn't launched, so nobody has seen the Settings window. Its
size on each tab needs a look, since the four older tabs now set it themselves. The
new tab shows only once Kite has its update key. No native speaker has read the
translations.

## Sparkle 2.11.2 — 2026-12-31

Work item: fahlman/Kite#16. Owner: Claude. Branch: `claude/sparkle-2-11-2`, on
`claude/updates-page`. Evidence:
`~/.claude-agent-work/evidence/Kite/16/sparkle-2-11-2/`.

Kite's pin moves from Sparkle 2.11.1 to 2.11.2. Everything ran on
`27323d74b0f0ffe387b450a302143867bf4b80c8`, clean and committed, with Xcode 27.3
(`27C47`), Swift 6.4.4 (`swiftlang-6.4.4.3.6`) and macOS 27.3 (`26C62`), as run
`claude-kite-dec31-sparkle-1`
([active](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8260988160),
[released](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8261002879)).

- **Fast check,** in a new derived-data folder. The build ended at 17:30:26 UTC,
  exit 0, with no compiler warnings. The tests ended at 17:30:31 UTC, exit 0: 65
  tests in 14 suites passed.
- **What was built in:** Sparkle was checked out at
  `436ee087635f9632a2337e3f8ad0d91a6daeff65`, and the app carries 2.11.2 (2071).
  The app's copy of Sparkle's license is this version's file, and the app's
  signature verifies.
- **The packaging script's own checks,** on that Debug build: 78 passed, none
  failed. The ones that need Release products didn't run.

**Unverified:** Kite wasn't launched, and it has never installed an update. That
needs the update key and a second version. No signed Release package has been made
with this version of Sparkle.

## A Dock click is never taken for Kite's own request — 2027-01-01

Work item: Codex-43-F1 on fahlman/Kite#43. Owner: Claude. Branch:
`claude/sparkle-updates`, and every branch above it. Evidence:
`~/.claude-agent-work/evidence/Kite/43/reopen/`.

**The finding:** Kite asks macOS to open Kite to bring its Settings window forward,
and told that request from a click on its Dock icon by time. For two seconds after
it, a real click was lost. `1302650` and `e5a4d18` put a label in the Apple event
of Kite's own request (`ReopenRequest` in KiteCore) and take the clock out. A
reopen without the label counts as a click.

Everything used Xcode 27.3 (`27C47`), Swift 6.4.4 (`swiftlang-6.4.4.3.6`) and
macOS 27.3 (`26C62`).

- **Builds and tests:** `claude-kite-dec31-reopen-light-1`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8262676458),
  [released](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8262748972)),
  18:48:26 to 18:51:52 UTC on 2026-12-31, on clean, committed heads, each in a new
  derived-data folder. No build had a compiler warning, and every test passed:

| Branch | Commit | Tests |
| --- | --- | --- |
| `claude/sparkle-updates` | `e5a4d18` | 25 in 6 suites |
| `claude/app-audit-fixes` | `bde46c2` | 63 in 13 suites |
| `claude/app-icon` | `c7d7a24` | 63 in 13 suites |
| `claude/publish-script` | `6b1eddf` | 64 in 13 suites |
| `claude/check-triggers` | `ab85275` | 65 in 14 suites |
| `claude/localization` | `c2a2d72` | 73 in 15 suites |
| `claude/engine-fixes` | `b72116b` | 68 in 15 suites |
| `claude/engine-update` | `90edf88` | 70 in 15 suites |
| `claude/updates-page` | `5576d80` | 70 in 15 suites |
| `claude/sparkle-2-11-2` | `f84f597` | 70 in 15 suites |

- **Without a run of their own,** because their app and tests are the same files:
  `claude/one-home` as `claude/check-triggers`, and `claude/network-capability` as
  `claude/engine-fixes`.
- **Fault patch** on `e5a4d18`, in the same run, 18:48:46 to 18:49:03 UTC. All five
  tests of `ReopenRequestTests` failed on their expectations, six issues in all.
  The tree was clean again afterwards.
- **Whether macOS passes the label on,** which a unit test can't show:
  `claude-kite-jan1-reopen-2`
  ([active](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8283052560),
  [released](https://github.com/fahlman/AgentGuidelines/issues/121#issuecomment-8283059727)),
  at 14:21 UTC on 2027-01-01, exit 0. A small sandboxed test app, not Kite, used
  the same `ReopenRequest.swift` and asked macOS to open itself the way Kite does.
  - All three of its own labeled requests arrived with the label, in the running
    app and without an error, once without and twice with a Dock icon. Each brought
    the app in front.
  - Another open request, sent with the `open` tool right after the third, arrived
    0.1 seconds later without the label and counted as a click.
  - Its own request without the label, as Kite's was before the fix, counted as a
    click, so it's the label that tells them apart.
  - Calling `activate()` alone didn't bring the app in front, so Kite still asks
    macOS to open it.

**Unverified:** Kite itself wasn't launched. A click on its real Dock icon while a
new version waits can't be tried until Kite has its update key.
`Docs/Releasing.md` lists those steps for the screen session.
