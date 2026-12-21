#!/usr/bin/env -S xcrun swift -swift-version 6
// Packages a Kite release candidate from the clean, committed tree. It archives the Release app, exports it with
// Developer ID signing, notarizes and staples it, and writes the ZIP and its SHA-256 file to dist/releases. It
// publishes nothing: no tag, release, upload or update feed. Docs/Releasing.md says when to run it and what each step
// needs from Ryan.
//
// The app and its helper each claim keychain-access-groups, which only a provisioning profile can authorize
// (fahlman/Kite#16), so a Developer ID build without one wouldn't launch. The export re-signs both bundles with
// Developer ID and embeds a Developer ID profile in each; with -allowProvisioningUpdates, Xcode gets those profiles
// through the Apple account signed in to it. The notarization credentials stay in the notarytool keychain profile
// named on the command line, and the script never reads them. The build folder stays in
// ~/Library/Caches/Kite/Package.*, and existing release files are never overwritten.
//
// Usage: ./script/package_release.swift --notarize KEYCHAIN_PROFILE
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

/// The dictionary in a property list file, or nil if it can't be read as one.
func dictionary(at url: URL) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path(url)) else { return nil }
    return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
}

let usage = "Usage: ./script/package_release.swift --notarize KEYCHAIN_PROFILE"
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--help"] || arguments == ["-h"] {
    say(usage)
    exit(0)
}
guard arguments.count == 2, arguments[0] == "--notarize", !arguments[1].isEmpty else { fail(usage, status: 2) }
let notaryProfile = arguments[1]

let script = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
let root = script.deletingLastPathComponent().deletingLastPathComponent()
guard FileManager.default.changeCurrentDirectoryPath(path(root)) else { fail("Could not open \(path(root))") }

/// The commit being packaged. Stops unless every change is committed, so the release files match that commit.
func committedRevision() -> String {
    let changes = capture("/usr/bin/git", ["status", "--porcelain"])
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

// The SHA-1 hashes of this keychain's valid Developer ID Application identities for Kite's team.
let identities = capture("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
let developerIDHashes = Set(identities.output.split(separator: "\n").compactMap { line -> String? in
    guard line.contains("\"Developer ID Application:"), line.contains("(\(team))\"") else { return nil }
    return line.split(separator: " ").first { $0.count == 40 && $0.allSatisfy(\.isHexDigit) }.map { $0.uppercased() }
})
guard identities.status == 0, !developerIDHashes.isEmpty else {
    fail("No valid Developer ID Application identity for team \(team) is in the keychain.")
}

// The export must sign with the identity whose certificate expires last. Provisioning profiles name their
// certificates, so when Ryan adds a new certificate, every later release moves to it at once and none goes out
// under the older one by chance.
var found: CFTypeRef?
let certificateQuery: [String: Any] = [kSecClass as String: kSecClassCertificate,
                                       kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnRef as String: true]
guard SecItemCopyMatching(certificateQuery as CFDictionary, &found) == errSecSuccess,
      let keychainCertificates = found as? [SecCertificate]
else { fail("Could not read the keychain's certificates.") }
let expiries = Dictionary(keychainCertificates.compactMap { certificate -> (String, Date)? in
    let hash = sha1(of: certificate)
    guard developerIDHashes.contains(hash), let expiry = SecCertificateCopyNotValidAfterDate(certificate) else {
        return nil
    }
    return (hash, expiry as Date)
}) { first, _ in first }
guard let newest = expiries.max(by: { $0.value < $1.value }) else {
    fail("Could not read the certificate of this keychain's Developer ID Application identity.")
}
let signingHash = newest.key
let signingExpiry = newest.value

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

/// Stops unless `bundle` is signed for release: by the newest of this keychain's Developer ID Application certificates
/// for Kite's team, with the hardened runtime, a secure timestamp and an embedded Developer ID provisioning profile,
/// carrying exactly the entitlements in `declared`, and built for Apple silicon only.
func checkRelease(_ bundle: URL, executable: String, declared: String) {
    let name = path(bundle)
    var staticCode: SecStaticCode?
    var signing: CFDictionary?
    guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &staticCode) == errSecSuccess, let code = staticCode,
          SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &signing)
              == errSecSuccess,
          let information = signing as? [String: Any]
    else { fail("Could not read the code signature of \(name)") }

    guard information[kSecCodeInfoTeamIdentifier as String] as? String == team else {
        fail("\(name) isn't signed by team \(team).")
    }
    guard let leaf = (information[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first,
          sha1(of: leaf) == signingHash
    else { fail("\(name) isn't signed with the newest Developer ID Application certificate, \(signingHash).") }
    let flags = information[kSecCodeInfoFlags as String] as? UInt32 ?? 0
    guard flags & SecCodeSignatureFlags.runtime.rawValue != 0 else { fail("\(name) lacks the hardened runtime.") }
    guard information[kSecCodeInfoTimestamp as String] is Date else { fail("\(name) has no secure timestamp.") }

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

guard let info = dictionary(at: app.appending(path: "Contents/Info.plist")),
      let version = info["CFBundleShortVersionString"] as? String,
      let buildNumber = info["CFBundleVersion"] as? String
else { fail("Could not read the app's version from its Info.plist.") }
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
run("/usr/bin/ditto", ["-c", "-k", "--keepParent", path(app), path(submission)])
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

guard committedRevision() == revision else {
    fail("This checkout moved from \(revision) while packaging; review it before making release files.")
}
refuseExistingReleaseFiles()
do { try FileManager.default.createDirectory(at: releases, withIntermediateDirectories: true) } catch {
    fail("Could not create \(path(releases)): \(error.localizedDescription)")
}
run("/usr/bin/ditto", ["-c", "-k", "--keepParent", path(app), path(zip)])
do {
    let digest = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe))
    // The same line `shasum -a 256` writes: the digest, two spaces and the file name.
    try "\(digest.map { String(format: "%02x", $0) }.joined())  \(zipName)\n"
        .write(to: checksum, atomically: true, encoding: .utf8)
} catch {
    fail("Could not write \(path(checksum)): \(error.localizedDescription)")
}
say("""
    Kite \(version) (build \(buildNumber)) from \(revision): Developer ID signed, notarized and stapled.
    Certificate: \(signingHash), valid until \(signingExpiry.formatted(.iso8601))
    App: \(path(app))
    ZIP: \(path(zip))
    SHA-256: \(path(checksum))
    Nothing was published.
    """)
