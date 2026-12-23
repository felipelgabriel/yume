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
        let link = WidgetLink(file: file, channel: channel, reload: { reloads += 1 }, onCommand: { _, _ in })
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
        var got: [WidgetCommand] = [], point: Double?
        let link = WidgetLink(file: file, channel: channel, reload: {}, onCommand: { got.append($0); if let v = $1 { point = v } })
        for c in WidgetCommand.allCases { c.send(c == .seek ? 0.42 : nil, on: channel) }
        for _ in 0..<40 where got.count < 6 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(got.map(\.rawValue).sorted(), WidgetCommand.allCases.map(\.rawValue).sorted())
        XCTAssertEqual(point, 0.42)
        link.publish(song())
        XCTAssertEqual(file.read().answered, 6)
    }

    func testProgressFollowsTheClock() {
        var s = NowPlayingState()
        XCTAssertEqual(s.progress(at: .now), 0)
        s.position = 50; s.duration = 200; s.isPlaying = true
        XCTAssertEqual(s.progress(at: s.measured.addingTimeInterval(50)), 0.5, accuracy: 0.001)
        XCTAssertEqual(s.progress(at: s.measured.addingTimeInterval(900)), 1)
        for at in stride(from: 0.0, through: 200, by: 7) {
            let steps = s.steps(from: s.measured.addingTimeInterval(at - 50))
            XCTAssertLessThanOrEqual(steps.count, 6)
            XCTAssertEqual(steps, steps.sorted())
            XCTAssertLessThan(steps.last!, s.measured.addingTimeInterval(151))
        }
        s.isPlaying = false
        XCTAssertEqual(s.steps(from: .now).count, 1)
        XCTAssertEqual(s.progress(at: s.measured.addingTimeInterval(50)), 0.25, accuracy: 0.001)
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
        func box(_ s: NowPlayingState, _ small: Bool, mono: Bool = false) -> some View {
            NowPlayingWidgetView(state: s, small: small, mono: mono).padding(16).frame(width: small ? 170 : 364, height: 170)
                .background { if !mono { NowPlayingWidgetBackground() } }.clipShape(.rect(cornerRadius: 24))
        }
        let board = Grid(horizontalSpacing: 20, verticalSpacing: 20) {
            GridRow { box(s, true); box(s, false) }
            GridRow { box(paused, true); box(paused, false) }
            GridRow { box(NowPlayingState(), true); box(idle, false) }
        }.padding(20).background(Color.gray)
        try await shoot(board, "15-widget")
        // Como na mesa: cada cor vira branco e só a transparência sobra.
        s.artwork = nil
        try await shoot(VStack(spacing: 20) { box(s, false, mono: true); box(paused, false, mono: true); box(s, true, mono: true) }, "16-widget-uma-cor", whiten: true)
    }

    private func shoot(_ view: some View, _ name: String, whiten: Bool = false) async throws {
        let host = NSHostingView(rootView: view)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.alphaValue = 0
        win.contentView = host; win.orderBack(nil)
        defer { win.close() }
        try await Task.sleep(for: .seconds(1))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        if whiten, let data = rep.bitmapData {
            for y in 0..<rep.pixelsHigh { for x in 0..<rep.pixelsWide {
                let p = data + y * rep.bytesPerRow + x * rep.samplesPerPixel, alpha = Int(p[3])
                p[0] = UInt8(20 + alpha * 235 / 255); p[1] = UInt8(30 + alpha * 225 / 255); p[2] = UInt8(50 + alpha * 205 / 255); p[3] = 255
            } }
        }
        let a = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }
}
