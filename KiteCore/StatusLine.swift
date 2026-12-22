import Foundation
import KiteEngine

/// What Kite's one-line status says. Several of these can be true at once, so the first that
/// applies counts: what's happening now, what stops Kite, and only then the last result.
public enum StatusLine: Equatable, Sendable {
    /// A check or a token test is running.
    case checking
    /// Kite can't read its settings, a check couldn't run, or the helper doesn't answer.
    case problem(LocalizedStringResource)
    /// No record is saved yet.
    case needsRecord
    /// A record is saved, but no token to check it with.
    case needsToken
    /// Kite doesn't check by itself until this ends (fahlman/Kite#33).
    case held(DDNSError)
    /// The last result may be out of date, and a check is due.
    case waiting
    /// The last result still stands.
    case result

    /// - Parameters:
    ///   - needsSetup: whether no token or no record is saved yet.
    ///   - helperIsSilent: whether the helper runs the checks and hasn't said how they went.
    public init(isChecking: Bool, problem: LocalizedStringResource?, needsSetup: Bool, helperIsSilent: Bool,
                status: UpdateStatus, configuration: Configuration, now: Date = Date()) {
        if isChecking { self = .checking }
        else if let problem { self = .problem(problem) }
        else if needsSetup { self = configuration.records.isEmpty ? .needsRecord : .needsToken }
        // Before "waiting", because no check is coming until this ends.
        else if let reason = status.holdReason(for: configuration, now: now) { self = .held(reason) }
        else if helperIsSilent || status.isHistorical(for: configuration, now: now) { self = .waiting }
        else { self = .result }
    }
}
