import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @State private var creating = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            YumeLogo().padding(.leading, 24).padding(.top, 50).padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect).gesture(WindowDragGesture())
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach([SidebarItem.home, .explore, .library, .nowPlaying], id: \.self) { row($0, large: true) }
                    divider
                    heading("Sua biblioteca")
                    ForEach(SidebarItem.libraryItems, id: \.self) { row($0, large: false) }
                    if model.signedIn == true {
                        divider
                        HStack {
                            heading("Playlists")
                            Spacer()
                            Button { name = ""; creating = true } label: {
                                Image(systemName: "plus").font(.system(size: 15)).frame(width: 26, height: 26).contentShape(.rect)
                            }
                            .buttonStyle(.plain).help("Nova playlist").accessibilityLabel("Nova playlist")
                        }
                        ForEach(model.playlists) { playlist($0) }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 16)
            }
            .scrollIndicators(.never)
            if model.signedIn == false {
                Button { model.engine.showSignIn() } label: {
                    Label("Entrar com o Google", systemImage: "person.crop.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).padding(14)
            }
        }
        .background { GlowBackground(base: .yumeSide, at: UnitPoint(x: 1.05, y: 0.62), strength: 0.5, radius: 300) }
        .alert("Nova playlist", isPresented: $creating) {
            TextField("Nome", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Criar") { model.createPlaylist(name) }
        } message: { Text("Ela será criada como privada no seu YouTube Music.") }
    }

    private var divider: some View {
        Rectangle().fill(.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 12)
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 13)).foregroundStyle(.secondary).padding(.leading, 12).padding(.bottom, 4)
    }

    private func row(_ item: SidebarItem, large: Bool) -> some View {
        Button { select(item) } label: {
            HStack(spacing: 13) {
                Image(systemName: item.icon).font(.system(size: large ? 16 : 15)).frame(width: 22)
                Text(item.title).font(.system(size: 14, weight: large ? .medium : .regular)).lineLimit(1)
            }
            .padding(.horizontal, 12).frame(height: large ? 38 : 33)
        }
        .buttonStyle(NavRowStyle(selected: model.selection == item))
        .accessibilityAddTraits(model.selection == item ? .isSelected : [])
    }

    private func playlist(_ p: MusicItem) -> some View {
        let item = SidebarItem.playlist(id: p.browseID ?? "", title: p.title)
        let parts = p.subtitle.components(separatedBy: " • ")
        return Button { select(item) } label: {
            HStack(spacing: 12) {
                Artwork(url: p.artwork, size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    if let info = parts.last(where: { $0.contains(where: \.isNumber) }) ?? parts.last, !info.isEmpty {
                        Text(info).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 5)
        }
        .buttonStyle(NavRowStyle(selected: model.selection == item))
        .contextMenu { ItemMenu(item: p) }
    }

    /// Tocar de novo no item atual volta ao começo dele.
    private func select(_ item: SidebarItem) {
        if model.selection == item { model.path = [] } else { model.selection = item }
    }
}
