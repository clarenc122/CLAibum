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
            self?.store(image, for: url)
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
    /// touches the UI thread. Sends platform Referer headers so QQ/NetEase CDNs never 403.
    private nonisolated static func load(_ url: URL, maxPixel: CGFloat) async -> NSImage? {
        let data: Data
        do {
            var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
            let host = url.host?.lowercased() ?? ""
            if host.contains("qq.com") || host.contains("gtimg.cn") || host.contains("qpic.cn") {
                request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
            } else if host.contains("126.net") || host.contains("163.com") {
                request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
            }
            request.setValue(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                forHTTPHeaderField: "User-Agent"
            )
            let (payload, response) = try await URLSession.shared.data(for: request)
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

/// Shared online album artwork renderer backed by `ArtworkStore` and canonical URL resolution.
struct OnlineArtwork: View {
    let song: AccountSong
    @ObservedObject private var online = OnlinePlayback.shared

    private func radius(_ width: CGFloat) -> CGFloat { max(10, min(22, width * 0.065)) }

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: radius(geo.size.width), style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Color(red: 0.20, green: 0.19, blue: 0.24),
                                                   Color(red: 0.11, green: 0.10, blue: 0.14)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                RemoteArtwork(url: online.artworkURL(for: song.id), maxPixel: 560) {
                    VStack(spacing: 10) {
                        Image(systemName: "music.note").font(.system(size: geo.size.width * 0.18))
                        Text(song.album).font(.system(size: max(11, geo.size.width * 0.055), design: .serif))
                            .lineLimit(2).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.55)).padding(20)
                }
                .scaledToFill()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.7))
        }.aspectRatio(1, contentMode: .fit)
    }
}
