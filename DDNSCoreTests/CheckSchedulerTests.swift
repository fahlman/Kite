import Foundation
import Testing
@testable import DDNSCore

/// The scheduling rules the app and the helper share, with the clock and the
/// pass replaced, so each test decides when a planned check starts and how it
/// ends. Each case is one of the paths in fahlman/Kite#18 that lost a network
/// change.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct CheckSchedulerTests {
    /// App path 1: a change heard during a save is checked fresh once the save
    /// ends, even if the save failed and the configuration didn't change.
    @Test func changeDuringSaveIsCheckedFreshAfterIt() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        scheduler.stop()  // The save starts.
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        // The check comes during the save, which holds the lock.
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        harness.finishCheck(.failure(DDNSError.busy))
        #expect(await harness.next() == .waiting(CheckScheduler.pendingRetry))
        scheduler.schedule(after: 1)  // The save ends.
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        harness.finishCheck(.success(.checked(UpdateStatus())))
        #expect(await harness.next() == .waiting(SchedulerHarness.ordinaryDelay))
        #expect(!scheduler.changePending)
    }

    /// Helper path: the app's cancel before a save keeps its five seconds and
    /// keeps the change pending, so a failed save, which sends no reload,
    /// can't turn the change's check into an ordinary one.
    @Test func helperCancelKeepsTheChangePending() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        await scheduler.interrupt(checkAfter: 5)
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(5))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
    }

    enum Failure: CaseIterable, Sendable { case thrown, passCancelled }

    /// App path 2 and the helper's: a fresh check that fails, or whose pass was
    /// cancelled under it, keeps the change pending and retries soon.
    @Test(arguments: Failure.allCases)
    func failedFreshCheckRetriesFresh(_ failure: Failure) async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        switch failure {
        case .thrown: harness.finishCheck(.failure(DDNSError.timeout))
        case .passCancelled:
            var stopped = UpdateStatus(); stopped.summary = .stopped(.cancelled)
            harness.finishCheck(.success(.checked(stopped)))
        }
        #expect(await harness.next() == .waiting(CheckScheduler.pendingRetry))
        #expect(scheduler.changePending)
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        harness.finishCheck(.success(.checked(UpdateStatus())))
        #expect(await harness.next() == .waiting(SchedulerHarness.ordinaryDelay))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: false))
    }

    /// With no change pending, a failed check waits as long as its host says.
    @Test func failedOrdinaryCheckUsesTheHostDelay() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        scheduler.schedule(after: 1)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: false))
        harness.finishCheck(.failure(DDNSError.busy))
        #expect(await harness.next() == .waiting(SchedulerHarness.failureDelay))
    }

    enum Request: CaseIterable, Sendable { case networkChange, helperCancel, helperReload }

    /// App path 3 and the helper's: when a newer request cancels a running
    /// check, the request plans what comes next. The cancelled check's late
    /// result plans nothing, so it can't replace the fresh check or shorten the
    /// helper's five seconds.
    @Test(arguments: Request.allCases)
    func cancelledCheckDoesNotReplaceTheNewerPlan(_ request: Request) async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        scheduler.schedule(after: 1)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: false))
        let wait: TimeInterval
        switch request {
        case .networkChange: await scheduler.networkChanged(); wait = 1
        case .helperCancel: await scheduler.interrupt(checkAfter: 5); wait = 5
        case .helperReload: await scheduler.interrupt(checkAfter: 1); wait = 1
        }
        #expect(await harness.next() == .cancelledPass)
        // Had the cancelled check planned anything, an extra wait would come
        // before the check: ahead of this one, or replacing it after it.
        #expect(await harness.next() == .waiting(wait))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: request == .networkChange))
    }

    /// App path 4 and the helper's manual check: a newer check replaces the
    /// running one rather than being dropped, and only the newer one's result
    /// decides what comes next.
    @Test func manualCheckReplacesTheRunningOne() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        let manual = Task { await scheduler.checkNow() }
        #expect(await harness.next() == .checking(manual: true, fresh: true))
        // The manual check fails, so the change stays pending.
        harness.finishCheck(.failure(DDNSError.busy), newest: true)
        await manual.value
        #expect(await harness.next() == .waiting(CheckScheduler.pendingRetry))
        // The replaced check's result comes last. Had it settled the change or
        // planned a check, the retry would be an ordinary check or come later.
        harness.finishCheck(.success(.checked(UpdateStatus())))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        harness.finishCheck(.failure(DDNSError.busy))
        #expect(await harness.next() == .waiting(CheckScheduler.pendingRetry))
        #expect(scheduler.changePending)
    }

    /// A server cooldown keeps the change pending, and its check comes when the
    /// cooldown ends rather than at the next due date.
    @Test func cooldownKeepsTheChangePendingUntilItEnds() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        var limited = UpdateStatus(); limited.cooldownUntil = Date().addingTimeInterval(600)
        harness.finishCheck(.success(.checked(limited)))
        guard case .waiting(let seconds) = await harness.next() else {
            Issue.record("Expected the scheduler to wait for the cooldown"); return
        }
        #expect((590...600).contains(seconds))
        #expect(scheduler.changePending)
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
    }

    /// A cooldown that ended before the check started doesn't hold the change.
    @Test func endedCooldownSettlesTheChange() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        var ended = UpdateStatus(); ended.cooldownUntil = Date().addingTimeInterval(-60)
        harness.finishCheck(.success(.checked(ended)))
        #expect(await harness.next() == .waiting(SchedulerHarness.ordinaryDelay))
        #expect(!scheduler.changePending)
    }

    /// While the helper runs the checks, the app's change stays pending, so the
    /// app's first check of its own after that is fresh.
    @Test func delegatedCheckLeavesTheChangePending() async {
        let harness = SchedulerHarness(), scheduler = harness.makeScheduler()
        defer { harness.close(scheduler) }
        await scheduler.networkChanged()
        #expect(await harness.next() == .cancelledPass)
        #expect(await harness.next() == .waiting(1))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
        harness.finishCheck(.success(.delegated))
        #expect(await harness.next() == .waiting(SchedulerHarness.ordinaryDelay))
        harness.fire()
        #expect(await harness.next() == .checking(manual: false, fresh: true))
    }
}

/// Stands in for the clock and the pass. Each planned wait and each check
/// suspends until the test fires the wait or finishes the check, and every
/// step is recorded in order, so a test waits for the step that proves the
/// scheduler acted, never for a set time.
@MainActor
final class SchedulerHarness {
    enum Event: Equatable { case waiting(TimeInterval), checking(manual: Bool, fresh: Bool), cancelledPass }
    /// The host's waits: after a finished check, and after a failed one.
    static let ordinaryDelay: TimeInterval = 300, failureDelay: TimeInterval = 45

    private var events: [Event] = []
    private var listener: CheckedContinuation<Event, Never>?
    private var timer: AsyncStream<Void>.Continuation?
    private var checks: [CheckedContinuation<Result<CheckScheduler.Outcome, any Error>, Never>] = []

    func makeScheduler() -> CheckScheduler {
        CheckScheduler(
            check: { manual, fresh in try await self.check(manual: manual, fresh: fresh) },
            delay: { outcome in outcome == nil ? Self.failureDelay : Self.ordinaryDelay },
            cancelPass: { self.cancelPass() },
            sleep: { seconds in try await self.wait(seconds) })
    }

    /// The next recorded step, waiting for it if needed.
    func next() async -> Event {
        if !events.isEmpty { return events.removeFirst() }
        return await withCheckedContinuation { listener = $0 }
    }
    /// Ends the current planned wait, so its check starts.
    func fire() {
        timer?.yield(); timer = nil
    }
    /// Ends the oldest running check, or the newest, with this result.
    func finishCheck(_ result: Result<CheckScheduler.Outcome, any Error>, newest: Bool = false) {
        (newest ? checks.removeLast() : checks.removeFirst()).resume(returning: result)
    }
    /// Ends whatever the test left running, so no task outlives it.
    func close(_ scheduler: CheckScheduler) {
        scheduler.stop()
        for check in checks { check.resume(returning: .failure(CancellationError())) }
        checks = []
    }

    private func record(_ event: Event) {
        if let listener { self.listener = nil; listener.resume(returning: event) } else { events.append(event) }
    }
    private func wait(_ seconds: TimeInterval) async throws {
        // A real sleep throws at once in a cancelled task, before waiting.
        try Task.checkCancellation()
        let (fired, timer) = AsyncStream.makeStream(of: Void.self)
        self.timer = timer
        record(.waiting(seconds))
        for await _ in fired { return }
        throw CancellationError()
    }
    /// Like `UpdateCoordinator.check`, this ignores the caller's cancellation;
    /// only a cancelled pass ends it early.
    private func check(manual: Bool, fresh: Bool) async throws -> CheckScheduler.Outcome {
        record(.checking(manual: manual, fresh: fresh))
        return try await withCheckedContinuation { checks.append($0) }.get()
    }
    /// Like `UpdateCoordinator.cancel`: each running pass ends stopped as cancelled.
    private func cancelPass() {
        record(.cancelledPass)
        var stopped = UpdateStatus(); stopped.summary = .stopped(.cancelled)
        for check in checks { check.resume(returning: .success(.checked(stopped))) }
        checks = []
    }
}
