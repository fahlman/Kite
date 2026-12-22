import Foundation
import KiteEngine

/// What the Updates tab holds until Save Changes: only the settings that tab edits. A record or a token
/// saved on another tab meanwhile isn't one of them, and saving these keeps it.
public struct UpdateEdits: Equatable {
    /// The check interval as typed. Save Changes reads it, so Command-S saves it without Return or Tab.
    public var interval: String
    public var backgroundUpdatesRequested: Bool
    public var restrictsNetwork: Bool
    /// The network Kite may update on. It stays here if someone looks at the other choice and comes back.
    public var network: NetworkBinding?
    public var dryRun: Bool

    public init(_ settings: Configuration) {
        interval = settings.updateIntervalSeconds.formatted()
        backgroundUpdatesRequested = settings.backgroundUpdatesRequested
        if case .designated(let binding) = settings.networkPolicy { network = binding }
        restrictsNetwork = network != nil
        dryRun = settings.dryRun
    }

    /// `settings` with these edits in them, or `nil` if they need a network and none was chosen.
    public func applied(to settings: Configuration) -> Configuration? {
        var result = settings
        // Anything but a number counts as 0, which the save refuses, naming the limits.
        result.updateIntervalSeconds = Int(typed: interval) ?? 0
        result.backgroundUpdatesRequested = backgroundUpdatesRequested
        result.dryRun = dryRun
        guard restrictsNetwork else { result.networkPolicy = .followCurrent; return result }
        guard let network else { return nil }
        result.networkPolicy = .designated(network)
        return result
    }
}
