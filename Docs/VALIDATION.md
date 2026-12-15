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

## Open acceptance

The development checks above do not cover Developer ID/notarized or Store builds,
channel replacement, relocation/upgrades, login, sleep/wake, approval revocation,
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
