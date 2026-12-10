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
    @Published var current: AccountSong?
    @Published var queue: [AccountSong] = []
    @Published var playing = false
    @Published var active = false
    @Published var progress = 0.0
    @Published var duration = 0.0
    @Published var message: String?
    @Published var artwork: [String: URL] = (UserDefaults.standard.dictionary(forKey: "albumArtwork.v3") as? [String: String] ?? [:]).compactMapValues(URL.init(string:))
    private var artworkPersistTask: Task<Void, Never>?

    func cacheArtwork(_ url: URL, for id: String) {
        guard artwork[id] != url else { return }
        artwork[id] = url
        scheduleArtworkPersist()
    }

    func cacheArtworkBatch(_ map: [String: URL]) {
        guard !map.isEmpty else { return }
        var changed = false
        for (id, url) in map where artwork[id] != url {
            artwork[id] = url
            changed = true
        }
        if changed {
            scheduleArtworkPersist()
        }
    }

    private func scheduleArtworkPersist() {
        artworkPersistTask?.cancel()
        artworkPersistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            UserDefaults.standard.set(self.artwork.mapValues(\.absoluteString), forKey: "albumArtwork.v3")
        }
    }

    @Published var webView: WKWebView?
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
    private var requestedPlay = false
    private var detailTicks = 0
    private var playAttempts = 0
    private weak var localPlayer: Player?
    private var playerStarted = false
    private var loadStartedAt = Date.distantPast
    private var selectionID = UUID()
    private var lastProgress = 0.0
    private var idleTicks = 0
    private var endHandledFor: String?
    private var lastAutoAdvanceAt = Date.distantPast
    /// True between a user pause and the next explicit resume/selection.
    /// While set, auto-advance is hard-locked: a paused song can never slide
    /// into the next or previous track on its own.
    private var pausedByUser = false
    private var mediaToken = UUID().uuidString
    private var seekLockUntil: Date = .distantPast
    private var seekTarget: Double = 0
    var index: Int { queue.firstIndex(where: { $0.id == current?.id }) ?? 0 }

    func play(_ song: AccountSong, account: MusicAccount, local: Player, queue requested: [AccountSong]? = nil) {
        let provider = account.providerID
        guard provider == "qq" || provider == "netease" else {
            message = tr("主页播放功能尚未接入", "Homepage playback isn't wired up yet.")
            active = false; playing = false; loading = false
            return
        }
        let url: URL
        if provider == "netease" {
            guard let songID = Self.neteaseSongID(song.url),
                  let page = URL(string: "https://music.163.com/outchain/player?type=2&id=\(songID)&auto=1&height=66") else {
                message = tr("无法识别这首歌的页面地址。", "Couldn't resolve that song's page.")
                return
            }
            url = page
        } else {
            guard let direct = URL(string: song.url), direct.host == "y.qq.com" else {
                message = tr("这个来源尚未接入主页播放。"); return
            }
            url = direct
        }
        providerID = provider
        let fallbackQueue = account.importedSongs.isEmpty ? account.songs : account.importedSongs
        Self.trace("play song=\(song.title) url=\(song.url) queue=\(requested?.count ?? account.importedSongs.count) reusedWebView=\(webView != nil)")
        local.pause(); localPlayer = local; active = true
        queue = requested?.isEmpty == false ? requested! : fallbackQueue
        current = song
        progress = 0; duration = 0; playing = false; loading = true
        domLyrics = []; domLyricIndex = -1
        message = provider == "netease" ? tr("正在连接网易云音乐…", "Connecting to NetEase Cloud Music…") : tr("正在连接 QQ 音乐…")
        pausedByUser = false
        requestedPlay = false; detailTicks = 0; playAttempts = 0; playerStarted = false; idleTicks = 0; lastProgress = 0; endHandledFor = nil
        loadStartedAt = Date()
        selectionID = UUID(); mediaToken = selectionID.uuidString
        poll?.cancel(); snapshotSongID = nil; snapshotBody = nil
        if accountID != account.id || webView == nil {
            webView?.pauseAllMediaPlayback(completionHandler: nil)
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
            // Playback is initiated only by a native play/skip gesture.
            configuration.mediaTypesRequiringUserActionForPlayback = []
            let mediaHook = #"""
            (() => {
              if (window.__meltMediaHooked) return;
              window.__meltMediaHooked = true;
              const list = (window.__meltMedia = []);
              const reg = (el) => {
                try {
                  if (!el || typeof el !== 'object') return el;
                  if (!list.includes(el)) {
                    list.push(el);
                    if (list.length > 16) list.shift();
                    try {
                      el.addEventListener('ended', () => {
                        // The platform page owns its own playlist and would
                        // otherwise auto-advance to a different song. Freeze
                        // every media element the moment ours ends; native
                        // playback then loads the real next track.
                        window.__meltAllowPlay = false;
                        try { el.pause(); } catch (_) {}
                        try {
                          window.webkit.messageHandlers.meltMediaEnded.postMessage({ token: window.__meltToken || '' });
                        } catch (_) {}
                      });
                    } catch (_) {}
                  }
                } catch (_) {}
                return el;
              };
              const origPlay = HTMLMediaElement.prototype.play;
              HTMLMediaElement.prototype.play = function() {
                reg(this);
                // Only a native arm may start audio. This is what keeps the
                // platform's own queue from stealing the next track.
                if (!window.__meltAllowPlay) {
                  try { this.pause(); } catch (_) {}
                  return Promise.resolve();
                }
                return origPlay.apply(this, arguments);
              };
              const origLoad = HTMLMediaElement.prototype.load;
              HTMLMediaElement.prototype.load = function() {
                reg(this);
                return origLoad.apply(this, arguments);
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
            let view = OnlineWebView(frame: .zero, configuration: configuration)
            view.navigationDelegate = self; view.uiDelegate = self
            webView = view; accountID = account.id
        }
        webView?.pauseAllMediaPlayback(completionHandler: nil)
        webView?.load(URLRequest(url: url))
        poll = Task { [weak self] in
            while !Task.isCancelled {
                let nearEnd = (self?.duration ?? 0) > 1
                    && (self?.progress ?? 0) >= (self?.duration ?? 0) - 2
                let interval: Duration = (self?.playing == true && self?.loading == false)
                    ? (nearEnd ? .milliseconds(200) : .milliseconds(800))
                    : .milliseconds(500)
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.sample()
            }
        }
    }

    private func playbackURL(for song: AccountSong, provider: String) -> URL? {
        if provider == "netease" {
            guard let songID = Self.neteaseSongID(song.url) else { return nil }
            return URL(string: "https://music.163.com/outchain/player?type=2&id=\(songID)&auto=1&height=66")
        }
        guard let direct = URL(string: song.url), direct.host == "y.qq.com" else { return nil }
        return direct
    }

    private func startPolling() {
        poll?.cancel()
        poll = Task { [weak self] in
            while !Task.isCancelled {
                let nearEnd = (self?.duration ?? 0) > 1
                    && (self?.progress ?? 0) >= (self?.duration ?? 0) - 2
                let interval: Duration = (self?.playing == true && self?.loading == false)
                    ? (nearEnd ? .milliseconds(200) : .milliseconds(800))
                    : .milliseconds(500)
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.sample()
            }
        }
    }

    func skip(_ delta: Int, local: Player, automatic: Bool = false) {
        guard !queue.isEmpty, let id = accountID,
              let account = MusicAccounts.shared.accounts.first(where: { $0.id == id }) else { return }
        // Hard rule: next/previous are always the literal neighbours in the
        // current queue. No shuffle branch, no wrap-around and no jump to a
        // platform recommendation. Manual and automatic use the same path.
        let targetIndex = index + delta
        Self.trace("skip delta=\(delta) auto=\(automatic) index=\(index) current=\(current?.title ?? "-") target=\(queue.indices.contains(targetIndex) ? queue[targetIndex].title : "OUT") head=\(queue.prefix(3).map { $0.title }.joined(separator: " | "))")
        guard queue.indices.contains(targetIndex) else {
            if automatic {
                playing = false
                progress = duration
            }
            return
        }
        play(queue[targetIndex], account: account, local: local, queue: queue)
    }

    func select(_ index: Int, local: Player) {
        guard queue.indices.contains(index), let id = accountID, let account = MusicAccounts.shared.accounts.first(where: { $0.id == id }) else { return }
        play(queue[index], account: account, local: local, queue: queue)
    }

    func pause() {
        pausedByUser = true
        // Freeze every deck, not just the visible one. A leftover hidden
        // web view would otherwise keep its own audio stream running after
        // the user pressed pause.
        let freeze = "window.__meltAllowPlay = false; (window.__meltMedia || []).forEach(e => { try { e.pause(); } catch (_) {} })"
        if let view = webView {
            view.pauseAllMediaPlayback(completionHandler: nil)
            view.evaluateJavaScript(freeze, completionHandler: nil)
            if providerID == "netease" {
                view.evaluateJavaScript(Self.neteasePauseScript, completionHandler: nil)
            }
        }
        playing = false
    }

    func stopForLocal() {
        poll?.cancel()
        poll = nil
        pause()
        loading = false
        active = false
    }

    func stopForExternal() {
        stopForLocal()
    }

    func toggle() {
        guard let webView else { return }
        if playing {
            if providerID == "netease" {
                pausedByUser = true
                Task { _ = try? await webView.evaluateJavaScript(Self.neteasePauseScript) }
                playing = false
            } else { pause() }
            return
        }
        // Resume the exact same media element at the exact same clock. We never
        // press the platform's generic play button, because that widget may
        // start a recommendation or reload the page at 0:00 on some skins.
        pausedByUser = false
        let resumeAt = (duration > 0 && progress >= duration - 0.1) ? 0 : progress
        // Lock the visible clock to the point we are resuming so no stale poll
        // tick can mistake the tail of the song for a natural end.
        progress = resumeAt
        seekTarget = resumeAt
        seekLockUntil = Date().addingTimeInterval(1.5)
        let script = Self.resumeScript(at: resumeAt)
        Task {
            await self.armMediaPlayback(webView)
            let played = (try? await webView.evaluateJavaScript(script)) as? Bool ?? false
            if !played {
                self.message = tr("当前播放器还没有可恢复的音频，请打开播放页查看。", "The player has no resumable audio yet — open the playback page for details.")
            }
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
        let knownDuration = duration > 0 ? duration : 0
        // Paint the thumb and clocks immediately; lock briefly so stale polling
        // ticks cannot snap progress backward while WebKit seeks.
        seekTarget = target
        seekLockUntil = Date().addingTimeInterval(2.5)
        progress = target
        let script = """
        (() => {
          const target = \(target);
          const knownDuration = \(knownDuration);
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
          candidates.sort((a, b) => {
            const aScore = ((Number.isFinite(a.duration) && a.duration > 0) ? 4 : 0) + (!a.paused ? 2 : 0) + (a.readyState >= 1 ? 1 : 0);
            const bScore = ((Number.isFinite(b.duration) && b.duration > 0) ? 4 : 0) + (!b.paused ? 2 : 0) + (b.readyState >= 1 ? 1 : 0);
            return bScore - aScore;
          });
          let seekedMedia = false;
          for (const e of candidates) {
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

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let activeView = webView === self.webView
        let token = activeView ? mediaToken : "preload"
        webView.evaluateJavaScript("window.__meltToken = '\(token)'") { _, _ in }
        // Wait for actual media progress before clearing loading.
    }

    nonisolated func userContentController(_ userContentController: WKUserContentController,
                                           didReceive message: WKScriptMessage) {
        guard message.name == "meltMediaEnded" else { return }
        let token = (message.body as? [String: Any])?["token"] as? String ?? ""
        Task { @MainActor [weak self] in
            self?.handleMediaEnded(token: token)
        }
    }

    private func handleMediaEnded(token: String) {
        guard let song = current, !pausedByUser, endHandledFor != song.id else { return }
        guard token.isEmpty || token == mediaToken else { return }
        endHandledFor = song.id
        playing = false
        autoAdvance(local: localPlayer)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { if (error as NSError).code != NSURLErrorCancelled { loading = false; message = tr("连接失败，请打开平台播放页重试。") } }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === self.webView else { return }
        playing = false; message = tr("平台播放进程已停止，请重新选择歌曲。")
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, url.scheme == "https",
           ["y.qq.com", "music.163.com"].contains(url.host ?? "") { webView.load(navigationAction.request) }
        return nil
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, ["https", "about", "blob"].contains(url.scheme ?? "") else { decisionHandler(.cancel); return }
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
        guard let webView, let song = current, active else { return }
        if providerID == "netease" { await sampleNetease(webView, song); return }
        let generation = selectionID
        do {
            let script = snapshotScript(for: song)
            guard let result = try await webView.evaluateJavaScript(script) as? [String: Any], generation == selectionID else { return }
            Self.trace("tick path=\(webView.url?.path ?? "-") matches=\(result["matches"] ?? "nil") ready=\(result["ready"] ?? "nil") time=\(result["time"] ?? "nil") dur=\(result["duration"] ?? "nil") playing=\(result["playing"] ?? "nil") msg=\(message ?? "-")")
            if let raw = result["artwork"] as? String, let url = URL(string: raw), url.scheme == "https" { cacheArtwork(url, for: song.id) }
            let path = webView.url?.path ?? ""
            if path.contains("/songDetail/") {
                detailTicks += 1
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
                let settled = Date().timeIntervalSince(loadStartedAt) > 2.0
                if mediaDuration > 0 {
                    duration = mediaDuration
                    let reportedPlaying = result["playing"] as? Bool ?? false
                    playing = reportedPlaying
                    if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                        progress = seekTarget
                    } else {
                        progress = mediaTime
                    }
                    if mediaTime > 0 {
                        loading = false
                        playerStarted = true
                        if message != nil { message = nil }
                    }
                    lastProgress = max(lastProgress, mediaTime)
                    let hardEnd = settled && mediaTime >= mediaDuration - 0.6 && lastProgress >= mediaDuration - 1.5
                    if hardEnd, endHandledFor != song.id, !pausedByUser {
                        endHandledFor = song.id
                        playing = false
                        autoAdvance(local: localPlayer)
                        return
                    }
                    let ended = result["ended"] as? Bool == true
                    let finished = settled && (ended || (mediaTime >= mediaDuration - 0.55 && !reportedPlaying))
                    if finished, endHandledFor != song.id, !pausedByUser {
                        endHandledFor = song.id
                        playing = false
                        autoAdvance(local: localPlayer)
                        return
                    }
                }
                if (result["playable"] as? Bool) == true, playAttempts < 8,
                   mediaTime <= 0, detailTicks == 1 || detailTicks % 3 == 0 {
                    playAttempts += 1
                    requestedPlay = true
                    await armMediaPlayback(webView)
                    let outcome = (try? await webView.evaluateJavaScript(Self.playScript)).map { "\($0 ?? "nil")" } ?? "error"
                    Self.trace("click play \(playAttempts) -> \(outcome)")
                }
                if detailTicks > 60 {
                    loading = false
                    message = tr("平台未开始播放，请展开平台播放页查看提示。", "Playback did not start — open the platform player for details.")
                }
                return
            }
            guard path.hasSuffix("/player") else { return }
            let matches = result["matches"] as? Bool ?? false
            let reportedTime = result["time"] as? Double ?? 0
            let reportedDuration = result["duration"] as? Double ?? 0
            // The platform's own playlist can swap the track before its
            // `ended` event ever fires. The moment the page no longer
            // matches our song, or its length changes, it has stolen the
            // deck: freeze it and reload our real next track.
            let lengthChanged = duration > 1 && reportedDuration > 1 && abs(reportedDuration - duration) > 3
            let nowPlaying = (result["nowPlaying"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let wrongSong = !nowPlaying.isEmpty && nowPlaying != song.title
            // Only a page that has actually started playing can "steal" a
            // track; during the initial load the metadata is still empty and
            // must not be mistaken for a takeover.
            // `matches` alone is unreliable during page/metadata load, so a
            // takeover needs hard evidence: a different length, or a different
            // now-playing title, plus audio that is already running.
            let settled = Date().timeIntervalSince(loadStartedAt) > 2.0
            let stoleTrack = settled && (lengthChanged || wrongSong) && reportedTime > 0.5 && lastProgress > 1
            if stoleTrack {
                Self.trace("platform takeover matches=\(matches) now=\(nowPlaying) len=\(reportedDuration) expected=\(duration)")
                stopPlatformTakeover(webView, local: localPlayer)
                return
            }
            if !playerStarted {
                playerStarted = true
                await armMediaPlayback(webView)
                _ = try await webView.evaluateJavaScript(Self.playScript)
                setVolume(volume)
            }
            let time = result["time"] as? Double ?? 0
            duration = result["duration"] as? Double ?? duration
            playing = result["playing"] as? Bool ?? false
            if Date() < seekLockUntil && abs(time - seekTarget) > 1.5 {
                progress = seekTarget
            } else {
                progress = time
            }
            if time > lastProgress { message = nil; loading = false; idleTicks = 0 }
            else if !playing && progress == 0 { idleTicks += 1 }
            lastProgress = time
            if idleTicks > 30 { message = tr("播放尚未开始。请打开平台播放页查看登录、版权或会员提示。") }
            if let rawLyrics = result["lyrics"] as? [String], !rawLyrics.isEmpty, domLyrics != rawLyrics {
                domLyrics = rawLyrics
            }
            if let lIdx = result["lyricIndex"] as? Int, domLyricIndex != lIdx {
                domLyricIndex = lIdx
            }
            // Cut over just before the platform's own end-of-track hook can
            // swap in its recommended song. Our queue is the only source of
            // truth, so the last fraction of a second is handed to the next
            // real neighbour instead.
            let hardEnd = settled && duration > 2 && time >= duration - 0.6 && lastProgress >= duration - 1.5
            if hardEnd, endHandledFor != song.id, !pausedByUser {
                endHandledFor = song.id
                playing = false
                autoAdvance(local: localPlayer)
                return
            }
            let finished = settled && ((result["ended"] as? Bool == true)
                || (duration > 1 && time >= duration - 0.55 && (result["playing"] as? Bool) != true))
            if finished, endHandledFor != song.id, !pausedByUser {
                endHandledFor = song.id
                playing = false
                autoAdvance(local: localPlayer)
            }
        } catch {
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

    /// A short native arm window: long enough for the page's async play to
    /// start, short enough that the platform's end-of-track auto-advance is
    /// rejected by the JS gate.
    private func armMediaPlayback(_ webView: WKWebView) async {
        _ = try? await webView.evaluateJavaScript("window.__meltAllowPlay = true")
        let view = webView
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            _ = try? await view.evaluateJavaScript("window.__meltAllowPlay = false")
        }
    }

    /// Called when the platform page starts playing a track that is not ours.
    /// It is stopped immediately, then our queue's real successor is loaded.
    /// At most one automatic advance every three seconds. This is the final
    /// guard against a page that is still serving the previous track's media
    /// while the next page loads.
    private func autoAdvance(local: Player?) {
        guard Date().timeIntervalSince(lastAutoAdvanceAt) > 3 else { return }
        lastAutoAdvanceAt = Date()
        playing = false
        if let local, !queue.isEmpty { skip(1, local: local, automatic: true) }
    }

    private func stopPlatformTakeover(_ webView: WKWebView, local: Player?) {
        webView.pauseAllMediaPlayback(completionHandler: nil)
        _ = try? webView.evaluateJavaScript("window.__meltAllowPlay = false; (window.__meltMedia || []).forEach(e => { try { e.pause(); } catch (_) {} })")
        playing = false
        if !pausedByUser { autoAdvance(local: local) }
    }

    private var activePlayScript: String {
        providerID == "netease" ? Self.neteasePlayScript : Self.playScript
    }

    private func sampleNetease(_ webView: WKWebView, _ song: AccountSong) async {
        let generation = selectionID
        do {
            guard let result = try await webView.evaluateJavaScript(snapshotScript(for: song)) as? [String: Any],
                  generation == selectionID else { return }
            let remaining = result["remaining"] as? Double ?? -1
            let reported = result["playing"] as? Bool ?? false
            let mediaDur = result["mediaDuration"] as? Double ?? 0
            let mediaTime = result["mediaTime"] as? Double ?? 0
            let mediaPlaying = result["mediaPlaying"] as? Bool ?? false
            Self.trace("ne tick remaining=\(remaining) mediaTime=\(mediaTime)/\(mediaDur) playing=\(reported || mediaPlaying) attempts=\(playAttempts)")

            if mediaDur > 0 {
                duration = mediaDur
                playing = mediaPlaying || reported
                if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = mediaTime
                }
                loading = false
                if message != nil, progress > 0 { message = nil }
                let finished = mediaTime >= mediaDur - 0.55 && !mediaPlaying
                if finished, endHandledFor != song.id {
                    endHandledFor = song.id
                    playing = false
                    if !pausedByUser, let localPlayer, !queue.isEmpty { skip(1, local: localPlayer, automatic: true) }
                }
                return
            }

            // The official embed plays through a detached media element, so the
            // countdown is the only honest clock if no media hook matched.
            if remaining >= 0 {
                if duration == 0 || remaining > duration { duration = remaining }
                if reported || remaining < duration { playing = true }
                let computed = max(0, duration - remaining)
                if Date() < seekLockUntil && abs(computed - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = computed
                }
                loading = false
                if message != nil, progress > 0 { message = nil }
                if !reported, remaining == duration, playAttempts < 3 {
                    playAttempts += 1
                    _ = try? await webView.evaluateJavaScript(Self.neteasePlayScript)
                }
                let finished = remaining <= 0.5 || (reported == false && progress >= duration - 1 && duration > 2)
                if finished, endHandledFor != song.id {
                    endHandledFor = song.id
                    playing = false
                    if !pausedByUser, let localPlayer, !queue.isEmpty { skip(1, local: localPlayer, automatic: true) }
                }
                return
            }

            detailTicks += 1
            if detailTicks % 5 == 1, playAttempts < 6 {
                playAttempts += 1
                _ = try? await webView.evaluateJavaScript(Self.neteasePlayScript)
            }
            if detailTicks > 25 {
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

    private static let neteasePlayScript = #"""
    (() => {
      const play = document.querySelector('#play, .play-sm, [data-action="play"]');
      if (play) { play.click(); return 'play' }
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
      const body = document.body ? document.body.innerText.replace(/\s+/g, ' ') : '';
      const clock = body.match(/(\d{1,2}):(\d{2})(?!.*\d{1,2}:\d{2})/);
      const remaining = clock ? Number(clock[1]) * 60 + Number(clock[2]) : -1;
      const pauseShown = !!document.querySelector('#pause, .pause-sm');
      const pauseHidden = !!document.querySelector('#pause.f-hide, .pause-sm.f-hide');
      const playing = pauseShown && !pauseHidden;
      const matches = body.indexOf(title) >= 0;
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
      }
      const allMedia = [];
      for (const d of docs) {
        const w = d.defaultView;
        allMedia.push(...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video'));
      }
      const active = allMedia.find(e => Number.isFinite(e.duration) && e.duration > 0 && (!e.paused || e.currentTime > 0))
        || allMedia.find(e => Number.isFinite(e.duration) && e.duration > 0);
      return {
        matches,
        artwork: '',
        remaining,
        playing,
        mediaTime: active ? (active.currentTime || 0) : -1,
        mediaDuration: active ? (active.duration || 0) : 0,
        mediaPlaying: active ? (!active.paused && !active.ended) : false,
        title: body.slice(0, 90)
      };
    })()
    """#
    private static func resumeScript(at time: Double) -> String {
        let target = max(0, time.isFinite ? time : 0)
        return #"""
        (() => {
          const target = \#(target);
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
          }
          let played = false;
          for (const d of docs) {
            const w = d.defaultView;
            const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
            for (const e of all) {
              try {
                if (!e || (!e.currentSrc && !e.src)) continue;
                if (Number.isFinite(e.duration) && e.duration > 0) {
                  const safe = Math.min(target, Math.max(0, e.duration - 0.05));
                  if (Math.abs((e.currentTime || 0) - safe) > 0.12) e.currentTime = safe;
                }
                const p = e.play();
                if (p && p.catch) p.catch(() => {});
                played = true;
              } catch (_) {}
            }
          }
          return played;
        })()
        """#
    }

    private static let playScript = #"""
    (() => {
      const visible = e => e.getClientRects().length > 0;
      const wants = ['开始播放', '播放', '立即播放', '继续播放'];
      const nodes = [...document.querySelectorAll('a,button,div[role="button"],span')]
        .filter(e => visible(e) && wants.includes(e.textContent.trim()));
      const button = nodes.find(e => e.textContent.trim() === '开始播放') || nodes[nodes.length - 1];
      if (button) { button.click(); return 'text:' + button.textContent.trim(); }
      const bar = document.querySelector('.btn_play, .player__btn--play, [class*="btn_play"], [class*="play_btn"], [class*="btn-play"]');
      if (bar) { bar.click(); return 'class'; }
      const docs = [document];
      for (const f of document.querySelectorAll('iframe')) {
        try { if (f.contentDocument) docs.push(f.contentDocument) } catch (_) {}
      }
      let found = 0;
      for (const d of docs) {
        const w = d.defaultView;
        const media = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
        media.forEach(e => { try { const p = e.play(); if (p && p.catch) p.catch(() => {}); found += 1; } catch (_) {} });
      }
      if (found) return 'media';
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
      const media = allMedia.find(e => Number.isFinite(e.duration) && e.duration > 0 && (!e.paused || e.currentTime > 0))
        || allMedia.find(e => Number.isFinite(e.duration) && e.duration > 0);
      // The artwork / match lookup walks the DOM; do it once per page instead
      // of on every tick.
      const cache = window.__meltSnapshot || (window.__meltSnapshot = {});
      const meta = navigator.mediaSession && navigator.mediaSession.metadata;
      const metaTitle = (meta && meta.title) || '';
      if (cache.title !== title || !cache.ready) {
        const square = e => e.naturalWidth >= 300 && Math.abs(e.naturalWidth / e.naturalHeight - 1) < 0.15 && clean(e);
        const img = [...document.images].find(e => e.alt === title && e.naturalWidth >= 200 && clean(e))
          || document.querySelector('a[href*="/albumDetail/"] img')
          || [...document.images].filter(square).sort((a, b) => b.naturalWidth - a.naturalWidth)[0];
        const matches = detail || (metaTitle && metaTitle === title)
          || [...document.querySelectorAll('a')].some(e => e.textContent.trim() === title && /歌曲名/.test(e.parentElement ? e.parentElement.textContent : ''));
        cache.title = title;
        cache.ready = !!img;
        cache.matches = !!matches;
        cache.art = detail
          ? ((img && (img.currentSrc || img.src)) || '')
          : (matches ? ((meta && meta.artwork && meta.artwork[0] && meta.artwork[0].src) || (img && (img.currentSrc || img.src)) || '') : '');
      }
      let playable = false, login = false;
      if (detail) {
        const visible = e => e.getClientRects().length > 0;
        const wants = ['开始播放', '播放', '立即播放', '继续播放'];
        playable = [...document.querySelectorAll('a,button,div[role="button"],span')]
          .some(e => visible(e) && wants.includes(e.textContent.trim()));
        const gate = document.querySelector('.popup, .modal, [class*="login"], [class*="Login"]');
        login = /登录|扫码/.test((gate && gate.textContent) || '');
      }
      let time = 0, duration = 0, playing = false;
      const ended = media ? !!media.ended : false;
      if (media) {
        time = media.currentTime || 0;
        duration = media.duration || 0;
        playing = !media.paused && !ended;
      } else {
        // Fallback only when the page exposes no media element: reading
        // innerText forces a full layout, so it must not run every tick.
        const timers = document.body.innerText.match(/\d{1,3}:\d{2}\s*\/\s*\d{1,3}:\d{2}/g);
        const values = (timers && timers.length ? timers[timers.length - 1] : '0:00/0:00')
          .split('/').map(t => t.trim().split(':').reduce((n, x) => n * 60 + Number(x), 0));
        time = values[0] || 0; duration = values[1] || 0;
        const paused = [...document.querySelectorAll('a,button')].some(e => e.getClientRects().length && e.textContent.trim() === '暂停');
        playing = paused && time > 0;
      }
      const lrcNodes = [...document.querySelectorAll('#qrc_ctn p, .song_info__lyric p, [class*="lyric"] p')];
      if ((!cache.lyrics || !cache.lyrics.length || cache.lyricTitle !== title) && lrcNodes.length) {
        const parsed = lrcNodes.map(n => (n.textContent || '').trim()).filter(t => t && !/^加载歌词/.test(t)).slice(0, 200);
        if (parsed.length > 1) { cache.lyrics = parsed; cache.lyricTitle = title; }
      }
      const lyricIndex = lrcNodes.findIndex(n => /\bon\b|active|current/i.test(n.className || ''));
      const liveMatches = detail || (metaTitle ? metaTitle === title : cache.matches);
      return { matches: liveMatches, nowPlaying: metaTitle, artwork: cache.art, ready: cache.ready, playable, login, time, duration, playing, ended, lyrics: cache.lyrics || [], lyricIndex };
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
