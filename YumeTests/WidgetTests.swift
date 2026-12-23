import SwiftUI
import XCTest
@testable import Yume

@MainActor
final class WidgetTests: XCTestCase {
    /// Arquivo e canal próprios, para não mexer no Yume aberto da pessoa.
    private let file = NowPlayingFile(url: FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)/t.json"))
    private let channel = "app.sintonia.mac.testes.\(UUID().uuidString)"

    private func song(_ title: String = "Vida Boa", at time: Double = 10, status: Double = 1) -> Playback {
        Playback(message: ["videoID": title, "title": title, "artist": "Victor & Leo", "time": time, "duration": 195.0, "status": status])
    }

    func testPublishesOnlyRealChanges() throws {
        var reloads = 0
        let link = WidgetLink(file: file, channel: channel, reload: { reloads += 1 }, onCommand: { _ in })
        link.publish(song())
        XCTAssertEqual(reloads, 1)
        link.publish(song(at: 10.4)); link.publish(song(at: 11))
        XCTAssertEqual(reloads, 1, "o tempo passar não é novidade")
        link.publish(song(at: 90))
        XCTAssertEqual(reloads, 2, "avançou na faixa")
        link.publish(song(at: 90, status: 2))
        link.publish(song("Outra", at: 0))
        XCTAssertEqual(reloads, 4)
        let s = file.read()
        XCTAssertTrue(s.hasTrack && s.isPlaying)
        XCTAssertEqual(s.title, "Outra")
        let span = try XCTUnwrap(s.span)
        XCTAssertEqual(span.upperBound.timeIntervalSince(span.lowerBound), 195, accuracy: 0.01)
        link.publish(Playback())
        XCTAssertFalse(file.read().hasTrack); XCTAssertTrue(file.read().isOpen)
    }

    func testButtonsReachTheApp() async throws {
        var got: [WidgetCommand] = []
        let link = WidgetLink(file: file, channel: channel, reload: {}, onCommand: { got.append($0) })
        for c in WidgetCommand.allCases { c.send(on: channel) }
        for _ in 0..<40 where got.count < 5 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(got.map(\.rawValue).sorted(), WidgetCommand.allCases.map(\.rawValue).sorted())
        link.publish(song())
        XCTAssertEqual(file.read().answered, 5)
    }

    func testAppearance() async throws {
        var s = NowPlayingState()
        s.title = "Me leva pra casa / Escrito nas estrelas"; s.artist = "Lauana Prado"; s.isOpen = true
        s.position = 70; s.duration = 200; s.isPlaying = true; s.shuffle = true
        let art = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { r in
            NSGradient(colors: [.systemOrange, .systemPurple])?.draw(in: r, angle: 60); return true
        }
        s.artwork = art.tiffRepresentation
        var paused = s; paused.isPlaying = false; paused.artwork = nil; paused.repeatMode = "ONE"
        var idle = NowPlayingState(); idle.isOpen = true
        func box(_ s: NowPlayingState, _ small: Bool) -> some View {
            NowPlayingWidgetView(state: s, small: small).padding(16).frame(width: small ? 170 : 364, height: 170)
                .background { NowPlayingWidgetBackground() }.clipShape(.rect(cornerRadius: 24))
        }
        let board = Grid(horizontalSpacing: 20, verticalSpacing: 20) {
            GridRow { box(s, true); box(s, false) }
            GridRow { box(paused, true); box(paused, false) }
            GridRow { box(NowPlayingState(), true); box(idle, false) }
        }.padding(20).background(Color.gray)
        let host = NSHostingView(rootView: board)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.alphaValue = 0
        win.contentView = host; win.orderBack(nil)
        defer { win.close() }
        try await Task.sleep(for: .seconds(1))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let a = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
        a.name = "15-widget"; a.lifetime = .keepAlways
        add(a)
    }
}
