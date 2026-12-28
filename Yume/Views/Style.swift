import SwiftUI

/// Cores do Yume. A versão escura é a principal; a clara segue a mesma hierarquia.
extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
    static let yumeCrimson = Color(.sRGB, red: 0.94, green: 0.13, blue: 0.27)
    static let yumeMain = pair(0xFCFAFB, 0x0B0A0E)
    static let yumeSide = pair(0xF3ECEF, 0x1B151E)
    static let yumePanel = pair(0xF6F1F3, 0x19151B)
    static let yumeField = pair(0xEFE8EB, 0x221D25)
}

/// Fundo das laterais e da barra: cor base com o brilho da logo num canto.
struct GlowBackground: View {
    var base: Color
    var at: UnitPoint
    var strength = 0.4
    var radius: CGFloat = 420
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        base.overlay {
            RadialGradient(colors: [.yumeCrimson.opacity(scheme == .dark ? strength : strength * 0.4), .clear],
                           center: at, startRadius: 0, endRadius: radius)
        }
    }
}

struct YumeLogo: View {
    var body: some View {
        HStack(spacing: 11) {
            Image("YumeSymbol").resizable().interpolation(.high).scaledToFit().frame(height: 34)
            Image("YumeWordmark").resizable().scaledToFit().frame(height: 23).foregroundStyle(.primary)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Yume")
    }
}

/// Barra fina arrastável, usada no progresso e no volume.
struct YumeSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var label: LocalizedStringKey
    var onEnd: () -> Void = {}
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        GeometryReader { geo in
            let span = max(range.upperBound - range.lowerBound, 0.0001)
            let part = min(1, max(0, (value - range.lowerBound) / span))
            let thumb: CGFloat = hover ? 14 : 12
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.18)).frame(height: 4)
                Capsule().fill(.tint).frame(width: max(4, geo.size.width * part), height: 4)
                Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .frame(width: thumb, height: thumb)
                    .offset(x: (geo.size.width - thumb) * part)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value = range.lowerBound + span * min(1, max(0, $0.location.x / max(1, geo.size.width))) }
                .onEnded { _ in onEnd() })
        }
        .frame(height: 16)
        .opacity(enabled ? 1 : 0.5)
        .onHover { hover = $0 }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { value }, set: { value = $0; onEnd() }), in: range) { Text(label) }
        }
    }
}

/// Item de navegação da lateral e linhas selecionáveis.
struct NavRowStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, selected: selected) }

    private struct Row: View {
        let configuration: Configuration
        let selected: Bool
        @State private var hover = false
        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 10)
                    if selected {
                        shape.fill(.tint.opacity(0.42)).overlay { shape.strokeBorder(.tint.opacity(0.5)) }
                    } else if hover {
                        shape.fill(.primary.opacity(0.07))
                    }
                }
                .contentShape(.rect)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .onHover { hover = $0 }
        }
    }
}
