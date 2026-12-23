import Foundation

/// O que o widget mostra. O app grava, o widget lê.
struct NowPlayingState: Codable, Equatable {
    var title = "", artist = ""
    var artwork: Data?
    var isPlaying = false, shuffle = false
    var repeatMode = "NONE"
    var position = 0.0, duration = 0.0
    /// Quando `position` foi medida; o widget calcula o resto sozinho.
    var measured = Date.now
    var isOpen = false
    /// Aumenta a cada pedido atendido, para o widget saber que o app respondeu.
    var answered = 0

    var hasTrack: Bool { isOpen && !title.isEmpty }
    /// Início e fim da faixa no relógio, enquanto toca.
    var span: ClosedRange<Date>? {
        guard isPlaying, duration > 0 else { return nil }
        let start = measured.addingTimeInterval(-min(position, duration))
        return start...start.addingTimeInterval(duration)
    }
    /// Quando redesenhar a barra. Poucos momentos de propósito: cada um pesa, e o widget precisa responder logo ao clique.
    func steps(from now: Date) -> [Date] {
        guard let end = span?.upperBound, end > now else { return [now] }
        let left = end.timeIntervalSince(now), step = max(5, duration / 40)
        let near = [step, step * 2, step * 3]
        return [now] + (near + [0.5, 0.75].map { $0 * left }.filter { $0 > step * 4 }).filter { $0 < left }.map(now.addingTimeInterval)
    }
    /// Quanto da faixa já tocou, de 0 a 1.
    func progress(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        let time = position + (isPlaying ? date.timeIntervalSince(measured) : 0)
        return min(max(time / duration, 0), 1)
    }
}

/// Arquivo em `~/Library/Application Support/Yume`. App Groups exigiria uma conta de desenvolvedor da Apple.
struct NowPlayingFile {
    var url = Self.home.appending(path: "Library/Application Support/Yume/tocando.json")

    /// A pasta pessoal de verdade; dentro do sandbox `NSHomeDirectory` aponta para o contêiner.
    private static var home: URL {
        URL(filePath: getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory())
    }

    func read() -> NowPlayingState {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(NowPlayingState.self, from: $0) } ?? NowPlayingState()
    }

    func write(_ state: NowPlayingState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Troca de uma vez só, para o widget nunca ler pela metade.
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }
}

/// Pedidos do widget ao app, por notificação do sistema.
enum WidgetCommand: String, CaseIterable {
    case toggle, next, previous, shuffle, repeatMode, seek
    static let channel = "app.sintonia.mac.widget"
    func notification(on channel: String) -> Notification.Name { Notification.Name("\(channel).\(rawValue)") }

    static let kind = "YumeNowPlaying"

    /// O valor vai como texto no objeto: o sandbox descarta `userInfo`.
    func send(_ value: Double? = nil, on channel: String = Self.channel) {
        DistributedNotificationCenter.default().postNotificationName(notification(on: channel), object: value.map { String($0) }, userInfo: nil, deliverImmediately: true)
    }
}
