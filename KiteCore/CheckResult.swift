import Foundation
import KiteEngine

/// What Kite may still say about a saved result as time passes.
extension UpdateStatus {
    /// Whether every enabled record of these settings has an outcome. During a check the engine
    /// saves the records it has finished so far, under a new run ID and beside the earlier check's
    /// summary, so until then the check hasn't ended.
    private func isWholeCheck(of configuration: Configuration) -> Bool {
        configurationRevision == configuration.revision
            && outcomes.count >= configuration.records.count(where: \.enabled)
    }

    /// Whether this is the result of a whole check of these settings that wasn't there in `earlier`.
    /// The check may have been part way through then: the helper answers a request for a check
    /// that joins the one it's running with that check's run ID.
    public func isFinishedCheck(after earlier: UpdateStatus?, of configuration: Configuration) -> Bool {
        guard runID != nil, isWholeCheck(of: configuration) else { return false }
        return runID != earlier?.runID || earlier?.isWholeCheck(of: configuration) == false
    }

    /// Whether a check of these settings hasn't ended yet, and nothing holds it back, so it's
    /// running or about to.
    public func awaitsCheck(of configuration: Configuration, now: Date = Date()) -> Bool {
        !isWholeCheck(of: configuration) && holdReason(for: configuration, now: now) == nil
    }

    /// Whether the result may no longer describe the records, so Kite doesn't show it as the state
    /// now: nothing was checked yet, it was a check of other settings, one is part way through, or
    /// the next is overdue.
    public func isHistorical(for configuration: Configuration, now: Date = Date()) -> Bool {
        guard let lastCheck, isWholeCheck(of: configuration) else { return true }
        return now.timeIntervalSince(lastCheck) > Double(configuration.updateIntervalSeconds + 60)
    }

    /// Why Kite isn't checking by itself, if it isn't. This stays true however old the result is,
    /// because no newer one is coming until the person changes the token or settings, or until a
    /// service's wait ends.
    public func holdReason(for configuration: Configuration, now: Date = Date()) -> DDNSError? {
        // First, because only the person can end this one.
        if blockedRevision == configuration.revision, case .stopped(let reason) = summary { return reason }
        if let cooldownUntil, cooldownUntil > now { return .rateLimited(cooldownUntil) }
        return nil
    }
}
