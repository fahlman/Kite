#!/usr/bin/env -S xcrun swift -swift-version 6
// Packages a Kite release candidate from the clean, committed tree. It archives the Release app, exports it with
// Developer ID signing, notarizes and staples it, and writes the ZIP and its SHA-256 file to dist/releases. It
// publishes nothing: no tag, release, upload or update feed. Docs/Releasing.md says when to run it and what each step
// needs from Ryan.
//
// The app and its helper each claim keychain-access-groups, which only a provisioning profile can authorize
// (fahlman/Kite#16), so a Developer ID build without one wouldn't launch. The export re-signs both bundles with
// Developer ID and embeds a Developer ID profile in each; with -allowProvisioningUpdates, Xcode gets those profiles
// through the Apple account signed in to it. It signs only with the Developer ID Application certificate Ryan
// approved, named on the command line by its SHA-1 hash, and checks that certificate before building. The
// notarization credentials stay in the notarytool keychain profile named on the command line, and the script never
// reads them. The build folder stays in ~/Library/Caches/Kite/Package.*, and existing release files are never
// replaced.
//
// Usage: ./script/package_release.swift --identity CERTIFICATE_SHA1 --notarize KEYCHAIN_PROFILE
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

/// Writes a ZIP of `app` at `destination`, the kind Apple's notary service and Finder take. ditto reports a file it
/// can't read but still exits 0, so any message from it stops the script rather than let an incomplete ZIP through.
func makeZIP(of app: URL, at destination: URL) {
    let result = capture("/usr/bin/ditto", ["-c", "-k", "--keepParent", path(app), path(destination)],
                         includingErrors: true)
    guard result.status == 0, result.output.isEmpty else {
        fail("Could not make a complete ZIP of \(path(app)); ditto exited with \(result.status):\n\(result.output)")
    }
}

/// The dictionary in a property list file, or nil if it can't be read as one.
func dictionary(at url: URL) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path(url)) else { return nil }
    return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
}

/// The approved certificate's SHA-1 hash, in uppercase, and the notarytool keychain profile, from the command line.
/// Nil unless each option is given exactly once with a value, and the hash is 40 hexadecimal digits.
func releaseOptions(_ arguments: [String]) -> (identity: String, notaryProfile: String)? {
    var values: [String: String] = [:]
    var remaining = arguments[...]
    while let name = remaining.popFirst() {
        guard name == "--identity" || name == "--notarize", values[name] == nil,
              let value = remaining.popFirst(), !value.isEmpty, !value.hasPrefix("-")
        else { return nil }
        values[name] = value
    }
    guard let identity = values["--identity"]?.uppercased(), identity.count == 40,
          identity.allSatisfy({ $0.isASCII && $0.isHexDigit }), let notaryProfile = values["--notarize"]
    else { return nil }
    return (identity, notaryProfile)
}

let usage = "Usage: ./script/package_release.swift --identity CERTIFICATE_SHA1 --notarize KEYCHAIN_PROFILE"
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--help"] || arguments == ["-h"] {
    say(usage)
    exit(0)
}
guard let commandOptions = releaseOptions(arguments) else { fail(usage, status: 2) }
let notaryProfile = commandOptions.notaryProfile

let script = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
let root = script.deletingLastPathComponent().deletingLastPathComponent()
guard FileManager.default.changeCurrentDirectoryPath(path(root)) else { fail("Could not open \(path(root))") }

/// The commit being packaged. Stops unless every change is committed, so the release files match that commit. Xcode
/// builds every file in Kite's synchronized source folders, so a new file must stop it too, even where Git's
/// `status.showUntrackedFiles` setting would hide untracked files.
func committedRevision() -> String {
    let changes = capture("/usr/bin/git", ["status", "--porcelain", "--untracked-files=all"])
    guard changes.status == 0 else { fail("Could not read this checkout's status.") }
    guard changes.output.isEmpty else { fail("Commit or remove every change before packaging:\n\(changes.output)") }
    let head = capture("/usr/bin/git", ["rev-parse", "HEAD"])
    guard head.status == 0 else { fail("Could not read this checkout's commit.") }
    return head.output
}
let revision = committedRevision()

/// A certificate's SHA-1 hash in uppercase hex, the form `security find-identity` prints.
func sha1(of certificate: SecCertificate) -> String {
    Insecure.SHA1.hash(data: SecCertificateCopyData(certificate) as Data).map { String(format: "%02X", $0) }.joined()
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

/// Stops unless the export should sign with the approved certificate, and returns when that certificate expires. The
/// export picks a certificate itself, and `xcodebuild -help` says Xcode's automatic selection takes the newest
/// installed one of the type. So the approved one has to be valid here and expire after every other valid one, and
/// each one's expiry has to be known. After the export, checkRelease confirms which certificate signed.
func checkApproved(_ approved: String, valid: Set<String>, expiries: [String: Date]) -> Date {
    guard valid.contains(approved) else {
        fail("""
            The approved certificate \(approved) isn't a valid Developer ID Application identity for team \(team) \
            in this keychain.
            """)
    }
    let unread = valid.filter { expiries[$0] == nil }
    guard unread.isEmpty, let expiry = expiries[approved] else {
        fail("""
            Could not read when \(unread.sorted().joined(separator: " and ")) expires, so it isn't certain which \
            certificate the export would sign with.
            """)
    }
    let rivals = valid.filter { $0 != approved && (expiries[$0] ?? .distantFuture) >= expiry }
    guard rivals.isEmpty else {
        fail("""
            \(rivals.sorted().joined(separator: " and ")) expires no earlier than the approved certificate \
            \(approved), and the export would sign with the newest. Ask Ryan which certificate to use.
            """)
    }
    return expiry
}

// Check the approved certificate before anything is built.
let identities = capture("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
guard identities.status == 0 else { fail("Could not list this keychain's signing identities.") }
let developerIDs = developerIDHashes(in: identities.output)
var found: CFTypeRef?
let certificateQuery: [String: Any] = [kSecClass as String: kSecClassCertificate,
                                       kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnRef as String: true]
guard SecItemCopyMatching(certificateQuery as CFDictionary, &found) == errSecSuccess,
      let keychainCertificates = found as? [SecCertificate]
else { fail("Could not read the keychain's certificates.") }
var expiries: [String: Date] = [:]
for certificate in keychainCertificates {
    let hash = sha1(of: certificate)
    if developerIDs.contains(hash), let expiry = SecCertificateCopyNotValidAfterDate(certificate) {
        expiries[hash] = expiry as Date
    }
}
let signingHash = commandOptions.identity
let signingExpiry = checkApproved(signingHash, valid: developerIDs, expiries: expiries)

// Stop before the long build if the notarization profile is missing or its credentials don't work.
let history = capture("/usr/bin/xcrun", ["notarytool", "history", "--keychain-profile", notaryProfile],
                      includingErrors: true)
guard history.status == 0 else {
    fail("The notarytool keychain profile \(notaryProfile) didn't work:\n\(history.output)")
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

let archive = build.appending(path: "Kite.xcarchive")
run("/usr/bin/xcodebuild", ["archive", "-project", "Kite.xcodeproj", "-scheme", "Kite", "-configuration", "Release",
                            "-destination", "generic/platform=macOS", "-archivePath", path(archive),
                            "-derivedDataPath", path(build.appending(path: "DerivedData")),
                            "-allowProvisioningUpdates", "-quiet"])

let exportOptions = build.appending(path: "ExportOptions.plist")
let options: [String: String] = ["method": "developer-id", "teamID": team, "signingStyle": "automatic",
                                 "destination": "export"]
do {
    try PropertyListSerialization.data(fromPropertyList: options, format: .xml, options: 0).write(to: exportOptions)
} catch {
    fail("Could not write \(path(exportOptions)): \(error.localizedDescription)")
}
let exported = build.appending(path: "Export")
run("/usr/bin/xcodebuild", ["-exportArchive", "-archivePath", path(archive), "-exportPath", path(exported),
                            "-exportOptionsPlist", path(exportOptions), "-allowProvisioningUpdates", "-quiet"])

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
          sha1(of: leaf) == signingHash
    else { fail("\(name) isn't signed with the approved Developer ID Application certificate, \(signingHash).") }
    let flags = information[kSecCodeInfoFlags as String] as? UInt32 ?? 0
    guard flags & SecCodeSignatureFlags.runtime.rawValue != 0 else { fail("\(name) lacks the hardened runtime.") }
    guard information[kSecCodeInfoTimestamp as String] is Date else { fail("\(name) has no secure timestamp.") }
    return information
}

/// Stops unless `bundle` is signed for release and also embeds a Developer ID provisioning profile, carries exactly
/// the entitlements in `declared`, and is built for Apple silicon only.
func checkRelease(_ bundle: URL, executable: String, declared: String) {
    let name = path(bundle)
    let information = checkSignature(bundle)

    // The target's entitlements file plus the two identifiers its profile adds, and nothing else: no debugging
    // entitlement, which notarization rejects, and no sandbox exception that only development builds get.
    guard let identifier = information[kSecCodeInfoIdentifier as String] as? String,
          let file = dictionary(at: root.appending(path: declared))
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

    // A Developer ID profile is the kind that provisions every device; development profiles list devices instead.
    let profile = capture("/usr/bin/security",
                          ["cms", "-D", "-i", path(bundle.appending(path: "Contents/embedded.provisionprofile"))])
    guard profile.status == 0,
          let contents = try? PropertyListSerialization.propertyList(from: Data(profile.output.utf8), format: nil)
              as? [String: Any],
          contents["ProvisionsAllDevices"] as? Bool == true,
          (contents["TeamIdentifier"] as? [String])?.contains(team) == true
    else { fail("\(name) doesn't embed a Developer ID provisioning profile for team \(team).") }

    let binary = bundle.appending(path: "Contents/MacOS/\(executable)")
    let architectures = capture("/usr/bin/lipo", ["-archs", path(binary)])
    guard architectures.status == 0, architectures.output == "arm64" else {
        fail("\(name) is built for \(architectures.output), not Apple silicon only.")
    }
}
checkRelease(app, executable: "Kite", declared: "Config/Kite.entitlements")
checkRelease(helper, executable: "KiteHelper", declared: "Config/KiteHelper.entitlements")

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
          let key = info["SUPublicEDKey"] as? String else { return false }
    return Data(base64Encoded: key)?.count == 32
}

guard let info = dictionary(at: app.appending(path: "Contents/Info.plist")),
      let version = info["CFBundleShortVersionString"] as? String,
      let buildNumber = info["CFBundleVersion"] as? String
else { fail("Could not read the app's version from its Info.plist.") }
guard updatesItself(info) else {
    fail("This build couldn't update itself: Config/Kite.xcconfig needs an update feed and its public key.")
}
let releases = root.appending(path: "dist/releases")
let zipName = "Kite-\(version)-macOS-arm64.zip"
let zip = releases.appending(path: zipName)
let checksum = releases.appending(path: "\(zipName).sha256")

func refuseExistingReleaseFiles() {
    if FileManager.default.fileExists(atPath: path(zip)) || FileManager.default.fileExists(atPath: path(checksum)) {
        fail("Release files for Kite \(version) already exist in \(path(releases)); this script never replaces them.")
    }
}
refuseExistingReleaseFiles()

let submission = build.appending(path: "notarize.zip")
makeZIP(of: app, at: submission)
// notarytool waits up to an hour; Apple usually answers within minutes. The JSON it prints names the submission.
let notarized = capture("/usr/bin/xcrun", ["notarytool", "submit", path(submission),
                                           "--keychain-profile", notaryProfile, "--wait", "--timeout", "1h",
                                           "--output-format", "json"])
let result = (try? JSONSerialization.jsonObject(with: Data(notarized.output.utf8))) as? [String: Any]
guard notarized.status == 0, result?["status"] as? String == "Accepted" else {
    let submissionID = result?["id"] as? String ?? "<submission ID>"
    fail("""
        Notarization didn't succeed. notarytool exited with \(notarized.status) and printed:
        \(notarized.output)
        Keep this output and Apple's log for the submission:
        xcrun notarytool log \(submissionID) --keychain-profile \(notaryProfile)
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

/// Moves `staged` to `destination` in one rename that refuses to replace anything, so the file appears whole or not
/// at all. Returns false if something is already at `destination`.
func place(_ staged: URL, at destination: URL) -> Bool {
    if renamex_np(path(staged), path(destination), UInt32(RENAME_EXCL)) == 0 { return true }
    let error = errno
    guard error == EEXIST else {
        fail("Could not move \(path(staged)) to \(path(destination)): \(String(cString: strerror(error)))")
    }
    return false
}

/// Writes the ZIP of `app` and its SHA-256 file in a private folder inside the release folder, then moves each into
/// place. A write that fails or stops leaves nothing in place, and nothing already there is replaced. If the
/// checksum's name is taken, the ZIP goes back to the private folder too, so a ZIP never appears without its own
/// checksum.
func writeReleaseFiles(of app: URL, zip: URL, checksum: URL) {
    let folder = zip.deletingLastPathComponent()
    do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
        fail("Could not create \(path(folder)): \(error.localizedDescription)")
    }
    var template = Array(path(folder.appending(path: ".staging.XXXXXX")).utf8CString)
    let staging = template.withUnsafeMutableBufferPointer { buffer in
        guard let created = mkdtemp(buffer.baseAddress) else { fail("Could not create a folder in \(path(folder))") }
        return URL(filePath: String(cString: created), directoryHint: .isDirectory)
    }
    let stagedZip = staging.appending(path: zip.lastPathComponent)
    let stagedChecksum = staging.appending(path: checksum.lastPathComponent)
    makeZIP(of: app, at: stagedZip)
    do {
        let digest = SHA256.hash(data: try Data(contentsOf: stagedZip, options: .mappedIfSafe))
        // The same line `shasum -a 256` writes: the digest, two spaces and the file name.
        try "\(digest.map { String(format: "%02x", $0) }.joined())  \(zip.lastPathComponent)\n"
            .write(to: stagedChecksum, atomically: false, encoding: .utf8)
    } catch {
        fail("Could not write \(path(stagedChecksum)): \(error.localizedDescription)")
    }
    guard place(stagedZip, at: zip) else {
        fail("\(path(zip)) appeared while packaging. Nothing was replaced; the new files are in \(path(staging)).")
    }
    guard place(stagedChecksum, at: checksum) else {
        guard place(zip, at: stagedZip) else { fail("Could not move \(path(zip)) back to \(path(staging)).") }
        fail("\(path(checksum)) appeared while packaging. Nothing was replaced; the new files are in \(path(staging)).")
    }
    if rmdir(path(staging)) != 0 {
        say("Could not remove the empty folder \(path(staging)): \(String(cString: strerror(errno)))")
    }
}

guard committedRevision() == revision else {
    fail("This checkout moved from \(revision) while packaging; review it before making release files.")
}
refuseExistingReleaseFiles()
writeReleaseFiles(of: app, zip: zip, checksum: checksum)
say("""
    Kite \(version) (build \(buildNumber)) from \(revision): Developer ID signed, notarized and stapled.
    Certificate: \(signingHash), the approved one, valid until \(signingExpiry.formatted(.iso8601))
    App: \(path(app))
    ZIP: \(path(zip))
    SHA-256: \(path(checksum))
    Nothing was published.
    """)
