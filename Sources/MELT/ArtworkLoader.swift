import WebKit

/// Reads album art from official song-detail pages without starting playback.
@MainActor final class ArtworkLoader {
    static let shared = ArtworkLoader()
    private var task: Task<Void, Never>?
    private var accountID: UUID?
    private var view: WKWebView?
    func preload(_ account: MusicAccount) {
        guard account.providerID == "qq", accountID != account.id else { return }
        task?.cancel(); accountID = account.id
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 900, height: 700), configuration: config)
        view = browser
        task = Task {
            for song in account.songs {
                guard !Task.isCancelled else { return }
                guard OnlinePlayback.shared.artwork[song.id] == nil, let url = URL(string: song.url), url.host == "y.qq.com" else { continue }
                browser.load(URLRequest(url: url))
                for _ in 0..<16 {
                    do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                    let script = "(() => { const clean = e => { const src = e.currentSrc || e.src || ''; return !/logo|favicon|icon|sprite|avatar|default|placeholder|loading/i.test(src + ' ' + (e.className || '')); }; const sq = [...document.images].filter(e => e.naturalWidth >= 300 && Math.abs(e.naturalWidth / e.naturalHeight - 1) < 0.15 && clean(e)); const e = document.querySelector('a[href*=\"/albumDetail/\"] img') || document.querySelector('.data__photo') || sq.sort((a,b)=>b.naturalWidth-a.naturalWidth)[0]; return e?.currentSrc || e?.src || ''; })()"
                    if let raw = try? await browser.evaluateJavaScript(script) as? String,
                       let art = URL(string: raw), art.scheme == "https" {
                        OnlinePlayback.shared.cacheArtwork(art, for: song.id); break
                    }
                }
            }
            browser.stopLoading()
        }
    }
}
