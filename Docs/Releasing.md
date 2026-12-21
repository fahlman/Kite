# Releasing Kite

Kite has no release yet. Its release plan, and the questions only Ryan answers,
are on [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)
([the plan](https://github.com/fahlman/Kite/issues/16#issuecomment-7795519471)).
Ryan started the release work on 2026-12-21
([his go](https://github.com/fahlman/Kite/issues/16#issuecomment-7919866573)).
That go covers doing the plan's work in order. It doesn't cover signing,
notarizing or publishing.

This file covers packaging only, and packaging publishes nothing. Publishing a
tag, a GitHub release or an update feed comes later, through its own script.
That script reads a release hold switch before each write, as the shared
release rules require.

## What a release build needs

- **Developer ID signing with provisioning profiles.**
  - The app (`com.fahlsing.DDNS`) and its helper (`com.fahlsing.DDNS.Helper`)
    both claim `keychain-access-groups`. Only a provisioning profile can
    authorize that entitlement
    ([TN3125](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)),
    so each needs a Developer ID profile.
  - The release is archived and then exported with the `developer-id` method,
    which embeds the profiles.
  - Their App Group, App Sandbox and launch agent need no profile, and neither
    does the sandbox exception that lets the app reach Sparkle's installer.
  - The full check is on
    [#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7920040448).
- **An update feed and its public key,** in `Config/Kite.xcconfig`. A copy
  released without them could never update itself, so the script refuses to
  package one. They're the plan's questions 3 and 9.
- **From Ryan** (the plan's questions 8 and 9):
  - **The certificate:** a Developer ID Application certificate for team
    `PUT2KYMV2W`, in his login keychain. The current one expires on
    2027-02-01, and nothing can be signed after that without a new one, which
    only he can make. So before the first run he's asked to make a new one,
    and question 8 asks him to approve the certificate that signs Kite. Its
    SHA-1 hash goes on the command line, and the script signs with no other.
  - **The two Developer ID profiles.** Xcode makes them during the export when
    his Apple account is signed in to Xcode. Otherwise he makes them on the
    Apple Developer website.
  - **The notarization credentials,** in a notarytool keychain profile. Agents
    use that profile only by name and never see or type the credentials.
  - **His presence at the first run,** to allow the keychain prompts for the
    signing key.
- **A Mac time** booked with the manager on
  [AgentGuidelines#22](https://github.com/fahlman/AgentGuidelines/issues/22).
  The build, export and notarization take about 45 minutes, and the first run
  needs Ryan.

## Packaging

Package a release from `main` once the PR stack has merged. Use the clean,
committed tree, with Xcode 27.3 selected:

```sh
./script/package_release.swift --identity <certificate-SHA-1> --notarize <keychain-profile>
```

`<certificate-SHA-1>` is the approved certificate's SHA-1 hash, as
`security find-identity -v -p codesigning` lists it.

The script does six things, and stops at the first step that fails:

1. **Checks first.** It stops unless every change is committed, new files
   included.
   - The approved certificate has to be a valid Developer ID Application
     identity for team `PUT2KYMV2W` in the keychain.
   - The export picks the certificate itself, and Xcode's help says it takes
     the newest. So the approved certificate has to expire after every other,
     and if any one's expiry can't be read, the script stops. Step 4 checks
     which one signed.
   - The notarytool profile has to work.
2. **Archives** the Release configuration into a new build folder,
   `~/Library/Caches/Kite/Package.*`. It keeps that folder and prints its
   path.
3. **Exports** the archive with the `developer-id` method and automatic
   signing (`-allowProvisioningUpdates`).
4. **Checks the app and the helper:**
   - Each passes a strict signature check.
   - Each is signed with the approved certificate, with the hardened runtime
     and a secure timestamp.
   - Each carries exactly the entitlements in `Config/Kite.entitlements` or
     `Config/KiteHelper.entitlements`, plus the two identifiers its profile
     adds. So there's no debugging entitlement and no sandbox exception that
     only development builds get.
   - Each embeds a Developer ID profile and is built for Apple silicon only.
   - Sparkle's framework and the four programs in it are signed with the
     approved certificate, the hardened runtime and a secure timestamp. They
     arrive with no one's signature, and an ordinary build signs only the
     framework.
   - The app has an update feed and a public key.
5. **Notarizes.** It submits the app to Apple's notary service and waits up to
   an hour for "Accepted". Then it staples and validates the ticket, and
   requires Gatekeeper to report `Notarized Developer ID`.
6. **Writes the release files.** It checks that the checkout didn't change.
   - It writes the ZIP and its `.sha256` in a new private folder in
     `dist/releases`. Then it moves them to
     `dist/releases/Kite-X.Y.Z-macOS-arm64.zip` and its `.sha256`, with a
     move that never replaces a file.
   - `ditto` makes the ZIP, here and for notarization. It reports a file it
     can't read but still exits 0, so the script stops at any message from
     it.
   - If either name is taken, it stops and leaves its new files in that
     folder, so a ZIP never appears without its own checksum.
   - Its last lines name the commit, the version, the certificate and the
     files, for the release record.

If notarization fails, stop. Keep the script's output and Apple's log
(`xcrun notarytool log <submission-id> --keychain-profile <keychain-profile>`),
fix the cause, and package again. Record every attempt, failed ones included,
with its commit, command and result, in #16 or the release's own issue.

`dist/` is ignored by Git. Each build that's released needs a higher
`CURRENT_PROJECT_VERSION` in `Config/Kite.xcconfig` than every earlier one.
It's the build number of both the app and its helper. Sparkle compares it to
find a newer version, and Kite registers its helper again when it changes.

## Not in place yet

- **The update feed, its key and what people see.** Sparkle is built in but
  off (**App updates** in [REPO_AGENTS.md](../REPO_AGENTS.md)). It still needs:
  - the feed's address and the key (#16, questions 3 and 9);
  - where "Check for App Updates…" goes, whether Kite checks by itself
    (`SUEnableAutomaticChecks`), and how it says that a new version is out
    (question 7). With no answer to the second in `Config/Kite-Info.plist`,
    Sparkle would ask the person at Kite's second launch;
  - a signed feed (`SURequireSignedFeed` and `SURequireFeedBundleIdentifier`),
    which comes with the publish script, since that script writes the feed;
  - Kite Help's privacy page and the README, which say what Kite contacts, to
    add where it looks for new versions.
- **The publish script,** with the release hold switch it reads before each
  write.
- **The tags and their ruleset.**
  - Kite's tags are annotated `X.Y.Z` tags with no `v`, like KiteEngine's
    planned `0.1.0`. Each stays on the commit it was made on.
  - A tag ruleset covering every tag (`~ALL`) keeps them from being deleted,
    moved or force-updated. Chunksee has one like it, and KiteEngine plans
    the same.
  - That ruleset is a repository setting, so it's Ryan's.
- **The release checks in #16's plan:** Ryan's look at the signed candidate,
  about 3 days running at login, and the update test.
