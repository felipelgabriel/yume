import SwiftUI

extension MusicItem {
    /// Mixes que o YouTube Music monta para a pessoa.
    var isPersonalMix: Bool { playlistID?.hasPrefix("RDTMAK") == true }
}

/// Destaque do início: o mix pessoal, ou a primeira playlist sugerida.
struct HeroCard: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    private let night = Color(.sRGB, red: 0.09, green: 0.06, blue: 0.1)

    private var title: String {
        if item.isPersonalMix, let name = model.account?.firstName { return String(localized: "Seu Mix, \(name)") }
        return item.title
    }

    var body: some View {
        let personal = item.isPersonalMix
        VStack(alignment: .leading, spacing: 8) {
            Text(personal ? "Mix personalizado" : "Em destaque").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tint)
            Text(title).font(.system(size: 34, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
            Text(personal ? String(localized: "Uma seleção feita especialmente para o seu momento.") : item.subtitle)
                .font(.system(size: 15)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
            Button { model.play(item) } label: {
                Label(personal ? "Tocar mix" : "Tocar agora", systemImage: "play.fill").font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 22).frame(height: 40).background(.tint, in: .capsule).contentShape(.capsule)
            }
            .buttonStyle(.plain).padding(.top, 8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 320, alignment: .leading)
        .padding(.leading, 34)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 230)
        .background {
            GeometryReader { geo in
                let side = max(geo.size.width * 0.68, geo.size.height)
                ZStack(alignment: .trailing) {
                    night
                    Artwork(url: item.artwork, size: side).frame(width: side, height: geo.size.height, alignment: .top).clipped()
                    LinearGradient(stops: [.init(color: night, location: 0.32), .init(color: night.opacity(0), location: 0.85)],
                                   startPoint: .leading, endPoint: .trailing)
                    RadialGradient(colors: [.yumeCrimson.opacity(0.45), .clear], center: .bottomLeading, startRadius: 0, endRadius: geo.size.width * 0.5)
                }
            }
        }
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12)) }
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture { if let route = Route(item) { model.path.append(route) } }
        .contextMenu { ItemMenu(item: item) }
    }
}

/// Cartão largo com o texto sobre a imagem.
struct MixCard: View {
    @Environment(AppModel.self) private var model
    let item: MusicItem
    @State private var hover = false

    var body: some View {
        Button { if let route = Route(item) { model.path.append(route) } else { model.play(item) } } label: {
            Artwork(url: item.artwork, size: 216).frame(width: 216, height: 150, alignment: .top)
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: UnitPoint(x: 0.5, y: 0.25), endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(item.subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                    }
                    .foregroundStyle(.white).multilineTextAlignment(.leading).padding(14).padding(.trailing, 42)
                }
                .clipShape(.rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(hover ? 0.35 : 0.1)) }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottomTrailing) {
            Button { model.play(item) } label: {
                Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(.white).frame(width: 34, height: 34)
                    .background(hover ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.28)), in: .circle).contentShape(.circle)
            }
            .buttonStyle(.plain).padding(12).accessibilityLabel("Reproduzir \(item.title)")
        }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
        .contextMenu { ItemMenu(item: item) }
    }
}
