import AppKit
import Carbon.Help
import OSLog
import DDNSCore

/// Opens Aerostat Help at the page for a topic.
///
/// SwiftUI's `HelpLink(anchor:)` and `NSHelpManager` find a topic by its anchor, and an anchor
/// lookup finds nothing until macOS has indexed the book. macOS starts that when the book is
/// first registered, and it took about 20 seconds in fahlman/DDNS#11's runs, so a Help click
/// soon after the first launch reached no topic (Codex-12-F1 on fahlman/Kite#12). `AHGotoPage`,
/// from Carbon's Help framework, loads a page by its path in the book instead. Once SwiftUI or
/// AppKit can open a page by path, this file uses that.
@MainActor
enum AppHelp {
    /// The page each Help button opens, by its path in the book.
    enum Topic: String {
        case start = "index.html"
        case cloudflare = "cloudflare.html"
        case records = "records.html"
        case updates = "updates.html"
        case diagnostics = "diagnostics.html"
    }

    private static let logger = Logger(subsystem: AppIdentity.app, category: "Help")

    /// Registers the book with macOS, which lets Help find it by name and starts indexing it
    /// for search. SwiftUI can't register a book.
    static func register() {
        if !NSHelpManager.shared.registerBooks(in: .main) {
            logger.error("macOS didn't register Aerostat Help")
        }
    }

    /// Asks macOS to show the topic's page. macOS doesn't say whether the page appeared, so a
    /// refused request is only logged.
    static func open(_ topic: Topic) {
        let book = Bundle.main.object(forInfoDictionaryKey: "CFBundleHelpBookName") as? String
        let status = AHGotoPage(book.map { $0 as CFString }, topic.rawValue as CFString, nil)
        if status != OSStatus(noErr) {
            logger.error("Help didn't open \(topic.rawValue, privacy: .public): \(status)")
        }
    }
}
