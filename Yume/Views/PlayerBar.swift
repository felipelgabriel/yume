import SwiftUI

func clock(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

extension Playback {
    var displayTitle: String { isAd ? String(localized: "Anúncio") : hasTrack ? title : String(localized: "Nada tocando") }
}

/// Aleatório, anterior, tocar, próxima e repetir.
struct TransportButtons: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 46

    var body: some View {
        let p = model.playback
        HStack(spacing: size * 0.42) {
            ToggleIcon("shuffle", on: p.shuffle, label: "Ordem aleatória") { model.engine.command("shuffle") }
                .font(.system(size: size * 0.34))
            icon("backward.end.fill", "Anterior", model.previous)
            Button { model.togglePlay() } label: {
                Image(systemName: p.isPlaying ? "pause.fill" : "play.fill").font(.system(size: size * 0.42))
                    .foregroundStyle(scheme == .dark ? .black : .white)
                    .frame(width: size, height: size).background(.primary, in: .circle).contentShape(.circle)
            }
            .buttonStyle(.plain).help(p.isPlaying ? "Pausar" : "Reproduzir").accessibilityLabel(p.isPlaying ? "Pausar" : "Reproduzir")
            icon("forward.end.fill", "Próxima", model.next)
            ToggleIcon(p.repeatMode == "ONE" ? "repeat.1" : "repeat", on: p.repeatMode != "NONE", label: "Repetir") { model.engine.command("repeat") }
                .font(.system(size: size * 0.34))
        }
        .disabled(!p.hasTrack)
    }

    private func icon(_ name: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).font(.system(size: size * 0.38)).frame(width: 28, height: 28).contentShape(.rect) }
            .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

struct ProgressSlider: View {
    @Environment(AppModel.self) private var model
    /// Tempos embaixo da barra, em vez de nas pontas.
    var stacked = false
    @State private var drag: Double?

    var body: some View {
        let p = model.playback
        let bar = YumeSlider(value: Binding(get: { drag ?? p.time }, set: { drag = $0 }), range: 0...max(p.duration, 1), label: "Posição da música") {
            if let d = drag { model.seek(d); drag = nil }
        }
        Group {
            if stacked {
                VStack(spacing: 2) { bar; HStack { Text(clock(drag ?? p.time)); Spacer(); Text(clock(p.duration)) } }
            } else {
                HStack(spacing: 10) {
                    Text(clock(drag ?? p.time)).frame(width: 40, alignment: .trailing)
                    bar
                    Text(clock(p.duration)).frame(width: 40, alignment: .leading)
                }
            }
        }
        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).disabled(!p.hasTrack || p.isAd)
    }
}

struct ArtistLink: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.playback
        Button(p.artist) { model.openArtist(p.artistID, p.artist) }
            .buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(1).disabled(p.artistID.isEmpty)
    }
}

struct LikeButton: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.playback
        if p.hasTrack {
            let liked = model.isLiked(p.videoID)
            ToggleIcon(liked ? "heart.fill" : "heart", on: liked, label: liked ? "Remover das curtidas" : "Curtir") { model.toggleLike(p.videoID) }
        }
    }
}

struct PlayerBar: View {
    @Environment(AppModel.self) private var model
    var showsProgress: Bool
    var wide: Bool

    var body: some View {
        let p = model.playback
        HStack(spacing: 20) {
            HStack(spacing: 14) {
                Button { model.openNowPlaying() } label: { Artwork(url: p.artwork, size: 54) }
                    .buttonStyle(.plain).help("Abrir Tocando agora").accessibilityLabel("Abrir Tocando agora")
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.displayTitle).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    if !p.isAd { ArtistLink().font(.system(size: 13)) }
                }
                LikeButton().font(.system(size: 17)).padding(.leading, 6)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 2) {
                TransportButtons(size: showsProgress ? 38 : 46)
                if showsProgress { ProgressSlider().frame(width: 340) }
            }
            .fixedSize()
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                if wide, let q = p.quality {
                    Text(q).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        .help("Formato que o player oficial está recebendo agora")
                }
                if wide { ToggleIcon("music.note.list", on: model.showPanel, label: "Mostrar ou ocultar o painel") { model.showPanel.toggle() } }
                VolumeSlider().frame(width: 120)
                ToggleIcon("arrow.up.left.and.arrow.down.right", on: false, label: "Abrir Tocando agora") { model.openNowPlaying() }
            }
            .font(.system(size: 15)).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24).frame(height: 84)
        .background { GlowBackground(base: .yumeSide, at: UnitPoint(x: 0.4, y: 0), strength: 0.38, radius: 300) }
        .clipped()
    }
}

struct VolumeSlider: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let volume = model.playback.volume
        HStack(spacing: 10) {
            Image(systemName: volume == 0 ? "speaker.slash" : "speaker.wave.2").font(.system(size: 14)).frame(width: 20)
            YumeSlider(value: Binding(get: { volume }, set: { model.setVolume($0) }), label: "Volume")
        }
    }
}

struct ToggleIcon: View {
    let icon: String
    let on: Bool
    let label: LocalizedStringKey
    let action: () -> Void
    init(_ icon: String, on: Bool, label: LocalizedStringKey, action: @escaping () -> Void) {
        self.icon = icon; self.on = on; self.label = label; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.85)))
                .frame(width: 24, height: 28).contentShape(.rect)
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct MiniPlayer: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.playback
        VStack(spacing: 12) {
            Artwork(url: p.artwork, size: 240)
            VStack(spacing: 2) {
                Text(p.displayTitle).fontWeight(.semibold).lineLimit(1)
                Text(p.artist).foregroundStyle(.secondary).lineLimit(1)
            }
            ProgressSlider(stacked: true)
            TransportButtons(size: 42)
        }
        .padding(20).padding(.top, 8).frame(width: 280)
        .background { GlowBackground(base: .yumeSide, at: .bottomTrailing).ignoresSafeArea() }
    }
}
