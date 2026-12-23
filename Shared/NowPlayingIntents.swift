import AppIntents
import Foundation

/// Avisa o app e espera a resposta, para o widget já se redesenhar com o estado novo.
private func ask(_ command: WidgetCommand, _ value: Double? = nil) async {
    let file = NowPlayingFile(), before = file.read()
    command.send(value)
    for _ in 0..<40 {
        try? await Task.sleep(for: .milliseconds(50))
        if file.read().answered != before.answered { return }
    }
    // Sem resposta, o app não está aberto.
    var closed = file.read()
    closed.isOpen = false
    closed.isPlaying = false
    try? file.write(closed)
}

struct TogglePlayIntent: AppIntent {
    static let title: LocalizedStringResource = "Reproduzir ou pausar"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await ask(.toggle); return .result() }
}

struct SeekIntent: AppIntent {
    static let title: LocalizedStringResource = "Ir para um ponto da música"
    static let isDiscoverable = false
    /// De 0 (início) a 1 (fim).
    @Parameter(title: "Ponto") var fraction: Double
    init() {}
    init(fraction: Double) { self.fraction = fraction }
    func perform() async throws -> some IntentResult { await ask(.seek, fraction); return .result() }
}

struct NextTrackIntent: AppIntent {
    static let title: LocalizedStringResource = "Próxima"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await ask(.next); return .result() }
}

struct PreviousTrackIntent: AppIntent {
    static let title: LocalizedStringResource = "Anterior"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await ask(.previous); return .result() }
}

struct ShuffleIntent: AppIntent {
    static let title: LocalizedStringResource = "Ordem aleatória"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await ask(.shuffle); return .result() }
}

struct RepeatIntent: AppIntent {
    static let title: LocalizedStringResource = "Repetir"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await ask(.repeatMode); return .result() }
}
