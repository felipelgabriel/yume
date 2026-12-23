import XCTest
@testable import Yume

final class ParserTests: XCTestCase {
    private func load(_ name: String, id: String? = nil) throws -> MusicPage {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
        return Parser.page(try JSON(text: String(contentsOf: url, encoding: .utf8)), browseID: id)
    }

    func testAccount() throws {
        let j = try JSON(text: #"{"actions":[{"openPopupAction":{"popup":{"multiPageMenuRenderer":{"header":{"activeAccountHeaderRenderer":{"accountName":{"runs":[{"text":"Ana Lima"}]},"accountPhoto":{"thumbnails":[{"url":"https://yt3.ggpht.com/a=s108","width":108,"height":108}]}}}}}}}]}"#)
        let a = try XCTUnwrap(Parser.account(j))
        XCTAssertEqual(a.firstName, "Ana")
        XCTAssertNotNil(a.photo)
        XCTAssertNil(Parser.account(try JSON(text: "{}")))
    }

    func testHome() throws {
        let p = try load("home")
        XCTAssertEqual(p.sections.count, 2)
        XCTAssertTrue(p.sections.allSatisfy { !$0.title.isEmpty })
        XCTAssertEqual(p.sections.flatMap(\.items).count, 30)
        XCTAssertTrue(p.sections.contains { $0.style == .cards } && p.sections.contains { $0.style == .tracks })
    }

    func testAlbum() throws {
        let p = try load("album", id: "MPREb_x")
        XCTAssertEqual(p.title.isEmpty, false)
        XCTAssertEqual(p.playlistID, "OLAK5uy_kT7WcNKutdQAavmWDj52cjHrpL8C8VnNI")
        let songs = p.sections[0].items
        XCTAssertEqual(songs.count, 5)
        XCTAssertEqual(songs[0].videoID, "HRh2zhE4t0M")
        XCTAssertTrue(songs.allSatisfy { $0.kind == .song && $0.duration.contains(":") })
    }

    func testPlaylistAndContinuation() throws {
        var p = try load("playlist", id: "VLRDCLAK5uy_x")
        XCTAssertEqual(p.playlistID, "RDCLAK5uy_x")
        XCTAssertEqual(p.sections[0].items.count, 90)
        // Aqui a continuação traz seções novas, não mais faixas.
        guard case .sections = try XCTUnwrap(p.next).target else { return XCTFail("alvo errado") }

        let id = p.sections[0].id
        let used = Continuation(token: "t", legacy: false, target: .items(section: id))
        let more = try JSON(text: #"{"onResponseReceivedActions":[{"appendContinuationItemsAction":{"continuationItems":[{"musicResponsiveListItemRenderer":{"flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"Nova","navigationEndpoint":{"watchEndpoint":{"videoId":"abc"}}}]}}}]}},{"continuationItemRenderer":{"continuationEndpoint":{"continuationCommand":{"token":"t2"}}}}]}}]}"#)
        Parser.append(more, for: used, to: &p)
        XCTAssertEqual(p.sections[0].items.count, 91)
        XCTAssertEqual(p.next?.token, "t2")
    }

    func testSearch() throws {
        let p = try load("search")
        XCTAssertEqual(p.sections.first?.items.first?.title, "Daft Punk")
        XCTAssertEqual(p.sections.first?.items.first?.kind, .artist)
        XCTAssertGreaterThan(p.sections.flatMap(\.items).count, 25)
        XCTAssertGreaterThan(p.filters.count, 3)
    }

    func testArtist() throws {
        let p = try load("artist")
        XCTAssertEqual(p.title, "Wintergatan")
        XCTAssertEqual(p.sections.count, 2)
        XCTAssertNotNil(p.artwork)
    }

    func testUnknownShapeDoesNotCrash() throws {
        XCTAssertTrue(Parser.page(try JSON(text: #"{"contents":{"x":[1,null,{"y":"z"}]}}"#)).sections.isEmpty)
    }

    func testQualityLabel() {
        XCTAssertEqual(Playback(message: ["codec": "0 / mp4a.40.2 (141)"]).quality, "AAC 256 kbps")
        XCTAssertNil(Playback(message: [:]).quality)
    }
}
