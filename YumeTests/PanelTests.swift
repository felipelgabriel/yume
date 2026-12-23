import SwiftUI
import XCTest
@testable import Yume

/// Arrasta a divisória do painel com eventos de mouse, como a pessoa faria.
@MainActor
final class PanelTests: XCTestCase {
    /// Em janela inativa o primeiro clique é descartado; aceitá-lo evita tirar o foco de quem usa o Mac.
    private final class FirstClickView<V: View>: NSHostingView<V> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func testWidthIsRemembered() {
        let saved = UserDefaults.standard.object(forKey: "panelWidth")
        defer { UserDefaults.standard.set(saved, forKey: "panelWidth") }
        let m = AppModel(engine: WebEngine(store: .nonPersistent()))
        m.panelWidth = 402
        m.savePanelWidth()
        XCTAssertEqual(AppModel(engine: WebEngine(store: .nonPersistent())).panelWidth, 402)
    }

    func testDraggingResizesPanelWithinLimits() async throws {
        let saved = UserDefaults.standard.object(forKey: "panelWidth") as? Double
        let m = AppModel(engine: WebEngine(store: .nonPersistent()), fixedVolume: 0)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 860),
                           styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.alphaValue = 0
        win.contentView = FirstClickView(rootView: RootView().environment(m))
        win.setContentSize(NSSize(width: 1440, height: 860))
        win.orderBack(nil)
        defer { win.close() }
        try await Task.sleep(for: .seconds(1))
        let right = win.contentLayoutRect.width

        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, clicks: Int = 1) async throws {
            win.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 400), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber, context: nil,
                eventNumber: 0, clickCount: clicks, pressure: 1)))
            try await Task.sleep(for: .milliseconds(30))
        }
        func drag(by dx: CGFloat) async throws {
            let x = right - m.panelWidth - 0.5
            try await mouse(.leftMouseDown, x)
            for i in 1...10 { try await mouse(.leftMouseDragged, x + dx * CGFloat(i) / 10) }
            try await mouse(.leftMouseUp, x + dx)
            try await Task.sleep(for: .milliseconds(200))
        }
        try await drag(by: -100)
        XCTAssertEqual(m.panelWidth, 416, accuracy: 3)
        try await drag(by: -400)
        XCTAssertEqual(m.panelWidth, PanelWidth.range.upperBound)
        try await drag(by: 500)
        XCTAssertEqual(m.panelWidth, PanelWidth.range.lowerBound)
        for n in 1...2 {
            try await mouse(.leftMouseDown, right - m.panelWidth - 0.5, clicks: n)
            try await mouse(.leftMouseUp, right - m.panelWidth - 0.5, clicks: n)
        }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(m.panelWidth, PanelWidth.standard)
        XCTAssertEqual(UserDefaults.standard.object(forKey: "panelWidth") as? Double, saved, "o teste mexeu na preferência da pessoa")
    }
}
