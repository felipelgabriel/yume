import SwiftUI
import XCTest
@testable import Yume

@MainActor
final class AppearanceTests: XCTestCase {
    /// O fundo já apareceu como um quadrado no meio da tela: precisa cobrir até os cantos.
    func testBackdropFillsWholeArea() throws {
        for size in [CGSize(width: 1000, height: 700), CGSize(width: 400, height: 900)] {
            let r = ImageRenderer(content: ArtworkBackdrop(url: nil).frame(width: size.width, height: size.height))
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(r.cgImage))
            XCTAssertEqual(CGFloat(bitmap.pixelsWide), size.width)
            let w = bitmap.pixelsWide, h = bitmap.pixelsHigh
            // Longe do ícone central, todos os pontos devem ter a mesma intensidade.
            let alphas = [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)].map { bitmap.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0 }
            XCTAssertGreaterThan(alphas.min()!, 0.005, "\(alphas)")
            XCTAssertEqual(alphas.min()!, alphas.max()!, accuracy: 0.02)
        }
    }

    func testPanelWidthStaysWithinLimits() {
        func fit(_ w: CGFloat, _ window: CGFloat) -> CGFloat { PanelWidth.fit(w, window: window, sidebar: 236) }
        XCTAssertEqual(fit(316, 1440), 316)
        XCTAssertEqual(fit(50, 1440), 270)
        XCTAssertEqual(fit(900, 1440), 520)
        XCTAssertEqual(fit(520, 1080), 323)
        XCTAssertGreaterThanOrEqual(1080 - 236 - 1 - fit(520, 1080), PanelWidth.pages)
    }

    func testThemeAppliesToWholeApp() {
        let before = NSApplication.shared.appearance
        defer { NSApplication.shared.appearance = before }
        Theme.dark.apply()
        XCTAssertEqual(NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), .darkAqua)
        Theme.light.apply()
        XCTAssertEqual(NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), .aqua)
        Theme.system.apply()
        XCTAssertNil(NSApplication.shared.appearance)
    }
}
