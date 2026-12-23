import Foundation
import Testing
import KiteCore

/// Kite Help, the book in `Kite/Kite.help`. macOS opens nothing, and says nothing, when the app
/// names its book wrongly, and a link to a missing page does nothing either.
@Suite struct HelpBookTests {
    private static let book = ConfigFolder.url.deletingLastPathComponent()
        .appending(path: "Kite/Kite.help", directoryHint: .isDirectory)
    private static let pages = book.appending(path: "Contents/Resources/en.lproj", directoryHint: .isDirectory)

    @Test func theAppNamesItsBook() throws {
        let app = try ConfigFolder.propertyList("Kite-Info.plist")
        let book = try ConfigFolder.propertyList(at: Self.book.appending(path: "Contents/Info.plist"))
        #expect(app["CFBundleHelpBookFolder"] as? String == Self.book.lastPathComponent)
        let identifier = try #require(book["CFBundleIdentifier"] as? String)
        #expect(app["CFBundleHelpBookName"] as? String == identifier)
    }

    @Test(arguments: HelpPage.allCases)
    func everyHelpButtonHasItsPage(page: HelpPage) {
        let file = Self.pages.appending(path: page.rawValue)
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }

    @Test func everyLinkInTheBookLeadsToAFile() throws {
        let files = try FileManager.default.contentsOfDirectory(at: Self.pages, includingPropertiesForKeys: nil)
        let pages = files.filter { $0.pathExtension == "html" }
        #expect(!pages.isEmpty)
        for page in pages {
            let text = try String(contentsOf: page, encoding: .utf8)
            let links = text.matches(of: /href="([^"]+)"/).map { String($0.output.1) }
            for link in links where !link.hasPrefix("https://") {
                let target = Self.pages.appending(path: link).standardizedFileURL
                #expect(FileManager.default.fileExists(atPath: target.path(percentEncoded: false)),
                        "\(page.lastPathComponent) links to \(link)")
            }
        }
    }
}
