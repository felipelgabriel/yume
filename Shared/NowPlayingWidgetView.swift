import AppIntents
import SwiftUI
import WidgetKit

struct NowPlayingWidgetView: View {
    let state: NowPlayingState
    let small: Bool
    /// Na mesa o macOS pode pintar tudo de uma cor só; aí o contraste vem da transparência.
    var mono = false
    var date = Date.now

    static let crimson = Color(.sRGB, red: 0.94, green: 0.13, blue: 0.27)

    var body: some View {
        if !state.hasTrack { idle } else if small { compact } else { wide }
    }

    private var idle: some View {
        VStack(spacing: 8) {
            Image("YumeSymbol").resizable().scaledToFit().frame(height: 40)
            Text(state.isOpen ? "Nada tocando" : "Yume fechado").font(.system(size: 14, weight: .semibold))
            Text(state.isOpen ? "Escolha uma música" : "Clique para abrir").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                cover(58)
                Spacer(minLength: 0)
                Image("YumeSymbol").resizable().scaledToFit().frame(height: 18)
            }
            Spacer(minLength: 6)
            names(title: 13, artist: 11.5)
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                control(PreviousTrackIntent(), "backward.fill", "Anterior", 14)
                Spacer(minLength: 0)
                playButton(34)
                Spacer(minLength: 0)
                control(NextTrackIntent(), "forward.fill", "Próxima", 14)
            }
        }
        .foregroundStyle(.white)
    }

    private var wide: some View {
        HStack(spacing: 14) {
            cover(126)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    names(title: 15, artist: 12.5)
                    Spacer(minLength: 6)
                    Image("YumeSymbol").resizable().scaledToFit().frame(height: 18)
                }
                Spacer(minLength: 4)
                progress
                Spacer(minLength: 4)
                HStack(spacing: 0) {
                    control(ShuffleIntent(), "shuffle", "Ordem aleatória", 12, toggles: true, on: state.shuffle)
                    Spacer(minLength: 0)
                    control(PreviousTrackIntent(), "backward.fill", "Anterior", 15)
                    Spacer(minLength: 0)
                    playButton(38)
                    Spacer(minLength: 0)
                    control(NextTrackIntent(), "forward.fill", "Próxima", 15)
                    Spacer(minLength: 0)
                    control(RepeatIntent(), state.repeatMode == "ONE" ? "repeat.1" : "repeat", "Repetir", 12, toggles: true, on: state.repeatMode != "NONE")
                }
            }
        }
        .foregroundStyle(.white)
    }

    private func names(title: CGFloat, artist: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.title).font(.system(size: title, weight: .semibold))
            if !state.artist.isEmpty { Text(state.artist).font(.system(size: artist)).foregroundStyle(.white.opacity(0.7)) }
        }
        .lineLimit(1)
    }

    /// Widgets não aceitam arrastar: a barra é feita de trechos, e clicar em um leva a música até ele.
    private var progress: some View {
        let done = state.progress(at: date), parts = 24
        return VStack(spacing: 1) {
            ZStack {
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.25))
                    Capsule().fill(mono ? .white : Self.crimson).frame(width: max(5, geo.size.width * done))
                }
                .frame(height: 5)
                HStack(spacing: 0) {
                    ForEach(0..<parts, id: \.self) { i in
                        let point = (Double(i) + 0.5) / Double(parts)
                        Button(intent: SeekIntent(fraction: i == 0 ? 0 : point)) { Color.clear.contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Ir para \(clock(point * state.duration))")
                            // Um ponto a cada seis basta para o leitor de tela.
                            .accessibilityHidden(i % 6 != 0)
                    }
                }
            }
            .frame(height: 18)
            HStack {
                if let span = state.span { Text(timerInterval: span, countsDown: false) } else { Text(clock(state.position)) }
                Spacer()
                Text(clock(state.duration))
            }
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
        }
    }

    private func clock(_ t: Double) -> String { Duration.seconds(t.rounded()).formatted(.time(pattern: .minuteSecond)) }

    private func cover(_ size: CGFloat) -> some View {
        ZStack {
            Rectangle().fill(.white.opacity(0.12))
            if let image = state.artwork.flatMap(NSImage.init(data:)) {
                Image(nsImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.35)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.1))
        .accessibilityHidden(true)
    }

    private func playButton(_ size: CGFloat) -> some View {
        Button(intent: TogglePlayIntent()) {
            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
                .frame(width: size, height: size).background(mono ? .white.opacity(0.25) : Self.crimson, in: .circle)
        }
        .buttonStyle(.plain).accessibilityLabel(state.isPlaying ? "Pausar" : "Reproduzir")
    }

    private func control(_ intent: some AppIntent, _ icon: String, _ label: LocalizedStringKey, _ size: CGFloat, toggles: Bool = false, on: Bool = false) -> some View {
        Button(intent: intent) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .foregroundStyle(mono ? .white.opacity(on || !toggles ? 1 : 0.5) : on ? Self.crimson : .white).frame(width: 30, height: 30).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fundo do Yume: escuro, com o brilho vermelho no canto.
struct NowPlayingWidgetBackground: View {
    var body: some View {
        Color(.sRGB, red: 0.075, green: 0.06, blue: 0.085).overlay {
            RadialGradient(colors: [NowPlayingWidgetView.crimson.opacity(0.5), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 260)
        }
    }
}
