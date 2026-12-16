#!/usr/bin/env -S xcrun swift -swift-version 6
// Builds the Debug app into this checkout's .build/DerivedData, stops this
// checkout's running copy first, and opens the new build. Another checkout may
// have its own copy running; it is left alone.
//
// Usage: ./script/build_and_run.swift [--verify | --debug | --logs | --telemetry]
//   (no option)  build and open the app.
//   --verify     also check that the opened app is still running 5 seconds later.
//   --debug      build, then run the app under lldb instead of opening it.
//   --logs       open the app, then stream its process's log messages.
//   --telemetry  open the app, then stream the com.fahlsing.DDNS subsystem's messages.
import AppKit

func fail(_ message: String, status: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

/// Runs a tool with this process's standard input, output and error, and returns its exit status.
func run(_ tool: String, _ arguments: [String], in directory: URL) -> Int32 {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    process.currentDirectoryURL = directory
    do { try process.run() } catch { fail("Could not start \(tool): \(error.localizedDescription)") }
    process.waitUntilExit()
    return process.terminationStatus
}

/// Asks the kernel directly, because a script runs no run loop to refresh `NSRunningApplication`.
func isRunning(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

/// Waits until `pid` has ended or 5 seconds have passed.
func watch(_ pid: pid_t) async throws {
    let deadline = ContinuousClock.now + .seconds(5)
    while isRunning(pid), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
}

let modes = ["--verify", "--debug", "--logs", "--telemetry"]
let options = Array(CommandLine.arguments.dropFirst())
guard options.count <= 1, options.allSatisfy(modes.contains) else {
    fail("Usage: ./script/build_and_run.swift [--verify | --debug | --logs | --telemetry]", status: 2)
}
let mode = options.first

let script = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
let root = script.deletingLastPathComponent().deletingLastPathComponent()
let app = root.appending(path: ".build/DerivedData/Build/Products/Debug/Aerostat.app")
let executable = app.appending(path: "Contents/MacOS/Aerostat").standardizedFileURL

// Stop only this checkout's copy, and wait for it to end so the new build is the one that runs.
let ownCopies = NSRunningApplication.runningApplications(withBundleIdentifier: "com.fahlsing.DDNS")
    .filter { $0.executableURL?.standardizedFileURL == executable }
for copy in ownCopies {
    let pid = copy.processIdentifier
    kill(pid, SIGTERM)
    try await watch(pid)
    if isRunning(pid) { fail("This checkout's Aerostat (process \(pid)) did not quit.") }
}

let built = run("/usr/bin/xcodebuild", ["-project", "DDNS.xcodeproj", "-scheme", "DDNS",
                                       "-configuration", "Debug", "-destination", "platform=macOS,arch=arm64",
                                       "-derivedDataPath", ".build/DerivedData", "-allowProvisioningUpdates", "build"],
                in: root)
guard built == 0 else { exit(built) }

if mode == "--debug" { exit(run("/usr/bin/lldb", ["--", executable.path], in: root)) }

// Always a new instance, so a copy running from another checkout is not activated instead.
let configuration = NSWorkspace.OpenConfiguration()
configuration.createsNewApplicationInstance = true
let opened: NSRunningApplication
do { opened = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration) }
catch { fail("Could not open \(app.path): \(error.localizedDescription)") }

switch mode {
case "--verify":
    let pid = opened.processIdentifier
    try await watch(pid)
    if !isRunning(pid) { fail("Aerostat did not remain running.") }
case "--logs":
    exit(run("/usr/bin/log", ["stream", "--info", "--predicate", "process == \"Aerostat\""], in: root))
case "--telemetry":
    exit(run("/usr/bin/log", ["stream", "--info", "--predicate", "subsystem == \"com.fahlsing.DDNS\""], in: root))
default:
    break
}
