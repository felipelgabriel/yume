import SwiftUI

enum Theme: String, CaseIterable {
    case system, light, dark
    var title: String { switch self { case .system: String(localized: "Automático"); case .light: String(localized: "Claro"); case .dark: String(localized: "Escuro") } }
    var icon: String { switch self { case .system: "circle.lefthalf.filled"; case .light: "sun.max"; case .dark: "moon" } }

    /// Vale para o app inteiro, inclusive menus, miniplayer e Ajustes.
    @MainActor func apply() {
        NSApplication.shared.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum Accent: String, CaseIterable {
    case yume, pink, red, orange, green, blue, purple
    var color: Color { switch self { case .yume: .yumeCrimson; case .pink: .pink; case .red: .red; case .orange: .orange; case .green: .green; case .blue: .blue; case .purple: .purple } }
    var title: String { switch self { case .yume: String(localized: "Yume"); case .pink: String(localized: "Rosa"); case .red: String(localized: "Vermelho"); case .orange: String(localized: "Laranja"); case .green: String(localized: "Verde"); case .blue: String(localized: "Azul"); case .purple: String(localized: "Roxo") } }
}

enum SettingsKey {
    static let theme = "theme", accent = "accent", backdrop = "backdrop", lyricsSize = "lyricsSize"
}

/// Aplica as preferências visuais a cada janela.
struct Themed: ViewModifier {
    @AppStorage(SettingsKey.theme) private var theme = Theme.dark
    @AppStorage(SettingsKey.accent) private var accent = Accent.yume
    func body(content: Content) -> some View {
        content.tint(accent.color).onChange(of: theme, initial: true) { _, new in new.apply() }
    }
}

enum SettingsTab { case appearance, audio, account, updates }

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var updater = model.updater
        TabView(selection: $updater.tab) {
            Tab("Aparência", systemImage: "paintbrush", value: SettingsTab.appearance) { AppearanceSettings() }
            Tab("Áudio", systemImage: "hifispeaker", value: SettingsTab.audio) { AudioSettings() }
            Tab("Conta", systemImage: "person.crop.circle", value: SettingsTab.account) { AccountSettings() }
            Tab("Atualização", systemImage: "arrow.down.circle", value: SettingsTab.updates) { UpdateSettings(updater: updater) }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 330)
    }
}

private struct AppearanceSettings: View {
    @AppStorage(SettingsKey.theme) private var theme = Theme.dark
    @AppStorage(SettingsKey.accent) private var accent = Accent.yume
    @AppStorage(SettingsKey.backdrop) private var backdrop = true
    @AppStorage(SettingsKey.lyricsSize) private var lyricsSize = 16.0

    var body: some View {
        Form {
            Picker("Tema", selection: $theme) {
                ForEach(Theme.allCases, id: \.self) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            .pickerStyle(.segmented)
            LabeledContent("Cor de destaque") {
                HStack(spacing: 10) {
                    ForEach(Accent.allCases, id: \.self) { option in
                        Button { accent = option } label: {
                            Circle().fill(option.color).frame(width: 18, height: 18)
                                .overlay { if option == accent { Circle().fill(.white).frame(width: 7, height: 7) } }
                        }
                        .buttonStyle(.plain).help(option.title).accessibilityLabel(option.title)
                        .accessibilityAddTraits(option == accent ? .isSelected : [])
                    }
                }
            }
            Section("Tocando agora") {
                Toggle("Fundo com as cores da capa", isOn: $backdrop)
                Slider(value: $lyricsSize, in: 13...28, step: 1) { Text("Tamanho da letra") }
                    minimumValueLabel: { Text("A").font(.caption) } maximumValueLabel: { Text("A").font(.title2) }
            }
        }
    }
}

private struct AudioSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            LabeledContent("Tocando agora em", value: model.playback.quality ?? String(localized: "Nada tocando"))
            Section {
                Button("Abrir player oficial…") { model.engine.showOfficialPlayer() }
            } footer: {
                Text("A qualidade é escolhida nas configurações do próprio YouTube Music, no menu da sua foto. As opções dependem da sua assinatura.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AccountSettings: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    var body: some View {
        Form {
            LabeledContent("YouTube Music") {
                Text(model.signedIn == nil ? "Verificando…" : model.signedIn == true ? "Conectado" : "Desconectado")
            }
            if model.signedIn == true {
                Button("Sair da conta…", role: .destructive) { confirming = true }
            } else {
                Button("Entrar com o Google…") { model.engine.showSignIn() }
            }
        }
        .confirmationDialog("Sair da conta?", isPresented: $confirming) {
            Button("Sair", role: .destructive) { Task { await model.engine.signOut() } }
        } message: { Text("A música para e você precisará entrar de novo para ver sua biblioteca.") }
    }
}
