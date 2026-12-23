import Foundation

/// Acesso tolerante a JSON: qualquer caminho ausente vira `nil` em vez de erro,
/// porque o formato do YouTube Music não é documentado e muda sem aviso.
struct JSON {
    let raw: Any?
    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }
    init(text: String) throws { self.init(try JSONSerialization.jsonObject(with: Data(text.utf8))) }

    subscript(key: String) -> JSON { JSON((raw as? [String: Any])?[key]) }
    subscript(index: Int) -> JSON {
        guard let a = raw as? [Any], a.indices.contains(index) else { return JSON(nil) }
        return JSON(a[index])
    }
    var exists: Bool { raw != nil }
    var string: String? { raw as? String }
    var array: [JSON] { (raw as? [Any])?.map(JSON.init) ?? [] }
    var keys: [String] { (raw as? [String: Any])?.keys.sorted() ?? [] }
    /// Texto no formato `{runs:[{text}]}` usado em todo o site.
    var text: String { self["runs"].array.compactMap { $0["text"].string }.joined() }

    /// Primeira ocorrência de uma chave, em profundidade.
    func first(_ key: String) -> JSON? {
        if let d = raw as? [String: Any] {
            if let hit = d[key] { return JSON(hit) }
            for k in d.keys.sorted() { if let r = JSON(d[k]).first(key) { return r } }
        } else if let a = raw as? [Any] {
            for v in a { if let r = JSON(v).first(key) { return r } }
        }
        return nil
    }
}

enum ItemKind: String, Hashable { case song, album, playlist, artist, other }

/// Relação da pessoa com uma playlist: a própria pode ser excluída, a de outro é salva ou deixa de ser seguida.
enum PlaylistTie: Hashable { case own, saved, available }

/// Remoção à espera de confirmação.
struct PlaylistRemoval: Equatable {
    var id: String
    var title: String
    var tie: PlaylistTie
}

struct MusicItem: Identifiable, Hashable {
    let id = UUID()
    var kind: ItemKind
    var title: String
    var subtitle = ""
    var artist = ""
    var artistID: String?
    var album = ""
    var duration = ""
    var artwork: URL?
    var browseID: String?
    var params: String?
    var videoID: String?
    var playlistID: String?
    var explicit = false
    var available = true
    var tie: PlaylistTie?

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct Continuation {
    enum Target { case items(section: UUID), sections }
    var token: String
    var legacy: Bool
    var target: Target
}

struct MusicSection: Identifiable {
    enum Style { case cards, tracks }
    let id = UUID()
    var title: String
    var items: [MusicItem]
    var style: Style
    var more: Route?
}

struct MusicPage {
    var title = ""
    var subtitle = ""
    var details = ""
    var about = ""
    var artwork: URL?
    var playlistID: String?
    var tie: PlaylistTie?
    var sections: [MusicSection] = []
    var filters: [SearchFilter] = []
    var next: Continuation?

    mutating func drop(_ playlists: Set<String>) {
        for i in sections.indices { sections[i].items.removeAll { $0.kind == .playlist && playlists.contains($0.playlistID ?? "") } }
        sections.removeAll(where: \.items.isEmpty)
    }
}

struct SearchFilter: Hashable { var title: String; var params: String }

enum Route: Hashable {
    case browse(id: String, params: String?, title: String)
    init?(_ item: MusicItem) {
        guard let id = item.browseID else { return nil }
        self = .browse(id: id, params: item.params, title: item.title)
    }
}

extension URL {
    /// As capas aceitam o tamanho na própria URL; pedimos o que a tela precisa.
    func artwork(_ size: Int) -> URL {
        let s = absoluteString.replacingOccurrences(
            of: #"=w\d+-h\d+"#, with: "=w\(size)-h\(size)", options: .regularExpression)
        return URL(string: s) ?? self
    }
}
