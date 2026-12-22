import Foundation

extension Int {
    /// The whole number someone typed, written the way their region writes numbers, or `nil` if the
    /// text is anything else. A text field bound to a number hands over what was typed only after
    /// Return or Tab, so a field whose window can be saved with Command-S holds text and asks here.
    public init?(typed text: String, locale: Locale = .autoupdatingCurrent) {
        // Where a narrow space separates thousands, people type an ordinary one.
        let text = text.filter { !$0.isWhitespace }
        // The parser drops decimals, so where a point starts them, "86.400" would become 86.
        guard !text.contains(locale.decimalSeparator ?? "."),
              let match = text.wholeMatch(of: .localizedInteger(locale: locale)) else { return nil }
        self = match.output
    }
}
