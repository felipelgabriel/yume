import SwiftUI

@main
struct YumeApp: App {
    @State private var model = AppModel()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some Scene {
        Window("Yume", id: "main") {
            // Durante os testes automáticos o app abre sem tela para não disputar o player.
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                RootView().environment(model).modifier(Themed()).task { model.updater.start() }
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1360, height: 820)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Buscar atualizações…") {
                    model.updater.tab = .updates
                    openSettings()
                    model.updater.check()
                }
            }
            CommandMenu("Controles") {
                Button(model.playback.isPlaying ? "Pausar" : "Reproduzir") { model.togglePlay() }
                    .keyboardShortcut("p", modifiers: .command)
                Button("Próxima") { model.next() }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button("Anterior") { model.previous() }.keyboardShortcut(.leftArrow, modifiers: .command)
                Divider()
                Button("Aumentar volume") { model.setVolume(min(100, model.playback.volume + 5)) }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Button("Diminuir volume") { model.setVolume(max(0, model.playback.volume - 5)) }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                Divider()
                Button("Ordem aleatória") { model.engine.command("shuffle") }
                Button("Repetir") { model.engine.command("repeat") }
            }
            CommandMenu("Conta") {
                if model.signedIn == true {
                    Button("Sair da conta") { Task { await model.engine.signOut() } }
                } else {
                    Button("Entrar com o Google…") { model.engine.showSignIn() }
                }
                Button("Mostrar player oficial") { model.engine.showOfficialPlayer() }
            }
            CommandGroup(after: .windowArrangement) {
                Button("Miniplayer") { openWindow(id: "mini") }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }

        Window("Miniplayer", id: "mini") {
            MiniPlayer().environment(model).modifier(Themed())
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowLevel(.floating)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings { SettingsView().environment(model).modifier(Themed()) }
    }
}
