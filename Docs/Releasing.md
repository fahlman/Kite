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

A release has two parts. **Packaging** makes the signed files and publishes
nothing. **Publishing** offers them to people, one step at a time, and waits for
Ryan's approval of that version and commit. Neither has been run yet.

## What a release build needs

- **Developer ID signing with provisioning profiles.**
  - The app (`com.fahlsing.DDNS`) and its helper (`com.fahlsing.DDNS.Helper`)
    both claim `keychain-access-groups`. Only a provisioning profile can
    authorize that entitlement
    ([TN3125](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)),
    so each needs a Developer ID profile.
  - macOS 27 hides the router's address from an app without the Network Topology
    Observation capability, and **Designated network only** recognizes a network
    by that address ([#50](https://github.com/fahlman/Kite/issues/50)). Ryan turns
    the capability on for both App IDs before he makes the profiles, because a
    change to an App ID cancels its earlier ones. The entitlement joins both
    `Config/*.entitlements` only after that: every development build may change
    his Apple account to match them. Xcode 27.3's own list gives this capability
    to Developer ID apps; no Kite profile has shown it yet.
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
- **A Mac time** booked with the manager on the shared-Mac reservation list. The
  build, export and notarization take about 45 minutes, and the first run needs
  Ryan.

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
     So no other identity can sign with it, older or newer. It also has to allow
     every one of Apple's capabilities (`com.apple.developer.*`) that its bundle
     claims.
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
   - The archive has debug symbols for the app and the helper, from exactly these
     builds.
5. **Notarizes.** It submits the app to Apple's notary service and waits up to
   an hour for "Accepted". Then it staples and validates the ticket, and
   requires Gatekeeper to report `Notarized Developer ID`.
6. **Writes the release files** in `dist/releases/Kite-X.Y.Z-macOS-arm64/`:
   `Kite-X.Y.Z-macOS-arm64.zip`, its `.sha256`, the debug symbols in
   `Kite-X.Y.Z-macOS-arm64-dSYMs.zip`, and `COMMIT`, which holds the commit's ID.
   - It writes them in a hidden `.staging` folder in `dist/releases`, then
     moves that folder into place in one step that never replaces anything. So
     they appear together or not at all.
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

## Publishing

Publish from the checkout that packaged the release, because its files are in
that checkout's `dist/`. `Scripts/publish-release.swift` does each step that
publishes to GitHub or checks what people get. **Never do a step it does by
hand.**

1. **Make the update feed.** This publishes nothing:

   ```sh
   ./Scripts/publish-release.swift feed X.Y.Z --notes <file>
   ```

   - `<file>` holds the release notes, in Markdown. People see them in Sparkle's
     window and on GitHub.
   - It runs Sparkle's `generate_appcast`, from the version Kite pins, on a copy
     of the ZIP. That adds this version to the feed people get now, and signs
     the ZIP and the whole feed with [Kite's update key](#kites-update-key).
     Ryan has to be there for the keychain prompt.
   - The feed that people get now has to be signed with the same key, and offer
     GitHub's newest release. Otherwise it stops: it would sign whatever is there
     as Kite's own, or leave that release out of every later feed.
   - Then it checks the result and stops if anything is wrong. Both signatures
     have to match the public key in the packaged app. The entry has to be the
     newest, have the right version, macOS version, address, size and notes, and
     no partial updates. Every earlier entry has to be there, unchanged.
   - It puts `appcast.xml` beside the ZIP and prints its SHA-256. The feed holds
     the notes, and the ZIP's size and signature, so that one hash stands for
     everything people will get.
   - Sparkle's tool keeps an unpacked copy of the app in
     `~/Library/Caches/Sparkle_generate_appcast/`. Never open that copy: opening
     any copy of Kite can change which helper macOS starts.
2. **Ask Ryan** to approve publishing. Give him the version, the commit, the
   release notes, the checks, what he tried and the known limits. Record his
   answer in #16 or the release's own issue, with the feed's SHA-256. Without a
   yes to that version and commit, stop. If the feed is made again after his
   yes, ask again.
3. **Publish on GitHub:**

   ```sh
   ./Scripts/publish-release.swift github X.Y.Z --commit <approved-commit> \
     --feed <approved-feed-SHA-256>
   ```

   - It stops unless the feed is the approved one and still passes every check,
     the ZIP was packaged from that commit, the commit is on `main`, and GitHub
     hasn't published that version.
   - It makes a draft release with the ZIP and its `.sha256`, downloads both and
     compares them. Then it makes the tag, checks that it points to the approved
     commit, and publishes the draft with the feed's notes. Last, it downloads
     the ZIP as anyone can.
   - Before each of those three writes it reads the
     [release hold](../REPO_AGENTS.md#release-paths-and-the-hold-switch), and
     stops if a hold is set or it can't tell.
   - **If it stops partway,** it says why, and which of the three it had started.
     Record that. Once the cause is gone, such as a lost connection or a hold
     that was lifted, run the same command again. It checks the draft and the tag
     that GitHub has, and goes on from there.
   - Stop and tell the coordinator if it says that the draft's files are wrong or
     that the tag points to another commit. Nobody can move or delete the tag, so
     that version number may be used up. If only the last download failed, the
     release is published: go on, and step 5 checks the ZIP again.
4. **Offer it to installed copies.** This is a change in the website's own
   project, reviewed there, which puts exactly that `appcast.xml` at
   `https://ryan.fahlsing.com/updates/kite/appcast.xml`. Merging it publishes
   it, so read the release hold first, by hand. The next version's feed starts
   from this one, so making that one stops until it's there.
5. **Check what people get:**

   ```sh
   ./Scripts/publish-release.swift check X.Y.Z
   ```

   It downloads the feed and the ZIP with no sign-in, and stops unless both are
   exactly the approved files.
6. **Record** the tag, the commit, the SHA-256, the notarization's submission ID
   and the links.
7. **Keep the release's files.** Copy its whole folder from `dist/` to the
   release's evidence folder, and pin it there.
   - Its debug symbols are the only thing that turns a crash report from a
     released copy into function names and line numbers. Building the same commit
     again doesn't dependably make them. So keep them as long as anyone may be
     running that version.
   - Don't upload them. The publish script doesn't either.
8. **Try the update** from an older installed copy through Sparkle, with Ryan.
   The first release has no older copy, so the update test in #16's plan comes
   before it.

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

- **The update feed and its key.** Sparkle is built in but off
  ([App updates](../PLAN.md#app-updates)). It still needs:
  - [Kite's update key](#kites-update-key);
  - a look at the app-update row, the Settings switch, the Dock icon, the
    notification and Sparkle's windows on screen, which needs that key. Include
    opening Settings from the panel while a version waits (Sparkle's window must
    stay closed), a click on the Dock icon at once after that (its window must
    come forward with Settings still open), opening Kite again with no version
    waiting, and what happens to an open Settings window when the Dock icon goes away;
  - Kite Help's privacy page and the README, which say what Kite contacts, to
    add ryan.fahlsing.com, where it looks for new versions, and GitHub, where it
    downloads them;
  - Kite Help, to say that **Check for Updates…** looks for a new version of
    Kite, that **Check Now** is the one that checks DNS records, what the switch
    and the Dock icon mean, and that the switch changes at once, like **Open at
    Login**. The README says that Kite has no Dock icon, so it needs the
    exception too.
- **A real run of the publish script.** It has published nothing yet.
- **The feed's folder on Ryan's website.** The website's own project adds it,
  with the first release.
- **The first tag.** [REPO_AGENTS.md](../REPO_AGENTS.md#release-tags) records
  what Kite's tags look like and how they're protected. Ryan approves each
  release before its tag is made.
- **The release checks in #16's plan:** Ryan's look at the signed candidate,
  about 3 days running at login, and the update test.
