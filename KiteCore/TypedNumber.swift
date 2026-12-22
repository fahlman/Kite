import Foundation

extension Int {
    /// The whole number someone typed, written the way their region writes numbers, or `nil` if the
    /// text is anything else. A text field bound to a number hands over what was typed only after
    /// Return or Tab, so a field whose window can be saved with Command-S holds text and asks here.
    public init?(typed text: String, locale: Locale = .autoupdatingCurrent) {
        let text = text.filter { !$0.isWhitespace }
        // The parser drops decimals, so where a point starts them, "86.400" would become 86. A number
        // counts only if it holds every digit typed. Looking for the decimal separator isn't enough:
        // the locale can name another one than the parser uses, and the parser takes look-alikes.
        let digits = text.compactMap(\.wholeNumberValue).map(String.init).joined()
        guard let match = text.wholeMatch(of: .localizedInteger(locale: locale)), Int(digits) == match.output else { return nil }
        self = match.output
    }
}
