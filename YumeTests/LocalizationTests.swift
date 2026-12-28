import XCTest
@testable import Yume

@MainActor
final class LocalizationTests: XCTestCase {
    private func table(_ language: String, in bundle: Bundle) throws -> [String: String] {
        let path = try XCTUnwrap(bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language), language)
        return try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    /// App e widget têm os mesmos textos nos dois idiomas, com os mesmos espaços para valores.
    func testBothLanguagesAreComplete() throws {
        let widget = try XCTUnwrap(Bundle(url: Bundle.main.bundleURL.appending(path: "Contents/PlugIns/YumeWidget.appex")))
        for bundle in [Bundle.main, widget] {
            let pt = try table("pt-BR", in: bundle), en = try table("en", in: bundle)
            XCTAssertGreaterThan(pt.count, 150)
            XCTAssertEqual(Set(pt.keys), Set(en.keys))
            for (key, text) in en {
                let slots = { (s: String) in s.matches(of: /%(@|lld)/).map { String($0.0) } }
                XCTAssertEqual(slots(key), slots(text), key)
                XCTAssertNil(text.firstMatch(of: /[ãõçáéíóúâêôà]/), text)
            }
        }
    }

    /// Português para quem usa português; inglês para todos os outros idiomas.
    func testChoosesLanguage() {
        let have = Bundle.main.localizations.filter { $0 != "Base" }
        func pick(_ wanted: String...) -> String? { Bundle.preferredLocalizations(from: have, forPreferences: wanted).first }
        XCTAssertEqual(pick("pt-BR"), "pt-BR")
        XCTAssertEqual(pick("pt-PT"), "pt-BR")
        XCTAssertEqual(pick("en-GB"), "en")
        XCTAssertEqual(pick("ja", "pt-BR"), "pt-BR")
        XCTAssertEqual(Bundle.main.developmentLocalization, "en")
    }

    /// O conteúdo do site acompanha o idioma do app.
    func testSiteFollowsLanguage() async throws {
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        for _ in 0..<150 where m.signedIn == nil { try await Task.sleep(for: .milliseconds(100)) }
        let filters = try await m.search("jazz").filters.map(\.title)
        let english = Bundle.main.preferredLocalizations.first == "en"
        XCTAssertTrue(filters.contains(english ? "Songs" : "Músicas"), "\(filters)")
        XCTAssertEqual(SidebarItem.home.title, english ? "Home" : "Início")
    }
}
