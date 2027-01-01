# Releasing Kite

Kite has no release yet. Its release plan, and the questions only Ryan answers,
are on [fahlman/Kite#16](https://github.com/fahlman/Kite/issues/16)
([the plan](https://github.com/fahlman/Kite/issues/16#issuecomment-7795519471)).
Ryan started the release work on 2026-12-21
([his go](https://github.com/fahlman/Kite/issues/16#issuecomment-7919866573)).
That go covers doing the plan's work in order. On the same day he also approved
signing and notarizing his apps without asking him each time. That covers the
certificates, profiles and credentials he already has. It doesn't cover making
new ones, or publishing.

He also answered these questions of the plan that day. None of them approves a
release:

- **Downloads** (question 2) are on this repository's own Releases page.
- **The update feed** (question 3) is on his website, at
  `https://ryan.fahlsing.com/updates/kite/appcast.xml`.
- **The first release** (question 4) is Kite 0.1.1.
- **KiteEngine 0.1.0** (question 5) is released first. He's still asked before
  that happens.
- **The certificate** (question 8) is the Developer ID certificate he has now.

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
    do the sandbox exceptions that let the app reach Sparkle's installer.
  - The full check is on
    [#16](https://github.com/fahlman/Kite/issues/16#issuecomment-7920040448).
- **An update feed and its public key,** in `Config/Kite.xcconfig`. A copy
  released without them could never update itself, so the script refuses to
  package one. The feed's address is set. It can't change after the first
  release, because installed copies keep asking there. The key is approved but
  not made ([Kite's update key](#kites-update-key)).
- **From Ryan** (the plan's questions 8 and 9):
  - **The certificate:** the Developer ID Application certificate for team
    `PUT2KYMV2W` that's in his login keychain. He chose it on 2026-12-21, so a
    run needs no further approval. Its SHA-1 hash goes on the command line.
    - It expires on 2027-02-01. Copies signed before then still install and
      open afterwards, because
      [Apple's rules](https://developer.apple.com/support/developer-id/) look at
      the certificate's date when a copy was signed, and the profiles last 18
      years.
    - Nothing can be signed with it after that. A later version, updates
      included, needs a new certificate and two new profiles, which only he can
      make. So does the first release, if it isn't signed by then.
  - **The two Developer ID profiles,** made before the first run. He makes them
    on the Apple Developer website, one for each bundle identifier, choosing
    that certificate alone, and opens each one so Xcode installs it. Their
    UUIDs go on the command line. The export can't make or fetch one itself.
  - **The notarization credentials,** in a notarytool keychain profile. Agents
    use that profile only by name and never see or type the credentials. Ryan
    sets it up.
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
./Scripts/package-release.swift --identity <certificate-SHA-1> \
  --app-profile <UUID> --helper-profile <UUID> --notarize <keychain-profile>
```

`<certificate-SHA-1>` is the approved certificate's SHA-1 hash, as
`security find-identity -v -p codesigning` lists it. Each `<UUID>` is an
approved profile's, which is also its file name in
`~/Library/Developer/Xcode/UserData/Provisioning Profiles`.

The script does six things, and stops at the first step that fails:

1. **Checks first.** It stops unless every change is committed, new files
   included.
   - The approved certificate has to be a valid Developer ID Application
     identity for team `PUT2KYMV2W` in the keychain.
   - Each approved profile has to be an installed, unexpired Developer ID
     profile for its bundle, and accept the approved certificate and no other.
     So no other identity can sign with it, older or newer.
   - The notarytool profile has to work.
2. **Archives** the Release configuration in a new build folder,
   `~/Library/Caches/Kite/Package.*`. It keeps that folder and prints its
   path.
   - It builds from a new clone of the commit in that folder, not from the
     checkout. Xcode builds every file in the source folders, so a file that
     Git ignores there could otherwise reach the app unreported.
   - Xcode signs the archive itself for development. The export replaces that
     signature, so only the exported app shows the release's identity.
3. **Exports** the archive with the `developer-id` method and manual signing,
   which names the approved certificate by its hash and the approved profile
   for each bundle. Xcode chooses none of them.
4. **Checks the app and the helper:**
   - Each passes a strict signature check.
   - Each is signed with the approved certificate, with the hardened runtime
     and a secure timestamp.
   - Each carries exactly the entitlements in `Config/Kite.entitlements` or
     `Config/KiteHelper.entitlements`, plus the two identifiers its profile
     adds. So there's no debugging entitlement and no sandbox exception that
     only development builds get.
   - Each embeds its approved profile and is built for Apple silicon only.
   - Sparkle's framework and the four programs in it are signed with the
     approved certificate, the hardened runtime and a secure timestamp. They
     arrive with no one's signature, and an ordinary build signs only the
     framework.
   - The app has an update feed and a public key, and lets Sparkle install.
5. **Notarizes.** It submits the app to Apple's notary service and waits up to
   an hour for "Accepted". Then it staples and validates the ticket, and
   requires Gatekeeper to report `Notarized Developer ID`.
6. **Writes the release files,** `Kite-X.Y.Z-macOS-arm64.zip` and its
   `.sha256`, in `dist/releases/Kite-X.Y.Z-macOS-arm64/`.
   - It writes both in a hidden `.staging` folder in `dist/releases`, then
     moves that folder into place in one step that never replaces anything. So
     the pair appears together or not at all.
   - If the move fails, it says why and where the finished files are. A run
     that's stopped can leave its `.staging` folder. Nothing in one is a
     release, and it doesn't stop a later run.
   - `ditto` makes the ZIP, here and for notarization. It reports a file it
     can't read but still exits 0, so the script stops at any message from
     it.
   - Its last lines name the commit, the version, the certificate, the
     profiles and the files, for the release record.

If notarization fails, stop. Keep the script's output and Apple's log
(`xcrun notarytool log <submission-id> --keychain-profile <keychain-profile>`),
fix the cause, and package again. Record every attempt, failed ones included,
with its commit, command and result, in #16 or the release's own issue.

`dist/` is ignored by Git. Each build that's released needs a higher
`CURRENT_PROJECT_VERSION` in `Config/Kite.xcconfig` than every earlier one.
It's the build number of both the app and its helper. Sparkle compares it to
find a newer version, and Kite registers its helper again when it changes.

## Kite's update key

Sparkle accepts an update only if it's signed with the private half of the key
whose public half is in the installed app. On 2026-12-21 Ryan approved one such
key for each app that uses Sparkle, made when the app's update feature is ready,
without asking him each time. For Kite, ready means that the Sparkle change is
built, tested and approved in review. The approval covers no certificate,
profile, notarization credential or publishing.

An agent makes the key, once, with `generate_keys` from the Sparkle release that
Kite pins:

1. **Look first:** `generate_keys --account com.fahlsing.DDNS -p`. It must say
   that there's no key. If there is one, or any other answer, stop and ask.
2. **Make it:** `generate_keys --account com.fahlsing.DDNS`. It saves the
   private half in Ryan's login keychain and prints only the public half, which
   goes in `Config/Kite.xcconfig`.
3. **Tell Ryan,** so he can back it up. If it's lost, installed copies can't
   accept Kite's ZIPs any more. By reading Sparkle 2.11.1, there's one way out,
   which nobody has tried: a disk image signed with the same team's Developer ID.
   Sparkle accepts one without the old key's signature, but can't do that for a
   ZIP, which holds no signature of its own. It takes three things:
   - The app inside has a new key's public half.
   - The feed's entry for the disk image is signed with that new key.
   - Time: each installed copy refuses the newly signed feed for 20 days after it
     first sees it.

- **Always name the account.** Without `--account`, the tool uses one account
  for every app, and shows the key it finds there as if it were Kite's.
- **Never export, import, print, log or commit the private half.** The tool's
  `-x` and `-f` options do the first two. The backup is Ryan's to make.
- **Only Ryan answers a keychain prompt or types a password.** If one appears,
  leave it and tell the coordinator.

## Not in place yet

- **The update feed and its key.** Sparkle is built in but off (**App updates**
  in [REPO_AGENTS.md](../REPO_AGENTS.md)). It still needs:
  - [Kite's update key](#kites-update-key);
  - a look at the app-update row, the Settings switch, the Dock icon, the
    notification and Sparkle's windows on screen, which needs that key. Include
    opening Settings from the panel while a version waits (Sparkle's window must
    stay closed), a click on the Dock icon at once after that (its window must
    come forward with Settings still open), opening Kite again with no version
    waiting, and what happens to an open Settings window when the Dock icon goes away;
  - a signed feed (`SURequireSignedFeed` and `SURequireFeedBundleIdentifier`),
    which comes with the publish script, since that script writes the feed;
  - Kite Help's privacy page and the README, which say what Kite contacts, to
    add ryan.fahlsing.com, where it looks for new versions, and GitHub, where it
    downloads them;
  - Kite Help, to say that **Check for Updates…** looks for a new version of
    Kite, that **Check Now** is the one that checks DNS records, and what the
    switch and the Dock icon mean. The README says that Kite has no Dock icon,
    so it needs the exception too.
- **The publish script,** with the release hold switch it reads before each
  write. The feed is on Ryan's website, so each release also needs a change
  there, made and reviewed in the website's own project:
  - The GitHub release comes first. The feed's entry gives the ZIP's address in
    that release, so an entry published earlier would offer a download that
    isn't there.
  - Publishing the website change is what offers the update to installed copies.
    It waits for Ryan's approval of that release.
  - Then check that the feed and the ZIP it lists download without a sign-in.
- **The first tag.** [REPO_AGENTS.md](../REPO_AGENTS.md#release-tags) records
  what Kite's tags look like and how they're protected. Ryan approves each
  release before its tag is made.
- **The release checks in #16's plan:** Ryan's look at the signed candidate,
  about 3 days running at login, and the update test.
