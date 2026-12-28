import SwiftUI

/// Painel direito: o que está tocando, com fila, letra e relacionadas.
struct NowPanel: View {
    private enum Tab: String, CaseIterable { case queue = "Fila", lyrics = "Letra", related = "Relacionadas" }
    @Environment(AppModel.self) private var model
    var width = PanelWidth.standard
    @State private var tab = Tab.queue

    var body: some View {
        GeometryReader { geo in
            // A capa acompanha a largura, mas deixa lugar para a fila.
            content(cover: min(width - 84, max(200, geo.size.height * 0.4)))
        }
        .background { GlowBackground(base: .yumePanel, at: .bottomTrailing, strength: 0.16) }
    }

    private func content(cover: CGFloat) -> some View {
        let p = model.playback
        return VStack(spacing: 0) {
            Button { model.openNowPlaying() } label: {
                Artwork(url: p.artwork, size: cover, loadSize: 436).shadow(color: .black.opacity(0.35), radius: 14, y: 8)
            }
            .buttonStyle(.plain).help("Abrir Tocando agora").accessibilityLabel("Abrir Tocando agora")
            .padding(.top, 34).padding(.bottom, 16)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.displayTitle).font(.system(size: 17, weight: .semibold)).lineLimit(1).help(p.title)
                    if p.isAd {
                        Button("Ver opções do anúncio") { model.openNowPlaying() }
                            .buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(.tint)
                    } else {
                        ArtistLink().font(.system(size: 13))
                    }
                }
                Spacer(minLength: 8)
                LikeButton().font(.system(size: 19))
            }
            ProgressSlider(stacked: true).padding(.top, 12)
            TransportButtons(size: 46).padding(.top, 6).padding(.bottom, 14)
            tabs
            Group {
                switch tab {
                case .queue: QueueView()
                case .lyrics: if p.hasTrack { LyricsView(videoID: p.videoID, compact: true) } else { Spacer() }
                case .related: if p.hasTrack { RelatedView(videoID: p.videoID) } else { Spacer() }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 18)
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button { tab = t } label: {
                    VStack(spacing: 8) {
                        Text(LocalizedStringKey(t.rawValue)).font(.system(size: 13, weight: tab == t ? .semibold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(tab == t ? .primary : .secondary)
                        Rectangle().fill(tab == t ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.1)))
                            .frame(height: tab == t ? 2 : 1).frame(height: 2, alignment: .bottom)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(.bottom, 8)
    }
}

/// Linha compacta usada na fila e nas relacionadas.
struct CompactRow: View {
    @Environment(AppModel.self) private var model
    var artwork: URL?
    var title: String
    var subtitle: String
    var trailing = ""
    var current = false
    var circle = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if current {
                    Image(systemName: "waveform").font(.system(size: 16)).frame(width: 38, height: 38)
                        .symbolEffect(.variableColor.iterative, isActive: model.playback.isPlaying)
                } else {
                    Artwork(url: artwork, size: 38, circle: circle)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(trailing).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
        }
        .buttonStyle(NavRowStyle(selected: current))
    }
}

struct QueueView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.queue) { e in
                        CompactRow(artwork: e.artwork, title: e.title, subtitle: e.artist, trailing: e.duration,
                                   current: e.id == model.playback.index) { model.jump(e.id) }
                            .id(e.id)
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)
            .overlay {
                if model.queue.isEmpty {
                    ContentUnavailableView("Fila vazia", systemImage: "list.bullet", description: Text("Toque uma música para começar."))
                }
            }
            .onAppear { proxy.scrollTo(model.playback.index, anchor: .top) }
            .onChange(of: model.playback.index) { _, i in withAnimation { proxy.scrollTo(i, anchor: .top) } }
        }
    }
}

struct RelatedView: View {
    @Environment(AppModel.self) private var model
    let videoID: String
    @State private var sections: [MusicSection]?
    @State private var failed = false

    var body: some View {
        Group {
            if failed {
                ContentUnavailableView("Não foi possível carregar", systemImage: "wifi.exclamationmark")
            } else if let sections {
                if sections.isEmpty {
                    ContentUnavailableView("Nada relacionado", systemImage: "music.note.list")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(sections) { s in
                                Text(s.title).font(.system(size: 13, weight: .semibold)).padding(.top, 10).padding(.leading, 9)
                                ForEach(s.items.prefix(6)) { item in
                                    CompactRow(artwork: item.artwork, title: item.title, subtitle: item.subtitle, circle: item.kind == .artist) {
                                        if let route = Route(item) { model.path.append(route) } else { model.play(item) }
                                    }
                                    .contextMenu { ItemMenu(item: item) }
                                }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                    .scrollIndicators(.never)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: videoID) {
            sections = nil; failed = false
            do { let found = try await model.related(to: videoID); if !Task.isCancelled { sections = found } }
            catch { if !Task.isCancelled { failed = true } }
        }
    }
}
