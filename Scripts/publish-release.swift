#!/usr/bin/env -S xcrun swift -swift-version 6
// Publishes a Kite release that Scripts/package-release.swift packaged. Docs/Releasing.md says when to run each step
// and what it needs from Ryan. The steps run one at a time, because his approval comes between them:
//
//   feed    Makes the update feed that offers the release, signs it with Kite's update key, and checks it. It
//           publishes nothing.
//   github  Publishes the release and its tag on GitHub. No other step publishes anything.
//   check   Downloads what installed copies will, after the feed is on Ryan's website, and compares it.
//
// This script never puts the feed on the website: that's a change in the website's own project. It comes after the
// GitHub release, because the feed gives the address of GitHub's ZIP.
//
// The release hold: while any open issue here has both the `release` and `hold` labels, nothing is published. `github`
// reads it before each write and stops if it can't.
//
// Usage: ./Scripts/publish-release.swift feed VERSION --notes FILE
//        ./Scripts/publish-release.swift github VERSION --commit APPROVED_COMMIT
//        ./Scripts/publish-release.swift check VERSION
import CryptoKit
import Foundation

let repository = "fahlman/Kite"
let identifier = "com.fahlsing.DDNS"

/// Why the script stopped.
struct Stop: Error {
    var message: String
    init(_ message: String) { self.message = message }
}

func fail(_ message: String, status: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

func say(_ message: String) {
    FileHandle.standardOutput.write(Data((message + "\n").utf8))
}

func path(_ url: URL) -> String { url.path(percentEncoded: false) }

/// Runs a tool and returns what it printed. Its error stream goes to this process's, and so does what it printed if it
/// fails, because Sparkle's tool prints its errors there.
@discardableResult
func run(_ tool: String, _ arguments: [String]) throws -> Data {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    do { try process.run() } catch { throw Stop("Could not start \(tool): \(error.localizedDescription)") }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else {
        FileHandle.standardError.write(output)
        throw Stop("\(tool) \(arguments.prefix(3).joined(separator: " ")) failed.")
    }
    return output
}

/// Runs GitHub's command-line tool and returns the lines it printed.
@discardableResult
func gh(_ arguments: [String]) throws -> [String] {
    let output = String(decoding: try run("/usr/bin/env", ["gh"] + arguments), as: UTF8.self)
    return output.split(separator: "\n").map(String.init)
}

func contents(of file: URL) throws -> Data {
    let data = FileManager.default.contents(atPath: path(file))
    guard let data else { throw Stop("Could not read \(path(file)).") }
    return data
}

/// What anyone can download from `address`: with no sign-in, and nothing from this Mac's own curl settings. It tries
/// again for half a minute, because a file that was just published can take a moment to appear.
func download(_ address: String) throws -> Data {
    try run("/usr/bin/curl", ["--disable", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                              "--retry", "5", "--retry-all-errors", address])
}

// MARK: The release's files

/// The files of one release. Packaging writes the first three, and `feed` adds the other two.
struct ReleaseFiles {
    let version: String
    let folder: URL
    var name: String { "Kite-\(version)-macOS-arm64" }
    var zip: URL { folder.appending(path: "\(name).zip") }
    var checksum: URL { folder.appending(path: "\(name).zip.sha256") }
    var commit: URL { folder.appending(path: "COMMIT") }
    var notes: URL { folder.appending(path: "\(name).md") }
    var feed: URL { folder.appending(path: "appcast.xml") }
    /// Where GitHub has the ZIP once the release is published.
    var address: String { "https://github.com/\(repository)/releases/download/\(version)/\(name).zip" }
}

/// What the app in a release's ZIP says about itself and its updates.
struct PackagedApp {
    var version: String
    var build: String
    var minimumSystem: String
    var feed: String
    /// The public half of Kite's update key.
    var key: Data
}

/// Reads the app's Info.plist from the ZIP, and stops unless the ZIP is the one that packaging wrote.
func packagedApp(in files: ReleaseFiles) throws -> PackagedApp {
    let digest = SHA256.hash(data: try contents(of: files.zip)).map { String(format: "%02x", $0) }.joined()
    let line = "\(digest)  \(files.zip.lastPathComponent)\n"
    guard try contents(of: files.checksum) == Data(line.utf8) else {
        throw Stop("\(path(files.zip)) doesn't match its SHA-256 file.")
    }
    let list = try run("/usr/bin/unzip", ["-p", path(files.zip), "Kite.app/Contents/Info.plist"])
    guard let info = (try? PropertyListSerialization.propertyList(from: list, format: nil)) as? [String: Any],
          let version = info["CFBundleShortVersionString"] as? String, let build = info["CFBundleVersion"] as? String,
          let minimumSystem = info["LSMinimumSystemVersion"] as? String, let feed = info["SUFeedURL"] as? String,
          let key = (info["SUPublicEDKey"] as? String).flatMap({ Data(base64Encoded: $0) })
    else { throw Stop("Could not read the app's version and update settings from \(path(files.zip)).") }
    guard info["CFBundleIdentifier"] as? String == identifier, version == files.version else {
        throw Stop("\(path(files.zip)) doesn't hold Kite \(files.version).")
    }
    return PackagedApp(version: version, build: build, minimumSystem: minimumSystem, feed: feed, key: key)
}

// MARK: Checking a feed

/// The part of a feed that's signed, and its signature, which Sparkle's tools put in a comment at the end.
func signedContent(of feed: Data) -> (content: Data, signature: Data)? {
    guard let comment = feed.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) else { return nil }
    let label = "edSignature:"
    guard let line = String(decoding: feed[comment.upperBound...], as: UTF8.self).split(separator: "\n")
              .first(where: { $0.hasPrefix(label) }),
          let signature = Data(base64Encoded: line.dropFirst(label.count).trimmingCharacters(in: .whitespaces))
    else { return nil }
    return (Data(feed[..<comment.lowerBound]), signature)
}

func isSigned(_ data: Data, with signature: Data, by key: Data) -> Bool {
    (try? Curve25519.Signing.PublicKey(rawRepresentation: key))?.isValidSignature(signature, for: data) ?? false
}

/// The feed's channel, or nil if it can't be read as a feed.
func feedChannel(_ feed: Data) -> XMLElement? {
    (try? XMLDocument(data: feed, options: .nodeLoadExternalEntitiesNever))?.rootElement()?
        .elements(forName: "channel").first
}

func text(_ name: String, in element: XMLElement) -> String? {
    element.elements(forName: name).first?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Everything that's wrong with `feed` as the one that offers `app` to installed copies. Sparkle's tool only warns when
/// the key doesn't match the app, and an installed copy that can't use the feed just stops finding updates.
func problems(with feed: Data, after earlier: Data?, offering app: PackagedApp, zip: Data,
              at address: String) -> [String] {
    guard let channel = feedChannel(feed) else { return ["It can't be read as a feed."] }
    var problems: [String] = []
    if let signed = signedContent(of: feed) {
        if !isSigned(signed.content, with: signed.signature, by: app.key) {
            problems.append("Its signature doesn't match the app's public key.")
        }
    } else {
        problems.append("It isn't signed.")
    }
    if !channel.elements(forName: "sparkle:bundleIdentifier").contains(where: { $0.stringValue == identifier }) {
        problems.append("It doesn't name \(identifier).")
    }

    let items = channel.elements(forName: "item")
    let matching = items.filter { text("sparkle:version", in: $0) == app.build }
    guard matching.count == 1, let item = matching.first else {
        return problems + ["It has \(matching.count) entries for build \(app.build), not one."]
    }
    // Sparkle offers the highest build number.
    let builds = items.map { text("sparkle:version", in: $0).flatMap { Int($0) } ?? .max }
    if builds.max() != Int(app.build) { problems.append("Build \(app.build) isn't its newest entry.") }
    if text("sparkle:shortVersionString", in: item) != app.version {
        problems.append("Its entry isn't for \(app.version).")
    }
    if text("sparkle:minimumSystemVersion", in: item) != app.minimumSystem {
        problems.append("Its entry doesn't ask for macOS \(app.minimumSystem).")
    }
    if text("description", in: item)?.isEmpty != false { problems.append("Its entry has no release notes.") }
    if !item.elements(forName: "sparkle:deltas").isEmpty { problems.append("Its entry has partial updates.") }

    let enclosures = item.elements(forName: "enclosure")
    let attribute = { (name: String) in enclosures.first?.attribute(forName: name)?.stringValue }
    if enclosures.count != 1 || attribute("url") != address {
        problems.append("Its entry's download isn't \(address).")
    }
    if attribute("length") != String(zip.count) { problems.append("Its entry gives the wrong size for the ZIP.") }
    let signature = attribute("sparkle:edSignature").flatMap { Data(base64Encoded: $0) }
    if signature.map({ isSigned(zip, with: $0, by: app.key) }) != true {
        problems.append("The ZIP's signature doesn't match the app's public key.")
    }

    if let earlier {
        let kept = Set(items.map(\.xmlString))
        let before = feedChannel(earlier)?.elements(forName: "item").map(\.xmlString)
        if before.map({ kept.isSuperset(of: $0) }) != true { problems.append("It drops or changes an earlier entry.") }
    }
    return problems
}

// MARK: What GitHub and the website have

/// Whether GitHub has this version's tag, or a release for it, drafts included.
func isOnGitHub(_ version: String) throws -> Bool {
    let tags = try gh(["api", "repos/\(repository)/git/matching-refs/tags/\(version)", "--jq", ".[].ref"])
    let releases = try gh(["api", "--paginate", "repos/\(repository)/releases", "--jq", ".[].tag_name"])
    return tags.contains("refs/tags/\(version)") || releases.contains(version)
}

/// The feed that installed copies read now, or nil before the first release.
func currentFeed(of app: PackagedApp) throws -> Data? {
    let published = try gh(["release", "list", "--repo", repository, "--exclude-drafts", "--limit", "1",
                            "--json", "tagName", "--jq", ".[].tagName"])
    return published.isEmpty ? nil : try download(app.feed)
}

/// Stops while a release hold is set, or when that can't be read. Without its two labels nobody could set one, so a
/// missing label stops it too.
func stopIfHeld() throws {
    for label in ["release", "hold"] { try gh(["api", "repos/\(repository)/labels/\(label)", "--jq", ".name"]) }
    let holds = try gh(["issue", "list", "--repo", repository, "--state", "open",
                        "--label", "release", "--label", "hold", "--json", "url", "--jq", ".[].url"])
    guard holds.isEmpty else { throw Stop("Releases are on hold: \(holds.joined(separator: ", "))") }
}

// MARK: The steps

/// Runs `work` with a new folder, and removes the folder afterward.
func withTemporaryFolder(_ work: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "Kite-publish-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try work(folder)
}

/// Makes the feed that offers this release, and puts it and its notes beside the ZIP once the feed passes every check.
func makeFeed(for files: ReleaseFiles, notes: URL, project: URL) throws {
    let app = try packagedApp(in: files)
    guard try !isOnGitHub(files.version) else { throw Stop("GitHub already has \(files.version).") }
    let notes = try contents(of: notes)
    let zip = try contents(of: files.zip)
    let earlier = try currentFeed(of: app)
    try withTemporaryFolder { work in
        // The tools of the Sparkle version that Kite pins. Resolving the packages downloads them.
        try run("/usr/bin/xcodebuild", ["-resolvePackageDependencies", "-project", path(project), "-scheme", "Kite",
                                        "-clonedSourcePackagesDirPath", path(work.appending(path: "Packages"))])
        let tool = work.appending(path: "Packages/artifacts/sparkle/Sparkle/bin/generate_appcast")

        // The tool gives every ZIP in its folder the same download address, so only this one goes in. It adds to a feed
        // that it finds there, and takes the notes from the file with the ZIP's name.
        let folder = work.appending(path: "Feed")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let feed = folder.appending(path: files.feed.lastPathComponent)
        try zip.write(to: folder.appending(path: files.zip.lastPathComponent))
        try notes.write(to: folder.appending(path: files.notes.lastPathComponent))
        try earlier?.write(to: feed)
        // Zero versions means that it keeps every earlier one.
        try run(path(tool), ["--account", identifier, "--embed-release-notes", "--maximum-versions", "0",
                             "--maximum-deltas", "0", "--download-url-prefix",
                             files.address.replacing(files.zip.lastPathComponent, with: ""), path(folder)])

        let made = try contents(of: feed)
        let found = problems(with: made, after: earlier, offering: app, zip: zip, at: files.address)
        guard found.isEmpty else { throw Stop("The new feed can't be used:\n\(found.joined(separator: "\n"))") }
        try notes.write(to: files.notes, options: .atomic)
        try made.write(to: files.feed, options: .atomic)
    }
    say("""
        Made and checked the feed for Kite \(app.version) (build \(app.build)): \(path(files.feed))
        Nothing was published. Ryan's approval comes next, for this version and the commit in \(path(files.commit)).
        """)
}

/// Publishes the release on GitHub. What can still be undone comes first: a draft, which the public can't see. Then
/// come the tag, which nobody can move or delete, and the release itself.
func publish(_ files: ReleaseFiles, commit: String) throws {
    let app = try packagedApp(in: files)
    let zip = try contents(of: files.zip)
    let found = problems(with: try contents(of: files.feed), after: try currentFeed(of: app), offering: app, zip: zip,
                         at: files.address)
    guard found.isEmpty else { throw Stop("The feed can't be used:\n\(found.joined(separator: "\n"))") }
    guard try contents(of: files.commit) == Data("\(commit)\n".utf8) else {
        throw Stop("Kite \(files.version) wasn't packaged from \(commit), the commit you gave as approved.")
    }
    let main = try gh(["api", "repos/\(repository)/compare/\(commit)...main", "--jq", ".status"])
    guard main == ["ahead"] || main == ["identical"] else { throw Stop("\(commit) isn't on main.") }
    guard try !isOnGitHub(files.version) else { throw Stop("GitHub already has \(files.version).") }

    // Named before each write, because a write that fails can still have changed something.
    var started: [String] = []
    do {
        try stopIfHeld()
        started.append("a draft release")
        try gh(["release", "create", files.version, path(files.zip), path(files.checksum), "--repo", repository,
                "--draft", "--target", commit, "--title", "Kite \(files.version)", "--notes-file", path(files.notes)])
        try withTemporaryFolder { copies in
            try gh(["release", "download", files.version, "--repo", repository, "--dir", path(copies)])
            for file in [files.zip, files.checksum] {
                guard try contents(of: copies.appending(path: file.lastPathComponent)) == contents(of: file) else {
                    throw Stop("GitHub's copy of \(file.lastPathComponent) differs.")
                }
            }
        }

        try stopIfHeld()
        started.append("the tag")
        let tag = try gh(["api", "repos/\(repository)/git/tags", "-f", "tag=\(files.version)",
                          "-f", "message=Kite \(files.version)", "-f", "object=\(commit)", "-f", "type=commit",
                          "--jq", ".sha"])
        try gh(["api", "repos/\(repository)/git/refs", "-f", "ref=refs/tags/\(files.version)",
                "-f", "sha=\(tag.joined())", "--jq", ".ref"])
        guard try gh(["api", "repos/\(repository)/commits/tags/\(files.version)", "--jq", ".sha"]) == [commit] else {
            throw Stop("The tag doesn't point to \(commit).")
        }

        try stopIfHeld()
        started.append("the published release")
        try gh(["release", "edit", files.version, "--repo", repository, "--draft=false", "--latest", "--verify-tag"])
        guard try download(files.address) == zip else { throw Stop("The ZIP at \(files.address) differs.") }
    } catch where !started.isEmpty {
        throw Stop("""
            \((error as? Stop)?.message ?? error.localizedDescription)
            Already started on GitHub for \(files.version): \(started.joined(separator: ", ")). See what's there, \
            leave it as it is, and report this.
            """)
    }
    say("""
        Published Kite \(app.version) (build \(app.build)) from \(commit): \
        https://github.com/\(repository)/releases/tag/\(files.version)
        Installed copies don't see it yet. That takes a change on the website that puts this exact file at \(app.feed):
        \(path(files.feed))
        """)
}

/// Stops unless installed copies get exactly the feed and the ZIP that were checked and approved.
func checkPublished(_ files: ReleaseFiles) throws {
    let app = try packagedApp(in: files)
    guard try download(app.feed) == contents(of: files.feed) else {
        throw Stop("The feed at \(app.feed) isn't \(path(files.feed)).")
    }
    guard try download(files.address) == contents(of: files.zip) else {
        throw Stop("The ZIP at \(files.address) isn't \(path(files.zip)).")
    }
    say("Installed copies are offered Kite \(app.version) (build \(app.build)), with the approved feed and ZIP.")
}

// MARK: The command line

enum Step {
    case feed(version: String, notes: String)
    case github(version: String, commit: String)
    case check(version: String)
}

/// The step that the command line asks for, or nil unless it's complete and has nothing else.
func step(from arguments: [String]) -> Step? {
    guard arguments.count >= 2 else { return nil }
    let version = arguments[1]
    let numbers = version.split(separator: ".", omittingEmptySubsequences: false)
    guard numbers.count == 3, numbers.allSatisfy({ number in
        !number.isEmpty && number.allSatisfy { $0.isASCII && $0.isNumber } && (number == "0" || !number.hasPrefix("0"))
    }) else { return nil }
    switch (arguments[0], arguments.count, arguments.dropFirst(2).first, arguments.last) {
    case ("feed", 4, "--notes"?, let notes?) where !notes.isEmpty && !notes.hasPrefix("-"):
        return .feed(version: version, notes: notes)
    case ("github", 4, "--commit"?, let commit?)
        where commit.count == 40 && commit.allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isUppercase }):
        return .github(version: version, commit: commit)
    case ("check", 2, _, _):
        return .check(version: version)
    default:
        return nil
    }
}

let usage = """
    Usage: ./Scripts/publish-release.swift feed VERSION --notes FILE
           ./Scripts/publish-release.swift github VERSION --commit APPROVED_COMMIT
           ./Scripts/publish-release.swift check VERSION
    """
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--help"] || arguments == ["-h"] {
    say(usage)
    exit(0)
}
guard let asked = step(from: arguments) else { fail(usage, status: 2) }

let root = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
    .deletingLastPathComponent().deletingLastPathComponent()
func files(of version: String) -> ReleaseFiles {
    ReleaseFiles(version: version, folder: root.appending(path: "dist/releases/Kite-\(version)-macOS-arm64"))
}
do {
    switch asked {
    case .feed(let version, let notes):
        try makeFeed(for: files(of: version), notes: URL(filePath: notes),
                     project: root.appending(path: "Kite.xcodeproj"))
    case .github(let version, let commit):
        try publish(files(of: version), commit: commit)
    case .check(let version):
        try checkPublished(files(of: version))
    }
} catch let stop as Stop {
    fail(stop.message)
} catch {
    fail(error.localizedDescription)
}
