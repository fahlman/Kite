/// The page of Kite Help that each Help button opens, by its file name in the book. It's here so
/// that a test can check that the book has them: macOS says nothing when a page is missing.
public enum HelpPage: String, CaseIterable, Sendable {
    case start = "index.html"
    case cloudflare = "cloudflare.html"
    case records = "records.html"
    case updates = "updates.html"
    case diagnostics = "diagnostics.html"
}
