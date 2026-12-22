import Foundation

extension Int {
    /// The whole number someone typed, written the way their region writes numbers, or `nil` if the
    /// text is anything else. A text field bound to a number hands over what was typed only after
    /// Return or Tab, so a field whose window can be saved with Command-S holds text and asks here.
    public init?(typed text: String, locale: Locale = .autoupdatingCurrent) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = text.wholeMatch(of: .localizedInteger(locale: locale)) else { return nil }
        self = match.output
    }
}
