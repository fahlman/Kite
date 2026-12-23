#!/usr/bin/env -S xcrun swift -swift-version 6
// Packages a Kite release candidate from the clean, committed tree. It archives the Release app, exports it with
// Developer ID signing, notarizes and staples it, and writes the ZIP, its SHA-256 file, its debug symbols and the
// commit to dist/releases. It publishes nothing: no tag, release, upload or update feed
// (Scripts/publish-release.swift does). Docs/Releasing.md says when to run it and what each step needs from Ryan.
//
// The app and its helper each claim keychain-access-groups, which only a provisioning profile can authorize
// (fahlman/Kite#16), so a Developer ID build without one wouldn't launch. The export re-signs both bundles with
// Developer ID and embeds a Developer ID profile in each. Ryan approves the certificate and both profiles, and the
// command line names them: the certificate by its SHA-1 hash, the profiles by their UUIDs. The script checks all three
// before building, and the export uses them by name, so Xcode never picks one. The notarization credentials stay in
// the notarytool keychain profile named on the command line, and the script never reads them. The build folder stays
// in ~/Library/Caches/Kite/Package.*, and existing release files are never replaced.
//
// Usage: ./Scripts/package-release.swift --identity CERTIFICATE_SHA1 --app-profile UUID --helper-profile UUID
//                                       --notarize KEYCHAIN_PROFILE
import CryptoKit
import Foundation
import Security

let team = "PUT2KYMV2W"

func fail(_ message: String, status: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

func say(_ message: String) {
    FileHandle.standardOutput.write(Data((message + "\n").utf8))
}

/// A finished tool's exit status as a shell reports it: a tool ended by a signal gives 128 plus the signal number.
func shellStatus(of process: Process) -> Int32 {
    process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
}

/// Runs a tool with this process's output and error, and stops with the tool's exit status if it fails.
func run(_ tool: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    do { try process.run() } catch { fail("Could not start \(tool): \(error.localizedDescription)") }
    process.waitUntilExit()
    let status = shellStatus(of: process)
    if status != 0 { exit(status) }
}

/// Runs a tool and returns its exit status and its output without trailing newlines. Its error stream goes to this
/// process's, unless `includingErrors` collects it with the output.
func capture(_ tool: String, _ arguments: [String], includingErrors: Bool = false) -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    if includingErrors { process.standardError = pipe }
    do { try process.run() } catch { fail("Could not start \(tool): \(error.localizedDescription)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    var output = String(decoding: data, as: UTF8.self)
    while output.hasSuffix("\n") { output.removeLast() }
    return (shellStatus(of: process), output)
}

func path(_ url: URL) -> String { url.path(percentEncoded: false) }

/// Writes a ZIP of `folder` at `destination`, the kind Apple's notary service and Finder take. ditto reports a file it
/// can't read but still exits 0, so any message from it stops the script rather than let an incomplete ZIP through.
func makeZIP(of folder: URL, at destination: URL) {
    let result = capture("/usr/bin/ditto", ["-c", "-k", "--keepParent", path(folder), path(destination)],
                         includingErrors: true)
    guard result.status == 0, result.output.isEmpty else {
        fail("Could not make a complete ZIP of \(path(folder)); ditto exited with \(result.status):\n\(result.output)")
    }
}

/// The dictionary in a property list file, or nil if it can't be read as one.
func dictionary(at url: URL) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path(url)) else { return nil }
    return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
}

/// The approved certificate's SHA-1 hash, in uppercase, the approved profiles, and the notarytool keychain profile,
/// from the command line. Nil unless each option is given exactly once with a value, the hash is 40 hexadecimal
/// digits, and the profiles are two different UUIDs.
func releaseOptions(_ arguments: [String])
    -> (identity: String, appProfile: UUID, helperProfile: UUID, notaryProfile: String)? {
    let names: Set = ["--identity", "--app-profile", "--helper-profile", "--notarize"]
    var values: [String: String] = [:]
    var remaining = arguments[...]
    while let name = remaining.popFirst() {
        guard names.contains(name), values[name] == nil,
              let value = remaining.popFirst(), !value.isEmpty, !value.hasPrefix("-")
        else { return nil }
        values[name] = value
    }
    guard let identity = values["--identity"]?.uppercased(), identity.count == 40,
          identity.allSatisfy({ $0.isASCII && $0.isHexDigit }),
          let appProfile = values["--app-profile"].flatMap(UUID.init(uuidString:)),
          let helperProfile = values["--helper-profile"].flatMap(UUID.init(uuidString:)), helperProfile != appProfile,
          let notaryProfile = values["--notarize"]
    else { return nil }
    return (identity, appProfile, helperProfile, notaryProfile)
}

let usage = """
    Usage: ./Scripts/package-release.swift --identity CERTIFICATE_SHA1 --app-profile UUID --helper-profile UUID \
    --notarize KEYCHAIN_PROFILE
    """
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--help"] || arguments == ["-h"] {
    say(usage)
    exit(0)
}
guard let approved = releaseOptions(arguments) else { fail(usage, status: 2) }

let script = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
let root = script.deletingLastPathComponent().deletingLastPathComponent()
guard FileManager.default.changeCurrentDirectoryPath(path(root)) else { fail("Could not open \(path(root))") }

/// The commit being packaged. Stops unless every change is committed, so nobody packages a commit that lacks work
/// they can see in the checkout. New files count too, even where Git's `status.showUntrackedFiles` setting would hide
/// them.
func committedRevision() -> String {
    let changes = capture("/usr/bin/git", ["status", "--porcelain", "--untracked-files=all"])
    guard changes.status == 0 else { fail("Could not read this checkout's status.") }
    guard changes.output.isEmpty else { fail("Commit or remove every change before packaging:\n\(changes.output)") }
    let head = capture("/usr/bin/git", ["rev-parse", "HEAD"])
    guard head.status == 0 else { fail("Could not read this checkout's commit.") }
    return head.output
}
let revision = committedRevision()

/// The SHA-1 hash of a certificate's data in uppercase hex, the form `security find-identity` prints.
func sha1(of certificate: Data) -> String {
    Insecure.SHA1.hash(data: certificate).map { String(format: "%02X", $0) }.joined()
}

/// The SHA-1 hashes of the valid Developer ID Application identities for Kite's team in the output of
/// `security find-identity -v -p codesigning`.
func developerIDHashes(in identities: String) -> Set<String> {
    Set(identities.split(separator: "\n").compactMap { line -> String? in
        guard line.contains("\"Developer ID Application:"), line.contains("(\(team))\"") else { return nil }
        return line.split(separator: " ").first { $0.count == 40 && $0.allSatisfy(\.isHexDigit) }
            .map { $0.uppercased() }
    })
}

/// What the provisioning profile in `file` says, or nil if it can't be read as one.
func profileContents(_ file: URL) -> [String: Any]? {
    let decoded = capture("/usr/bin/security", ["cms", "-D", "-i", path(file)])
    guard decoded.status == 0 else { return nil }
    return (try? PropertyListSerialization.propertyList(from: Data(decoded.output.utf8), format: nil)) as? [String: Any]
}

/// Stops unless `profile` is the approved Developer ID profile `uuid` for the bundle `identifier`, still valid, and
/// accepts only the approved certificate. A profile lists every certificate that can sign with it, so a second one in
/// that list, older or newer, means that another identity could.
func checkProfile(_ profile: [String: Any], is uuid: UUID, for identifier: String, claiming claimed: [String: Any],
                  signedBy certificate: String) {
    guard (profile["UUID"] as? String).flatMap(UUID.init(uuidString:)) == uuid else {
        fail("The installed profile \(uuid) names itself \(profile["UUID"] ?? "nothing").")
    }
    // A Developer ID profile is the kind that provisions every device; development profiles list devices instead.
    guard profile["ProvisionsAllDevices"] as? Bool == true, profile["TeamIdentifier"] as? [String] == [team] else {
        fail("The profile \(uuid) isn't a Developer ID profile for team \(team).")
    }
    let allowed = profile["Entitlements"] as? [String: Any] ?? [:]
    let application = allowed["com.apple.application-identifier"] as? String
    guard application == "\(team).\(identifier)" else {
        fail("The profile \(uuid) is for \(application ?? "no app"), not \(team).\(identifier).")
    }
    // macOS doesn't start an app that claims one of Apple's capabilities when its profile doesn't allow it.
    let missing = claimed.keys.filter { $0.hasPrefix("com.apple.developer.") && allowed[$0] == nil }.sorted()
    guard missing.isEmpty else {
        fail("""
            The profile \(uuid) doesn't allow \(missing.joined(separator: ", ")), which \(identifier) claims. Ryan has \
            to turn that capability on for its App ID, and then make a new profile.
            """)
    }
    guard let expiry = profile["ExpirationDate"] as? Date, expiry > .now else {
        fail("The profile \(uuid) has expired, or doesn't say when it does.")
    }
    let accepted = (profile["DeveloperCertificates"] as? [Data] ?? []).map(sha1)
    guard accepted == [certificate] else {
        fail("""
            The profile \(uuid) accepts these certificates: \(accepted.joined(separator: ", ")). It has to accept the \
            approved one, \(certificate), and no other. Ask Ryan for a profile made with that one alone.
            """)
    }
}

// Check the approved certificate and profiles before anything is built.
let identities = capture("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
guard identities.status == 0 else { fail("Could not list this keychain's signing identities.") }
guard developerIDHashes(in: identities.output).contains(approved.identity) else {
    fail("""
        The approved certificate \(approved.identity) isn't a valid Developer ID Application identity for team \
        \(team) in this keychain.
        """)
}

/// The profile Xcode has installed as `uuid`, once it passes `checkProfile` for the entitlements in `declared`.
func installedProfile(_ uuid: UUID, for identifier: String, declared: String) -> [String: Any] {
    let folder = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Developer/Xcode/UserData/Provisioning Profiles")
    let file = folder.appending(path: "\(uuid.uuidString.lowercased()).provisionprofile")
    guard let profile = profileContents(file) else { fail("Could not read the profile \(path(file)).") }
    guard let claimed = dictionary(at: root.appending(path: declared)) else { fail("Could not read \(declared).") }
    checkProfile(profile, is: uuid, for: identifier, claiming: claimed, signedBy: approved.identity)
    return profile
}
let appProfile = installedProfile(approved.appProfile, for: "com.fahlsing.DDNS", declared: "Config/Kite.entitlements")
let helperProfile = installedProfile(approved.helperProfile, for: "com.fahlsing.DDNS.Helper",
                                     declared: "Config/KiteHelper.entitlements")

// Stop before the long build if the notarization profile is missing or its credentials don't work.
let history = capture("/usr/bin/xcrun", ["notarytool", "history", "--keychain-profile", approved.notaryProfile],
                      includingErrors: true)
guard history.status == 0 else {
    fail("The notarytool keychain profile \(approved.notaryProfile) didn't work:\n\(history.output)")
}

let caches = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Caches/Kite")
do { try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true) } catch {
    fail("Could not create \(path(caches)): \(error.localizedDescription)")
}
var template = Array(path(caches.appending(path: "Package.XXXXXX")).utf8CString)
let build = template.withUnsafeMutableBufferPointer { buffer in
    guard let created = mkdtemp(buffer.baseAddress) else { fail("Could not create a build folder in \(path(caches))") }
    return URL(filePath: String(cString: created), directoryHint: .isDirectory)
}
say("Packaging \(revision) in \(path(build))")

/// Makes `source` a new clone of `checkout` at `revision`, holding that commit's files and nothing else. Xcode builds
/// every file in Kite's synchronized source folders, including any that Git ignores and so never reports. The empty
/// template keeps this Mac's Git hooks out.
func clone(_ checkout: URL, at revision: String, to source: URL) {
    run("/usr/bin/git", ["clone", "--quiet", "--no-checkout", "--template=", path(checkout), path(source)])
    run("/usr/bin/git", ["-C", path(source), "checkout", "--quiet", "--detach", revision])
    let extra = capture("/usr/bin/git", ["-C", path(source), "status", "--porcelain", "--untracked-files=all",
                                         "--ignored"])
    guard extra.status == 0, extra.output.isEmpty else {
        fail("\(path(source)) doesn't match \(revision):\n\(extra.output)")
    }
}
let source = build.appending(path: "Source", directoryHint: .isDirectory)
clone(root, at: revision, to: source)

let archive = build.appending(path: "Kite.xcarchive")
run("/usr/bin/xcodebuild", ["archive", "-project", path(source.appending(path: "Kite.xcodeproj")), "-scheme", "Kite",
                            "-configuration", "Release", "-destination", "generic/platform=macOS",
                            "-archivePath", path(archive),
                            "-derivedDataPath", path(build.appending(path: "DerivedData")),
                            "-allowProvisioningUpdates", "-quiet"])

/// The export's settings. Only manual signing takes a certificate by its hash and a profile for each bundle, so with
/// these Xcode has nothing left to choose.
func exportSettings(identity: String, appProfile: UUID, helperProfile: UUID) -> [String: Any] {
    ["method": "developer-id", "destination": "export", "teamID": team, "signingStyle": "manual",
     "signingCertificate": identity,
     "provisioningProfiles": ["com.fahlsing.DDNS": appProfile.uuidString.lowercased(),
                              "com.fahlsing.DDNS.Helper": helperProfile.uuidString.lowercased()]]
}
let settingsFile = build.appending(path: "ExportOptions.plist")
do {
    let settings = exportSettings(identity: approved.identity, appProfile: approved.appProfile,
                                  helperProfile: approved.helperProfile)
    try PropertyListSerialization.data(fromPropertyList: settings, format: .xml, options: 0).write(to: settingsFile)
} catch {
    fail("Could not write \(path(settingsFile)): \(error.localizedDescription)")
}
let exported = build.appending(path: "Export")
// Without -allowProvisioningUpdates, so the export can't fetch or make a profile in place of an approved one.
run("/usr/bin/xcodebuild", ["-exportArchive", "-archivePath", path(archive), "-exportPath", path(exported),
                            "-exportOptionsPlist", path(settingsFile), "-quiet"])

let app = exported.appending(path: "Kite.app")
let helper = app.appending(path: "Contents/Library/Helpers/KiteHelper.app")
run("/usr/bin/codesign", ["--verify", "--strict", "--deep", path(app)])

/// Stops unless `item` is signed for release: by the approved Developer ID Application certificate for Kite's team,
/// with the hardened runtime and a secure timestamp. Returns what its signature says.
func checkSignature(_ item: URL) -> [String: Any] {
    let name = path(item)
    var staticCode: SecStaticCode?
    var signing: CFDictionary?
    guard SecStaticCodeCreateWithPath(item as CFURL, [], &staticCode) == errSecSuccess, let code = staticCode,
          SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &signing)
              == errSecSuccess,
          let information = signing as? [String: Any]
    else { fail("Could not read the code signature of \(name)") }

    guard information[kSecCodeInfoTeamIdentifier as String] as? String == team else {
        fail("\(name) isn't signed by team \(team).")
    }
    guard let leaf = (information[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first,
          sha1(of: SecCertificateCopyData(leaf) as Data) == approved.identity
    else {
        fail("\(name) isn't signed with the approved Developer ID Application certificate, \(approved.identity).")
    }
    let flags = information[kSecCodeInfoFlags as String] as? UInt32 ?? 0
    guard flags & SecCodeSignatureFlags.runtime.rawValue != 0 else { fail("\(name) lacks the hardened runtime.") }
    guard information[kSecCodeInfoTimestamp as String] is Date else { fail("\(name) has no secure timestamp.") }
    return information
}

/// Stops unless `bundle` is signed for release and also embeds the approved profile, `profile`, carries exactly the
/// entitlements in `declared`, and is built for Apple silicon only.
func checkRelease(_ bundle: URL, executable: String, declared: String, profile: [String: Any]) {
    let name = path(bundle)
    let information = checkSignature(bundle)

    // The target's entitlements file plus the two identifiers its profile adds, and nothing else: no debugging
    // entitlement, which notarization rejects, and no sandbox exception that only development builds get.
    guard let identifier = information[kSecCodeInfoIdentifier as String] as? String,
          let file = dictionary(at: source.appending(path: declared))
    else { fail("Could not read the identifier of \(name) or \(declared).") }
    let expected = file.merging(["com.apple.application-identifier": "\(team).\(identifier)",
                                 "com.apple.developer.team-identifier": team]) { fromFile, _ in fromFile }
    let signed = information[kSecCodeInfoEntitlementsDict as String] as? [String: Any] ?? [:]
    guard NSDictionary(dictionary: signed).isEqual(to: expected) else {
        fail("""
            \(name) is signed with entitlements \(signed.keys.sorted()), \
            but \(declared) and its profile give \(expected.keys.sorted()).
            """)
    }

    guard let embedded = profileContents(bundle.appending(path: "Contents/embedded.provisionprofile")),
          NSDictionary(dictionary: embedded).isEqual(to: profile)
    else { fail("\(name) doesn't embed the approved profile, \(profile["UUID"] ?? "").") }

    let binary = bundle.appending(path: "Contents/MacOS/\(executable)")
    let architectures = capture("/usr/bin/lipo", ["-archs", path(binary)])
    guard architectures.status == 0, architectures.output == "arm64" else {
        fail("\(name) is built for \(architectures.output), not Apple silicon only.")
    }
}
checkRelease(app, executable: "Kite", declared: "Config/Kite.entitlements", profile: appProfile)
checkRelease(helper, executable: "KiteHelper", declared: "Config/KiteHelper.entitlements", profile: helperProfile)

/// The identifiers of the build in a program or in its debug symbols, one for each architecture.
func buildUUIDs(in file: URL) -> Set<String> {
    let result = capture("/usr/bin/xcrun", ["dwarfdump", "--uuid", path(file)])
    guard result.status == 0 else { fail("Could not read the build's identifier in \(path(file)).") }
    // Each line is "UUID: <identifier> (<architecture>) <file>".
    return Set(result.output.split(separator: "\n").compactMap { line in
        let words = line.split(separator: " ")
        return words.count >= 2 && words[0] == "UUID:" ? String(words[1]) : nil
    })
}

/// Stops unless `symbols` belong to the build in `program`. A crash report from a released copy can be read only with
/// the symbols of that exact build, and building the same commit again doesn't dependably make them.
func checkSymbols(_ symbols: URL, of program: URL) {
    guard FileManager.default.fileExists(atPath: path(symbols)) else {
        fail("The archive has no debug symbols for \(path(program)): \(path(symbols)) is missing.")
    }
    let builds = buildUUIDs(in: program)
    guard !builds.isEmpty, buildUUIDs(in: symbols) == builds else {
        fail("\(path(symbols)) belongs to another build than \(path(program)).")
    }
}
let symbols = archive.appending(path: "dSYMs")
checkSymbols(symbols.appending(path: "Kite.app.dSYM"), of: app.appending(path: "Contents/MacOS/Kite"))
checkSymbols(symbols.appending(path: "KiteHelper.app.dSYM"), of: helper.appending(path: "Contents/MacOS/KiteHelper"))

// Sparkle's framework and the programs in it that install updates. They arrive with ad hoc signatures, and an
// ordinary build signs only the framework again. The export signs each one, and this checks that it did.
let sparkle = app.appending(path: "Contents/Frameworks/Sparkle.framework")
for item in ["Versions/B", "Versions/B/Autoupdate", "Versions/B/Updater.app", "Versions/B/XPCServices/Installer.xpc",
             "Versions/B/XPCServices/Downloader.xpc"] {
    _ = checkSignature(sparkle.appending(path: item))
}

/// Whether an app with this Info.plist can update itself: the rule Kite follows at launch, in
/// KiteCore/AppUpdateSettings.swift.
func updatesItself(_ info: [String: Any]) -> Bool {
    guard let address = info["SUFeedURL"] as? String, let feed = URL(string: address),
          feed.scheme == "https", feed.host()?.isEmpty == false,
          let key = info["SUPublicEDKey"] as? String,
          info["SUEnableInstallerLauncherService"] as? Bool == true else { return false }
    return Data(base64Encoded: key)?.count == 32
}

guard let info = dictionary(at: app.appending(path: "Contents/Info.plist")),
      let version = info["CFBundleShortVersionString"] as? String,
      let buildNumber = info["CFBundleVersion"] as? String
else { fail("Could not read the app's version from its Info.plist.") }
guard updatesItself(info) else {
    fail("""
        This build couldn't update itself. Config/Kite.xcconfig needs an update feed and its public key, and
        Config/Kite-Info.plist needs Sparkle's launcher service.
        """)
}
let release = root.appending(path: "dist/releases/Kite-\(version)-macOS-arm64")
guard !FileManager.default.fileExists(atPath: path(release)) else {
    fail("Kite \(version) already has release files in \(path(release)); this script never replaces them.")
}

let submission = build.appending(path: "notarize.zip")
makeZIP(of: app, at: submission)
// notarytool waits up to an hour; Apple usually answers within minutes. The JSON it prints names the submission.
let notarized = capture("/usr/bin/xcrun", ["notarytool", "submit", path(submission),
                                           "--keychain-profile", approved.notaryProfile, "--wait", "--timeout", "1h",
                                           "--output-format", "json"])
let result = (try? JSONSerialization.jsonObject(with: Data(notarized.output.utf8))) as? [String: Any]
guard notarized.status == 0, result?["status"] as? String == "Accepted" else {
    let submissionID = result?["id"] as? String ?? "<submission ID>"
    fail("""
        Notarization didn't succeed. notarytool exited with \(notarized.status) and printed:
        \(notarized.output)
        Keep this output and Apple's log for the submission:
        xcrun notarytool log \(submissionID) --keychain-profile \(approved.notaryProfile)
        """)
}
say("Notarized: submission \(result?["id"] as? String ?? "")")
run("/usr/bin/xcrun", ["stapler", "staple", path(app)])
run("/usr/bin/xcrun", ["stapler", "validate", path(app)])
let assessment = capture("/usr/sbin/spctl", ["--assess", "--type", "execute", "--verbose=4", path(app)],
                         includingErrors: true)
guard assessment.status == 0, assessment.output.contains("source=Notarized Developer ID") else {
    fail("Gatekeeper didn't accept \(path(app)) as notarized Developer ID software:\n\(assessment.output)")
}

/// Writes the ZIP of `app`, its SHA-256 file, the ZIP of its debug symbols and the commit it was built from in a
/// private folder beside `release`, then moves that folder to `release` in one rename that refuses to replace anything.
/// So the files appear together or not at all, and a run that fails or is stopped leaves at most a hidden `.staging`
/// folder, which no later run reads.
func writeRelease(of app: URL, symbols: URL, from revision: String, to release: URL) {
    let folder = release.deletingLastPathComponent()
    do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
        fail("Could not create \(path(folder)): \(error.localizedDescription)")
    }
    var template = Array(path(folder.appending(path: ".staging.XXXXXX")).utf8CString)
    let staging = template.withUnsafeMutableBufferPointer { buffer in
        guard let created = mkdtemp(buffer.baseAddress) else { fail("Could not create a folder in \(path(folder))") }
        return URL(filePath: String(cString: created), directoryHint: .isDirectory)
    }
    let zip = staging.appending(path: "\(release.lastPathComponent).zip")
    makeZIP(of: app, at: zip)
    makeZIP(of: symbols, at: staging.appending(path: "\(release.lastPathComponent)-dSYMs.zip"))
    let checksum = staging.appending(path: "\(zip.lastPathComponent).sha256")
    do {
        let digest = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe))
        // The same line `shasum -a 256` writes: the digest, two spaces and the file name.
        try "\(digest.map { String(format: "%02x", $0) }.joined())  \(zip.lastPathComponent)\n"
            .write(to: checksum, atomically: false, encoding: .utf8)
        // Publishing reads this, so that it can't tag another commit.
        try "\(revision)\n".write(to: staging.appending(path: "COMMIT"), atomically: false, encoding: .utf8)
    } catch {
        fail("Could not write the files that go with \(path(zip)): \(error.localizedDescription)")
    }
    guard renamex_np(path(staging), path(release), UInt32(RENAME_EXCL)) == 0 else {
        let reason = String(cString: strerror(errno))
        fail("""
            Could not move the finished files to \(path(release)): \(reason). Nothing was replaced; they're in \
            \(path(staging)).
            """)
    }
}
writeRelease(of: app, symbols: symbols, from: revision, to: release)
say("""
    Kite \(version) (build \(buildNumber)) from \(revision): Developer ID signed, notarized and stapled.
    Certificate: \(approved.identity), the approved one
    Profiles: \(approved.appProfile) for the app and \(approved.helperProfile) for its helper
    App: \(path(app))
    ZIP, SHA-256, debug symbols and commit: \(path(release))
    Nothing was published.
    """)
