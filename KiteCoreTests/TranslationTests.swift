import Foundation
import Testing

/// The languages Kite comes in, and its String Catalog, read from the files the app is built from.
enum Translations {
    private static let project = ConfigFolder.url.deletingLastPathComponent()

    /// The project file's list is the one the others follow: Xcode builds only the languages in it.
    static func languages() throws -> Set<String> {
        let file = try ConfigFolder.propertyList(at: project.appending(path: "Kite.xcodeproj/project.pbxproj"))
        let objects = try #require(file["objects"] as? [String: [String: Any]])
        let regions = try #require(objects.values.compactMap { $0["knownRegions"] as? [String] }.first)
        return Set(regions).subtracting(["Base"])
    }

    static func catalog() throws -> Catalog {
        let data = try Data(contentsOf: project.appending(path: "Kite/Localizable.xcstrings"))
        return try JSONDecoder().decode(Catalog.self, from: data)
    }

    /// The parts of Xcode's String Catalog format that these tests read.
    struct Catalog: Decodable {
        var strings: [String: Entry]

        /// The app's words for an English text. The text itself, for English and for names that
        /// aren't translated.
        func text(_ key: String, in language: String) throws -> String {
            let entry = try #require(strings[key], "The app has no text “\(key)”")
            return entry.localizations?[language]?.stringUnit?.value ?? key
        }
    }
    struct Entry: Decodable {
        var shouldTranslate: Bool?
        var localizations: [String: Localization]?
    }
    struct Localization: Decodable {
        var stringUnit: Unit?
        var substitutions: [String: Substitution]?
    }
    struct Unit: Decodable {
        var state: String
        var value: String
    }
    struct Substitution: Decodable {
        var argNum: Int
        var variations: Variations
    }
    struct Variations: Decodable {
        var plural: [String: Form]
    }
    struct Form: Decodable {
        var stringUnit: Unit
    }
}

/// A text without a translation shows in English in the middle of another language, and one that
/// lost a placeholder shows the wrong number or none. Neither stops a build.
@Suite struct TranslationTests {
    @Test func everyTextIsInEveryLanguage() throws {
        let languages = try Translations.languages().subtracting(["en"])
        #expect(!languages.isEmpty)
        for (key, entry) in try Translations.catalog().strings where entry.shouldTranslate != false {
            for language in languages {
                let unit = entry.localizations?[language]?.stringUnit
                #expect(unit?.state == "translated" && unit?.value.isEmpty == false, "\(language): “\(key)”")
            }
        }
    }

    @Test func noTextIsInAnotherLanguage() throws {
        let languages = try Translations.languages()
        for (key, entry) in try Translations.catalog().strings {
            let others = Set((entry.localizations ?? [:]).keys).subtracting(languages)
            #expect(others.isEmpty, "“\(key)” is also in \(others.sorted())")
        }
    }

    @Test func translationsKeepEveryPlaceholder() throws {
        for (key, entry) in try Translations.catalog().strings {
            let expected = Self.arguments(in: key, [:])
            for (language, text) in entry.localizations ?? [:] {
                let value = text.stringUnit?.value ?? ""
                #expect(Self.arguments(in: value, text.substitutions ?? [:]) == expected, "\(language): “\(key)”")
            }
        }
    }

    /// Russian needs four forms of a counted word. The other languages here need two, or have only one.
    @Test func countedWordsHaveTheirLanguagesForms() throws {
        for (key, entry) in try Translations.catalog().strings {
            for (language, text) in entry.localizations ?? [:] {
                let expected: Set<String> = switch language {
                case "ru": ["one", "few", "many", "other"]
                case "ja", "ko", "zh-Hans", "zh-Hant": ["other"]
                default: ["one", "other"]
                }
                for (name, counted) in text.substitutions ?? [:] {
                    #expect(Set(counted.variations.plural.keys) == expected, "\(language): \(name) in “\(key)”")
                }
            }
        }
    }

    /// Which of the text's arguments it shows: `%@` and `%lld` take them in order, and `%2$lld` takes
    /// the second. `%#@name@` stands for words that its substitution picks by an argument. It shows
    /// that argument only if all its forms do.
    private static func arguments(
        in text: String, _ substitutions: [String: Translations.Substitution]
    ) -> Set<Int> {
        var next = 1
        var found: Set<Int> = []
        for match in text.matches(of: /%(?:(\d+)\$)?(?:@|lld|#@(\w+)@)/) {
            if let name = match.output.2 {
                guard let counted = substitutions[String(name)] else {
                    // No argument has this number, so a name without a substitution fails the comparison.
                    found.insert(0)
                    continue
                }
                if counted.variations.plural.values.allSatisfy({ $0.stringUnit.value.contains("%arg") }) {
                    found.insert(counted.argNum)
                }
            } else if let number = match.output.1.flatMap({ Int($0) }) {
                found.insert(number)
            } else {
                found.insert(next)
                next += 1
            }
        }
        return found
    }
}
