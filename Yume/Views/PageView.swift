import SwiftUI

struct PageView: View {
    @Environment(AppModel.self) private var model
    let browseID: String
    let params: String?
    let fallbackTitle: String
    var isHome = false
    @State private var page: MusicPage?
    @State private var error: String?
    @State private var attempt = 0

    private var loadKey: String { "\(browseID)|\(params ?? "")|\(model.sessionID)|\(attempt)" }

    var body: some View {
        Group {
            if let page {
                PageContent(page: page, endpoint: "browse", isHome: isHome, fallbackTitle: fallbackTitle, isPlaylist: browseID.hasPrefix("VL"), update: { self.page = $0 })
                    .onChange(of: model.deleted) { _, gone in self.page?.drop(gone) }
                    .onChange(of: model.unfollowed) { _, gone in
                        // No início e na busca ela continua aparecendo; só sai da biblioteca.
                        if browseID.hasPrefix("FEmusic_li") { self.page?.drop(gone) }
                    }
            } else if let error {
                ContentUnavailableView {
                    Label("Não foi possível carregar", systemImage: "wifi.exclamationmark")
                } description: { Text(error) } actions: {
                    Button("Tentar de novo") { self.error = nil; attempt += 1 }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(page.flatMap { $0.title.isEmpty ? nil : $0.title } ?? fallbackTitle)
        .task(id: loadKey) {
            // Antes de a sessão ser conhecida, a resposta seria a de um visitante.
            guard model.signedIn != nil else { return }
            do { page = try await model.browse(browseID, params: params); error = nil }
            catch is CancellationError {}
            catch { if page == nil { self.error = error.localizedDescription } }
        }
    }
}

struct PageContent: View {
    @Environment(AppModel.self) private var model
    let page: MusicPage
    let endpoint: String
    var isHome = false
    var fallbackTitle = ""
    /// Álbuns também têm lista de reprodução e marcador, mas não são playlists.
    var isPlaylist = false
    let update: (MusicPage) -> Void
    @State private var loadingMore = false

    /// O mix pessoal vem primeiro; sem ele, a primeira playlist sugerida.
    private var hero: MusicItem? {
        guard isHome else { return nil }
        let lists = page.sections.flatMap(\.items).filter { $0.kind == .playlist && $0.artwork != nil }
        return lists.first(where: \.isPersonalMix) ?? lists.first
    }
    private var mixSection: UUID? {
        guard isHome else { return nil }
        let candidates = page.sections.filter { $0.items.count > 1 && $0.items.allSatisfy { $0.kind == .playlist } }
        return (candidates.first { $0.items.contains(where: \.isPersonalMix) } ?? candidates.first)?.id
    }

    private var hasHeader: Bool { !page.title.isEmpty && (page.artwork != nil || page.playlistID != nil) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if let hero { HeroCard(item: hero) }
                if hasHeader { header } else if !isHome && !fallbackTitle.isEmpty {
                    Text(page.title.isEmpty ? fallbackTitle : page.title).font(.system(size: 30, weight: .bold))
                }
                if page.sections.isEmpty {
                    ContentUnavailableView("Nada por aqui ainda", systemImage: "music.note.list")
                        .frame(maxWidth: .infinity).padding(.top, 60)
                }
                ForEach(page.sections) { section in
                    SectionView(section: section, page: page, alone: page.sections.count == 1 && !isHome, isHome: isHome, asMixes: section.id == mixSection)
                }
                if page.next != nil {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                        .onAppear(perform: loadMore)
                        .id(page.sections.reduce(0) { $0 + $1.items.count })
                }
            }
            .padding(.horizontal, 26).padding(.top, 6).padding(.bottom, 28)
        }
    }

    private func loadMore() {
        guard !loadingMore else { return }
        loadingMore = true
        Task {
            defer { loadingMore = false }
            if let new = try? await model.more(page, endpoint: endpoint) { update(new) }
            else { var stop = page; stop.next = nil; update(stop) }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 24) {
            Artwork(url: page.artwork, size: 220).shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            VStack(alignment: .leading, spacing: 8) {
                Text(page.title).font(.largeTitle.bold()).lineLimit(3).textSelection(.enabled)
                if !page.subtitle.isEmpty { Text(page.subtitle).font(.title3).foregroundStyle(.tint) }
                if !page.details.isEmpty { Text(page.details).font(.callout).foregroundStyle(.secondary) }
                if !page.about.isEmpty { Text(page.about).font(.callout).foregroundStyle(.secondary).lineLimit(3).help(page.about) }
                ViewThatFits(in: .horizontal) {
                    HStack { playButtons; libraryButton }
                    VStack(alignment: .leading) { HStack { playButtons }; libraryButton }
                }
                .controlSize(.large).padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var playButtons: some View {
        Button { model.play(page) } label: { Label("Reproduzir", systemImage: "play.fill").frame(minWidth: 100) }
            .buttonStyle(.borderedProminent)
        Button { model.play(page, shuffle: true) } label: { Label("Aleatório", systemImage: "shuffle").frame(minWidth: 100) }
    }

    @ViewBuilder private var libraryButton: some View {
        if isPlaylist, let id = page.playlistID {
            LibraryButton(item: MusicItem(kind: .playlist, title: page.title, subtitle: page.details, artwork: page.artwork,
                                          browseID: "VL" + id, playlistID: id, tie: page.tie))
        }
    }
}

struct SectionView: View {
    @Environment(AppModel.self) private var model
    let section: MusicSection
    let page: MusicPage
    let alone: Bool
    var isHome = false
    var asMixes = false

    /// "Artista · Álbum • 2026" vira só "Artista".
    private var albumArtist: String {
        let parts = page.subtitle.components(separatedBy: " · ")
        return parts.count > 1 ? parts[0] : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !section.title.isEmpty || section.more != nil {
                HStack {
                    Text(section.title).font(.system(size: 21, weight: .bold)).lineLimit(1)
                    Spacer()
                    if let more = section.more { 
                        NavigationLink(value: more) {
                            HStack(spacing: 6) { Text("Ver todos"); Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)) }
                        }
                        .buttonStyle(.plain).font(.system(size: 13))
                    }
                }
            }
            if asMixes {
                shelf { ForEach(section.items) { MixCard(item: $0) } }
            } else if isHome && section.style == .tracks {
                // Quatro linhas por coluna, para a lista não empurrar o resto do início.
                let rows = min(4, section.items.count)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(52), spacing: 4), count: rows), spacing: 14) {
                        ForEach(Array(section.items.enumerated()), id: \.element.id) { i, item in
                            TrackRow(item: item, number: i + 1, playlistID: nil, fallbackArtist: "", compact: true).frame(width: 330)
                        }
                    }
                }
                .contentMargins(.trailing, 26, for: .scrollContent).padding(.trailing, -26)
                .frame(height: CGFloat(rows) * 56)
            } else if section.style == .tracks {
                LazyVStack(spacing: 0) {
                    ForEach(Array(section.items.enumerated()), id: \.element.id) { i, item in
                        TrackRow(item: item, number: i + 1, playlistID: page.playlistID, fallbackArtist: albumArtist)
                    }
                }
            } else if alone {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 20, alignment: .top)], alignment: .leading, spacing: 24) {
                    ForEach(section.items) { ItemCard(item: $0) }
                }
            } else {
                shelf { ForEach(section.items) { ItemCard(item: $0) } }
            }
        }
    }

    private func shelf<C: View>(@ViewBuilder _ cards: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { LazyHStack(alignment: .top, spacing: 16) { cards() } }
            .contentMargins(.trailing, 26, for: .scrollContent).padding(.trailing, -26)
    }
}

struct ItemCard: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    @State private var hover = false

    var body: some View {
        Button {
            if let route = Route(item) { model.path.append(route) } else { model.play(item) }
        } label: {
            VStack(alignment: item.kind == .artist ? .center : .leading, spacing: 4) {
                Artwork(url: item.artwork, size: 148, circle: item.kind == .artist)
                    .padding(.bottom, 4)
                Text(item.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                if !item.subtitle.isEmpty { Text(item.subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(width: 148)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if hover && item.kind != .artist && item.kind != .other {
                Button { model.play(item) } label: {
                    Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(.white).frame(width: 36, height: 36).background(.tint, in: .circle)
                }
                .buttonStyle(.plain)
                .padding(.top, 104).padding(.trailing, 8)
                .accessibilityLabel("Reproduzir \(item.title)")
            }
        }
        .onHover { hover = $0 }
        .contextMenu { ItemMenu(item: item) }
        .help(item.title)
    }
}

struct TrackRow: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    let number: Int
    let playlistID: String?
    let fallbackArtist: String
    var compact = false
    @State private var hover = false

    private var current: Bool { item.videoID != nil && item.videoID == model.playback.videoID }

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(item.title).lineLimit(1).foregroundStyle(current ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    if item.explicit { Image(systemName: "e.square.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Explícita") }
                }
                let line = item.browseID == nil ? (item.artist.isEmpty ? fallbackArtist : item.artist) : item.subtitle
                if !line.isEmpty { Text(line).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !compact && !item.album.isEmpty && item.browseID == nil {
                Text(item.album).font(.callout).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 220, alignment: .leading)
            }
            if item.browseID != nil {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            } else if !compact {
                Text(item.duration).monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 40, alignment: .trailing)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(hover ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .opacity(item.available ? 1 : 0.4)
        .onHover { hover = $0 }
        .onTapGesture(count: item.browseID == nil ? 2 : 1, perform: open)
        .contextMenu { ItemMenu(item: item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
    }

    @ViewBuilder private var leading: some View {
        ZStack {
            if item.artwork != nil {
                Artwork(url: item.artwork, size: 40, circle: item.kind == .artist)
            } else {
                Text("\(number)").monospacedDigit().foregroundStyle(.secondary).opacity(hover || current ? 0 : 1)
            }
            if item.videoID != nil && item.browseID == nil && (hover || current) {
                Button(action: { current ? model.togglePlay() : open() }) {
                    Image(systemName: current && model.playback.isPlaying ? (hover ? "pause.fill" : "speaker.wave.2.fill") : "play.fill")
                        .foregroundStyle(item.artwork != nil ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                        .frame(width: 40, height: 40)
                        .background(.black.opacity(item.artwork != nil ? 0.45 : 0), in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 40, height: 40)
    }

    private func open() {
        if let route = Route(item) { model.path.append(route) } else { model.play(item, in: playlistID) }
    }
}

/// Salvar, deixar de seguir ou excluir, conforme a relação com a playlist. As duas últimas abrem a confirmação.
struct LibraryButton: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    var body: some View {
        if let id = item.playlistID, let tie = model.tie(id, seen: item.tie) {
            let ask = { model.removing = PlaylistRemoval(id: id, title: item.title, tie: tie) }
            switch tie {
            case .available: Button { model.save(item) } label: { Label("Salvar playlist", systemImage: "bookmark") }
            case .saved: Button(role: .destructive, action: ask) { Label("Deixar de seguir", systemImage: "bookmark.slash") }
            case .own: Button(role: .destructive, action: ask) { Label("Excluir playlist", systemImage: "trash") }
            }
        }
    }
}

struct ItemMenu: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    var body: some View {
        if item.kind != .artist && item.kind != .other { Button("Reproduzir") { model.play(item) } }
        if let v = item.videoID {
            Button("Iniciar rádio") { model.play(item, in: "RDAMVM" + v) }
            if model.signedIn == true {
                Button(model.isLiked(v) ? "Remover das curtidas" : "Curtir") { model.toggleLike(v) }
                Menu("Adicionar à playlist") {
                    ForEach(model.playlists) { p in Button(p.title) { model.add(item, to: p) } }
                }
            }
            if let a = item.artistID { Button("Ir para o artista") { model.openArtist(a, item.artist) } }
        } else if let route = Route(item) {
            Button("Abrir") { model.path.append(route) }
            if item.kind == .playlist {
                Divider()
                LibraryButton(item: item)
            }
        }
    }
}
