import XCTest
import WebKit
@testable import Yume

/// Usa o site real, sem login e com volume zero. Precisa de internet.
@MainActor
final class LiveTests: XCTestCase {
    private static let playlist = "VLRDCLAK5uy_kNueKS0Wo4zrtTFdYSa571cAP4a6z8GcA"
    private func printVersion(_ m: AppModel, _ what: String) async throws {
        let classic = try await m.engine.webView.callAsyncJavaScript("return !!document.querySelector('ytmusic-player-bar')", contentWorld: .page) as? Bool
        print("LIVE \(what) na barra \(classic == true ? "clássica" : "nova")")
    }
    private func ready() async throws -> AppModel {
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        try await wait("sessão") { m.signedIn == false && m.playback.volume == 0 }
        return m
    }
    private func wait(_ what: String, _ seconds: Double = 20, _ check: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !check() {
            guard Date() < end else { return XCTFail("Tempo esgotado: \(what)") }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func testBrowseSearchAndLongPlaylist() async throws {
        let m = try await ready()
        var home = try await m.browse("FEmusic_home")
        XCTAssertFalse(home.sections.isEmpty)
        if home.next != nil { let n = home.sections.count; home = try await m.more(home); XCTAssertGreaterThan(home.sections.count, n) }
        var list = try await m.browse("VLPLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI")
        let n = list.sections[0].items.count
        XCTAssertNotNil(list.next)
        list = try await m.more(list)
        XCTAssertGreaterThan(list.sections[0].items.count, n)
        print("LIVE playlist \(n) -> \(list.sections[0].items.count)")
        let r = try await m.search("daft punk")
        let f = try XCTUnwrap(r.filters.first { $0.title == "Músicas" || $0.title == "Songs" })
        var songs = try await m.search("daft punk", filter: f.params)
        let c = songs.sections.flatMap(\.items).count
        songs = try await m.more(songs, endpoint: "search")
        print("LIVE busca \(f.title) \(c) -> \(songs.sections.flatMap(\.items).count)")
        XCTAssertGreaterThan(songs.sections.flatMap(\.items).count, c)
    }

    func testPlaybackControls() async throws {
        let m = try await ready()
        let page = try await m.browse(Self.playlist)
        m.play(page)
        let first = page.sections[0].items[0].videoID
        try await wait("tocar") { m.playback.videoID == first && m.playback.isPlaying && m.playback.time > 0.5 }
        XCTAssertEqual(m.playback.volume, 0)
        XCTAssertNotNil(m.playback.quality)
        try await wait("fila") { m.queue.count > 5 }
        print("LIVE \(m.playback.title) — \(m.playback.artist) [\(m.playback.quality ?? "?")] fila \(m.queue.count) artista \(m.playback.artistID)")

        m.togglePlay(); try await wait("pausar") { m.playback.status == 2 }
        m.togglePlay(); try await wait("retomar") { m.playback.status == 1 }
        m.seek(60); try await wait("avançar no tempo") { m.playback.time > 60.3 }
        m.next(); try await wait("próxima") { m.playback.index == 1 && m.playback.time > 0.2 && m.playback.videoID != first }
        XCTAssertEqual(m.playback.volume, 0)
        m.jump(4); try await wait("pular na fila") { m.playback.index == 4 && m.playback.videoID == m.queue[4].videoID }
        m.engine.command("repeat")
        try await wait("repetir") { m.playback.repeatMode == "ALL" }
        try await printVersion(m, "repetir")
        m.engine.command("pause")
    }

    func testShufflePlay() async throws {
        let m = try await ready()
        let page = try await m.browse(Self.playlist)
        m.play(page, shuffle: true)
        try await wait("aleatório") { m.playback.shuffle && m.playback.isPlaying && m.queue.count > 5 }
        try await printVersion(m, "aleatório")
        print("LIVE aleatório \(m.queue.prefix(4).map(\.title))")
        m.engine.command("pause")
    }

    func testQueueFollowsAlbumPlayedFromTheMiddle() async throws {
        let m = try await ready()
        let r = try await m.search("Encontros Ao Vivo em Recife Marco Telles")
        let album = try XCTUnwrap(r.sections.flatMap(\.items).first { $0.kind == .album }?.browseID)
        let page = try await m.browse(album), songs = page.sections[0].items
        let plays = WebEngine.language == "pt" ? "Tocou" : "play"
        XCTAssertTrue(songs.allSatisfy { !$0.artist.contains(plays) && $0.album.contains(plays) }, "\(songs.map(\.artist))")
        print("LIVE artista do álbum: \(page.subtitle)")
        func expect(_ i: Int, _ what: String) async throws {
            try await wait(what) { m.playback.videoID == songs[i].videoID && m.playback.index == i }
            print("LIVE \(what): tocando \(m.playback.title), fila \(m.playback.index) \(m.queue[safe: m.playback.index]?.title ?? "-")")
            XCTAssertEqual(m.queue[safe: m.playback.index]?.videoID, m.playback.videoID)
        }
        m.play(songs[2], in: page.playlistID)
        try await expect(2, "3ª faixa")
        XCTAssertFalse(m.playback.artistID.isEmpty && m.playback.artist.isEmpty)
        try await wait("duração") { m.playback.isPlaying && m.playback.duration > 60 }
        m.next()
        try await expect(3, "próxima")
        try await wait("duração") { m.playback.isPlaying && m.playback.duration > 60 }
        m.seek(m.playback.duration - 3)
        try await expect(4, "troca automática")
        m.jump(8)
        try await expect(8, "clique na fila")
    }

    func testShuffleTogglesWithoutChangingTrack() async throws {
        let m = try await ready()
        let r = try await m.search("Encontros Ao Vivo em Recife Marco Telles")
        let album = try XCTUnwrap(r.sections.flatMap(\.items).first { $0.kind == .album }?.browseID)
        for (id, i) in [(album, 4), ("VLPLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI", 6)] {
            let page = try await m.browse(id), song = try XCTUnwrap(page.sections[0].items[i].videoID)
            m.play(page.sections[0].items[i], in: page.playlistID)
            try await wait("início") { m.playback.videoID == song && m.playback.isPlaying && m.playback.duration > 60 && m.queue.count > i }
            m.seek(30)
            try await wait("posição") { m.playback.time > 30 && m.playback.isPlaying }
            let order = m.queue.map(\.videoID)
            for turn in 1...3 {
                let before = m.queue.map(\.videoID)
                m.engine.command("shuffle")
                try await wait("embaralhar") { m.playback.shuffle && m.queue.map(\.videoID) != before && m.playback.index == 0 }
                let mixed = m.queue.map(\.videoID)
                XCTAssertEqual(m.playback.videoID, song)
                XCTAssertGreaterThanOrEqual(mixed.count, order.count)
                XCTAssertEqual(Set(mixed).count, mixed.count, "música repetida na fila embaralhada")
                m.engine.command("shuffle")
                try await wait("ordenar") { !m.playback.shuffle && m.playback.index == i }
                XCTAssertEqual(m.playback.videoID, song)
                XCTAssertEqual(Array(m.queue.map(\.videoID).prefix(order.count)), order)
                print("LIVE aleatório \(turn): \(order.count) -> \(mixed.count) faixas, segue em \(m.playback.title) aos \(Int(m.playback.time)) s")
            }
            XCTAssertGreaterThan(m.playback.time, 30, "a música recomeçou")
            m.next()
            try await wait("próxima em ordem") { m.playback.videoID == order[i + 1] && m.playback.index == i + 1 }
            let ordered = m.queue.map(\.videoID)
            m.engine.command("shuffle")
            try await wait("embaralhar de novo") { m.playback.shuffle && m.playback.index == 0 && m.queue.map(\.videoID) != ordered }
            let follow = m.queue[1].videoID
            try await wait("tocando") { m.playback.isPlaying && m.playback.duration > 60 }
            m.next()
            try await wait("próxima embaralhada") { m.playback.videoID == follow && m.playback.index == 1 }
        }
    }

    func testPublicPlaylistCanBeSaved() async throws {
        let m = try await ready()
        let page = try await m.browse("VLRDCLAK5uy_kNueKS0Wo4zrtTFdYSa571cAP4a6z8GcA")
        XCTAssertEqual(page.tie, .available)
        let cards = try await m.browse("FEmusic_home").sections.flatMap(\.items).filter { $0.kind == .playlist }
        XCTAssertTrue(cards.contains { $0.tie == .available })
    }

    func testWidgetSeeks() async throws {
        let m = try await ready()
        let page = try await m.browse("VLRDCLAK5uy_kNueKS0Wo4zrtTFdYSa571cAP4a6z8GcA")
        m.play(page)
        try await wait("tocando") { m.playback.isPlaying && m.playback.duration > 60 }
        let song = m.playback.videoID, goal = m.playback.duration * 0.6
        m.handle(.seek, 7); m.handle(.seek, .nan); m.handle(.seek)
        XCTAssertLessThan(m.playback.time, 30, "ponto inválido não pode mexer na música")
        m.handle(.seek, 0.6)
        try await Task.sleep(for: .seconds(3))
        XCTAssertEqual(m.playback.time, goal, accuracy: 6)
        XCTAssertEqual(m.playback.videoID, song)
    }

    func testRelated() async throws {
        let m = try await ready()
        let s = try await m.related(to: "4NRXx6U8ABQ")
        print("LIVE relacionadas \(s.map { "\($0.title): \($0.items.count)" })")
        XCTAssertFalse(s.flatMap(\.items).isEmpty)
    }

    func testLyrics() async throws {
        let m = try await ready()
        let found = try await m.lyrics(for: "m8tNWGJk6jM")
        let l = try XCTUnwrap(found)
        XCTAssertGreaterThan(l.text.components(separatedBy: "\n").count, 10)
        XCTAssertFalse(l.source.isEmpty)
        print("LIVE letra com \(l.text.count) caracteres, \(l.source)")
    }

    /// Um videoclipe toca escondido, aparece na tela e volta a ficar escondido sem parar.
    func testVideoShowsAndHidesWithoutStopping() async throws {
        let m = try await ready()
        m.play(MusicItem(kind: .song, title: "", videoID: "5NV6Rdv1a3I"))
        try await wait("tocar") { m.playback.isPlaying }
        let win = NSWindow(contentRect: NSRect(x: 120, y: 120, width: 480, height: 270), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.orderFrontRegardless()
        let host = win.contentView!
        m.engine.attach(to: host)
        func js(_ s: String) async -> Double { (try? await m.engine.webView.callAsyncJavaScript(s, contentWorld: .page) as? NSNumber)?.doubleValue ?? -1 }
        let time = "return document.querySelector('#movie_player video').currentTime"
        var width = 0.0
        for _ in 0..<60 where width <= 0 { try await Task.sleep(for: .milliseconds(150)); width = await js("return document.querySelector('#movie_player video').videoWidth") }
        XCTAssertGreaterThan(width, 0)
        let drawn = await js("return document.querySelector('#movie_player video').getBoundingClientRect().width")
        XCTAssertEqual(drawn, 480)
        try await wait("indicador de vídeo", 5) { m.playback.hasVideo || m.playback.isAd }
        m.engine.release(from: host)
        win.orderOut(nil)
        XCTAssertFalse(m.engine.webView.superview === host)
        let t = await js(time)
        // Escondido logo no começo, o vídeo ainda pode estar carregando: espera, mas ele tem de seguir sozinho.
        var after = t, waited = 0.0
        while after <= t + 1, waited < 10 { try await Task.sleep(for: .milliseconds(250)); waited += 0.25; after = await js(time) }
        XCTAssertGreaterThan(after, t + 1, "a música parou ao esconder o vídeo")
        if waited > 3 { print("LIVE vídeo demorou \(waited) s para seguir") }
        print("LIVE vídeo \(width) px, anúncio \(m.playback.isAd), escondido \(t) -> \(after)")
        // A proteção não pode desfazer uma pausa pedida pela pessoa.
        m.engine.attach(to: host)
        m.togglePlay()
        m.engine.release(from: host)
        try await Task.sleep(for: .seconds(3))
        XCTAssertEqual(m.playback.status, 2)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
