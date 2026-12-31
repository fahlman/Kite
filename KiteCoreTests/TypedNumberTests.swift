import Foundation
import Testing
import KiteCore

/// What the check interval's field makes of what was typed.
@Suite struct TypedNumberTests {
    @Test(arguments: [("600", "en_US", 600), (" 600 ", "en_US", 600), ("86400", "en_US", 86400), ("86400", "de_DE", 86400), ("86 400", "fr_FR", 86400), ("８６４００", "ja_JP", 86400)])
    func aNumberIsReadAsTyped(_ text: String, _ region: String, _ number: Int) {
        #expect(Int(typed: text, locale: Locale(identifier: region)) == number)
    }

    /// The field shows its number with the region's separators, so its own text must read back.
    @Test(arguments: [
        "en_US", "de_DE", "es_ES", "fr_FR", "it_IT", "ja_JP", "ko_KR", "nl_NL", "pt_BR", "ru_RU", "zh_Hans_CN", "zh_Hant_TW",
        "de_AT", "de_CH", "en_DE", "en_IN", "es_MX", "fr_CH", "pt_PT",
    ])
    func whatTheFieldShowsReadsBack(_ region: String) {
        let locale = Locale(identifier: region)
        for seconds in [60, 300, 86400] {
            #expect(Int(typed: seconds.formatted(.number.locale(locale)), locale: locale) == seconds)
        }
    }

    /// Another region's thousands separator can start decimals here. A number cut short there would
    /// be saved without a word.
    @Test(arguments: [
        ("600.5", "en_US"), ("600,5", "en_US"), ("86.400", "en_US"), ("60.000", "en_US"),
        ("86,400", "en_DE"), ("60,000", "de_DE"), ("86.400", "es_MX"), ("86.400", "de_CH"), ("86.400", "fr_FR"),
        ("86．400", "ja_JP"),
    ])
    func aNumberIsNeverCutShort(_ text: String, _ region: String) {
        #expect(Int(typed: text, locale: Locale(identifier: region)) == nil)
    }

    @Test(arguments: ["", " ", "abc", "600 seconds"])
    func anythingElseIsNoNumber(_ text: String) {
        #expect(Int(typed: text, locale: Locale(identifier: "en_US")) == nil)
    }
}
