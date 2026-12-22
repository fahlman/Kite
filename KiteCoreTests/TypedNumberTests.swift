import Foundation
import Testing
import KiteCore

/// What the check interval's field makes of what was typed.
@Suite struct TypedNumberTests {
    private let american = Locale(identifier: "en_US")

    @Test func aNumberIsReadAsTyped() {
        #expect(Int(typed: "600", locale: american) == 600)
        #expect(Int(typed: " 600 ", locale: american) == 600)
        #expect(Int(typed: "86400", locale: american) == 86400)
    }

    /// The field shows its number with the region's separators, so its own text must read back.
    @Test(arguments: ["en_US", "de_DE", "es_ES", "fr_FR", "it_IT", "ja_JP", "ko_KR", "nl_NL", "pt_BR", "ru_RU", "zh_Hans_CN", "zh_Hant_TW"])
    func whatTheFieldShowsReadsBack(_ region: String) {
        let locale = Locale(identifier: region)
        for seconds in [60, 300, 86400] {
            #expect(Int(typed: seconds.formatted(.number.locale(locale)), locale: locale) == seconds)
        }
    }

    @Test(arguments: ["", " ", "abc", "600 seconds"])
    func anythingElseIsNoNumber(_ text: String) {
        #expect(Int(typed: text, locale: american) == nil)
    }
}
