import SwiftUI

struct TopBar: View {
    @Environment(AppModel.self) private var model
    @FocusState private var searching: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                arrow("chevron.left", "Voltar", enabled: !model.path.isEmpty, action: model.goBack)
                    .keyboardShortcut("[", modifiers: .command)
                arrow("chevron.right", "Avançar", enabled: !model.forwardPath.isEmpty, action: model.goForward)
                    .keyboardShortcut("]", modifiers: .command)
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Pesquisar músicas, álbuns, artistas e playlists", text: $model.query)
                    .textFieldStyle(.plain).focused($searching).onSubmit(openSearch)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel("Limpar busca")
                }
            }
            .font(.system(size: 13.5))
            .padding(.horizontal, 13).frame(height: 36).frame(maxWidth: 460)
            .background(Color.yumeField, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(searching ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.1))) }
            Spacer(minLength: 0)
            SettingsLink {
                Image(systemName: "gearshape").font(.system(size: 17)).frame(width: 30, height: 30).contentShape(.rect)
                    .overlay(alignment: .topTrailing) {
                        if model.updater.hasNews { Circle().fill(.tint).frame(width: 8, height: 8).offset(x: -3, y: 3) }
                    }
            }
            .buttonStyle(.plain)
            .help(model.updater.hasNews ? "Atualização disponível" : "Ajustes")
            .accessibilityLabel(model.updater.hasNews ? "Ajustes, atualização disponível" : "Ajustes")
            profile
        }
        .padding(.horizontal, 26).frame(height: 68)
        .background { Color.yumeMain.gesture(WindowDragGesture()) }
        .background {
            Button("Buscar") { searching = true }.keyboardShortcut("f", modifiers: .command).opacity(0).accessibilityHidden(true)
        }
        .onChange(of: model.query) { _, text in if !text.isEmpty { openSearch() } }
    }

    private func openSearch() {
        guard !model.query.isEmpty else { return }
        model.selection = .search
        model.path = []
    }

    private func arrow(_ icon: String, _ label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).frame(width: 30, height: 30).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.35).help(label).accessibilityLabel(label)
    }

    private var profile: some View {
        Menu {
            if model.signedIn == true {
                Section(model.account?.name ?? "YouTube Music") {
                    Button("Sair da conta") { Task { await model.engine.signOut() } }
                }
            } else {
                Button("Entrar com o Google…") { model.engine.showSignIn() }
            }
        } label: {
            Artwork(url: model.account?.photo, size: 32, circle: true)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Conta").accessibilityLabel("Conta")
    }
}
