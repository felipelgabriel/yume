import SwiftUI
import WidgetKit

@main
struct YumeWidgets: WidgetBundle {
    var body: some Widget { NowPlayingWidget() }
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetCommand.kind, provider: Provider()) { Content(entry: $0) }
            .configurationDisplayName("Tocando agora")
            .description("A música que está tocando no Yume, com os controles.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct Content: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: Entry
    var body: some View {
        NowPlayingWidgetView(state: entry.state, small: family == .systemSmall, mono: mode != .fullColor, date: entry.date)
            .containerBackground(for: .widget) { NowPlayingWidgetBackground() }
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let state: NowPlayingState
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, state: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let state = NowPlayingFile().read()
        completion(Entry(date: .now, state: context.isPreview && !state.hasTrack ? .sample : state))
    }

    /// O app pede a atualização quando algo muda; o fim da faixa é só uma garantia.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let state = NowPlayingFile().read()
        let end = state.span?.upperBound ?? .distantPast
        let now = Date.now
        let dates = state.steps(from: now)
        // Enquanto toca, pede os próximos passos depois do último dos próximos; os distantes cobrem um atraso.
        completion(Timeline(entries: dates.map { Entry(date: $0, state: state) },
                            policy: dates.count > 3 ? .after(dates[3]) : end > now ? .after(end.addingTimeInterval(5)) : .never))
    }
}

private extension NowPlayingState {
    static var sample: Self {
        var s = Self()
        s.title = String(localized: "Sua música"); s.artist = String(localized: "Artista"); s.position = 70; s.duration = 200; s.isOpen = true
        return s
    }
}
