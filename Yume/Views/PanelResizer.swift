import SwiftUI

/// Limites da largura do painel direito.
enum PanelWidth {
    static let standard: CGFloat = 316
    static let range: ClosedRange<CGFloat> = 270...520
    /// Espaço que as páginas nunca perdem para o painel.
    static let pages: CGFloat = 520

    static func fit(_ width: CGFloat, window: CGFloat, sidebar: CGFloat) -> CGFloat {
        let most = min(range.upperBound, window - sidebar - 1 - pages)
        return max(range.lowerBound, min(width, most))
    }
}

/// Divisória do painel: arraste para mudar a largura, dois cliques para voltar ao padrão.
struct PanelResizer: View {
    @Environment(AppModel.self) private var model
    /// Largura em uso, já dentro dos limites da janela.
    let width: CGFloat
    let fit: (CGFloat) -> CGFloat
    @State private var start: CGFloat?
    @State private var hovering = false

    var body: some View {
        let active = hovering || start != nil
        Rectangle().fill(.primary.opacity(0.08)).frame(width: 1)
            .overlay {
                Rectangle().fill(.tint).frame(width: 3).opacity(active ? 0.9 : 0)
                    .animation(.easeOut(duration: 0.15), value: active)
            }
            .overlay {
                Color.clear.frame(width: 11).contentShape(.rect)
                    .pointerStyle(.frameResize(position: .leading))
                    .onHover { hovering = $0 }
                    .gesture(drag)
                    .simultaneousGesture(TapGesture(count: 2).onEnded { model.panelWidth = PanelWidth.standard; model.savePanelWidth() })
                    .help("Arraste para mudar a largura. Dois cliques voltam ao padrão.")
                    .accessibilityElement()
                    .accessibilityLabel("Largura do painel")
                    .accessibilityValue("\(Int(width)) pontos")
                    .accessibilityAdjustableAction { direction in
                        model.panelWidth = fit(width + (direction == .increment ? 20 : -20))
                        model.savePanelWidth()
                    }
            }
    }

    private var drag: some Gesture {
        // Coordenadas da janela: a divisória se move junto com o arraste.
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { g in
                let from = start ?? width
                start = from
                model.panelWidth = fit(from - g.translation.width)
            }
            .onEnded { _ in start = nil; model.savePanelWidth() }
    }
}
