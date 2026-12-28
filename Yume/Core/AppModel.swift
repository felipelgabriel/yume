import SwiftUI

struct QueueEntry: Identifiable, Equatable {
    var id: Int
    var videoID, title, artist, duration: String
    var artwork: URL?
}

struct Playback: Equatable {
    var videoID = "", title = "", artist = "", artistID = "", album = "", codec = "", like = "", repeatMode = "NONE"
    var artwork: URL?
    var time = 0.0, duration = 0.0, volume = 100.0
    var status = -1, index = 0
    var shuffle = false, isAd = false, hasVideo = false
    var byline = ""
    var isPlaying: Bool { status == 1 || status == 3 }
    var hasTrack: Bool { !videoID.isEmpty }

    /// Nome legível do formato que o player está mesmo recebendo.
    var quality: String? {
        guard let itag = codec.matches(of: /\((\d+)\)/).last.map({ String($0.1) }) else { return nil }
        return switch itag {
        case "141": "AAC 256 kbps"
        case "774": "Opus 256 kbps"
        case "140": "AAC 128 kbps"
        case "251": String(localized: "Opus até 160 kbps")
        case "250": "Opus 70 kbps"
        case "249", "139": String(localized: "Qualidade baixa")
        default: String(localized: "Formato \(itag)")
        }
    }

    /// Ano, visualizações etc.: o que o site informa além de artista e álbum.
    var extras: [String] {
        byline.components(separatedBy: " • ").dropFirst().filter { !$0.isEmpty && $0 != album }
    }
    var year: String? { extras.first { $0.wholeMatch(of: /\d{4}/) != nil } }

    init() {}
    init(message m: [String: Any]) {
        func s(_ k: String) -> String { m[k] as? String ?? "" }
        func d(_ k: String) -> Double { (m[k] as? NSNumber)?.doubleValue ?? 0 }
        videoID = s("videoID"); title = s("title"); artist = s("artist"); artistID = s("artistID"); album = s("album")
        codec = s("codec"); like = s("like"); repeatMode = s("repeat"); artwork = URL(string: s("artwork"))
        time = d("time"); duration = d("duration"); volume = d("volume")
        status = Int(d("status")); index = Int(d("index"))
        shuffle = m["shuffle"] as? Bool ?? false; isAd = m["ad"] as? Bool ?? false
        hasVideo = m["hasVideo"] as? Bool ?? false; byline = s("byline")
    }
}

enum SidebarItem: Hashable {
    case nowPlaying, home, explore, library, search, liked, songs, albums, artists, playlists, history, uploads
    case playlist(id: String, title: String)

    var title: String {
        switch self {
        case .nowPlaying: String(localized: "Tocando agora")
        case .home: String(localized: "Início"); case .explore: String(localized: "Explorar"); case .library: String(localized: "Biblioteca"); case .search: String(localized: "Buscar")
        case .liked: String(localized: "Músicas curtidas"); case .songs: String(localized: "Músicas"); case .albums: String(localized: "Álbuns"); case .artists: String(localized: "Artistas")
        case .playlists: String(localized: "Playlists"); case .history: String(localized: "Histórico"); case .uploads: String(localized: "Enviadas por mim")
        case .playlist(_, let t): t
        }
    }
    var icon: String {
        switch self {
        case .nowPlaying: "play.circle"
        case .home: "house"; case .explore: "safari"; case .library: "books.vertical"; case .search: "magnifyingglass"
        case .liked: "heart"; case .songs: "music.note"; case .albums: "opticaldisc"; case .artists: "person"
        case .playlists: "music.note.list"; case .history: "clock"; case .uploads: "arrow.up.circle"
        case .playlist: "music.note.list"
        }
    }
    var browseID: String? {
        switch self {
        case .home: "FEmusic_home"; case .explore: "FEmusic_explore"; case .library: "FEmusic_library_landing"; case .search, .nowPlaying: nil
        case .liked: "VLLM"; case .songs: "FEmusic_liked_videos"; case .albums: "FEmusic_liked_albums"
        case .artists: "FEmusic_library_corpus_track_artists"; case .playlists: "FEmusic_liked_playlists"
        case .history: "FEmusic_history"; case .uploads: "FEmusic_library_privately_owned_tracks"
        case .playlist(let id, _): id
        }
    }
    var needsAccount: Bool { ![.nowPlaying, .home, .explore, .search].contains(self) }
    static let libraryItems: [SidebarItem] = [.playlists, .artists, .albums, .liked, .songs, .history, .uploads]
}

struct Account: Equatable {
    var name: String
    var photo: URL?
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

struct Lyrics: Equatable { var text: String; var source: String }

@MainActor @Observable
final class AppModel {
    let engine: WebEngine
    let updater = Updater()
    var playback = Playback()
    var queue: [QueueEntry] = []
    /// `nil` enquanto a sessão ainda está sendo verificada.
    var signedIn: Bool?
    /// Muda a cada entrada ou saída, para as telas recarregarem.
    var sessionID = 0
    var selection: SidebarItem? = .home { 
        didSet {
            guard oldValue != selection else { return }
            path = []; forwardPath = []
            if oldValue == .search { query = "" }
        }
    }
    var path: [Route] = [] {
        didSet { if path.count > oldValue.count && !goingForward { forwardPath = [] } }
    }
    private(set) var forwardPath: [Route] = []
    private var goingForward = false
    var account: Account?
    var query = ""
    var playlists: [MusicItem] = []
    /// Mudanças desta sessão, para as páginas já carregadas acompanharem.
    private(set) var deleted: Set<String> = []
    private(set) var unfollowed: Set<String> = []
    var removing: PlaylistRemoval?
    var showPanel = true
    /// Largura escolhida para o painel direito; a tela ainda aplica o limite da janela.
    var panelWidth = PanelWidth.standard
    /// Preferência da pessoa; só vale quando a faixa tem vídeo.
    var wantsVideo = false
    var alert: String?
    private var likes: [String: Bool] = [:]
    private var lyricsCache: [String: Lyrics?] = [:]
    private let fixedVolume: Double?
    /// Leva o que está tocando ao widget; nos testes fica desligado.
    private var widget: WidgetLink?
    private var pendingSeek: (value: Double, until: Date)?

    /// `fixedVolume` ignora o volume salvo; os testes usam zero.
    init(engine: WebEngine? = nil, fixedVolume: Double? = nil) {
        self.fixedVolume = fixedVolume
        if fixedVolume == nil, let saved = UserDefaults.standard.object(forKey: "panelWidth") as? Double { panelWidth = saved }
        self.engine = engine ?? WebEngine()
        self.engine.onMessage = { [weak self] in self?.receive($0) }
        self.engine.onSession = { [weak self] in self?.session($0) }
        self.engine.start()
        if fixedVolume == nil, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            widget = WidgetLink { [weak self] in self?.handle($0, $1) }
        }
    }

    /// Pedido vindo de um botão do widget.
    func handle(_ command: WidgetCommand, _ value: Double? = nil) {
        switch command {
        case .toggle: togglePlay()
        case .next: next()
        case .previous: previous()
        case .shuffle: engine.command("shuffle")
        case .repeatMode: engine.command("repeat")
        case .seek:
            // Qualquer programa pode mandar a notificação: só vale um ponto dentro da faixa.
            if let value, (0...1).contains(value), playback.hasTrack, !playback.isAd { seek(value * playback.duration) }
        }
        widget?.publish(playback)
    }

    /// Os testes não gravam por cima da preferência da pessoa.
    func savePanelWidth() {
        if fixedVolume == nil { UserDefaults.standard.set(Double(panelWidth), forKey: "panelWidth") }
    }

    private func session(_ loggedIn: Bool) {
        signedIn = loggedIn
        sessionID += 1
        likes = [:]
        deleted = []
        unfollowed = []
        playlists = []
        account = nil
        let volume = fixedVolume ?? UserDefaults.standard.object(forKey: "volume") as? Double ?? 100
        Task {
            try? await engine.waitUntilReady()
            engine.command("volume", volume)
            if loggedIn {
                account = (try? await engine.api("account/account_menu", [:])).flatMap(Parser.account)
                await loadPlaylists()
            }
        }
    }

    private func receive(_ m: [String: Any]) {
        if m["type"] as? String == "queue" {
            queue = (m["items"] as? [[String: Any]] ?? []).enumerated().map { i, e in
                func s(_ k: String) -> String { e[k] as? String ?? "" }
                return QueueEntry(id: i, videoID: s("videoID"), title: s("title"), artist: s("artist"),
                                  duration: s("duration"), artwork: URL(string: s("artwork")))
            }
            return
        }
        var new = Playback(message: m)
        if let p = pendingSeek {
            if Date() < p.until, abs(new.time - p.value) > 2 { new.time = p.value } else { pendingSeek = nil }
        }
        playback = new
        widget?.publish(new)
    }

    // MARK: Biblioteca

    func browse(_ id: String, params: String? = nil) async throws -> MusicPage {
        var body: [String: Any] = ["browseId": id]
        if let params { body["params"] = params }
        return Parser.page(try await engine.api("browse", body), browseID: id)
    }

    func search(_ text: String, filter: String? = nil) async throws -> MusicPage {
        var body: [String: Any] = ["query": text]
        if let filter { body["params"] = filter }
        return Parser.page(try await engine.api("search", body))
    }

    /// Carrega o próximo trecho de uma lista longa.
    func more(_ page: MusicPage, endpoint: String = "browse") async throws -> MusicPage {
        guard let next = page.next else { return page }
        // O token às vezes já vem codificado para URL: normaliza antes de montar a consulta.
        let token = (next.token.removingPercentEncoding ?? next.token)
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? next.token
        let json = next.legacy
            ? try await engine.api(endpoint, [:], query: "&ctoken=\(token)&continuation=\(token)&type=next")
            : try await engine.api(endpoint, ["continuation": next.token])
        var copy = page
        Parser.append(json, for: next, to: &copy)
        return copy
    }

    func loadPlaylists() async {
        guard var page = try? await browse("FEmusic_liked_playlists") else { return }
        for _ in 0..<10 where page.next != nil { page = (try? await more(page)) ?? page }
        playlists = page.sections.flatMap(\.items).filter { $0.kind == .playlist && $0.browseID != "VLLM" }
    }

    func createPlaylist(_ title: String) {
        let title = title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        run {
            let r = try await self.engine.api("playlist/create", ["title": title, "privacyStatus": "PRIVATE"])
            guard r["playlistId"].string != nil else { throw MusicError.badResponse }
            await self.loadPlaylists()
        }
    }

    /// O que dá para fazer com a playlist; `nil` quando nada, como em "Músicas curtidas", que é automática.
    func tie(_ id: String?, seen: PlaylistTie?) -> PlaylistTie? {
        guard signedIn == true, let id, id != "LM", id != "SE", !deleted.contains(id) else { return nil }
        let listed = playlists.first { $0.playlistID == id }
        if seen == .own || listed?.tie == .own { return .own }
        if unfollowed.contains(id) { return .available }
        return listed != nil ? .saved : seen
    }

    /// Guarda na biblioteca uma playlist de outra pessoa ou da plataforma.
    func save(_ item: MusicItem) {
        guard let id = item.playlistID else { return }
        run {
            try self.check(await self.engine.api("like/like", ["target": ["playlistId": id]]), String(localized: "“\(item.title)” não foi salva"))
            self.unfollowed.remove(id)
            guard !self.playlists.contains(where: { $0.playlistID == id }) else { return }
            var kept = item
            kept.tie = .saved
            self.playlists.insert(kept, at: 0)
        }
    }

    /// Exclui a playlist própria ou deixa de seguir a de outra pessoa. A tela já pediu a confirmação.
    func remove(_ target: PlaylistRemoval) {
        run {
            let failure = String(localized: "“\(target.title)” não foi removida")
            if target.tie == .own {
                try self.check(await self.engine.api("playlist/delete", ["playlistId": target.id]), failure)
                self.deleted.insert(target.id)
                self.close(target.id)
            } else {
                try self.check(await self.engine.api("like/removelike", ["target": ["playlistId": target.id]]), failure)
                self.unfollowed.insert(target.id)
            }
            self.playlists.removeAll { $0.playlistID == target.id }
        }
    }

    private func check(_ answer: JSON, _ failure: String) throws {
        if let status = answer["status"].string, status != "STATUS_SUCCEEDED" { throw MusicError.server(failure) }
    }

    /// Fecha a página de uma playlist que deixou de existir.
    private func close(_ id: String) {
        let page = "VL" + id
        func shows(_ r: Route) -> Bool { if case .browse(page, _, _) = r { true } else { false } }
        forwardPath.removeAll(where: shows)
        if case .playlist(page, _) = selection { selection = .playlists }
        else if let i = path.firstIndex(where: shows) { path.removeSubrange(i...) }
    }

    func add(_ item: MusicItem, to playlist: MusicItem) {
        guard let video = item.videoID, let id = playlist.playlistID else { return }
        run {
            let r = try await self.engine.api("browse/edit_playlist",
                ["playlistId": id, "actions": [["action": "ACTION_ADD_VIDEO", "addedVideoId": video]]])
            if r["status"].string != "STATUS_SUCCEEDED" {
                throw MusicError.server(String(localized: "a música não foi adicionada a “\(playlist.title)”; ela pode já estar lá ou a playlist não é sua"))
            }
        }
    }

    func isLiked(_ videoID: String) -> Bool { likes[videoID] ?? (playback.videoID == videoID && playback.like == "LIKE") }

    func toggleLike(_ videoID: String) {
        guard signedIn == true else { engine.showSignIn(); return }
        let new = !isLiked(videoID)
        likes[videoID] = new
        run {
            do { _ = try await self.engine.api(new ? "like/like" : "like/removelike", ["target": ["videoId": videoID]]) }
            catch { self.likes[videoID] = !new; throw error }
        }
    }

    /// `nil` quando a música não tem letra no YouTube Music.
    func lyrics(for videoID: String) async throws -> Lyrics? {
        if let hit = lyricsCache[videoID] { return hit }
        let next = try await engine.api("next", ["videoId": videoID])
        let result: Lyrics?
        if let id = Parser.lyricsID(next) {
            result = Parser.lyrics(try await engine.api("browse", ["browseId": id]))
        } else { result = nil }
        lyricsCache[videoID] = result
        return result
    }

    func related(to videoID: String) async throws -> [MusicSection] {
        let next = try await engine.api("next", ["videoId": videoID])
        guard let id = Parser.relatedID(next) else { return [] }
        return Parser.page(try await engine.api("browse", ["browseId": id])).sections
    }

    // MARK: Navegação

    func goBack() { if let last = path.popLast() { forwardPath.append(last) } }
    func goForward() {
        guard let next = forwardPath.popLast() else { return }
        goingForward = true
        path.append(next)
        goingForward = false
    }

    // MARK: Reprodução

    /// A barra some só na tela que já tem todos os controles.
    var isShowingNowPlaying: Bool { selection == .nowPlaying && path.isEmpty }

    func openNowPlaying() { selection = .nowPlaying; path = [] }

    func setVideo(_ on: Bool) {
        wantsVideo = on
        engine.command("video", on ? 1 : 0)
    }

    func play(_ item: MusicItem, in playlistID: String? = nil) {
        guard item.available else { return }
        if let v = item.videoID {
            // Sem lista de origem, abre a rádio da música, como faz o site.
            start(v, playlistID ?? item.playlistID ?? "RDAMVM" + v)
        } else if let id = item.browseID {
            run {
                let page = try await self.browse(id, params: item.params)
                self.play(page)
            }
        }
    }

    func play(_ page: MusicPage, shuffle: Bool = false) {
        let songs = page.sections.flatMap(\.items).filter { $0.videoID != nil && $0.available }
        guard let song = shuffle ? songs.randomElement() : songs.first, let v = song.videoID else {
            alert = String(localized: "Não há músicas disponíveis para tocar aqui.")
            return
        }
        start(v, page.playlistID ?? song.playlistID ?? "RDAMVM" + v, shuffle: shuffle)
    }

    private func start(_ video: String, _ playlist: String, shuffle: Bool = false) {
        run { try await self.engine.play(videoID: video, playlistID: playlist, shuffle: shuffle) }
    }

    func togglePlay() {
        guard playback.hasTrack else { return }
        engine.command(playback.isPlaying ? "pause" : "play")
        playback.status = playback.isPlaying ? 2 : 1
    }
    func next() { engine.command("next") }
    func previous() { engine.command(playback.time > 4 ? "seek" : "previous") }
    func seek(_ t: Double) {
        pendingSeek = (t, Date().addingTimeInterval(2))
        playback.time = t
        engine.command("seek", t)
    }
    func setVolume(_ v: Double) {
        let v = v.rounded()
        playback.volume = v
        UserDefaults.standard.set(v, forKey: "volume")
        engine.command("volume", v)
    }
    func jump(_ index: Int) { engine.command("jump", Double(index)) }

    func openArtist(_ id: String, _ name: String) {
        guard !id.isEmpty else { return }
        path.append(.browse(id: id, params: nil, title: name))
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task { do { try await work() } catch { alert = error.localizedDescription } }
    }
}
