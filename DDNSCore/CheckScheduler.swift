import Foundation

/// Decides when one process runs its checks, and whether each may run before
/// it's due.
///
/// The app and the helper each own one, so both follow the same rule: a network
/// change stays pending until a pass on the new network completes. A save, a
/// busy lock, a server cooldown, the other process's turn or a newer request can
/// delay that fresh check, but can't drop it (fahlman/Kite#18). Every check runs
/// in the one planned task, so a newer request replaces an older one, and only
/// the newest decides what comes next.
@MainActor
public final class CheckScheduler {
    /// What one check did.
    public enum Outcome: Sendable {
        /// This process asked its coordinator for a pass, with this result.
        case checked(PassResult)
        /// Another process runs the checks now; this one only refreshed what it shows.
        case delegated
    }
    /// Runs one check. `fresh` lets a scheduled check run before it's due. The
    /// scheduler cancels the check's task when a newer request replaces it; by
    /// then the check's result is out of date, so it shouldn't show it.
    public typealias Check = @MainActor (_ manual: Bool, _ fresh: Bool) async throws -> Outcome
    /// The host's wait before its next check, given what the last one did, or
    /// nil if it threw.
    public typealias Delay = @MainActor (_ outcome: Outcome?) -> TimeInterval

    /// The longest wait before a retry while a network change is pending, unless
    /// the server limits checks for longer.
    public static let pendingRetry: TimeInterval = 30

    /// A network change that no pass on the new network has completed for yet.
    public var changePending: Bool { pending != nil }
    /// The pending change, if any.
    private var pending: PendingChange?
    private struct PendingChange {
        /// Checks in a row that a server limit held back.
        var throttles = 0
    }
    private let check: Check
    private let delay: Delay
    private let cancelPass: @MainActor () async -> Void
    private let minimumDelay: TimeInterval
    private let sleep: @MainActor (TimeInterval) async throws -> Void
    private let now: @MainActor () -> Date
    private var planned: Task<Void, Never>?
    /// The newest request's number. Each request that replaces the plan takes
    /// the next one, so a check or an interruption that waited can tell whether
    /// a newer request came meanwhile, and leave what comes next to it.
    private var newest = 0

    /// - Parameters:
    ///   - cancelPass: stops this process's running pass, if any, and returns
    ///     once it has ended.
    ///   - minimumDelay: the shortest wait the host allows between a check and
    ///     the next one planned after it.
    ///   - sleep: waits before a planned check, throwing if cancelled. Tests
    ///     replace it and `now` to control time.
    public init(check: @escaping Check, delay: @escaping Delay,
                cancelPass: @escaping @MainActor () async -> Void,
                minimumDelay: TimeInterval = 1,
                sleep: @escaping @MainActor (TimeInterval) async throws -> Void = CheckScheduler.wait,
                now: @escaping @MainActor () -> Date = { Date() }) {
        self.check = check; self.delay = delay; self.cancelPass = cancelPass
        self.minimumDelay = minimumDelay; self.sleep = sleep; self.now = now
    }

    /// A cancellable wait with tolerance, so the system can coalesce timers.
    public nonisolated static func wait(_ seconds: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(seconds / 10, 2)))
    }

    /// Call from the network observer's callback. It only marks the change and
    /// plans a check: a check run inside the callback could still write the
    /// previous connection's address.
    public func networkChanged() async {
        if pending == nil { pending = PendingChange() }
        await interrupt(checkAfter: 1)
    }

    /// Stops the running check and its pass, then plans the next check, unless
    /// a newer request came while the pass was ending. That one, a stop
    /// included, decides what comes next.
    public func interrupt(checkAfter seconds: TimeInterval) async {
        let request = replace()
        await cancelPass()
        guard request == newest else { return }
        schedule(after: seconds)
    }

    /// Plans a check, replacing any planned or running one.
    public func schedule(after seconds: TimeInterval) {
        let request = replace()
        planned = Task { [weak self] in
            guard let sleep = self?.sleep else { return }
            do { try await sleep(seconds) } catch { return }
            await self?.run(manual: false, request: request)
        }
    }

    /// Runs a manual check now in place of any planned one, and waits for it.
    public func checkNow() async {
        let request = replace()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.run(manual: true, request: request)
        }
        planned = task
        await task.value
    }

    /// Cancels the planned check, or stops waiting for the running one, without
    /// planning another. A running pass goes on; `interrupt` stops that too.
    /// A pending network change stays pending.
    public func stop() {
        replace()
    }

    /// Cancels the planned or running check, and numbers the request that
    /// replaces it.
    @discardableResult private func replace() -> Int {
        planned?.cancel(); planned = nil
        newest += 1
        return newest
    }

    private func run(manual: Bool, request: Int) async {
        // A newer request cancelled this check's task, but its wait may have
        // ended first, or it may not have started yet. Either way it starts
        // nothing, so no check begins after a stop or a pass's cancellation.
        guard request == newest else { return }
        let outcome: Outcome?
        do { outcome = try await check(manual, changePending) } catch { outcome = nil }
        // A newer request replaced this check while it ran, and it plans what
        // comes next. A network change heard while this check ran came with such
        // a request; one heard later marks itself pending again. So settling
        // below loses nothing.
        guard request == newest else { return }
        let ordinary = delay(outcome)
        let next = changePending ? pendingWait(after: outcome, ordinary: ordinary) : ordinary
        schedule(after: max(minimumDelay, next))
    }

    /// The wait before the next check while a network change is pending. Only a
    /// pass on the new network that completed settles the change; until then,
    /// each check here is fresh.
    private func pendingWait(after outcome: Outcome?, ordinary: TimeInterval) -> TimeInterval {
        let throttles = pending?.throttles ?? 0
        pending?.throttles = 0
        switch outcome {
        case .checked(.completed)?:
            pending = nil
            return ordinary
        case .checked(.throttled(_, let until))?:
            // The first retry comes as soon as the server allows. Each limit in a
            // row after that doubles the wait, up to the host's own, so short
            // limits can't make a loop. No retry comes before the server allows.
            pending?.throttles = throttles + 1
            let backoff = throttles == 0 ? 0 : min(ordinary, Self.pendingRetry * pow(2, Double(throttles - 1)))
            return max(until.timeIntervalSince(now()), backoff)
        case .checked(.skipped)?, .delegated?:
            // No pass ran here: the other process has the checks, or a credential
            // block held this one back. Waiting as long as the host says keeps
            // either from being polled. The other process watches the network
            // itself; if checks come back to this one, its first is fresh.
            return ordinary
        case .checked(.interrupted)?, nil:
            // The pass stopped, or the check failed, before a pass completed on
            // the new network.
            return min(ordinary, Self.pendingRetry)
        }
    }
}
