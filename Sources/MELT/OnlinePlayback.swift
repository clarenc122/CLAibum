import SwiftUI
import WebKit

final class OnlineWebView: WKWebView {
    var acceptsPointerInput = false
    override func hitTest(_ point: NSPoint) -> NSView? {
        acceptsPointerInput ? super.hitTest(point) : nil
    }
}

@MainActor final class OnlinePlayback: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    static let shared = OnlinePlayback()
    private let loadPage: (WKWebView, URLRequest) -> WKNavigation?

    init(loadPage: @escaping (WKWebView, URLRequest) -> WKNavigation? = { $0.load($1) }) {
        self.loadPage = loadPage
        super.init()
    }
    @Published var current: AccountSong?
    @Published var queue: [AccountSong] = []
    @Published var playing = false
    @Published var active = false
    @Published var progress = 0.0
    @Published var duration = 0.0
    @Published var message: String?
    @Published var artwork: [String: URL] = {
        // One-time migration from albumArtwork.v3 -> v4: discard previously corrupted
        // cover mappings and stale disk-cached JPEGs so official albumMid covers repopulate cleanly.
        if UserDefaults.standard.object(forKey: "albumArtwork.v3") != nil {
            UserDefaults.standard.removeObject(forKey: "albumArtwork.v3")
            if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
                let artDir = caches.appendingPathComponent("CrystalArtwork", isDirectory: true)
                try? FileManager.default.removeItem(at: artDir)
            }
        }
        let raw = UserDefaults.standard.dictionary(forKey: "albumArtwork.v4") as? [String: String] ?? [:]
        return raw.compactMapValues(URL.init(string:))
    }()
    private var artworkPersistTask: Task<Void, Never>?

    func cacheArtwork(_ url: URL, for id: String) {
        guard artwork[id] != url else { return }
        artwork[id] = url
        scheduleArtworkPersist()
    }

    func cacheArtworkBatch(_ map: [String: URL]) {
        guard !map.isEmpty else { return }
        var next = artwork
        var changed = false
        for (id, url) in map where artwork[id] != url {
            next[id] = url
            changed = true
        }
        if changed {
            artwork = next
            scheduleArtworkPersist()
        }
    }

    private func scheduleArtworkPersist() {
        artworkPersistTask?.cancel()
        artworkPersistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            UserDefaults.standard.set(self.artwork.mapValues(\.absoluteString), forKey: "albumArtwork.v4")
        }
    }

    @Published var webView: WKWebView?
    @Published private(set) var preloadWebView: WKWebView?
    @Published var showSource = false
    @Published var loading = false
    @Published var volume = 0.8
    var shuffle = false
    var repeatAll = false
    @Published var domLyrics: [String] = []
    @Published var domLyricIndex: Int = -1
    private var accountID: UUID?
    private var providerID = "qq"
    private var poll: Task<Void, Never>?
    private var preloadSongID: String?
    private var preloadAccountID: UUID?
    private var preloadReady = false
    private var preloadAttempt: UUID?
    private var preloadPosition: Int?
    private var sourceAccount: MusicAccount?
    private var sampleID: UUID?
    private var pendingNavigation: WKNavigation?
    private var reconnectTask: Task<Void, Never>?
    private var reconnects = 0
    private var resumeOffset: Double?
    private var lastMovingAt = Date()
    private var lastClock = 0.0
    private var clockHasMoved = false
    private var needsReload = false
    var currentAccountID: UUID? { accountID }
    private var queuePosition = 0
    private var observedClockRunning = false
    private var mediaSuspended = false
    private var documentID = UUID()
    private var startPending = false
    private var startIssued = false
    private weak var localPlayer: Player?
    private var playerStarted = false
    private var loadStartedAt = Date.distantPast
    private var selectionID = UUID()
    private var lastProgress = 0.0
    private var idleTicks = 0
    private var endHandledFor: String?
    /// True between a user pause and the next explicit resume/selection.
    /// While set, auto-advance is hard-locked: a paused song can never slide
    /// into the next or previous track on its own.
    private var pausedByUser = false
    private var mediaToken = UUID().uuidString
    // A seek invalidates old end events but must not cancel un-suspending the page.
    private var resumeGeneration = UUID()
    private var navigationCommitted = false
    private var mismatchSince: Date?
    private var correctedRow = false
    private var mutedForWrongSong = false
    private var oauthPopupWindow: NSWindow?
    private var seekLockUntil: Date = .distantPast
    private var seekTarget: Double = 0
    var index: Int {
        if queue.indices.contains(queuePosition), queue[queuePosition].id == current?.id { return queuePosition }
        return queue.firstIndex(where: { $0.id == current?.id }) ?? 0
    }

    /// Clears cookies/storage for the active platform account and reloads the
    /// current track so the user can switch from QQ login to WeChat login cleanly.
    func clearSessionAndReload() {
        guard let view = webView else { return }
        pause()
        discardPreload()
        let generation = selectionID
        oauthPopupWindow?.close()
        oauthPopupWindow = nil
        let store = view.configuration.websiteDataStore
        let accID = accountID
        let song = current
        let local = localPlayer
        let q = queue
        Task { @MainActor [weak self] in
            await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
            guard let self, self.selectionID == generation, self.webView === view, self.pausedByUser else { return }
            self.message = tr("已清除平台网页登录，请在下方选择「微信登录」扫码。", "Cleared platform session — sign in with WeChat below.")
            if let song, let accID,
               let account = MusicAccounts.shared.accounts.first(where: { $0.id == accID }),
               let local {
                self.play(song, account: account, local: local, queue: q, position: self.index)
            } else {
                view.load(URLRequest(url: URL(string: "https://y.qq.com/n/ryqq_v2/profile")!))
            }
        }
    }

    func play(_ song: AccountSong, account: MusicAccount, local: Player, queue requested: [AccountSong]? = nil, position: Int? = nil) {
        let provider = account.providerID
        guard provider == "qq" || provider == "netease" else {
            message = tr("主页播放功能尚未接入", "Homepage playback isn't wired up yet.")
            active = false; playing = false; loading = false
            return
        }
        guard let url = playbackURL(for: song, provider: provider) else {
            message = provider == "netease"
                ? tr("无法识别这首歌的页面地址。", "Couldn't resolve that song's page.")
                : tr("这个来源尚未接入主页播放。")
            return
        }
        let canPromote = preloadReady && preloadSongID == song.id && preloadAccountID == account.id
            && position == preloadPosition && sourceAccount?.profileURL == account.profileURL
            && sourceAccount?.nickname == account.nickname && MusicAccounts.shared.matches(account)
        let isUnusedView = sourceAccount == nil && accountID == account.id && webView != nil
        sourceAccount = account
        local.stepUnified = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnects = 0
        resumeOffset = nil
        needsReload = false
        lastMovingAt = Date()
        clockHasMoved = false
        providerID = provider
        Self.trace("play song=\(song.title) url=\(song.url) queue=\(requested?.count ?? account.songs.count) reusedWebView=\(webView != nil)")
        local.pause(); localPlayer = local; active = true
        if let requested, !requested.isEmpty { queue = requested }
        else { queue = account.importedSongs }
        if let position, queue.indices.contains(position), queue[position].id == song.id {
            queuePosition = position
        } else if let first = queue.firstIndex(where: { $0.id == song.id }) {
            queuePosition = first
        } else {
            queue = [song]
            queuePosition = 0
        }
        current = song
        progress = 0; duration = 0; playing = false; loading = true
        domLyrics = []; domLyricIndex = -1
        message = provider == "netease" ? tr("正在连接网易云音乐…", "Connecting to NetEase Cloud Music…") : tr("正在连接 QQ 音乐…")
        pausedByUser = false
        sampleID = nil
        pendingNavigation = nil
        seekLockUntil = .distantPast
        seekTarget = 0
        observedClockRunning = false
        navigationCommitted = false
        mismatchSince = nil
        correctedRow = false
        mutedForWrongSong = false
        startIssued = false
        startPending = false
        playerStarted = false
        idleTicks = 0
        lastProgress = 0
        endHandledFor = nil
        loadStartedAt = Date()
        selectionID = UUID(); mediaToken = selectionID.uuidString
        poll?.cancel()
        snapshotSongID = nil; snapshotBody = nil

        let disarmOld = #"""
        (() => {
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            if (w) { w.__meltUserPaused = true; w.__meltAllowPlay = false; w.__meltToken = 'stale'; }
            const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
            for (const e of all) { try { e.muted = true; e.pause(); } catch (_) {} }
          }
        })()
        """#

        // A QQ player stores the old song list in sessionStorage. Reusing its tab
        // also lets a delayed navigation or a late play() reach the new selection.
        if !isUnusedView, let old = webView {
            old.navigationDelegate = nil
            old.uiDelegate = nil
            old.stopLoading()
            old.evaluateJavaScript(disarmOld, completionHandler: nil)
            old.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            old.pauseAllMediaPlayback(completionHandler: nil)
            old.configuration.userContentController.removeScriptMessageHandler(forName: "meltMediaStarted")
            old.configuration.userContentController.removeScriptMessageHandler(forName: "meltMediaClock")
            old.configuration.userContentController.removeScriptMessageHandler(forName: "meltMediaEnded")
        }

        // Fast path: promote the silently prewarmed next-track WebView (which is
        // already mounted in OnlineDeckSurface with real layout) so switching
        // tracks skips page download & hydration.
        if canPromote, let readyView = preloadWebView {
            preloadWebView = nil
            preloadSongID = nil
            preloadAccountID = nil
            preloadPosition = nil
            preloadReady = false
            webView = readyView
            accountID = account.id
            navigationCommitted = true
            mediaSuspended = true
            let gen = selectionID
            Task { @MainActor [weak self, weak readyView] in
                guard let self, let readyView, readyView === self.webView,
                      self.selectionID == gen, !self.pausedByUser else { return }
                await self.armMediaPlayback(readyView)
                guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                self.setVolume(self.volume)
                self.mediaSuspended = false
                await self.ensureMediaUnsuspended(readyView)
                guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                self.startPolling()
                await self.requestStart(in: readyView)
                guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                await self.sample()
            }
            return
        }

        discardPreload()
        if !isUnusedView { webView = makeWebView(for: account.id) }
        guard let activeView = webView else { return }
        accountID = account.id
        mediaSuspended = false
        pendingNavigation = loadPage(activeView, URLRequest(url: url))
        startPolling()
    }

    /// Pre-creates the WKWebView & WebContent process before the user clicks a track
    /// so the first song skips cold WebKit process startup (~1.5-2.5s).
    func warmUpIfNeeded(for account: MusicAccount) {
        guard account.providerID == "qq" || account.providerID == "netease" else { return }
        guard webView == nil else { return }
        let view = makeWebView(for: account.id, allowInitialPlay: true)
        webView = view
        accountID = account.id
        mediaSuspended = false
    }

    /// Retries the currently loading/stalled track immediately.
    func retryCurrent(local: Player) {
        guard let song = current, let accID = accountID,
              let account = MusicAccounts.shared.accounts.first(where: { $0.id == accID }) else { return }
        let step = local.stepUnified
        play(song, account: account, local: local, queue: queue, position: index)
        local.stepUnified = step
    }

    var loadElapsedSeconds: TimeInterval {
        Date().timeIntervalSince(loadStartedAt)
    }

    private func makeWebView(for accountID: UUID, allowInitialPlay: Bool = true) -> OnlineWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: accountID)
        // Playback is initiated only by a native play/skip gesture.
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let initialAllow = allowInitialPlay ? "true" : "false"
        let initialUserPaused = allowInitialPlay ? "false" : "true"
        let mediaHook = """
        (() => {
          if (window.__meltMediaHooked) return;
          window.__meltMediaHooked = true;
          if (typeof window.__meltAllowPlay === 'undefined') { window.__meltAllowPlay = \(initialAllow); }
          if (typeof window.__meltUserPaused === 'undefined') { window.__meltUserPaused = \(initialUserPaused); }
        """ + #"""
          // Only the playback pages get tab-local queue state. Keep the official
          // WebKit account session intact, without erasing platform history.
          if ((location.hostname === 'y.qq.com' && /\/(songDetail\/|player(?:\/|$))/.test(location.pathname)) ||
              (location.hostname === 'music.163.com' && location.pathname === '/outchain/player')) {
            try {
              Object.defineProperty(window, 'localStorage', {value: window.sessionStorage});
              window.__meltTabStorage = window.localStorage === window.sessionStorage;
            } catch (_) {}
          }
          const list = (window.__meltMedia = []);
          // Same-origin frames share the active element. An old paused element,
          // a background video, or a second player must never end our song.
          const owner = (() => { try { return top.document ? top : window; } catch (_) { return window; } })();
          window.__meltPrimary = (elements) => {
            const audio = elements.filter(e => e && e.tagName === 'AUDIO');
            const active = owner.__meltPlayingAudio;
            if (active && !active.paused && !active.ended) return active;
            if (active && audio.includes(active) && !audio.some(e => !e.paused && !e.ended)) return active;
            return audio.find(e => !e.paused && !e.ended)
              || audio.find(e => e.readyState >= 1 && !e.ended)
              || audio.find(e => e.currentSrc || e.src);
          };
          const rejectPlayback = el => {
            if (window.__meltUserPaused || owner.__meltUserPaused || !window.__meltAllowPlay) return true;
            if (el.tagName !== 'AUDIO') return false;
            if (owner.__meltHold && el.__meltOriginalMute === undefined) {
              el.__meltOriginalMute = el.muted;
              el.muted = true;
            }
            const live = owner.__meltPlayingAudio;
            return live && live !== el && !live.paused && !live.ended;
          };
          const notePlaying = (el) => {
            if (rejectPlayback(el)) { el.pause(); return; }
            if (el.tagName !== 'AUDIO' || window.__meltUserPaused || owner.__meltUserPaused) return;
            const previous = owner.__meltPlayingAudio;
            if (!previous || previous.paused || previous.ended) owner.__meltPlayingAudio = el;
            owner.__meltStarted = true;
            if (owner.__meltPlayingAudio === el && owner.__meltToken && owner.__meltNotified !== owner.__meltToken) {
              owner.__meltNotified = owner.__meltToken;
              try { window.webkit.messageHandlers.meltMediaStarted.postMessage(owner.__meltToken); } catch (_) {}
            }
          };
          const reg = (el) => {
            try {
              if (!el || typeof el !== 'object') return el;
              if (!list.includes(el)) {
                list.push(el);
                if (list.length > 16) list.shift();
                try {
                  el.addEventListener('timeupdate', () => {
                    if (window.__meltUserPaused) {
                      try { el.pause(); } catch (_) {}
                      return;
                    }
                    if (owner.__meltPlayingAudio !== el || owner.__meltHold || !owner.__meltToken ||
                        el.paused || el.ended || el.seeking || !Number.isFinite(el.currentTime)) return;
                    try {
                      window.webkit.messageHandlers.meltMediaClock.postMessage({
                        token: owner.__meltToken, time: el.currentTime,
                        duration: Number.isFinite(el.duration) ? el.duration : 0
                      });
                    } catch (_) {}
                  });
                  el.addEventListener('play', () => {
                    if (rejectPlayback(el)) {
                      try { el.pause(); } catch (_) {}
                    }
                  });
                  el.addEventListener('playing', () => notePlaying(el));
                  el.addEventListener('ended', () => {
                    if (owner.__meltHold || owner.__meltPlayingAudio !== el || !el.ended || el.seeking ||
                        owner.__meltUserPaused || !owner.__meltAllowPlay || !owner.__meltToken) return;
                    const dur = el.duration, cur = el.currentTime;
                    if (!Number.isFinite(dur) || dur <= 0 || !Number.isFinite(cur) || cur < dur - 0.25) return;
                    // Freeze platform autoplay only after the selected audio actually ended.
                    owner.__meltUserPaused = window.__meltUserPaused = true;
                    owner.__meltAllowPlay = window.__meltAllowPlay = false;
                    try {
                      window.webkit.messageHandlers.meltMediaEnded.postMessage({
                        token: owner.__meltToken, time: cur, duration: dur
                      });
                    } catch (_) {}
                  }, true);
                } catch (_) {}
              }
            } catch (_) {}
            return el;
          };
          // Parser-created autoplay elements do not call the JS play() method.
          document.addEventListener('playing', event => {
            if (event.target?.tagName === 'AUDIO') notePlaying(reg(event.target));
          }, true);
          const origPlay = HTMLMediaElement.prototype.play;
          HTMLMediaElement.prototype.play = function() {
            reg(this);
            if (rejectPlayback(this)) {
              try { this.pause(); } catch (_) {}
              return Promise.resolve();
            }
            return origPlay.apply(this, arguments);
          };
          const OrigAudio = window.Audio;
          if (typeof OrigAudio === 'function') {
            window.Audio = function(...args) { return reg(new OrigAudio(...args)); };
            window.Audio.prototype = OrigAudio.prototype;
          }
          const origCreate = document.createElement.bind(document);
          document.createElement = function(tag, opts) {
            const el = origCreate(tag, opts);
            if (typeof tag === 'string' && /^(audio|video)$/i.test(tag)) reg(el);
            return el;
          };
        })();
        """#
        configuration.userContentController.addUserScript(
            WKUserScript(source: mediaHook, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        )
        configuration.userContentController.add(self, name: "meltMediaEnded")
        configuration.userContentController.add(self, name: "meltMediaStarted")
        configuration.userContentController.add(self, name: "meltMediaClock")
        let view = OnlineWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 600), configuration: configuration)
        view.navigationDelegate = self; view.uiDelegate = self
        return view
    }

    private func ensureMediaUnsuspended(_ view: WKWebView) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            view.setAllMediaPlaybackSuspended(false) {
                cont.resume()
            }
        }
    }

    private func prewarmNextTrack() {
        guard active, playing, !pausedByUser, duration > 2, !shuffle, !showSource,
              preloadAttempt != selectionID, localPlayer?.stepUnified == nil,
              let id = accountID, let sourceAccount, MusicAccounts.shared.matches(sourceAccount),
              queue.indices.contains(index + 1) else { return }
        let next = queue[index + 1]
        guard next.id != current?.id,
              let url = playbackURL(for: next, provider: providerID),
              url.scheme == "https", ["music.163.com", "y.qq.com"].contains(url.host) else { return }
        preloadAttempt = selectionID
        let view = makeWebView(for: id, allowInitialPlay: false)
        preloadSongID = next.id
        preloadAccountID = id
        preloadPosition = index + 1
        preloadReady = false
        preloadWebView = view
        view.setAllMediaPlaybackSuspended(true) { [weak self, weak view] in
            guard let self, let view, self.preloadWebView === view else { return }
            _ = self.loadPage(view, URLRequest(url: url))
        }
    }

    private func discardPreload() {
        preloadReady = false
        preloadSongID = nil
        preloadPosition = nil
        preloadAccountID = nil
        guard let view = preloadWebView else { return }
        preloadWebView = nil
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
        view.pauseAllMediaPlayback(completionHandler: nil)
    }

    private static func isAllowedPlatformHost(_ host: String?) -> Bool {
        guard let h = host?.lowercased(), !h.isEmpty else { return false }
        return h == "y.qq.com" || h.hasSuffix(".y.qq.com")
            || h == "qq.com" || h.hasSuffix(".qq.com")
            || h == "weixin.qq.com" || h.hasSuffix(".weixin.qq.com")
            || h == "music.163.com" || h.hasSuffix(".music.163.com")
    }

    private static func isOAuthPopupHost(_ host: String?) -> Bool {
        guard let h = host?.lowercased(), !h.isEmpty else { return false }
        return h.contains("weixin.qq.com")
            || h.contains("ptlogin2.qq.com")
            || h.contains("graph.qq.com")
            || h.contains("open.weixin")
    }

    func canPlay(_ song: AccountSong, from provider: String) -> Bool {
        ["qq", "netease"].contains(provider) && playbackURL(for: song, provider: provider) != nil
    }

    private func playbackURL(for song: AccountSong, provider: String) -> URL? {
        if provider == "netease" {
            guard let songID = Self.neteaseSongID(song.url) else { return nil }
            // requestStart is the sole initiator on both cold and preloaded pages.
            return URL(string: "https://music.163.com/outchain/player?type=2&id=\(songID)&auto=0&height=66")
        }
        let trimmed = song.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasPrefix("http://") ? "https://" + trimmed.dropFirst(7) : trimmed
        guard let direct = URL(string: normalized),
              let host = direct.host?.lowercased(),
              (host == "y.qq.com" || host.hasSuffix(".y.qq.com")) else { return nil }
        return direct
    }

    private func startPolling() {
        poll?.cancel()
        poll = Task { [weak self] in
            while !Task.isCancelled {
                let nearEnd = (self?.duration ?? 0) > 1
                    && (self?.progress ?? 0) >= (self?.duration ?? 0) - 2
                let isLoading = self?.loading == true
                let interval: Duration = isLoading
                    ? .milliseconds(180)
                    : ((self?.playing == true)
                        ? (nearEnd ? .milliseconds(180) : .milliseconds(500))
                        : .milliseconds(500))
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.sample()
                guard !Task.isCancelled, self.active, !self.pausedByUser else { continue }
                if self.playing, self.clockHasMoved, self.reconnectTask == nil,
                   Date().timeIntervalSince(self.lastMovingAt) > 9, self.endHandledFor == nil {
                    self.reconnect()
                }
            }
        }
    }

    func skip(_ delta: Int, local: Player, automatic: Bool = false) {
        if !automatic, local.stepUnified?(delta) == true { return }
        guard !queue.isEmpty, let id = accountID,
              let account = MusicAccounts.shared.accounts.first(where: { $0.id == id }) else { return }
        // Hard rule: next/previous are always the literal neighbours in the
        // current queue. No shuffle branch, no wrap-around and no jump to a
        // platform recommendation. Manual and automatic use the same path.
        guard let sourceAccount, MusicAccounts.shared.matches(sourceAccount) else {
            discardPreload()
            message = tr("账号已更改，请重新选择歌曲。", "Account changed. Select a track again.")
            return
        }
        let targetIndex = index + delta
        Self.trace("skip delta=\(delta) auto=\(automatic) index=\(index) current=\(current?.title ?? "-") target=\(queue.indices.contains(targetIndex) ? queue[targetIndex].title : "OUT") head=\(queue.prefix(3).map { $0.title }.joined(separator: " | "))")
        guard queue.indices.contains(targetIndex) else {
            if automatic {
                playing = false
                progress = duration
            }
            return
        }
        play(queue[targetIndex], account: account, local: local, queue: queue, position: targetIndex)
    }

    func select(_ index: Int, local: Player) {
        guard queue.indices.contains(index), let sourceAccount, MusicAccounts.shared.matches(sourceAccount),
              let id = accountID, let account = MusicAccounts.shared.accounts.first(where: { $0.id == id }) else { return }
        play(queue[index], account: account, local: local, queue: queue, position: index)
    }

    func pause() {
        reconnectTask?.cancel()
        reconnectTask = nil
        pausedByUser = true
        sampleID = nil
        loading = false
        // Suspend WebKit media playback at the exact current timestamp (covers
        // cross-origin iframes, detached Audio objects, and Web Audio contexts)
        // and also pause accessible media elements in JS.
        let freeze = #"""
        (() => {
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            if (w) { w.__meltUserPaused = true; w.__meltAllowPlay = false; }
            const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
            for (const e of all) { try { e.pause(); } catch (_) {} }
          }
        })()
        """#
        poll?.cancel()
        if let view = webView {
            // Pause the element before freezing the page, so WebKit does not
            // remember it as playing while a pending seek is completing.
            view.evaluateJavaScript(freeze, completionHandler: nil)
            if providerID == "netease" {
                view.evaluateJavaScript(Self.neteasePauseScript, completionHandler: nil)
            }
            if !mediaSuspended {
                mediaSuspended = true
                view.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            }
        }
        playing = false
    }

    func stopForLocal() {
        poll?.cancel()
        poll = nil
        pause()
        if let view = webView {
            view.pauseAllMediaPlayback(completionHandler: nil)
        }
        discardPreload()
        loading = false
        active = false
    }

    func stopForExternal() {
        stopForLocal()
    }

    var playbackRequested: Bool { active && !pausedByUser && (playing || loading) }

    func toggle() {
        if playbackRequested { pause() } else { resume() }
    }

    // The system may send Play immediately after Next, before WebKit has
    // reported its first frame. A Play request must never suspend that load.
    func resume() {
        guard active, !playbackRequested, let webView else { return }
        if needsReload {
            pausedByUser = false
            reconnects = 0
            startPolling()
            reconnect()
            return
        }
        lastMovingAt = Date()
        if endHandledFor != nil, let localPlayer {
            retryCurrent(local: localPlayer)
            return
        }
        // A pending pause invalidates in-flight probes and end messages.
        let generation = selectionID
        mediaToken = UUID().uuidString
        resumeGeneration = UUID()
        let resumeToken = resumeGeneration
        sampleID = nil
        pausedByUser = false
        startPolling()
        loading = true
        let resumeAt = progress
        // Lock the visible clock to the point we are resuming so no stale poll
        // tick can mistake the tail of the song for a natural end.
        progress = resumeAt
        seekTarget = resumeAt
        seekLockUntil = Date().addingTimeInterval(1.5)
        let script = Self.resumeScript
        Task { @MainActor [weak self, weak webView] in
            guard let self, let webView else { return }
            @MainActor func valid() -> Bool {
                self.active && !self.pausedByUser && webView === self.webView &&
                    self.selectionID == generation && self.resumeGeneration == resumeToken
            }
            guard valid() else { return }
            self.mediaSuspended = false
            await self.ensureMediaUnsuspended(webView)
            guard valid() else { return }
            await self.armMediaPlayback(webView)
            guard valid() else { return }
            let played = (try? await webView.evaluateJavaScript(script)) as? Bool ?? false
            guard valid() else { return }
            if !played { self.playing = false; self.loading = true }
            await self.sample()
            guard played, valid() else { return }
            try? await Task.sleep(for: .milliseconds(550))
            guard valid(), !Task.isCancelled else { return }
            _ = try? await webView.evaluateJavaScript(Self.recoverStalledResumeScript)
        }
    }

    func setVolume(_ value: Double) {
        volume = min(1, max(0, value))
        let volScript = """
        (() => {
          const v = \(volume);
          const seen = new Set();
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            const all = [...((w && w.__meltMedia) || []), ...d.querySelectorAll('audio,video')];
            for (const e of all) {
              if (e && !seen.has(e)) { seen.add(e); try { e.volume = v; } catch (_) {} }
            }
          }
        })()
        """
        webView?.evaluateJavaScript(volScript, completionHandler: nil)
    }

    func seek(_ value: Double) {
        guard value.isFinite else { return }
        let target = duration > 0 ? min(duration, max(0, value)) : max(0, value)
        lastMovingAt = Date()
        if needsReload || resumeOffset != nil { resumeOffset = target }
        let knownDuration = duration > 0 ? duration : 0
        // Paint the thumb and clocks immediately; lock briefly so stale polling
        // ticks cannot snap progress backward while WebKit seeks.
        sampleID = nil
        mediaToken = UUID().uuidString
        observedClockRunning = false
        lastProgress = target
        if target < duration { endHandledFor = nil }
        seekTarget = target
        seekLockUntil = Date().addingTimeInterval(2.5)
        progress = target
        let script = """
        (() => {
          const target = \(target);
          const knownDuration = \(knownDuration);
          window.__meltToken = '\(mediaToken)';
          const docs = [document];
          for (const frame of document.querySelectorAll('iframe')) {
            try { if (frame.contentDocument) docs.push(frame.contentDocument) } catch (_) {}
          }
          const seen = new Set();
          const candidates = [];
          for (const doc of docs) {
            const win = doc.defaultView;
            const list = [...((win && win.__meltMedia) || []), ...doc.querySelectorAll('audio,video')];
            for (const el of list) {
              if (el && !seen.has(el)) { seen.add(el); candidates.push(el); }
            }
          }
          let seekedMedia = false;
          const e = window.__meltPrimary?.(candidates);
          if (e) {
            if (Number.isFinite(e.duration) && e.duration > 0 && e.readyState >= 1) {
              const d = e.duration;
              const clamped = Math.min(Math.max(0, target), Math.max(0, d - 0.1));
              try {
                e.currentTime = clamped;
                if (typeof e.fastSeek === 'function' && Math.abs((e.currentTime || 0) - clamped) > 1.5) {
                  e.fastSeek(clamped);
                }
                if (e.seeking === true || Math.abs((e.currentTime || 0) - clamped) <= 4.0) {
                  seekedMedia = true;
                }
              } catch (_) {}
            }
          }
          if (!seekedMedia && knownDuration > 0) {
            const ratio = Math.min(0.995, Math.max(0.005, target / knownDuration));
            const bars = [...document.querySelectorAll('.player_progress__inner, .player_progress, #progress, .m-pbar .barbg, .barbg')];
            const bar = bars.find(el => {
              const r = el.getBoundingClientRect();
              return r.width > 40 && r.height > 0;
            });
            if (bar) {
              const rect = bar.getBoundingClientRect();
              const x = rect.left + rect.width * ratio;
              const y = rect.top + rect.height / 2;
              ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].forEach(type => {
                const Ev = type.startsWith('pointer') && typeof PointerEvent === 'function' ? PointerEvent : MouseEvent;
                bar.dispatchEvent(new Ev(type, { bubbles: true, cancelable: true, view: window, clientX: x, clientY: y }));
              });
            }
          }
        })()
        """
        webView?.evaluateJavaScript(script, completionHandler: nil)
    }

    /// Arm playback the instant navigation commits (HTML headers arrive) so the
    /// platform's very first audio.play() is NEVER blocked waiting for slow
    /// images/trackers in didFinish.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if webView === preloadWebView {
            preloadReady = false
            guard let position = preloadPosition, queue.indices.contains(position),
                  let target = playbackURL(for: queue[position], provider: providerID),
                  let url = webView.url, url.host == target.host, url.path == target.path,
                  providerID != "netease" || url.query == target.query else { discardPreload(); return }
            webView.evaluateJavaScript("window.__meltTabStorage === true") { [weak self, weak webView] result, _ in
                guard let self, let webView, webView === self.preloadWebView, webView.url == url else { return }
                if result as? Bool == true { self.preloadReady = true }
                else { self.discardPreload() }
            }
            return
        }
        guard webView === self.webView else { return }
        if let pendingNavigation, pendingNavigation !== navigation { return }
        pendingNavigation = nil
        if let url = webView.url, url.absoluteString != "about:blank" {
            // A detail page may hand off to a separate player document.
            documentID = UUID()
            mediaToken = UUID().uuidString
            mismatchSince = nil
            mutedForWrongSong = false
            sampleID = nil
            startIssued = false
            startPending = false
            navigationCommitted = true
        }
        let token = mediaToken
        let allowFlag = (active && !pausedByUser) ? "true" : "false"
        let userPausedFlag = (active && !pausedByUser) ? "false" : "true"
        let expectedTitleJSON = (try? JSONEncoder().encode(current?.title ?? "")).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        let stamp = """
        (() => {
          window.__meltToken = '\(token)';
          window.__meltAllowPlay = \(allowFlag);
          window.__meltUserPaused = \(userPausedFlag);
          window.__meltExpectedTitle = \(expectedTitleJSON);
          for (const f of document.querySelectorAll('iframe')) {
            try {
              if (f.contentWindow) {
                f.contentWindow.__meltToken = '\(token)';
                f.contentWindow.__meltAllowPlay = \(allowFlag);
                f.contentWindow.__meltUserPaused = \(userPausedFlag);
                f.contentWindow.__meltExpectedTitle = \(expectedTitleJSON);
              }
            } catch (_) {}
          }
        })()
        """
        webView.evaluateJavaScript(stamp) { _, _ in }
        if active && !pausedByUser {
            let gen = selectionID
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView,
                      webView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                await self.armMediaPlayback(webView)
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else {
            webView.pauseAllMediaPlayback(completionHandler: nil)
            return
        }
        guard navigationCommitted, pendingNavigation == nil else { return }
        // Page finished loading: immediately arm & probe so we don't sit idle
        // waiting for the next polling interval.
        guard active, !pausedByUser else { return }
        let gen = selectionID
        Task { @MainActor [weak self, weak webView] in
            guard let self, let webView,
                  webView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
            await self.armMediaPlayback(webView)
            guard webView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
            await self.sample()
        }
    }

    func userContentController(_ userContentController: WKUserContentController,
                                           didReceive message: WKScriptMessage) {
        if message.name == "meltMediaClock" {
            guard message.webView === webView, active, navigationCommitted, !pausedByUser,
                  !mediaSuspended, !mutedForWrongSong, endHandledFor == nil,
                  let body = message.body as? [String: Any], body["token"] as? String == mediaToken,
                  let time = body["time"] as? Double, time.isFinite, time > 0,
                  Date() >= seekLockUntil || abs(time - seekTarget) <= 1.5 else { return }
            if let length = body["duration"] as? Double, length.isFinite, length > 0, duration != length {
                duration = length
            }
            if !playing { playing = true }
            if loading { loading = false }
            if self.message != nil { self.message = nil }
            if progress != time { progress = time; lastMovingAt = Date() }
            return
        }
        if message.name == "meltMediaStarted" {
            guard let view = message.webView, view === webView, let token = message.body as? String,
                  token == mediaToken, !pausedByUser, active, navigationCommitted else { return }
            // Sample the real clock after the first audio frames, without waiting for the UI timer.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, token == self.mediaToken, !self.pausedByUser else { return }
                await self.sample()
            }
            return
        }
        guard message.name == "meltMediaEnded" else { return }
        let body = message.body as? [String: Any]
        let token = body?["token"] as? String ?? ""
        let reportedTime = (body?["time"] as? NSNumber)?.doubleValue ?? 0
        let reportedDuration = (body?["duration"] as? NSNumber)?.doubleValue ?? 0
        guard let senderView = message.webView, senderView === webView else { return }
        handleMediaEnded(token: token, reportedTime: reportedTime, reportedDuration: reportedDuration)
    }

    private func handleMediaEnded(token: String, reportedTime: Double, reportedDuration: Double) {
        guard active, navigationCommitted, token == mediaToken,
              reportedDuration.isFinite, reportedDuration > 0, reportedTime.isFinite,
              reportedTime >= reportedDuration - 0.25, !mutedForWrongSong else { return }
        finishCurrent()
    }

    // One commit point shared by the WebKit event and both provider probes.
    // A page clock is rounded. It may read 0:00 for a whole second while audio plays.
    private func finishCurrent() {
        guard active, let song = current, !pausedByUser, endHandledFor == nil,
              let localPlayer else { return }
        endHandledFor = song.id
        playing = false
        loading = false
        progress = duration
        if localPlayer.shouldStopOnAutomaticTrackEnd?() == true { pause(); return }
        if localPlayer.stepUnified?(1) == true { return }
        if !queue.indices.contains(index + 1) {
            pause()
            return
        }
        skip(1, local: localPlayer, automatic: true)
        if endHandledFor != nil { pause() } // unavailable account or invalid successor
    }

    private func checkEnd(_ snapshot: [String: Any], time: Double, length: Double, running: Bool) -> Bool {
        guard !pausedByUser, length.isFinite, length > 0, time.isFinite else { return false }
        if running, time > 0, time < length {
            observedClockRunning = true
            if !clockHasMoved || abs(time - lastClock) > 0.01 {
                lastClock = time
                lastMovingAt = Date()
                clockHasMoved = true
            }
        }
        let hasAudio = snapshot["hasAudio"] as? Bool == true
        let atEnd = hasAudio
            ? snapshot["ended"] as? Bool == true && time >= length - 0.25
            : observedClockRunning && !running && time >= length && Date() >= seekLockUntil
        guard atEnd, !running else { return false }
        finishCurrent()
        return true
    }

    // Recovery stays on this selection. Never skip a failed track, and never
    // retry a login, entitlement or certificate failure as a network outage.
    private func recoverNetworkError(_ error: Error) -> Bool {
        guard let reason = error as? URLError,
              [.timedOut, .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
               .cannotFindHost, .dnsLookupFailed].contains(reason.code) else { return false }
        reconnect()
        return true
    }

    private func reconnect() {
        guard active, !pausedByUser, endHandledFor == nil, reconnectTask == nil,
              let view = webView, let song = current,
              let url = playbackURL(for: song, provider: providerID) else { return }
        let generation = selectionID
        resumeOffset = resumeOffset ?? max(0, progress)
        needsReload = true
        sampleID = nil
        navigationCommitted = false
        mediaToken = UUID().uuidString
        playing = false
        view.pauseAllMediaPlayback(completionHandler: nil)
        guard reconnects < 2 else {
            loading = false
            message = tr("连接中断。按播放从原处重试。", "Connection lost. Press Play to retry here.")
            return
        }
        reconnects += 1
        loading = true
        message = tr("正在恢复当前歌曲…", "Reconnecting to this track…")
        reconnectTask = Task { @MainActor [weak self, weak view] in
            guard let self, let view else { return }
            try? await Task.sleep(for: .milliseconds(self.reconnects == 1 ? 750 : 2200))
            guard !Task.isCancelled, self.selectionID == generation, !self.pausedByUser, self.active else { return }
            if self.mediaSuspended {
                self.mediaSuspended = false
                await self.ensureMediaUnsuspended(view)
            }
            guard !Task.isCancelled, self.selectionID == generation, !self.pausedByUser, self.active else { return }
            self.reconnectTask = nil
            self.needsReload = false
            self.playerStarted = false
            self.clockHasMoved = false
            self.observedClockRunning = false
            self.startIssued = false
            self.startPending = false
            self.idleTicks = 0
            self.lastProgress = 0
            self.loadStartedAt = Date()
            self.pendingNavigation = self.loadPage(view, URLRequest(url: url))
        }
    }

    private func restorePosition(_ snapshot: [String: Any], length: Double) -> Bool {
        guard let target = resumeOffset, length.isFinite, length > 0,
              snapshot["hasAudio"] as? Bool == true else { return false }
        resumeOffset = nil
        guard target > 0 else { return false }
        duration = length
        seek(min(target, max(0, length - 0.1)))
        return true
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === self.preloadWebView {
            discardPreload()
            return
        }
        guard webView === self.webView, pendingNavigation == nil || pendingNavigation === navigation else { return }
        if (error as NSError).code != NSURLErrorCancelled {
            pendingNavigation = nil
            if recoverNetworkError(error) { return }
            loading = false
            message = tr("连接失败，请展开播放页重试。", "Connection failed — open the player to retry.")
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if webView === self.preloadWebView {
            discardPreload()
            return
        }
        guard webView === self.webView, pendingNavigation == nil || pendingNavigation === navigation else { return }
        if (error as NSError).code != NSURLErrorCancelled {
            pendingNavigation = nil
            if recoverNetworkError(error) { return }
            loading = false
            message = tr("页面加载中断，请展开播放页或点击重试。", "Page load interrupted — open the player or retry.")
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === self.preloadWebView {
            discardPreload()
            return
        }
        guard webView === self.webView else { return }
        guard active else { return }
        needsReload = true
        if !pausedByUser { reconnect() }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard webView === self.webView, active, !pausedByUser, let url = navigationAction.request.url,
              (url.scheme == "https" || url.scheme == "http"),
              Self.isAllowedPlatformHost(url.host) else { return nil }
        if Self.isOAuthPopupHost(url.host) {
            // Open WeChat / QQ OAuth QR login in a real popup window so window.opener
            // stays intact and the WeChat login callback writes cookies cleanly.
            let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 640), configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = tr("微信 / 平台扫码登录", "Platform Sign-In")
            win.isReleasedWhenClosed = false
            win.contentView = popup
            win.center()
            win.makeKeyAndOrderFront(nil)
            oauthPopupWindow?.close()
            oauthPopupWindow = win
            return popup
        }
        webView.load(navigationAction.request)
        return nil
    }
    func webViewDidClose(_ webView: WKWebView) {
        if webView !== self.webView && webView !== self.preloadWebView {
            oauthPopupWindow?.close()
            oauthPopupWindow = nil
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, ["https", "about", "blob"].contains(url.scheme ?? "") else { decisionHandler(.cancel); return }
        if webView === self.webView, action.targetFrame?.isMainFrame == true, !showSource,
           let song = current, let target = playbackURL(for: song, provider: providerID) {
            if url.path.contains("/songDetail/"), url.lastPathComponent != target.lastPathComponent {
                decisionHandler(.cancel); return
            }
            if url.host == "music.163.com", url.path == "/outchain/player", Self.neteaseSongID(url.absoluteString) != Self.neteaseSongID(target.absoluteString) {
                decisionHandler(.cancel); return
            }
        }
        decisionHandler(.allow)
    }

    private var snapshotSongID: String?
    private var snapshotBody: String?
    /// The title is baked into the page probe; build it once per song instead of
    /// re-encoding and re-sending a fresh string twice a second.
    private func snapshotScript(for song: AccountSong) -> String {
        let key = providerID + "|" + song.id
        if snapshotSongID == key, let snapshotBody { return snapshotBody }
        let encoded = (try? JSONEncoder().encode(song.title)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        let template = providerID == "netease" ? Self.neteaseSnapshotScript : Self.snapshotScript
        let body = template.replacingOccurrences(of: "__TITLE__", with: encoded)
        snapshotSongID = key; snapshotBody = body
        return body
    }

    static var traceEnabled = ProcessInfo.processInfo.environment["MELT_TRACE_PLAY"] != nil
    static func trace(_ message: String) {
        guard traceEnabled else { return }
        FileHandle.standardError.write(("[melt] " + message + "\n").data(using: .utf8)!)
    }

    private var statusDeadline: Task<Void, Never>?

    /// TSA-089: show a notice briefly, then clear it so the dock stays intact.
    private func flashStatus(_ text: String) {
        if message != text { message = text }
        statusDeadline?.cancel()
        let generation = selectionID
        statusDeadline = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_500_000_000)
            guard !Task.isCancelled, let self, self.selectionID == generation else { return }
            if self.message == text { self.message = nil }
        }
    }

    private func sample() async {
        guard sampleID == nil, !pausedByUser, endHandledFor == nil, let webView, let song = current, active else { return }
        guard navigationCommitted, let curURL = webView.url, curURL.absoluteString != "about:blank" else { return }
        let probe = UUID()
        sampleID = probe
        defer { if sampleID == probe { sampleID = nil } }
        if providerID == "netease" { await sampleNetease(webView, song, probe: probe); return }
        do {
            let script = snapshotScript(for: song)
            guard let result = try await webView.evaluateJavaScript(script) as? [String: Any], sampleID == probe else { return }
            Self.trace("tick path=\(webView.url?.path ?? "-") matches=\(result["matches"] ?? "nil") ready=\(result["ready"] ?? "nil") time=\(result["time"] ?? "nil") dur=\(result["duration"] ?? "nil") playing=\(result["playing"] ?? "nil") msg=\(message ?? "-")")
            if restorePosition(result, length: result["duration"] as? Double ?? 0) { return }
            if artwork[song.id] == nil,
               (result["matches"] as? Bool) == true,
               let raw = result["artwork"] as? String,
               let url = URL(string: raw), url.scheme == "https" {
                cacheArtwork(url, for: song.id)
            }
            let path = webView.url?.path ?? ""
            if path.contains("/songDetail/") {
                // The detail page often paints a login-like gate before the
                // player is ready; never block on it or flash a false notice.
                
                // Clicking play must not wait for cover art: the detail page
                // paints its artwork late (sometimes never, when it is set as a
                // CSS background), and gating on it meant nothing ever played.
                // The detail page can already be playing on the platform's
                // own clock. Mirror it before pressing anything, otherwise a
                // track playing under the surface leaves the UI frozen.
                let mediaTime = result["time"] as? Double ?? 0
                let mediaDuration = result["duration"] as? Double ?? 0
                if mediaDuration > 0 || result["hasAudio"] as? Bool == true {
                    if mediaDuration > 0 && duration != mediaDuration { duration = mediaDuration }
                    let reportedPlaying = result["playing"] as? Bool ?? false
                    if playing != reportedPlaying { playing = reportedPlaying }
                    if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                        progress = seekTarget
                    } else {
                        progress = mediaTime
                    }
                    if mediaTime > 0 {
                        if loading { loading = false }
                        playerStarted = true
                        if message != nil { message = nil }
                    }
                    lastProgress = mediaTime
                    if checkEnd(result, time: mediaTime, length: mediaDuration, running: reportedPlaying) { return }
                    if playing && mediaTime > 1 { prewarmNextTrack() }
                }
                if (result["login"] as? Bool) == true, mediaTime <= 0, Date().timeIntervalSince(loadStartedAt) > 3.0 {
                    message = tr("QQ 音乐提示需要登录，请点击「展开播放页」扫码登录。", "QQ Music requires sign-in — click Open Player to sign in.")
                }
                if result["playable"] as? Bool == true, mediaTime <= 0, result["playing"] as? Bool != true {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                if Date().timeIntervalSince(loadStartedAt) > 14, loading {
                    loading = false
                    message = tr("平台未开始播放，请点击「展开播放页」查看登录或会员提示。", "Playback did not start — click Open Player for login/VIP details.")
                }
                return
            }
            guard path.contains("/player") || result["hasAudio"] as? Bool == true else {
                if Date().timeIntervalSince(loadStartedAt) > 10, loading {
                    loading = false
                    message = tr("平台跳转异常或需要登录，请点击「展开播放页」查看。", "Platform redirected or requires sign-in — click Open Player.")
                }
                return
            }
            let reportedTime = result["time"] as? Double ?? 0
            let reportedPlaying = result["playing"] as? Bool ?? false
            // A late MediaSession title alone cannot identify the stream. Prefer
            // the actual song link and never search the queue by partial title.
            let liveID = result["songID"] as? String ?? ""
            let targetID = URL(string: song.url)?.lastPathComponent ?? ""
            let hasID = !liveID.isEmpty && !targetID.isEmpty
            let nowPlaying = result["nowPlaying"] as? String ?? ""
            let continuing = result["sameStream"] as? Bool == true && observedClockRunning &&
                reportedTime >= lastProgress && reportedTime > 0
            let mismatch = hasID ? liveID != targetID : !nowPlaying.isEmpty && !Self.titlesMatch(nowPlaying, song.title)
            if mismatch && !continuing {
                if mismatchSince == nil { mismatchSince = Date() }
                let elapsed = Date().timeIntervalSince(mismatchSince ?? Date())
                if !mutedForWrongSong {
                    mutedForWrongSong = true
                    _ = try? await webView.evaluateJavaScript(Self.silenceUnverified)
                    guard sampleID == probe else { return }
                }
                if hasID, elapsed > 0.8, !correctedRow {
                    let clicked = try? await webView.callAsyncJavaScript(Self.selectExactRow,
                        arguments: ["target":targetID], in: nil, contentWorld: .page) as? Bool
                    guard sampleID == probe else { return }
                    if clicked == true { correctedRow = true; startIssued = true; return }
                }
                if elapsed > 5 {
                    pause()
                    message = tr("平台返回的歌曲与所选歌曲不符，已暂停。请重新选择或打开播放页。",
                                 "The service returned a different song. Playback paused. Reselect it or open the player.")
                }
                return
            }
            mismatchSince = nil
            if mutedForWrongSong {
                _ = try? await webView.evaluateJavaScript(Self.restoreVerified)
                guard sampleID == probe else { return }
                mutedForWrongSong = false
                setVolume(volume)
            }
            let time = result["time"] as? Double ?? 0
            if let measured = result["duration"] as? Double, measured != duration { duration = measured }
            if playing != reportedPlaying { playing = reportedPlaying }
            if !playerStarted { playerStarted = true; setVolume(volume) }
            if !playing && time <= 0.05 {
                await requestStart(in: webView)
                guard sampleID == probe else { return }
            }
            if Date() < seekLockUntil && abs(time - seekTarget) > 1.5 {
                progress = seekTarget
            } else {
                progress = time
            }
            if time > lastProgress || time > 0.05 || (playing && duration > 0) {
                if message != nil { message = nil }
                if loading { loading = false }
                idleTicks = 0
            } else if !playing && progress <= 0.05 {
                idleTicks += 1
            }
            if !loading && playing && time > 1.0 { prewarmNextTrack() }
            lastProgress = time
            if loading && (idleTicks > 32 || (Date().timeIntervalSince(loadStartedAt) > 12 && progress <= 0.05)) {
                loading = false
                message = tr("播放尚未开始（可能需要登录或会员），请点击「展开播放页」查看。", "Playback hasn't started (login or VIP may be required) — click Open Player.")
            }
            if let rawLyrics = result["lyrics"] as? [String], !rawLyrics.isEmpty, domLyrics != rawLyrics {
                domLyrics = rawLyrics
            }
            if let lIdx = result["lyricIndex"] as? Int, domLyricIndex != lIdx {
                domLyricIndex = lIdx
            }
            _ = checkEnd(result, time: time, length: duration, running: playing)
        } catch {
            guard sampleID == probe else { return }
            Self.trace("js error \(error.localizedDescription)")
            if !loading { message = tr("正在等待平台播放器响应…") }
        }
    }

    /// Pulls the numeric song id out of any NetEase link shape.
    static func neteaseSongID(_ raw: String) -> String? {
        guard let range = raw.range(of: "id=") else { return nil }
        let tail = raw[range.upperBound...]
        let digits = tail.prefix { $0.isNumber }
        return digits.isEmpty ? nil : String(digits)
    }

    /// Tolerant song title matcher so platform metadata formatting differences
    /// (full-width parentheses, "(Live)", "feat.", case, whitespace) never
    /// falsely trigger a platform takeover jump.
    private static func titlesMatch(_ a: String, _ b: String) -> Bool {
        func normalize(_ raw: String) -> String {
            let folded = raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            let stripped = folded.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]|（[^）]*）"#, with: "", options: .regularExpression)
            let scalars = stripped.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || (0x4E00...0x9FFF).contains($0.value) }
            return String(String.UnicodeScalarView(scalars))
        }
        let na = normalize(a)
        let nb = normalize(b)
        if na.isEmpty || nb.isEmpty { return true }
        if na == nb { return true }
        return na.contains(nb) || nb.contains(na)
    }

    /// Arms playback for the current track and stamps expected title on main window
    /// and iframes. Does NOT auto-disarm after 2.5s (which previously caused our own
    /// timeupdate listener to pause audio 2.5s into every song); src/element hard-lock
    /// and the `ended` gate handle hijacking and auto-advance prevention instead.
    private func armMediaPlayback(_ webView: WKWebView) async {
        guard active, !pausedByUser, endHandledFor == nil, webView === self.webView else { return }
        let expectedTitleJSON = (try? JSONEncoder().encode(current?.title ?? "")).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        let armAll = """
        (() => {
          window.__meltToken = '\(mediaToken)';
          window.__meltUserPaused = false;
          window.__meltAllowPlay = true;
          window.__meltExpectedTitle = \(expectedTitleJSON);
          for (const f of document.querySelectorAll('iframe')) {
            try {
              if (f.contentWindow) {
                f.contentWindow.__meltUserPaused = false;
                f.contentWindow.__meltAllowPlay = true;
                f.contentWindow.__meltExpectedTitle = \(expectedTitleJSON);
              }
            } catch (_) {}
          }
        })()
        """
        _ = try? await webView.evaluateJavaScript(armAll)
    }

    // Poll for a control that has not rendered yet. Once playback was requested,
    // further samples only read state, even while buffering at 0:00.
    private func requestStart(in view: WKWebView) async {
        guard active, view === webView, navigationCommitted, !mediaSuspended, !pausedByUser,
              !startIssued, !startPending, !clockHasMoved, !mutedForWrongSong, endHandledFor == nil else { return }
        let generation = selectionID
        let document = documentID
        startPending = true
        let outcome = try? await view.evaluateJavaScript(activePlayScript) as? String
        guard generation == selectionID, document == documentID, view === webView else { return }
        startPending = false
        if let outcome, outcome != "none" { startIssued = true }
    }

    private var activePlayScript: String {
        providerID == "netease" ? Self.neteasePlayScript : Self.playScript
    }

    private func sampleNetease(_ webView: WKWebView, _ song: AccountSong, probe: UUID) async {
        do {
            guard let result = try await webView.evaluateJavaScript(snapshotScript(for: song)) as? [String: Any],
                  sampleID == probe else { return }
            let remaining = result["remaining"] as? Double ?? -1
            let reported = result["playing"] as? Bool ?? false
            let mediaDur = result["mediaDuration"] as? Double ?? 0
            let mediaTime = result["mediaTime"] as? Double ?? 0
            let mediaPlaying = result["mediaPlaying"] as? Bool ?? false
            Self.trace("ne tick remaining=\(remaining) mediaTime=\(mediaTime)/\(mediaDur) playing=\(reported || mediaPlaying)")

            if mediaDur > 0 || mediaPlaying || mediaTime > 0 {
                if restorePosition(result, length: mediaDur) { return }
                if duration != mediaDur { duration = mediaDur }
                if playing != mediaPlaying { playing = mediaPlaying }
                if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = mediaTime
                }
                lastProgress = mediaTime
                if loading { loading = false }
                if message != nil, progress > 0 { message = nil }
                if playing && mediaTime > 1.0 { prewarmNextTrack() }
                if !mediaPlaying, !reported, mediaTime <= 0 {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                _ = checkEnd(result, time: mediaTime, length: mediaDur, running: mediaPlaying)
                return
            }

            // The official embed plays through a detached media element, so the
            // countdown is the only honest clock if no media hook matched.
            if remaining >= 0 {
                if duration == 0 || remaining > duration { duration = remaining }
                playing = reported
                let computed = max(0, duration - remaining)
                if Date() < seekLockUntil && abs(computed - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = computed
                }
                lastProgress = computed
                loading = false
                if message != nil, progress > 0 { message = nil }
                if playing && computed > 1.0 { prewarmNextTrack() }
                if !reported, remaining == duration {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                _ = checkEnd(result, time: computed, length: duration, running: reported)
                return
            }

            await requestStart(in: webView)
            guard sampleID == probe else { return }
            if Date().timeIntervalSince(loadStartedAt) > 11, loading {
                loading = false
                if message == nil {
                    message = tr("官方外链播放器没有开始播放，这首歌可能限制了外链试听。",
                                 "The official embed didn't start; this track may not allow embedded playback.")
                }
            }
        } catch {
            Self.trace("ne js error \(error.localizedDescription)")
        }
    }

    private static let silenceUnverified = #"""
    (() => {
      window.__meltHold = true;
      for (const e of [...(window.__meltMedia || []), ...document.querySelectorAll('audio')]) {
        if (e.tagName !== 'AUDIO') continue;
        if (e.__meltOriginalMute === undefined) e.__meltOriginalMute = e.muted;
        e.muted = true;
      }
    })()
    """#
    private static let restoreVerified = #"""
    (() => {
      window.__meltHold = false;
      for (const e of [...(window.__meltMedia || []), ...document.querySelectorAll('audio')]) {
        if (e.__meltOriginalMute === undefined) continue;
        e.muted = e.__meltOriginalMute;
        delete e.__meltOriginalMute;
      }
    })()
    """#
    private static let selectExactRow = #"""
    if (window.__meltCorrected || !window.__meltHold) return false;
    for (const link of document.querySelectorAll('.songlist__item a[href*="/songDetail/"]')) {
      if (link.pathname.split('/').filter(Boolean).pop() !== target) continue;
      const row = link.closest('.songlist__item');
      const button = row.querySelector('.list_menu__item[title="播放"],.list_menu__play,[title="播放"]');
      if (!button) continue;
      window.__meltCorrected = true;
      window.__meltPlayingAudio?.pause();
      button.click();
      return true;
    }
    return false;
    """#
    private static let neteasePlayScript = #"""
    (() => {
      const audio = window.__meltPrimary?.([...(window.__meltMedia || []), ...document.querySelectorAll('audio')]);
      if (window.__meltStarted || (audio && !audio.paused && !audio.ended)) return 'playing';
      const play = document.querySelector('#play, .play-sm, [data-action="play"]');
      if (play) { play.click(); return 'play' }
      if (audio && (audio.currentSrc || audio.src)) { audio.play().catch(() => {}); return 'audio'; }
      return 'none'
    })()
    """#
    private static let neteasePauseScript = #"""
    (() => {
      const pause = document.querySelector('#pause, .pause-sm, [data-action="pause"]');
      if (pause) { pause.click(); return 'pause' }
      return 'none'
    })()
    """#
    private static let neteaseSnapshotScript = #"""
    (() => {
      const title = __TITLE__;
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
      }
      const allMedia = [];
      for (const d of docs) {
        const w = d.defaultView;
        allMedia.push(...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video'));
      }
      const active = window.__meltPrimary?.(allMedia);
      const body = document.body && !(active?.duration > 0) ? document.body.innerText.replace(/\s+/g, ' ') : '';
      const clock = body.match(/(\d{1,2}):(\d{2})(?!.*\d{1,2}:\d{2})/);
      const remaining = clock ? Number(clock[1]) * 60 + Number(clock[2]) : -1;
      const pauseShown = !!document.querySelector('#pause, .pause-sm');
      const pauseHidden = !!document.querySelector('#pause.f-hide, .pause-sm.f-hide');
      const playing = pauseShown && !pauseHidden;
      const matches = body.indexOf(title) >= 0;
      return {
        matches,
        artwork: '',
        remaining,
        playing,
        hasAudio: !!active,
        ended: !!active?.ended && !active.seeking && active === window.__meltPlayingAudio,
        mediaTime: active ? (active.currentTime || 0) : -1,
        mediaDuration: active && Number.isFinite(active.duration) ? active.duration : 0,
        mediaPlaying: active ? (!active.paused && !active.ended) : false,
        title: body.slice(0, 90)
      };
    })()
    """#
    private static let resumeScript = #"""
    (() => {
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
      }
      const elements = docs.flatMap(d => [...(d.defaultView?.__meltMedia || []), ...d.querySelectorAll('audio')]);
      const audio = window.__meltPrimary?.(elements);
      if (audio) {
        // The displayed clock may be a poll behind the actual paused time.
        if (audio.ended) audio.currentTime = 0;
        window.__meltResume = { audio, token: window.__meltToken, src: audio.currentSrc, time: audio.currentTime };
        if (audio.paused) audio.play().catch(() => {});
        return true;
      }
      const button = document.querySelector('#play, .play-sm, [data-action="play"]');
      if (button) button.click();
      return !!button;
    })()
    """#

    // A seek immediately followed by suspension can leave WebKit reporting
    // playing + HAVE_ENOUGH_DATA while the clock never moves. Retry once at
    // the precise paused time, never after a pause, seek, source change or end.
    private static let recoverStalledResumeScript = #"""
    (() => {
      const saved = window.__meltResume;
      if (!saved || window.__meltUserPaused || !window.__meltAllowPlay || window.__meltToken !== saved.token) return;
      delete window.__meltResume;
      const e = saved.audio;
      if (window.__meltPlayingAudio !== e || e.currentSrc !== saved.src || e.ended || e.paused ||
          e.seeking || e.readyState < 3 || e.playbackRate <= 0 || Math.abs(e.currentTime - saved.time) > 0.001) return;
      const time = e.currentTime;
      e.pause();
      e.currentTime = time;
      e.play().catch(() => {});
    })()
    """#

    private static let playScript = #"""
    (() => {
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
      }
      const allMedia = [];
      for (const d of docs) {
        const w = d.defaultView;
        allMedia.push(...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video'));
      }
      // Never click a play/pause toggle if audio is already playing!
      if (window.__meltStarted || allMedia.some(e => e?.tagName === 'AUDIO' && !e.paused && !e.ended)) {
        return 'already-playing';
      }
      const visible = e => e && !e.disabled && e.getClientRects().length > 0 &&
        !e.closest('aside,[class*="recommend"],.mod_other,.songlist__item,[class*="playlist__item"]');
      const norm = e => (e.textContent || '').replace(/\s+/g, '');
      const isDetail = location.pathname.includes('/songDetail/');
      // On QQ Music /songDetail/, always click the green play button first so any
      // background <video> or stub <audio> tag never skips the real play handoff.
      if (isDetail) {
        const green = [...document.querySelectorAll('.mod_btn_green, [class*="btn_green"]')].find(visible);
        if (green && visible(green)) { green.click(); return 'green'; }
      } else {
        const audio = window.__meltPrimary?.(allMedia);
        if (audio && (audio.currentSrc || audio.src) && !audio.ended) {
          try { audio.play().catch(() => {}); return 'media-direct'; } catch (_) {}
        }
      }
      const wants = ['开始播放', '立即播放', '继续播放', '播放'];
      const clickables = [...document.querySelectorAll('a,button,[role="button"]')]
        .filter(e => visible(e) && wants.includes(norm(e)));
      const btn = clickables.find(e => norm(e) === '开始播放')
        || clickables.find(e => norm(e) === '立即播放')
        || clickables[clickables.length - 1];
      if (btn) { btn.click(); return 'text:' + norm(btn); }
      const bar = document.querySelector('.btn_big_play:not(.btn_big_play--pause), .btn_play:not(.btn_play--pause), .player__btn--play, [class*="btn_play"]:not([class*="pause"]), [class*="play_btn"]:not([class*="pause"])');
      if (bar && visible(bar)) { bar.click(); return 'class'; }
      return 'none';
    })()
    """#
    private static let snapshotScript = #"""
    (() => {
      const clean = e => { const src = e.currentSrc || e.src || ''; return !/logo|favicon|icon|sprite|avatar|default|placeholder|loading/i.test(src + ' ' + (e.className || '')); };
      const title = __TITLE__;
      const detail = location.pathname.includes('/songDetail/');
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
      }
      const allMedia = [];
      for (const d of docs) {
        const w = d.defaultView;
        allMedia.push(...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video'));
      }
      const media = window.__meltPrimary?.(allMedia);
      // The artwork / match lookup walks the DOM; do it once per page instead
      // of on every tick.
      const cache = window.__meltSnapshot || (window.__meltSnapshot = {});
      const sameStream = !!media && cache.audio === media && !!media.currentSrc && cache.source === media.currentSrc;
      cache.audio = media;
      cache.source = media?.currentSrc;
      const meta = navigator.mediaSession && navigator.mediaSession.metadata;
      // On /player, read the live DOM song title first because mediaSession.metadata lags 1-2s.
      let metaTitle = '', songID = '';
      if (!detail) {
        const domTitleEl = document.querySelector('.player_music__info a[href*="songDetail"], .song_info__name a, .player_song__name');
        if (domTitleEl) {
          metaTitle = (domTitleEl.textContent || '').trim();
          const link = domTitleEl.matches('a') ? domTitleEl : domTitleEl.querySelector('a[href*="/songDetail/"]');
          songID = link?.pathname?.match(/\/songDetail\/([^/]+)/)?.[1] || '';
        }
      }
      if (!metaTitle && meta && meta.title) metaTitle = meta.title;
      if (cache.title !== title || !cache.ready) {
        const normT = s => (s || '').toLowerCase().replace(/\s+/g, '');
        const targetNorm = normT(title);
        const pageTitleMatches = targetNorm && (normT(document.title).includes(targetNorm) || normT(metaTitle).includes(targetNorm));
        const img = [...document.images].find(e => e.alt && normT(e.alt) === targetNorm && e.naturalWidth >= 150 && clean(e))
          || (detail && pageTitleMatches ? document.querySelector('a[href*="/albumDetail/"] img') : null);
        const matches = (detail && pageTitleMatches) || (metaTitle && normT(metaTitle).includes(targetNorm))
          || [...document.querySelectorAll('a')].some(e => e.textContent.trim() === title && /歌曲名/.test(e.parentElement ? e.parentElement.textContent : ''));
        cache.title = title;
        cache.ready = !!(img && matches);
        cache.matches = !!matches;
        cache.art = matches
          ? ((meta && meta.artwork && meta.artwork[0] && meta.artwork[0].src) || (img && (img.currentSrc || img.src)) || '')
          : '';
      }
      let playable = false, login = false;
      if (detail) {
        const visible = e => e.getClientRects().length > 0;
        const green = document.querySelector('.mod_btn_green, [class*="btn_green"], .btn_play, [class*="btn_play"]');
        if (green && visible(green)) {
          playable = true;
        } else {
          const norm = e => (e.textContent || '').replace(/\s+/g, '');
          const wants = ['开始播放', '播放', '立即播放', '继续播放'];
          playable = [...document.querySelectorAll('a,button,[role="button"]')]
            .some(e => visible(e) && wants.includes(norm(e)));
        }
        const gate = document.querySelector('.popup, .modal, [class*="login"], [class*="Login"]');
        login = /登录|扫码/.test((gate && gate.textContent) || '');
      }
      let time = 0, duration = 0, playing = false;
      const ended = !!media?.ended && !media.seeking && media === window.__meltPlayingAudio;
      if (media) {
        time = media.currentTime || 0;
        duration = Number.isFinite(media.duration) ? media.duration : 0;
        playing = !media.paused && !ended;
      } else if (!detail) {
        const timerEl = document.querySelector('.player_music__time, #time_show');
        if (timerEl) {
          const m = (timerEl.textContent || '').match(/(\d{1,3}):(\d{2})\s*\/\s*(\d{1,3}):(\d{2})/);
          if (m) {
            time = Number(m[1]) * 60 + Number(m[2]);
            duration = Number(m[3]) * 60 + Number(m[4]);
            playing = !!document.querySelector('.btn_big_play--pause, .btn_play--pause') && time > 0;
          }
        }
      }
      let lyricIndex = -1;
      if (!detail) {
        const lrcNodes = document.querySelectorAll('#qrc_ctn p, .song_info__lyric p');
        if ((!cache.lyrics || !cache.lyrics.length || cache.lyricTitle !== title) && lrcNodes.length) {
          const parsed = [];
          for (let i = 0; i < lrcNodes.length && parsed.length < 200; i++) {
            const txt = (lrcNodes[i].textContent || '').trim();
            if (txt && !/^加载歌词/.test(txt)) parsed.push(txt);
          }
          if (parsed.length > 1) { cache.lyrics = parsed; cache.lyricTitle = title; }
        }
        for (let i = 0; i < lrcNodes.length; i++) {
          if (/\bon\b|active|current/i.test(lrcNodes[i].className || '')) { lyricIndex = i; break; }
        }
      }
      const liveMatches = detail || (metaTitle ? metaTitle === title : cache.matches);
      return { matches: liveMatches, songID, nowPlaying: metaTitle, artwork: cache.art, ready: cache.ready, playable, login, time, duration, playing, hasAudio: !!media, ended, sameStream, lyrics: cache.lyrics || [], lyricIndex };
    })()
    """#
}

struct OnlineSurface: NSViewRepresentable {
    let webView: WKWebView
    var interactive: Bool = true
    func makeNSView(context: Context) -> WKWebView {
        (webView as? OnlineWebView)?.acceptsPointerInput = interactive
        return webView
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        (view as? OnlineWebView)?.acceptsPointerInput = interactive
    }
}

/// Hosts both the active and silently prewarmed WKWebViews inside a live
/// window-attached NSView container so the prewarmed deck gets real layout
/// geometry (getClientRects > 0) and swaps to front with zero detach/reattach.
struct OnlineDeckSurface: NSViewRepresentable {
    let activeWebView: WKWebView?
    let preloadWebView: WKWebView?
    var interactive: Bool = false

    func makeNSView(context: Context) -> NSView {
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 960, height: 600))
        host.wantsLayer = true
        sync(host)
        return host
    }

    func updateNSView(_ host: NSView, context: Context) {
        sync(host)
    }

    private func sync(_ host: NSView) {
        let desired: [WKWebView] = [preloadWebView, activeWebView].compactMap { $0 }
        for sub in host.subviews where !desired.contains(where: { $0 === sub }) {
            sub.removeFromSuperview()
        }
        let targetBounds = host.bounds.width > 10 && host.bounds.height > 10
            ? host.bounds
            : NSRect(x: 0, y: 0, width: 960, height: 600)
        if let pre = preloadWebView {
            (pre as? OnlineWebView)?.acceptsPointerInput = false
            pre.frame = NSRect(x: 0, y: 0, width: 960, height: 600)
            pre.autoresizingMask = []
            pre.alphaValue = 0.02
            if pre.superview !== host {
                host.addSubview(pre)
            }
        }
        if let act = activeWebView {
            (act as? OnlineWebView)?.acceptsPointerInput = interactive
            act.frame = targetBounds
            act.autoresizingMask = [.width, .height]
            act.alphaValue = 1.0
            if act.superview !== host {
                host.addSubview(act)
            } else if host.subviews.last !== act {
                host.addSubview(act, positioned: .above, relativeTo: nil)
            }
        }
    }
}
