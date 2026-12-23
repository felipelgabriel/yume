import AppKit
import WidgetKit

/// Lado do app na conversa com o widget: publica o que está tocando e recebe os botões.
@MainActor
final class WidgetLink {
    private let file: NowPlayingFile
    private let reload: () -> Void
    private var last: NowPlayingState?
    private var cover: (url: URL, data: Data?)?
    private var loading: Task<Void, Never>?
    private var answered = 0

    init(file: NowPlayingFile = NowPlayingFile(), channel: String = WidgetCommand.channel,
         reload: @escaping () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetCommand.kind) },
         onCommand: @escaping (WidgetCommand, Double?) -> Void) {
        self.file = file
        self.reload = reload
        answered = file.read().answered
        for command in WidgetCommand.allCases {
            DistributedNotificationCenter.default().addObserver(forName: command.notification(on: channel), object: nil, queue: .main) { [weak self] note in
                let value = (note.object as? String).flatMap(Double.init)
                MainActor.assumeIsolated {
                    self?.answered += 1
                    onCommand(command, value)
                }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func publish(_ p: Playback) {
        var s = NowPlayingState()
        s.isOpen = true; s.answered = answered
        if p.hasTrack {
            s.title = p.displayTitle; s.artist = p.isAd ? "" : p.artist
            s.isPlaying = p.isPlaying; s.shuffle = p.shuffle; s.repeatMode = p.repeatMode
            s.position = p.time; s.duration = p.duration
            if let url = p.artwork?.artwork(300) {
                if cover?.url == url { s.artwork = cover?.data } else { load(url, for: p) }
            }
        }
        // O estado chega duas vezes por segundo; o widget só precisa das mudanças de verdade.
        guard last.map({ changed($0, s) }) ?? true else { return }
        save(s)
    }

    private func changed(_ a: NowPlayingState, _ b: NowPlayingState) -> Bool {
        let expected = a.position + (a.isPlaying ? b.measured.timeIntervalSince(a.measured) : 0)
        if abs(expected - b.position) > 3 { return true }
        var same = b
        same.position = a.position; same.measured = a.measured
        return same != a
    }

    private func load(_ url: URL, for p: Playback) {
        cover = (url, nil)
        loading?.cancel()
        loading = Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled, NSImage(data: data) != nil,
                  var s = last, s.isOpen else { return }
            cover = (url, data)
            s.artwork = data
            save(s)
        }
    }

    private func save(_ s: NowPlayingState) {
        last = s
        try? file.write(s)
        reload()
    }

    private func close() {
        loading?.cancel()
        var s = NowPlayingState()
        s.answered = answered
        save(s)
    }
}
