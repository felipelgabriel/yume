import SwiftUI
import XCTest
@testable import Yume

/// Desenha as telas reais com dados de visitante e guarda as imagens no resultado do teste.
@MainActor
final class SnapshotTests: XCTestCase {
    func testScreens() async throws {
        let id = "VLRDCLAK5uy_kNueKS0Wo4zrtTFdYSa571cAP4a6z8GcA"
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 860),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = NSHostingView(rootView: RootView().environment(m).tint(Accent.yume.color))
        win.setContentSize(NSSize(width: 1440, height: 860))
        func shoot(_ name: String) async throws {
            try await Task.sleep(for: .seconds(2.5))
            let view = try XCTUnwrap(win.contentView?.superview)
            view.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let a = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
            a.name = name; a.lifetime = .keepAlways
            add(a)
        }
        for _ in 0..<150 where m.signedIn == nil { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(m.signedIn, false)
        m.play(try await m.browse(id))
        for _ in 0..<100 where !m.playback.isPlaying || m.queue.count < 5 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(m.playback.isPlaying)
        try await shoot("1-inicio")
        m.panelWidth = PanelWidth.range.upperBound
        try await shoot("8-painel-largo")
        win.setContentSize(NSSize(width: 1080, height: 600))
        try await shoot("9-painel-janela-minima")
        win.setContentSize(NSSize(width: 1440, height: 860))
        m.panelWidth = PanelWidth.range.lowerBound
        try await shoot("10-painel-estreito")
        m.panelWidth = PanelWidth.standard
        m.path = [.browse(id: id, params: nil, title: "Playlist")]
        try await shoot("2-playlist")
        m.goBack()
        XCTAssertTrue(m.path.isEmpty)
        m.goForward()
        XCTAssertEqual(m.path.count, 1)
        m.openNowPlaying()
        try await shoot("3-tocando")
        m.query = "daft punk"; m.selection = .search
        try await shoot("4-busca")
        win.appearance = NSAppearance(named: .aqua)
        m.selection = .home
        try await shoot("5-claro")
        win.appearance = NSAppearance(named: .darkAqua)
        win.setContentSize(NSSize(width: 960, height: 700))
        try await shoot("6-pequena")
        m.openNowPlaying()
        try await shoot("7-tocando-pequena")
        m.engine.command("pause")
    }
}
