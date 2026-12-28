import Foundation

enum Parser {
    private static let results = String(localized: "Resultados")

    // MARK: Página

    static func page(_ root: JSON, browseID: String? = nil) -> MusicPage {
        var page = MusicPage()
        header(root, into: &page)
        if let id = browseID, id.hasPrefix("VL") { page.playlistID = String(id.dropFirst(2)) }
        collect(root["contents"], into: &page)

        if let chips = root.first("chipCloudRenderer") {
            page.filters = chips["chips"].array.compactMap {
                let c = $0["chipCloudChipRenderer"]
                guard let p = c["navigationEndpoint"]["searchEndpoint"]["params"].string, !c["text"].text.isEmpty
                else { return nil }
                return SearchFilter(title: c["text"].text, params: p)
            }
        }
        return page
    }

    static func header(_ root: JSON, into page: inout MusicPage) {
        let names = ["musicResponsiveHeaderRenderer", "musicImmersiveHeaderRenderer",
                     "musicVisualHeaderRenderer", "musicDetailHeaderRenderer", "musicHeaderRenderer"]
        guard let h = names.lazy.compactMap({ root.first($0) }).first else { return }
        page.tie = root.first("musicEditablePlaylistDetailHeaderRenderer") != nil ? .own : tie(h["buttons"].array + [h["menu"]])
        page.title = h["title"].text
        page.subtitle = [h["straplineTextOne"].text, h["subtitle"].text].filter { !$0.isEmpty }.joined(separator: " · ")
        page.details = h["secondSubtitle"].text
        page.about = h["description"].first("description")?.text ?? h["description"].text
        page.artwork = artwork(h["foregroundThumbnail"]) ?? artwork(h["thumbnail"])
        if let play = h.first("playNavigationEndpoint") {
            page.playlistID = play.first("playlistId")?.string
        }
    }

    /// O site só oferece "excluir" e "editar" ao dono; nas de outras pessoas há um marcador, ligado quando está na biblioteca.
    static func tie(_ buttons: [JSON]) -> PlaylistTie? {
        let entries = buttons + buttons.flatMap { $0["menuRenderer"]["items"].array }
        if entries.contains(where: { $0.first("deletePlaylistEndpoint") != nil || $0.first("playlistEditorEndpoint") != nil }) { return .own }
        for e in entries {
            let t = e["toggleButtonRenderer"].exists ? e["toggleButtonRenderer"] : e["toggleMenuServiceItemRenderer"]
            let on = t["isToggled"].raw as? Bool ?? false
            // O ícone cheio é "na biblioteca", esteja ele no estado padrão ou no alternado.
            switch t[on ? "toggledIcon" : "defaultIcon"]["iconType"].string {
            case "BOOKMARK": return .saved
            case "BOOKMARK_BORDER": return .available
            default: continue
            }
        }
        return nil
    }

    // MARK: Seções

    static func collect(_ node: JSON, into page: inout MusicPage) {
        for child in node.array { collect(child, into: &page) }
        for key in node.keys {
            let r = node[key]
            switch key {
            case "musicCarouselShelfRenderer":
                let head = r["header"]["musicCarouselShelfBasicHeaderRenderer"]
                add(r["contents"], title: head["title"].text, style: nil, more: more(head), source: r, to: &page)
            case "gridRenderer":
                add(r["items"], title: r["header"]["gridHeaderRenderer"]["title"].text, style: .cards, more: nil, source: r, to: &page)
            case "musicShelfRenderer", "musicPlaylistShelfRenderer":
                add(r["contents"], title: r["title"].text, style: .tracks,
                    more: more(r), source: r, to: &page)
            case "musicCardShelfRenderer":
                card(r, to: &page)
            case "itemSectionRenderer":
                // Na busca cada linha vem na sua própria seção: juntamos as vizinhas.
                let rows = r["contents"].array.compactMap(item)
                if rows.isEmpty { collect(r["contents"], into: &page) }
                else if let last = page.sections.indices.last, page.sections[last].style == .tracks, page.sections[last].title == results {
                    page.sections[last].items += rows
                } else {
                    page.sections.append(MusicSection(title: results, items: rows, style: .tracks))
                }
            case "sectionListRenderer":
                collect(r["contents"], into: &page)
                if page.next == nil, let c = continuation(r, target: .sections) { page.next = c }
            case "header", "menu", "chipCloudRenderer":
                continue
            default:
                collect(r, into: &page)
            }
        }
    }

    private static func add(_ list: JSON, title: String, style: MusicSection.Style?, more: Route?, source: JSON, to page: inout MusicPage) {
        let items = list.array.compactMap(item)
        guard !items.isEmpty else { return }
        let rows = list[0]["musicResponsiveListItemRenderer"].exists || list[0]["musicMultiRowListItemRenderer"].exists
        let section = MusicSection(title: title, items: items, style: style == .cards ? .cards : (rows ? .tracks : .cards), more: more)
        page.sections.append(section)
        if let c = continuation(source, target: .items(section: section.id)) { page.next = c }
    }

    private static func card(_ r: JSON, to page: inout MusicPage) {
        var items: [MusicItem] = []
        let run = r["title"]["runs"][0]
        var top = MusicItem(kind: .other, title: r["title"].text, subtitle: r["subtitle"].text, artwork: artwork(r["thumbnail"]))
        apply(run["navigationEndpoint"], to: &top)
        if top.browseID != nil || top.videoID != nil { items.append(top) }
        items += r["contents"].array.compactMap(item)
        if !items.isEmpty { page.sections.append(MusicSection(title: String(localized: "Melhor resultado"), items: items, style: .tracks)) }
    }

    private static func more(_ head: JSON) -> Route? {
        let candidates = [head["moreContentButton"].first("browseEndpoint"), head["bottomEndpoint"]["browseEndpoint"],
                          head["title"].first("browseEndpoint")]
        for case let e? in candidates {
            if let id = e["browseId"].string {
                return .browse(id: id, params: e["params"].string, title: head["title"].text)
            }
        }
        return nil
    }

    // MARK: Continuação

    static func continuation(_ r: JSON, target: Continuation.Target) -> Continuation? {
        if let t = r["continuations"][0]["nextContinuationData"]["continuation"].string {
            return Continuation(token: t, legacy: true, target: target)
        }
        let list = r["contents"].array.isEmpty ? r["items"].array : r["contents"].array
        return token(in: list, target: target)
    }

    private static func token(in list: [JSON], target: Continuation.Target) -> Continuation? {
        guard let last = list.last, last["continuationItemRenderer"].exists,
              let t = last.first("continuationCommand")?["token"].string else { return nil }
        return Continuation(token: t, legacy: false, target: target)
    }

    static func append(_ root: JSON, for used: Continuation, to page: inout MusicPage) {
        page.next = nil
        let appended = root["onResponseReceivedActions"][0]["appendContinuationItemsAction"]["continuationItems"]
        let old = root["continuationContents"]
        switch used.target {
        case .items(let id):
            let body = old.keys.first.map { old[$0] } ?? JSON(nil)
            let list = appended.exists ? appended : (body["contents"].exists ? body["contents"] : body["items"])
            guard let i = page.sections.firstIndex(where: { $0.id == id }) else { return }
            page.sections[i].items += list.array.compactMap(item)
            page.next = appended.exists ? token(in: list.array, target: used.target) : continuation(body, target: used.target)
        case .sections:
            if appended.exists {
                collect(appended, into: &page)
                if page.next == nil { page.next = token(in: appended.array, target: .sections) }
            } else {
                let body = old["sectionListContinuation"]
                collect(body["contents"], into: &page)
                if page.next == nil { page.next = continuation(body, target: .sections) }
            }
        }
    }

    // MARK: Itens

    static func item(_ node: JSON) -> MusicItem? {
        if node["musicTwoRowItemRenderer"].exists { return twoRow(node["musicTwoRowItemRenderer"]) }
        if node["musicResponsiveListItemRenderer"].exists { return row(node["musicResponsiveListItemRenderer"]) }
        return nil
    }

    private static func twoRow(_ r: JSON) -> MusicItem? {
        var it = MusicItem(kind: .other, title: r["title"].text, subtitle: r["subtitle"].text, artwork: artwork(r["thumbnailRenderer"]))
        apply(r["navigationEndpoint"], to: &it)
        if it.playlistID == nil { it.playlistID = r["thumbnailOverlay"].first("playlistId")?.string }
        if it.kind == .song { it.artist = it.subtitle }
        if it.kind == .playlist { it.tie = tie([r["menu"]]) }
        it.explicit = r["subtitleBadges"].exists
        return it.title.isEmpty || (it.browseID == nil && it.videoID == nil) ? nil : it
    }

    private static func row(_ r: JSON) -> MusicItem? {
        let cols = r["flexColumns"].array.map { $0["musicResponsiveListItemFlexColumnRenderer"]["text"] }
        guard let first = cols.first, !first.text.isEmpty else { return nil }
        let rest = cols.dropFirst().map(\.text).filter { !$0.isEmpty }
        var it = MusicItem(kind: .other, title: first.text, subtitle: rest.joined(separator: " · "), artwork: artwork(r["thumbnail"]))
        // Em alguns álbuns a coluna do artista vem vazia; a seguinte é o número de reproduções.
        it.artist = cols.count > 1 ? cols[1].text : ""
        if cols.count > 2 { it.album = cols[2].text }
        it.duration = r["fixedColumns"][0]["musicResponsiveListItemFixedColumnRenderer"]["text"].text
        it.explicit = r["badges"].exists
        it.available = r["musicItemRendererDisplayPolicy"].string != "MUSIC_ITEM_RENDERER_DISPLAY_POLICY_GREY_OUT"

        apply(r["navigationEndpoint"], to: &it)
        if it.browseID == nil {
            apply(first["runs"][0]["navigationEndpoint"], to: &it)
            if let play = r["overlay"].first("watchEndpoint") {
                it.videoID = it.videoID ?? play["videoId"].string
                it.playlistID = it.playlistID ?? play["playlistId"].string
            }
            it.videoID = it.videoID ?? r["playlistItemData"]["videoId"].string
            if it.videoID != nil { it.kind = .song }
        } else if it.playlistID == nil {
            it.playlistID = r["overlay"].first("playlistId")?.string
        }
        if it.kind == .playlist { it.tie = tie([r["menu"]]) }
        for col in cols.dropFirst() {
            for run in col["runs"].array {
                let id = run["navigationEndpoint"]["browseEndpoint"]["browseId"].string
                if let id, kind(run["navigationEndpoint"]["browseEndpoint"]) == .artist, it.artistID == nil { it.artistID = id }
            }
        }
        return it.videoID == nil && it.browseID == nil && it.available ? nil : it
    }

    private static func apply(_ endpoint: JSON, to it: inout MusicItem) {
        let b = endpoint["browseEndpoint"], w = endpoint["watchEndpoint"]
        if let id = b["browseId"].string {
            it.browseID = id; it.params = b["params"].string; it.kind = kind(b)
            if id.hasPrefix("VL") { it.playlistID = String(id.dropFirst(2)) }
        } else if let v = w["videoId"].string {
            it.videoID = v; it.playlistID = w["playlistId"].string; it.kind = .song
        }
    }

    private static func kind(_ b: JSON) -> ItemKind {
        let type = b.first("pageType")?.string ?? "", id = b["browseId"].string ?? ""
        if type.contains("ALBUM") || type.contains("AUDIOBOOK") || id.hasPrefix("MPRE") { return .album }
        if type.contains("PLAYLIST") || id.hasPrefix("VL") { return .playlist }
        if type.contains("ARTIST") || type.contains("USER_CHANNEL") || id.hasPrefix("UC") || id.hasPrefix("MPLAUC") { return .artist }
        return .other
    }

    static func lyricsID(_ next: JSON) -> String? { tabID(next, "MUSIC_PAGE_TYPE_TRACK_LYRICS") }
    static func relatedID(_ next: JSON) -> String? { tabID(next, "MUSIC_PAGE_TYPE_TRACK_RELATED") }

    static func account(_ root: JSON) -> Account? {
        guard let h = root.first("activeAccountHeaderRenderer"), !h["accountName"].text.isEmpty else { return nil }
        return Account(name: h["accountName"].text, photo: artwork(h["accountPhoto"]))
    }

    private static func tabID(_ next: JSON, _ type: String) -> String? {
        let tabs = next.first("watchNextTabbedResultsRenderer")?["tabs"].array ?? []
        return tabs.lazy.map { $0["tabRenderer"]["endpoint"]["browseEndpoint"] }
            .first { $0.first("pageType")?.string == type }?["browseId"].string
    }

    static func lyrics(_ root: JSON) -> Lyrics? {
        guard let s = root.first("musicDescriptionShelfRenderer") else { return nil }
        let text = s["description"].text.replacingOccurrences(of: "\r\n", with: "\n")
        return text.isEmpty ? nil : Lyrics(text: text, source: s["footer"].text)
    }

    static func artwork(_ node: JSON) -> URL? {
        node.first("thumbnails")?.array.last?["url"].string.flatMap {
            URL(string: $0.hasPrefix("//") ? "https:" + $0 : $0)
        }
    }
}
