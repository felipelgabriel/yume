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
    case toggle, next, previous, shuffle, repeatMode
    static let channel = "app.sintonia.mac.widget"
    func notification(on channel: String) -> Notification.Name { Notification.Name("\(channel).\(rawValue)") }

    static let kind = "YumeNowPlaying"

    func send(on channel: String = Self.channel) {
        DistributedNotificationCenter.default().postNotificationName(notification(on: channel), object: nil, userInfo: nil, deliverImmediately: true)
    }
}
