import AppKit
import Carbon.Help
import OSLog
import KiteCore

/// Opens Kite Help at a page.
///
/// SwiftUI's `HelpLink(anchor:)` and `NSHelpManager` find a topic by its anchor, and an anchor
/// lookup finds nothing until macOS has indexed the book. macOS starts that when the book is
/// first registered, and it took about 20 seconds in fahlman/Kite#11's runs, so a Help click
/// soon after the first launch reached no topic (Codex-12-F1 on fahlman/Kite#12). `AHGotoPage`,
/// from Carbon's Help framework, loads a page by its path in the book instead. Once SwiftUI or
/// AppKit can open a page by path, this file uses that.
@MainActor
enum AppHelp {
    private static let logger = Logger(subsystem: AppIdentity.app, category: "Help")

    /// Registers the book with macOS, which lets Help find it by name and starts indexing it
    /// for search. SwiftUI can't register a book.
    static func register() {
        if !NSHelpManager.shared.registerBooks(in: .main) {
            logger.error("macOS didn't register Kite Help")
        }
    }

    /// Asks macOS to show the page. macOS doesn't say whether it appeared, so a refused request
    /// is only logged.
    static func open(_ page: HelpPage) {
        let book = Bundle.main.object(forInfoDictionaryKey: "CFBundleHelpBookName") as? String
        let status = AHGotoPage(book.map { $0 as CFString }, page.rawValue as CFString, nil)
        if status != OSStatus(noErr) {
            logger.error("Help didn't open \(page.rawValue, privacy: .public): \(status)")
        }
    }
}
