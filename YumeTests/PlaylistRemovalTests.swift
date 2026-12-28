import SwiftUI
import XCTest
@testable import Yume

/// Excluir e deixar de seguir. O servidor é simulado: nenhuma playlist real é tocada.
@MainActor
final class PlaylistRemovalTests: XCTestCase {
    private func menu(_ entries: String) throws -> [JSON] { [try JSON(text: #"{"menuRenderer":{"items":[\#(entries)]}}"#)] }
    private func bookmark(on: Bool, filledFirst: Bool = false) -> String {
        let a = filledFirst ? "BOOKMARK" : "BOOKMARK_BORDER", b = filledFirst ? "BOOKMARK_BORDER" : "BOOKMARK"
        return #"{"toggleMenuServiceItemRenderer":{"isToggled":\#(on),"defaultIcon":{"iconType":"\#(a)"},"toggledIcon":{"iconType":"\#(b)"}}}"#
    }

    func testTieComesFromTheMenu() throws {
        let delete = #"{"menuNavigationItemRenderer":{"navigationEndpoint":{"confirmDialogEndpoint":{"content":{"confirmDialogRenderer":{"confirmEndpoint":{"deletePlaylistEndpoint":{"playlistId":"PL1"}}}}}}}}"#
        XCTAssertEqual(Parser.tie(try menu(delete)), .own)
        XCTAssertEqual(Parser.tie(try menu(bookmark(on: true))), .saved)
        XCTAssertEqual(Parser.tie(try menu(bookmark(on: false))), .available)
        XCTAssertEqual(Parser.tie(try menu(bookmark(on: false, filledFirst: true))), .saved)
        XCTAssertEqual(Parser.tie(try menu(bookmark(on: true, filledFirst: true))), .available)
        XCTAssertNil(Parser.tie([]))
    }

    private func item(_ id: String, _ tie: PlaylistTie?) -> MusicItem {
        var i = MusicItem(kind: .playlist, title: id); i.browseID = "VL" + id; i.playlistID = id; i.tie = tie
        return i
    }

    private func signedIn(answer: String) async throws -> AppModel {
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        for _ in 0..<150 where m.signedIn == nil { try await Task.sleep(for: .milliseconds(100)) }
        try await m.engine.waitUntilReady()
        try await fake(m, answer)
        m.signedIn = true
        m.playlists = [item("PLminha", .own), item("PLoutra", .saved), item("PLfica", nil)]
        return m
    }
    private func fake(_ m: AppModel, _ answer: String) async throws {
        _ = try await m.engine.webView.callAsyncJavaScript(
            "window.__calls = []; window.__yume.api = async (e, b) => { window.__calls.push(e + ' ' + JSON.stringify(b)); \(answer) }", contentWorld: .page)
    }
    private func calls(_ m: AppModel) async throws -> [String] {
        try await m.engine.webView.callAsyncJavaScript("return window.__calls", contentWorld: .page) as? [String] ?? []
    }
    private func wait(_ what: String, _ ok: () -> Bool) async throws {
        for _ in 0..<60 { if ok() { return }; try await Task.sleep(for: .milliseconds(50)) }
        XCTFail("Tempo esgotado: \(what)")
    }

    func testDeleteAndUnfollow() async throws {
        let m = try await signedIn(answer: #"return '{"status":"STATUS_SUCCEEDED"}'"#)
        XCTAssertEqual(m.tie("PLminha", seen: nil), .own)
        XCTAssertEqual(m.tie("PLfica", seen: nil), .saved)
        XCTAssertNil(m.tie("PLdesconhecida", seen: nil))
        XCTAssertNil(m.tie("LM", seen: .own), "Músicas curtidas não pode ser excluída")

        m.selection = .playlist(id: "VLPLminha", title: "")
        m.remove(PlaylistRemoval(id: "PLminha", title: "Minha", tie: .own))
        try await wait("excluir") { m.playlists.count == 2 }
        XCTAssertEqual(m.selection, .playlists)

        m.path = [.browse(id: "UCx", params: nil, title: ""), .browse(id: "VLPLoutra", params: nil, title: ""), .browse(id: "UCy", params: nil, title: "")]
        m.remove(PlaylistRemoval(id: "PLoutra", title: "Outra", tie: .saved))
        try await wait("deixar de seguir") { m.playlists.count == 1 }
        XCTAssertEqual(m.path.count, 3, "a playlist continua existindo: a página fica aberta")
        XCTAssertEqual(m.tie("PLoutra", seen: .saved), .available)
        XCTAssertNil(m.tie("PLminha", seen: .own))
        XCTAssertEqual(m.playlists.first?.playlistID, "PLfica")
        let made = try await calls(m)
        XCTAssertEqual(made, [#"playlist/delete {"playlistId":"PLminha"}"#, #"like/removelike {"target":{"playlistId":"PLoutra"}}"#])

        // Salvar de novo desfaz, e salvar uma nova a põe no topo da barra lateral.
        m.save(item("PLoutra", .saved))
        try await wait("salvar de novo") { m.playlists.count == 2 }
        XCTAssertEqual(m.tie("PLoutra", seen: .available), .saved)
        XCTAssertEqual(m.tie("PLnova", seen: .available), .available)
        m.save(item("PLnova", .available))
        try await wait("salvar") { m.playlists.first?.playlistID == "PLnova" }
        XCTAssertEqual(m.tie("PLnova", seen: .available), .saved)
        let saved = try await calls(m).suffix(2)
        XCTAssertEqual(Array(saved), [#"like/like {"target":{"playlistId":"PLoutra"}}"#, #"like/like {"target":{"playlistId":"PLnova"}}"#])
        XCTAssertNil(m.alert)
    }

    func testRefusalKeepsPlaylist() async throws {
        let m = try await signedIn(answer: "throw new Error('HTTP 403')")
        m.remove(PlaylistRemoval(id: "PLminha", title: "Minha", tie: .own))
        try await wait("aviso") { m.alert != nil }
        XCTAssertEqual(m.playlists.count, 3)
        m.alert = nil
        m.save(item("PLnova", .available))
        try await wait("aviso ao salvar") { m.alert != nil }
        XCTAssertEqual(m.playlists.count, 3)
        m.alert = nil
        try await fake(m, #"return '{"status":"STATUS_FAILED"}'"#)
        m.remove(PlaylistRemoval(id: "PLminha", title: "Minha", tie: .own))
        try await wait("aviso") { m.alert != nil }
        XCTAssertEqual(m.playlists.count, 3)
    }

    func testPageButtonAsksFirst() async throws {
        let id = "RDCLAK5uy_kNueKS0Wo4zrtTFdYSa571cAP4a6z8GcA"
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        for _ in 0..<150 where m.signedIn == nil { try await Task.sleep(for: .milliseconds(100)) }
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1300, height: 760),
                           styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.alphaValue = 0
        win.titlebarAppearsTransparent = true; win.titleVisibility = .hidden
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = NSHostingView(rootView: RootView().environment(m).tint(Accent.yume.color))
        win.setContentSize(NSSize(width: 1300, height: 760))
        win.orderBack(nil)
        defer { win.close() }
        m.signedIn = true
        m.playlists = [item(id, .own)]
        m.selection = .playlist(id: "VL" + id, title: "Teste")
        try await Task.sleep(for: .seconds(4))
        try await fake(m, #"return '{"status":"STATUS_SUCCEEDED"}'"#)
        try shoot(win, "11-excluir")
        m.playlists = []
        try await Task.sleep(for: .milliseconds(500))
        try shoot(win, "14-salvar")
        m.playlists = [item(id, .saved)]
        win.setContentSize(NSSize(width: 1080, height: 700))
        try await Task.sleep(for: .seconds(1))
        try shoot(win, "12-seguindo-estreita")

        m.removing = PlaylistRemoval(id: id, title: "Teste", tie: .own)
        try await wait("confirmação") { win.attachedSheet != nil }
        func buttons(_ v: NSView?) -> [NSButton] { v.map { ($0 as? NSButton).map { [$0] } ?? $0.subviews.flatMap(buttons) } ?? [] }
        let found = buttons(win.attachedSheet?.contentView)
        XCTAssertEqual(Set(found.map(\.title)), [String(localized: "Excluir"), String(localized: "Cancelar")])
        var made = try await calls(m)
        XCTAssertEqual(made, [], "pediu a exclusão antes da confirmação")

        found.first { $0.title == String(localized: "Cancelar") }?.performClick(nil)
        try await wait("cancelar") { m.removing == nil && win.attachedSheet == nil }
        made = try await calls(m)
        XCTAssertEqual(made, []); XCTAssertEqual(m.playlists.count, 1)

        m.removing = PlaylistRemoval(id: id, title: "Teste", tie: .own)
        try await wait("confirmação") { win.attachedSheet != nil }
        buttons(win.attachedSheet?.contentView).first { $0.title == String(localized: "Excluir") }?.performClick(nil)
        try await wait("excluir") { m.playlists.isEmpty }
        made = try await calls(m)
        XCTAssertEqual(made.first, #"playlist/delete {"playlistId":"\#(id)"}"#)
    }

    private func shoot(_ win: NSWindow, _ name: String) throws {
        let view = try XCTUnwrap(win.contentView?.superview ?? win.contentView)
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let a = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }
}
