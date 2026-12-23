import SwiftUI

@MainActor
private enum ArtworkCache {
    static let images: NSCache<NSURL, NSImage> = { let c = NSCache<NSURL, NSImage>(); c.countLimit = 600; return c }()
}

/// Capa com cache em memória, para a rolagem não piscar.
struct Artwork: View {
    let url: URL?
    var size: CGFloat
    var circle = false
    /// Tamanho fixo para baixar, quando `size` muda ao vivo.
    var loadSize: CGFloat?
    @State private var image: NSImage?

    private var source: URL? { url?.artwork(Int((loadSize ?? size) * 2)) }

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image = image ?? cached {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: circle ? "person.fill" : "music.note")
                    .font(.system(size: size * 0.3)).foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: min(10, size * 0.1 + 2))))
        .accessibilityHidden(true)
        .task(id: source) {
            image = cached
            guard image == nil, let source else { return }
            guard let (data, _) = try? await URLSession.shared.data(from: source), !Task.isCancelled,
                  let loaded = NSImage(data: data) else { return }
            ArtworkCache.images.setObject(loaded, forKey: source as NSURL)
            image = loaded
        }
    }

    private var cached: NSImage? { source.flatMap { ArtworkCache.images.object(forKey: $0 as NSURL) } }
}
