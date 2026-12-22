import AppKit
import OSLog
import KiteCore

/// Brings Kite in front of the other apps.
///
/// SwiftUI has no action that brings an app forward, and a window that an app with no Dock
/// icon opens stays behind the app in front: on 2026-12-08 Ryan saw Settings opened from the
/// panel do this on macOS 27.2.1 (fahlman/Kite#7), as SwiftGuard's windows had. Asking macOS
/// to open Kite's own bundle, as a click on it in Finder does, brings the running app
/// forward; SwiftGuard uses the same call. Once SwiftUI can bring an app forward, this file goes.
enum OwnBundle {
    private static let logger = Logger(subsystem: AppIdentity.app, category: "OwnBundle")
    @MainActor private static var lastRequest: ContinuousClock.Instant?

    /// Whether Kite itself asked in the last two seconds. macOS reports that request to the app the
    /// same way as a click on its Dock icon, and says nothing about who asked.
    @MainActor static var justAsked: Bool {
        lastRequest.map { $0.duration(to: .now) < .seconds(2) } ?? false
    }

    /// Asks macOS to open Kite, which brings the running app in front of the others. If
    /// macOS can't, the window stays where it opened and nothing else changes, so the failure
    /// is only logged.
    static func comeForward() async {
        await MainActor.run { lastRequest = .now }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let failure: (any Error)? = await withCheckedContinuation { continuation in
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
                continuation.resume(returning: error)
            }
        }
        if let failure = failure as NSError? {
            logger.error("Not brought forward: error \(failure.domain, privacy: .public) \(failure.code)")
        }
    }
}
