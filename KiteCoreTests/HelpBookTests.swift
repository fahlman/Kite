import Foundation
import Testing
import KiteCore

/// Kite Help, the book in `Kite/Kite.help`. macOS opens nothing, and says nothing, when the app
/// names its book wrongly, and a link to a missing page does nothing either.
@Suite struct HelpBookTests {
    private static let book = ConfigFolder.url.deletingLastPathComponent()
        .appending(path: "Kite/Kite.help", directoryHint: .isDirectory)
    private static let resources = book.appending(path: "Contents/Resources", directoryHint: .isDirectory)

    /// The names on Kite's buttons, tabs and switches that each page mentions.
    private static let wordsFromTheApp = [
        "index.html": ["Set Up…"],
        "cloudflare.html": ["Save Token", "Test Saved Token", "Replace Token", "Remove…"],
        "records.html": ["DNS Records", "Add Record", "Enable updates"],
        "updates.html": [
            "Updates", "Save Changes", "Open at Login", "Check Now", "Keep updating when Kite is closed",
            "Follow current connection", "Designated network only", "Use Current Network",
            "Dry run — preview changes without updating DNS", "Diagnostics",
        ],
        "diagnostics.html": [
            "Diagnostics", "Waiting until", "Already matches", "Updated", "Would update",
            "Confirmed after reconnecting", "Refresh Status", "Check Now", "Show observed public addresses",
        ],
        "privacy.html": [
            "Diagnostics", "Updates", "Keep updating when Kite is closed", "Save Changes", "Remove…",
        ],
    ]
    /// Labels that a page explains under a heading with the same words.
    private static let headingsFromTheApp = ["diagnostics.html": ["Saved results are historical"]]

    @Test func theAppNamesItsBook() throws {
        let app = try ConfigFolder.propertyList("Kite-Info.plist")
        let book = try ConfigFolder.propertyList(at: Self.book.appending(path: "Contents/Info.plist"))
        #expect(app["CFBundleHelpBookFolder"] as? String == Self.book.lastPathComponent)
        let identifier = try #require(book["CFBundleIdentifier"] as? String)
        #expect(app["CFBundleHelpBookName"] as? String == identifier)
    }

    @Test func theBookIsInEveryLanguageOfTheApp() throws {
        let folders = try FileManager.default.contentsOfDirectory(atPath: Self.resources.path(percentEncoded: false))
        let languages = folders.filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(".lproj".count)) }
        #expect(try Set(languages) == Translations.languages())
        let pages = try Self.pages(in: "en")
        #expect(Set(pages.keys) == Set(Self.wordsFromTheApp.keys))
        for language in languages {
            #expect(try Set(Self.pages(in: language).keys) == Set(pages.keys), "\(language)")
        }
    }

    /// The book's name in Tips. English is in the book's `Info.plist`.
    @Test func theBookHasTheAppsNameForIt() throws {
        let catalog = try Translations.catalog()
        for language in try Translations.languages().subtracting(["en"]) {
            let names = try ConfigFolder.propertyList(at: Self.folder(language).appending(path: "InfoPlist.strings"))
            let expected = try catalog.text("Kite Help", in: language)
            #expect(names["HPDBookTitle"] as? String == expected, "\(language)")
            #expect(names["CFBundleName"] as? String == expected, "\(language)")
        }
    }

    /// In English, and so in every language.
    @Test(arguments: HelpPage.allCases)
    func everyHelpButtonHasItsPage(page: HelpPage) throws {
        #expect(try Self.pages(in: "en")[page.rawValue] != nil)
    }

    @Test func everyLinkInTheBookLeadsToAFile() throws {
        for language in try Translations.languages() {
            for (name, text) in try Self.pages(in: language) {
                for link in Self.links(in: text) where !link.hasPrefix("https://") {
                    let target = Self.folder(language).appending(path: link).standardizedFileURL
                    #expect(FileManager.default.fileExists(atPath: target.path(percentEncoded: false)),
                            "\(language) \(name) links to \(link)")
                }
            }
        }
    }

    @Test func translatedPagesKeepTheEnglishPagesLinks() throws {
        let english = try Self.pages(in: "en")
        for language in try Translations.languages() {
            for (name, text) in try Self.pages(in: language) {
                #expect(text.contains("<html lang=\"\(language)\">"), "\(language) \(name)")
                // In any order, since languages put the parts of a sentence in different places.
                #expect(Self.links(in: text).sorted() == Self.links(in: english[name] ?? "").sorted(),
                        "\(language) \(name)")
            }
        }
    }

    /// Help that calls a button something else than the app does sends people looking for it.
    @Test func helpUsesTheAppsWords() throws {
        let catalog = try Translations.catalog()
        for language in try Translations.languages() {
            for (name, text) in try Self.pages(in: language) {
                for key in Self.wordsFromTheApp[name] ?? [] {
                    let words = try Self.name(from: catalog.text(key, in: language))
                    #expect(Self.page(text, names: words, in: language), "\(language) \(name) doesn't name “\(words)”")
                }
                for key in Self.headingsFromTheApp[name] ?? [] {
                    let words = try catalog.text(key, in: language)
                    #expect(Self.withoutSpaces(text).contains("<h2>\(Self.withoutSpaces(words))</h2>"),
                            "\(language) \(name) has no heading “\(words)”")
                }
            }
        }
    }

    private static func folder(_ language: String) -> URL {
        resources.appending(path: "\(language).lproj", directoryHint: .isDirectory)
    }

    /// The text of each page in a language, by file name.
    private static func pages(in language: String) throws -> [String: String] {
        let files = try FileManager.default.contentsOfDirectory(at: folder(language), includingPropertiesForKeys: nil)
        return try Dictionary(uniqueKeysWithValues: files.filter { $0.pathExtension == "html" }
            .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) })
    }

    private static func links(in page: String) -> [String] {
        page.matches(of: /href="([^"]+)"/).map { String($0.output.1) }
    }

    /// Whether a page names a control with these words. Translated pages put a name in quotation
    /// marks or make it a link, so the same word in a sentence or a heading doesn't count. English
    /// pages have no marks to look for.
    private static func page(_ text: String, names words: String, in language: String) -> Bool {
        let text = withoutSpaces(text), words = withoutSpaces(words)
        guard language != "en" else { return text.contains(words) }
        let marks = [("„", "“"), ("“", "”"), ("«", "»"), ("‘", "’"), ("「", "」"), (">", "</a>")]
        return marks.contains { opening, closing in text.contains(opening + words + closing) }
    }

    /// What Help calls a control: its label without the dots that say it asks for more, and
    /// without the explanation that follows “Dry run”.
    private static func name(from label: String) -> String {
        label.prefix { !"—–:：…⋯".contains($0) }.trimmingCharacters(in: .whitespaces)
    }

    /// Chinese has a space beside Latin letters in Help, as in Apple's guides, but not in the app.
    private static func withoutSpaces(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }
}
