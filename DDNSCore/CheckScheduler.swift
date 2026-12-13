import Foundation

/// Decides when one process runs its checks, and whether each may run before
/// it's due.
///
/// The app and the helper each own one, so both follow the same rule: a network
/// change stays pending until a check on the new network finishes. A save, a
/// busy lock, a server cooldown or a newer request can delay that fresh check,
/// but can't drop it (fahlman/Kite#18). Every check runs in the one planned
/// task, so a newer request replaces an older one, and only the newest decides
/// what comes next.
@MainActor
public final class CheckScheduler {
    /// What one check did.
    public enum Outcome: Sendable {
        /// A check ran in this process and left this status.
        case checked(UpdateStatus)
        /// Another process runs the checks now; this one only refreshed what it shows.
        case delegated
    }
    /// Runs one check. `fresh` lets a scheduled check run before it's due.
    public typealias Check = @MainActor (_ manual: Bool, _ fresh: Bool) async throws -> Outcome
    /// The host's wait before its next check, given what the last one did, or
    /// nil if it threw.
    public typealias Delay = @MainActor (_ outcome: Outcome?) -> TimeInterval

    /// The longest wait before a retry while a network change is pending.
    public static let pendingRetry: TimeInterval = 30

    /// A network change that no check on the new network has finished for yet.
    public private(set) var changePending = false
    private let check: Check
    private let delay: Delay
    private let cancelPass: @MainActor () async -> Void
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private var planned: Task<Void, Never>?

    /// - Parameters:
    ///   - cancelPass: stops this process's running pass, if any, and returns
    ///     once it has ended.
    ///   - sleep: waits before a planned check, throwing if cancelled. Tests
    ///     replace it to control time.
    public init(check: @escaping Check, delay: @escaping Delay,
                cancelPass: @escaping @MainActor () async -> Void,
                sleep: @escaping @Sendable (TimeInterval) async throws -> Void = CheckScheduler.wait) {
        self.check = check; self.delay = delay; self.cancelPass = cancelPass; self.sleep = sleep
    }

    /// A cancellable wait with tolerance, so the system can coalesce timers.
    public nonisolated static func wait(_ seconds: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(seconds / 10, 2)))
    }

    /// Call from the network observer's callback. It only marks the change and
    /// plans a check: a check run inside the callback could still write the
    /// previous connection's address.
    public func networkChanged() async {
        changePending = true
        await interrupt(checkAfter: 1)
    }

    /// Stops the running check and its pass, then plans the next check.
    public func interrupt(checkAfter seconds: TimeInterval) async {
        stop()
        await cancelPass()
        schedule(after: seconds)
    }

    /// Plans a check, replacing any planned or running one.
    public func schedule(after seconds: TimeInterval) {
        planned?.cancel()
        planned = Task { [weak self, sleep = self.sleep] in
            do { try await sleep(seconds) } catch { return }
            await self?.run(manual: false)
        }
    }

    /// Runs a manual check now in place of any planned one, and waits for it.
    public func checkNow() async {
        planned?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.run(manual: true)
        }
        planned = task
        await task.value
    }

    /// Cancels the planned check, or stops waiting for the running one, without
    /// planning another. A running pass goes on; `interrupt` stops that too.
    /// A pending network change stays pending.
    public func stop() {
        planned?.cancel(); planned = nil
    }

    private func run(manual: Bool) async {
        let fresh = changePending, asked = Date()
        let outcome: Outcome?
        do { outcome = try await check(manual, fresh) } catch { outcome = nil }
        // A newer request replaced this check and plans what comes next. A
        // network change heard while this check ran came with such a request; one
        // heard later marks itself pending again. So settling below loses nothing.
        guard !Task.isCancelled else { return }
        var next = delay(outcome)
        if changePending {
            switch outcome {
            case .checked(let status)?:
                if let until = status.cooldownUntil, until > asked {
                    // A server cooldown held this check back or stopped it. The
                    // change stays pending, and its check comes when the cooldown ends.
                    next = max(1, until.timeIntervalSinceNow)
                } else if status.summary == .stopped(.cancelled) {
                    // The pass was cancelled under this check, so nothing was checked.
                    next = min(next, Self.pendingRetry)
                } else {
                    changePending = false
                }
            case .delegated?:
                // The other process watches the network itself. If checks come
                // back to this process, its first one is fresh.
                break
            case nil:
                next = min(next, Self.pendingRetry)
            }
        }
        schedule(after: next)
    }
}
