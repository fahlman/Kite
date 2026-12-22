import AppKit
import KiteCore
import KiteEngine
import Testing

/// How sleep, wake and network changes reach the checks, in the app and the helper alike. It uses
/// the real network observer, and a notification center of its own in place of the workspace's.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct CheckTriggersTests {
    private struct Check: Sendable {
        /// It may run before it's due, because something changed.
        var fresh: Bool
        /// The observer refused it the network, because the Mac is asleep.
        var refused: Bool
    }

    @Test func checksStayOffTheNetworkDuringSleepAndStartFreshAfterIt() async {
        let network = NetworkObserver(), workspace = NotificationCenter()
        let (checks, seen) = AsyncStream.makeStream(of: Check.self)
        let scheduler = CheckScheduler(
            check: { _, fresh in
                var refused = false
                // Every pass asks this before it uses the network.
                do { _ = try await network.context(policy: .followCurrent, types: [.A]) }
                catch { refused = error as? DDNSError == .paused(.sleeping) }
                seen.yield(Check(fresh: fresh, refused: refused))
                return .checked(.completed(UpdateStatus(), configuration: Configuration()))
            },
            delay: { _ in 3600 }, cancelPass: {},
            // A check planned after a change starts at once, and one planned after a check never does.
            sleep: { seconds in if seconds > 60 { try await Task.sleep(for: .seconds(seconds)) } })
        let triggers = CheckTriggers(network: network, scheduler: scheduler, workspace: workspace)
        defer { scheduler.stop() }
        await triggers.start()

        // The observer reports the connection it finds first as a change.
        var results = checks.makeAsyncIterator()
        var check = await results.next(isolation: #isolation)
        while check?.fresh == false { check = await results.next(isolation: #isolation) }
        #expect(check?.refused == false)

        workspace.post(name: NSWorkspace.willSleepNotification, object: NSWorkspace.shared)
        while check?.refused == false { check = await results.next(isolation: #isolation) }
        #expect(check?.fresh == true)

        // Until the Mac wakes, the observer refuses every check, so the next allowed one comes after.
        workspace.post(name: NSWorkspace.didWakeNotification, object: NSWorkspace.shared)
        while check?.refused == true { check = await results.next(isolation: #isolation) }
        #expect(check?.fresh == true)
    }
}
