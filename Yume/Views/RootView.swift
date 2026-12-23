import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    private let sidebar: CGFloat = 236

    var body: some View {
        GeometryReader { geo in
            // Em janelas estreitas o conteúdo tem prioridade sobre o painel.
            let wide = geo.size.width >= 1080
            let panel = model.showPanel && wide && !model.isShowingNowPlaying
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Sidebar().frame(width: sidebar)
                    VStack(spacing: 0) {
                        TopBar()
                        pages
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.yumeMain)
                    if panel {
                        let fit = { PanelWidth.fit($0, window: geo.size.width, sidebar: sidebar) }
                        let width = fit(model.panelWidth)
                        PanelResizer(width: width, fit: fit).zIndex(1)
                        NowPanel(width: width).frame(width: width)
                    }
                }
                if !model.isShowingNowPlaying {
                    Rectangle().fill(.primary.opacity(0.12)).frame(height: 1)
                    PlayerBar(showsProgress: !panel, wide: wide)
                }
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 900, minHeight: 600)
        .alert("Não deu certo", isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })) {
            Button("OK") {}
        } message: { Text(model.alert ?? "") }
        .background { RemovalPrompt() }
    }

    private var pages: some View {
        @Bindable var model = model
        return NavigationStack(path: $model.path) {
            content
                .modifier(PlainTitleBar())
                .navigationDestination(for: Route.self) { route in
                    if case .browse(let id, let params, let title) = route {
                        PageView(browseID: id, params: params, fallbackTitle: title)
                            .navigationBarBackButtonHidden()
                            .modifier(PlainTitleBar())
                            .background(Color.yumeMain)
                    }
                }
        }
    }

    private var content: some View {
        let item = model.selection ?? .home
        return Group {
            if item == .nowPlaying {
                NowPlayingView()
            } else if item == .search {
                SearchView()
            } else if item.needsAccount && model.signedIn == false {
                SignInPrompt(title: item.title)
            } else if let id = item.browseID {
                PageView(browseID: id, params: nil, fallbackTitle: item.title, isHome: item == .home).id(item)
            }
        }
        .background(Color.yumeMain)
    }
}

/// Tira título e fundo da barra do sistema. Esconder a barra inteira levaria junto fechar, minimizar e maximizar.
private struct PlainTitleBar: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar(removing: .title).toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

/// Confirmação única para excluir ou deixar de seguir, venha o pedido do menu ou da página.
private struct RemovalPrompt: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let own = model.removing?.tie == .own
        Color.clear.alert(own ? "Excluir “\(model.removing?.title ?? "")”?" : "Deixar de seguir “\(model.removing?.title ?? "")”?",
                          isPresented: Binding(get: { model.removing != nil }, set: { if !$0 { model.removing = nil } }),
                          presenting: model.removing) { target in
            Button(own ? "Excluir" : "Deixar de seguir", role: .destructive) { model.remove(target) }
            Button("Cancelar", role: .cancel) {}
        } message: { target in
            Text(target.tie == .own
                 ? "A playlist será apagada da sua conta do YouTube Music. Não dá para desfazer."
                 : "Ela sai da sua biblioteca, mas continua existindo no YouTube Music.")
        }
    }
}

struct SignInPrompt: View {
    @Environment(AppModel.self) private var model
    var title: String
    var body: some View {
        ContentUnavailableView {
            Label("Entre para ver sua biblioteca", systemImage: "person.crop.circle")
        } description: {
            Text("O login é feito na página do Google. O app não vê sua senha.")
        } actions: {
            Button("Entrar com o Google") { model.engine.showSignIn() }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
    }
}
