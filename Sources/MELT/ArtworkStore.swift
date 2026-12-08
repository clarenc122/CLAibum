import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// One shared, cached source of album art for every surface that shows a cover.
///
/// `AsyncImage` re-downloads and re-decodes on every appearance, on the main
/// thread, with no cache — which is what made switching songs hitch. Here the
/// bytes are fetched once, decoded to a thumbnail off the main actor, and the
/// decoded image is kept for the life of the app.
@MainActor
final class ArtworkStore {
    static let shared = ArtworkStore()

    private var images: [URL: NSImage] = [:]
    private var order: [URL] = []
    private var inflight: [URL: Task<NSImage?, Never>] = [:]
    private let limit = 260

    func cached(_ url: URL?) -> NSImage? {
        guard let url else { return nil }
        return images[url]
    }

    func image(for url: URL?, maxPixel: CGFloat = 640) async -> NSImage? {
        guard let url else { return nil }
        if let image = images[url] { return image }
        if let running = inflight[url] { return await running.value }

        let task = Task<NSImage?, Never> { [weak self] in
            guard let image = await Self.load(url, maxPixel: maxPixel) else { return nil }
            await self?.store(image, for: url)
            return image
        }
        inflight[url] = task
        let image = await task.value
        inflight[url] = nil
        return image
    }

    /// Warms the cache for covers the user is about to see.
    func prefetch(_ urls: [URL], maxPixel: CGFloat = 480) {
        for url in urls where images[url] == nil && inflight[url] == nil {
            Task { _ = await image(for: url, maxPixel: maxPixel) }
        }
    }

    private func store(_ image: NSImage, for url: URL) {
        if images[url] == nil { order.append(url) }
        images[url] = image
        while order.count > limit, let oldest = order.first {
            order.removeFirst()
            if inflight[oldest] == nil { images.removeValue(forKey: oldest) }
        }
    }

    /// Download + downsample. Runs off the main actor; the decoded bitmap never
    /// touches the UI thread.
    private nonisolated static func load(_ url: URL, maxPixel: CGFloat) async -> NSImage? {
        let data: Data
        do {
            let (payload, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 { return nil }
            data = payload
        } catch {
            return nil
        }
        let cgImage = await Task.detached(priority: .userInitiated) {
            Self.thumbnail(from: data, maxPixel: maxPixel)
        }.value
        guard let cgImage else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    nonisolated static func thumbnail(from data: Data, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixel)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Drop-in replacement for `AsyncImage` that reads from `ArtworkStore` and
/// fades in once, so covers never flash empty while the user swipes.
struct RemoteArtwork<Placeholder: View>: View {
    let url: URL?
    var maxPixel: CGFloat = 640
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable()
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            if let cached = ArtworkStore.shared.cached(url) {
                image = cached
                return
            }
            image = nil
            let loaded = await ArtworkStore.shared.image(for: url, maxPixel: maxPixel)
            guard !Task.isCancelled else { return }
            image = loaded
        }
        .animation(.easeOut(duration: 0.18), value: image)
    }
}

@MainActor
extension MeltAuraCoordinator {
    func update(forRemoteURL url: URL?, key: String) {
        guard let url else {
            update(forRemoteImage: nil, key: key)
            return
        }
        if let cached = ArtworkStore.shared.cached(url) {
            update(forRemoteImage: cached, key: key)
            return
        }
        let gen = beginAsyncGeneration()
        Task { [weak self] in
            guard let img = await ArtworkStore.shared.image(for: url, maxPixel: 120) else { return }
            let nextColors = AlbumAmbientStore.shared.colors(for: img, key: key)
            _ = self?.commitIfCurrent(gen, colors: nextColors)
        }
    }
}
