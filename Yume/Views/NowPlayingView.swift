import SwiftUI

/// Tela do que está tocando: capa ou vídeo, controles, letra, fila e dados da música.
struct NowPlayingView: View {
    private enum Panel: String, CaseIterable { case lyrics = "Letra", queue = "A seguir", info = "Detalhes" }
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.backdrop) private var showsBackdrop = true
    @State private var panel = Panel.lyrics

    /// Em anúncios o player oficial aparece sempre, para o botão "Pular" ficar ao alcance.
    private var showsVideo: Bool {
        let p = model.playback
        return model.path.isEmpty && p.hasTrack && (p.isAd || (model.wantsVideo && p.hasVideo))
    }

    var body: some View {
        Group {
            if model.playback.hasTrack {
                GeometryReader { geo in
                    HStack(spacing: 32) {
                        player(in: CGSize(width: geo.size.width * (showsVideo ? 0.58 : 0.44), height: geo.size.height - 48))
                        panelView
                    }
                    .padding(.horizontal, 28).padding(.vertical, 24)
                }
                .background { if showsBackdrop { ArtworkBackdrop(url: model.playback.artwork).ignoresSafeArea() } }
            } else {
                ContentUnavailableView("Nada tocando", systemImage: "play.circle", description: Text("Escolha uma música para ver a capa, a letra e o vídeo aqui."))
            }
        }
        .navigationTitle("Tocando agora")
    }

    /// Altura dos textos e controles abaixo da capa.
    private let controls: CGFloat = 320

    private func player(in area: CGSize) -> some View {
        let p = model.playback
        let side = max(140, min(area.width, area.height - controls))
        return VStack(spacing: 14) {
            Spacer(minLength: 0)
            if showsVideo {
                VideoHost(engine: model.engine)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: area.width, maxHeight: max(140, area.height - controls))
                    .clipShape(.rect(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            } else {
                Artwork(url: p.artwork, size: side).shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            }
            Picker("Exibição", selection: Binding(get: { model.wantsVideo && p.hasVideo }, set: { model.setVideo($0) })) {
                Text("Capa").tag(false)
                Text("Vídeo").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 180)
            .disabled(!p.hasVideo || p.isAd)
            .help(p.hasVideo ? "Alternar entre capa e vídeo" : "Esta música não tem vídeo")

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.displayTitle).font(.title2.bold()).lineLimit(1).help(p.title).textSelection(.enabled)
                    Button(p.artist) { model.openArtist(p.artistID, p.artist) }
                        .buttonStyle(.plain).font(.title3).foregroundStyle(.tint).lineLimit(1).disabled(p.artistID.isEmpty)
                    let line = [p.album, p.year ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !line.isEmpty { Text(line).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                LikeButton().font(.system(size: 22))
            }
            ProgressSlider(stacked: true)
            TransportButtons(size: 54)
            VolumeSlider().frame(maxWidth: 220)
            Spacer(minLength: 0)
        }
        .frame(width: area.width)
    }

    private var panelView: some View {
        VStack(spacing: 14) {
            Picker("Painel", selection: $panel) {
                ForEach(Panel.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
            switch panel {
            case .lyrics: LyricsView(videoID: model.playback.videoID)
            case .queue: QueueView()
            case .info: details
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var details: some View {
        let p = model.playback
        let rows: [(String, String)] = [
            (String(localized: "Título"), p.title), (String(localized: "Artista"), p.artist), (String(localized: "Álbum"), p.album), (String(localized: "Ano"), p.year ?? ""),
            (String(localized: "Duração"), clock(p.duration)), (String(localized: "Áudio recebido"), p.quality ?? ""), (String(localized: "Vídeo"), p.hasVideo ? String(localized: "Disponível") : String(localized: "Não disponível")),
            (String(localized: "No YouTube Music"), p.extras.filter { $0 != p.year }.joined(separator: "\n")),
        ]
        return ScrollView {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 12) {
                ForEach(rows.filter { !$0.1.isEmpty }, id: \.0) { name, value in
                    GridRow {
                        Text(name).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                        Text(value).textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        }
    }
}

/// Cores da capa desfocadas, preenchendo toda a área disponível.
struct ArtworkBackdrop: View {
    let url: URL?
    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = 300
            Artwork(url: url, size: side)
                // Folga extra para as bordas desfocadas ficarem fora da tela.
                .scaleEffect((max(geo.size.width, geo.size.height) + 400) / side)
                .blur(radius: 90)
                .opacity(0.28)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
        .allowsHitTesting(false)
    }
}

struct LyricsView: View {
    @AppStorage(SettingsKey.lyricsSize) private var size = 16.0
    @Environment(AppModel.self) private var model
    let videoID: String
    var compact = false
    private enum Phase { case loading, none, failed(String), ready(Lyrics) }
    @State private var phase = Phase.loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch phase {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .none: ContentUnavailableView("Letra não disponível", systemImage: "text.quote", description: Text("O YouTube Music não tem a letra desta música."))
            case .failed(let message):
                ContentUnavailableView {
                    Label("Não foi possível carregar a letra", systemImage: "wifi.exclamationmark")
                } description: { Text(message) } actions: { Button("Tentar de novo") { attempt += 1 } }
            case .ready(let lyrics):
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(lyrics.text).font(.system(size: compact ? size - 2 : size, weight: .medium)).lineSpacing(size * 0.55).textSelection(.enabled)
                        if !lyrics.source.isEmpty { Text(lyrics.source).font(.caption).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                }
                .id(videoID)
            }
        }
        .task(id: "\(videoID)|\(attempt)") {
            phase = .loading
            do {
                let found = try await model.lyrics(for: videoID)
                if !Task.isCancelled { phase = found.map(Phase.ready) ?? .none }
            } catch { if !Task.isCancelled { phase = .failed(error.localizedDescription) } }
        }
    }
}

/// Recebe a página oficial emprestada enquanto está na tela.
struct VideoHost: NSViewRepresentable {
    let engine: WebEngine
    func makeCoordinator() -> WebEngine { engine }
    func makeNSView(context: Context) -> NSView {
        let v = NSView(); v.wantsLayer = true; v.layer?.backgroundColor = .black
        return v
    }
    func updateNSView(_ view: NSView, context: Context) { engine.attach(to: view) }
    static func dismantleNSView(_ view: NSView, coordinator: WebEngine) { coordinator.release(from: view) }
}
