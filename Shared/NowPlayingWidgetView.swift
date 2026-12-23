import AppIntents
import SwiftUI
import WidgetKit

struct NowPlayingWidgetView: View {
    let state: NowPlayingState
    let small: Bool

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
                    control(ShuffleIntent(), "shuffle", "Ordem aleatória", 12, on: state.shuffle)
                    Spacer(minLength: 0)
                    control(PreviousTrackIntent(), "backward.fill", "Anterior", 15)
                    Spacer(minLength: 0)
                    playButton(38)
                    Spacer(minLength: 0)
                    control(NextTrackIntent(), "forward.fill", "Próxima", 15)
                    Spacer(minLength: 0)
                    control(RepeatIntent(), state.repeatMode == "ONE" ? "repeat.1" : "repeat", "Repetir", 12, on: state.repeatMode != "NONE")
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

    @ViewBuilder private var progress: some View {
        if let span = state.span {
            // O sistema anima a barra sozinho, sem precisar atualizar o widget.
            ProgressView(timerInterval: span, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(Self.crimson)
        } else {
            ProgressView(value: min(state.position, state.duration), total: max(state.duration, 1)).tint(Self.crimson)
        }
    }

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
                .frame(width: size, height: size).background(Self.crimson, in: .circle)
        }
        .buttonStyle(.plain).accessibilityLabel(state.isPlaying ? "Pausar" : "Reproduzir")
    }

    private func control(_ intent: some AppIntent, _ icon: String, _ label: String, _ size: CGFloat, on: Bool = false) -> some View {
        Button(intent: intent) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .foregroundStyle(on ? Self.crimson : .white).frame(width: 30, height: 30).contentShape(.rect)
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
