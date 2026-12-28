import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var page: MusicPage?
    @State private var filters: [SearchFilter] = []
    @State private var filter: SearchFilter?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            if !filters.isEmpty && !model.query.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        chip(String(localized: "Tudo"), on: filter == nil) { filter = nil }
                        ForEach(filters, id: \.self) { f in chip(f.title, on: filter?.title == f.title) { filter = f } }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 10)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let error { ContentUnavailableView("Não foi possível buscar", systemImage: "wifi.exclamationmark", description: Text(error)) }
            else if model.query.isEmpty { ContentUnavailableView("Busque no YouTube Music", systemImage: "magnifyingglass", description: Text("Músicas, álbuns, artistas e playlists")) }
            else if let page { PageContent(page: page, endpoint: "search", update: { self.page = $0 }) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .navigationTitle("Buscar")
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: model.query) { filter = nil }
        .task(id: "\(model.query)|\(filter?.params ?? "")") {
            let q = model.query.trimmingCharacters(in: .whitespaces)
            guard !q.isEmpty else { page = nil; filters = []; return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            do {
                let result = try await model.search(q, filter: filter?.params)
                guard !Task.isCancelled else { return }
                if filter == nil { filters = result.filters }
                page = result; error = nil
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.bordered).buttonBorderShape(.capsule).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}
