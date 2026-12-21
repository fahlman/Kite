#!/usr/bin/env -S xcrun swift -swift-version 6
// Runs Scripts/build-and-run.swift with the same arguments, input, output and exit status. Only Codex's
// Run action still uses this path: its .codex/environments/environment.toml is generated, not edited here.
import Foundation

let here = URL(filePath: #filePath, relativeTo: .currentDirectory()).standardizedFileURL
let script = here.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Scripts/build-and-run.swift")
let arguments = [script.path] + CommandLine.arguments.dropFirst()
// execv replaces this process, so it returns only if the script couldn't start.
execv(script.path, arguments.map { strdup($0) } + [nil])
FileHandle.standardError.write(Data("Could not start \(script.path): \(String(cString: strerror(errno)))\n".utf8))
exit(1)
