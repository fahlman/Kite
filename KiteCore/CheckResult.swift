import Foundation
import KiteEngine

/// What Kite may still say about a saved result as time passes.
extension UpdateStatus {
    /// Whether this is the result of a check of these settings that hadn't ended in `earlier`. The
    /// engine changes the run ID only when a check ends, so one that was already running counts.
    public func isFinishedCheck(after earlier: UpdateStatus?, of configuration: Configuration) -> Bool {
        runID != nil && runID != earlier?.runID && configurationRevision == configuration.revision
    }

    /// Whether no check of these settings has ended yet, and nothing holds it back, so it's
    /// running or about to.
    public func awaitsCheck(of configuration: Configuration, now: Date = Date()) -> Bool {
        configurationRevision != configuration.revision && holdReason(for: configuration, now: now) == nil
    }

    /// Whether the result may no longer describe the records, so Kite doesn't show it as the state
    /// now: nothing was checked yet, it was a check of other settings, or the next is overdue.
    public func isHistorical(for configuration: Configuration, now: Date = Date()) -> Bool {
        guard let lastCheck, configurationRevision == configuration.revision else { return true }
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
