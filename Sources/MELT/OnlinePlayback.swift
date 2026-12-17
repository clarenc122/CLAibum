import AVFoundation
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
        var map = raw.compactMapValues(URL.init(string:))
        // Populate canonical keys so ryqq vs ryqq_v2 and NetEase URL variants always resolve existing covers
        for (k, v) in Array(map) {
            if let canon = OnlinePlayback.canonicalArtworkKey(for: k), map[canon] == nil {
                map[canon] = v
            }
        }
        return map
    }()
    private var artworkPersistTask: Task<Void, Never>?

    static func canonicalArtworkKey(for rawID: String) -> String? {
        if let range = rawID.range(of: #"/songDetail/([A-Za-z0-9]+)"#, options: .regularExpression) {
            let tail = rawID[range].replacingOccurrences(of: "/songDetail/", with: "")
            if !tail.isEmpty { return "qq:\(tail)" }
        }
        if rawID.contains("163.com"), let songID = neteaseSongID(rawID), !songID.isEmpty {
            return "netease:\(songID)"
        }
        return nil
    }

    func artworkURL(for id: String) -> URL? {
        if let direct = artwork[id] { return direct }
        if let canon = Self.canonicalArtworkKey(for: id), let byCanon = artwork[canon] {
            return byCanon
        }
        if id.contains("/n/ryqq_v2/songDetail/") {
            let alt = id.replacingOccurrences(of: "/n/ryqq_v2/songDetail/", with: "/n/ryqq/songDetail/")
            if let found = artwork[alt] { return found }
        } else if id.contains("/n/ryqq/songDetail/") {
            let alt = id.replacingOccurrences(of: "/n/ryqq/songDetail/", with: "/n/ryqq_v2/songDetail/")
            if let found = artwork[alt] { return found }
        }
        return nil
    }

    func cacheArtwork(_ url: URL, for id: String) {
        let canon = Self.canonicalArtworkKey(for: id)
        var changed = false
        if artwork[id] != url {
            artwork[id] = url
            changed = true
        }
        if let canon, artwork[canon] != url {
            artwork[canon] = url
            changed = true
        }
        if changed {
            scheduleArtworkPersist()
        }
    }

    func cacheArtworkBatch(_ map: [String: URL]) {
        guard !map.isEmpty else { return }
        var next = artwork
        var changed = false
        for (id, url) in map {
            if next[id] != url {
                next[id] = url
                changed = true
            }
            if let canon = Self.canonicalArtworkKey(for: id), next[canon] != url {
                next[canon] = url
                changed = true
            }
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
    var onSpectrumUpdate: (([Float]) -> Void)?
    var onLoginRequired: ((String) -> Void)?
    private var loginPromptedForSelection: UUID?
    @Published private(set) var preloadWebView: WKWebView?
    @Published private(set) var warmDeckViews: [WKWebView] = []
    @Published var showSource = false {
        didSet {
            guard showSource != oldValue else { return }
            syncContentBlockerForActiveView()
        }
    }
    @Published var loading = false
    @Published var volume = 0.8
    private var currentFXJSON: String = ""
    private var currentFXConfig: AudioFXConfig = AudioFXConfig()
    private var autoLoudnessEnabled: Bool = true
    private var dspMirrorPlayer: AVPlayer?
    private var dspMirrorEndObserver: NSObjectProtocol?
    private var dspMirrorTask: Task<Void, Never>?
    private var dspMirrorURL: String?
    private var dspMirrorTempFile: URL?
    private var dspMirrorLastAttemptAt: Date = .distantPast
    private var dspMirrorActive = false
    @Published private(set) var dspEngineLabel: String = ""

    private static func logDSP(_ msg: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(msg)\n"
        let path = "/tmp/claibum-dsp.log"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: path),
               let fh = FileHandle(forWritingAtPath: path) {
                fh.seekToEndOfFile()
                fh.write(data)
                fh.closeFile()
            } else {
                try? data.write(to: URL(fileURLWithPath: path))
            }
        }
    }
    var shuffle = false {
        didSet {
            if shuffle != oldValue {
                plannedNextIndex = nil
                plannedNextSongID = nil
                if active && playing { scheduleLookaheadPrewarm() }
            }
        }
    }
    var repeatAll = false
    @Published var domLyrics: [String] = []
    @Published var domLyricIndex: Int = -1
    private(set) var telemetry = PlaybackScheduleTelemetry()
    private var accountID: UUID?
    private var providerID = "qq"
    private var poll: Task<Void, Never>?
    private var warmDecks: [WarmDeckSlot] = []
    private var prewarmTimeouts: [UUID: Task<Void, Never>] = [:]
    private var speculateTask: Task<Void, Never>?
    private var hotSpareReplenishTask: Task<Void, Never>?
    private var skipCoalescer = SkipCoalescer()
    private var pipelineWarmedUp = false
    private var lastAudioStartedAt: Date = .distantPast
    private var plannedNextIndex: Int?
    private var plannedNextSongID: String?
    private var preloadAttempt: UUID?
    private var sourceAccount: MusicAccount?
    private var sampleID: UUID?
    private var pendingNavigation: WKNavigation?
    private var reconnectTask: Task<Void, Never>?
    private var reconnects = 0
    private var resumeOffset: Double?
    private var lastMovingAt = Date()
    private var lastSpectrumAudioAt = Date.distantPast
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
    private var pausedAtTime: Double?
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
            if let accID {
                PlatformSessionKeeper.shared.clear(accountID: accID)
            }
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
        skipCoalescer.cancel()
        speculateTask?.cancel()
        speculateTask = nil
        teardownDSPMirror(unmuteWebView: false)

        let previousWebView = webView as? OnlineWebView
        let previousSong = current
        let previousAccountID = accountID
        let previousProviderID = providerID
        let previousQueuePos = queuePosition
        // Only retain previous deck for NetEase (direct <audio>); for QQ Music always cleanly
        // tear down & unload the previous player WebView to prevent any WebAudio/detached ghost audio.
        let canRetainPrevious = provider == "netease"
            && previousWebView != nil
            && previousSong != nil
            && previousSong?.id != song.id
            && previousAccountID == account.id
            && previousProviderID == provider
            && playerStarted
            && !mutedForWrongSong
            && !needsReload
            && !showSource

        let matchingWarmSlot = takeWarmDeck(songID: song.id, accountID: account.id, providerID: provider)
        let isUnusedView = matchingWarmSlot == nil && sourceAccount == nil && accountID == account.id && webView != nil
        sourceAccount = account
        local.stepUnified = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnects = 0
        resumeOffset = nil
        needsReload = false
        lastMovingAt = Date()
        lastSpectrumAudioAt = .distantPast
        lastAudioStartedAt = .distantPast
        clockHasMoved = false
        providerID = provider
        telemetry.totalPlays += 1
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
        // Reset planned next index if it pointed to the track we are now playing
        if plannedNextSongID == song.id || plannedNextIndex == queuePosition {
            plannedNextIndex = nil
            plannedNextSongID = nil
        }
        current = song
        progress = 0; duration = 0; playing = false; loading = true
        domLyrics = []; domLyricIndex = -1
        message = nil
        pausedByUser = false
        sampleID = nil
        pendingNavigation = nil
        seekLockUntil = .distantPast
        seekTarget = 0
        pausedAtTime = nil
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

        // Park the previous active deck as a silent buffered `.previousRetained` slot
        // (for instant ~50 ms Previous switching), or tear it down cleanly.
        if !isUnusedView, let old = previousWebView {
            if canRetainPrevious, let prevSong = previousSong {
                demoteActiveToPreviousSlot(
                    old,
                    song: prevSong,
                    accountID: account.id,
                    providerID: provider,
                    position: previousQueuePos
                )
            } else {
                teardownWebView(old)
            }
        }

        // Ensure all background warm slots stay strictly silenced & suspended while active plays.
        for slot in warmDecks where slot.stage == .audioBuffered || slot.stage == .blankHotSpare {
            slot.preUnsuspended = false
            slot.webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        }

        // FAST PATH 1: Instant promotion from Warm Deck Pool (`.audioBuffered` ~0-50 ms, or `.pageReady`/`.loading` in-flight).
        if let slot = matchingWarmSlot {
            let readyView = slot.webView
            let wasBuffered = slot.stage == .audioBuffered
            let alreadyUnsuspended = slot.preUnsuspended
            telemetry.lastTier = wasBuffered ? .audioBufferedHit : .warmPageHit
            telemetry.warmHits += 1
            Self.trace("play PROMOTE(\(slot.stage.rawValue), preUnsuspended=\(alreadyUnsuspended)) song=\(song.title) hitRate=\(telemetry.hitRatePercent)%")

            webView = readyView
            accountID = account.id
            navigationCommitted = (slot.stage != .loading) || (readyView.url != nil && readyView.url?.absoluteString != "about:blank")
            mediaSuspended = wasBuffered && !alreadyUnsuspended
            // CRITICAL: Replace the baked-in prewarmMode=true user script with an active-mode
            // user script so any in-flight or subsequent navigation (/songDetail -> /player)
            // never re-arms prewarm silence on the promoted active deck!
            reconfigureUserScript(on: readyView, allowInitialPlay: true, prewarmMode: false)
            syncContentBlockerForActiveView()

            let gen = selectionID
            let token = mediaToken
            let expectedTitleJSON = (try? JSONEncoder().encode(song.title)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
            let vol = volume
            let promoteJS = """
            (() => {
              const apply = (win, doc) => {
                if (!win || !doc) return;
                win.__meltPrewarmMode = false;
                win.__meltToken = '\(token)';
                win.__meltNotified = null;
                win.__meltBuffered = false;
                win.__meltIgniterDone = false;
                win.__meltDetailClickAt = 0;
                win.__meltPlayerClickAt = 0;
                win.__meltNeteaseClickAt = 0;
                win.__meltStarted = false;
                win.__meltAllowPlay = true;
                win.__meltUserPaused = false;
                win.__meltExpectedTitle = \(expectedTitleJSON);
                win.__meltHold = false;
                for (const ctx of (win.__meltAudioContexts || [])) {
                  try { ctx.resume?.().catch(() => {}); } catch (_) {}
                }
              };
              apply(window, document);
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentWindow && f.contentDocument) apply(f.contentWindow, f.contentDocument); } catch (_) {}
              }
              const docs = [document];
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
              }
              const allMedia = docs.flatMap(d => [...(d.defaultView?.__meltMedia || []), ...d.querySelectorAll('audio')]);
              const audio = window.__meltPrimary?.(allMedia);
              if (audio && (audio.currentSrc || audio.src)) {
                for (const other of allMedia) {
                  if (other && other !== audio) {
                    try { other.muted = true; other.volume = 0; other.pause(); } catch (_) {}
                  }
                }
                try {
                  audio.muted = false;
                  audio.volume = \(vol);
                  if (audio.currentTime > 0.25 || audio.ended) audio.currentTime = 0;
                  window.__meltPlayingAudio = audio;
                  const p = audio.play();
                  if (p && p.catch) p.catch(() => {});
                  return 'direct-audio';
                } catch (_) {}
              }
              if (location.hostname.includes('y.qq.com') && location.pathname.includes('/songDetail/')) {
                const visible = e => e && !e.disabled && e.getClientRects && e.getClientRects().length > 0 &&
                  !e.closest('aside,[class*="recommend"],.mod_other,.songlist__item,[class*="playlist__item"]');
                const green = [...document.querySelectorAll('.mod_btn_green, [class*="btn_green"]')].find(visible);
                if (green) {
                  window.__meltDetailClickAt = Date.now();
                  green.click();
                  return 'detail-clicked';
                }
              }
              if (typeof window.__meltKickIgniter === 'function') {
                window.__meltKickIgniter();
              }
              return 'kicked';
            })()
            """
            if (wasBuffered && alreadyUnsuspended && provider == "netease") || (provider == "qq" && !self.mediaSuspended) {
                // Direct zero-hop promotion: NetEase buffered audio OR QQ /songDetail warm deck (never suspended).
                self.mediaSuspended = false
                readyView.evaluateJavaScript(promoteJS) { [weak self, weak readyView] result, _ in
                    Task { @MainActor in
                        guard let self, let readyView, readyView === self.webView,
                              self.selectionID == gen, !self.pausedByUser else { return }
                        let outcome = result as? String ?? "kicked"
                        Self.trace("promoteJS(fast) outcome=\(outcome) url=\(readyView.url?.absoluteString ?? "-")")
                        self.startPolling()
                        if outcome != "direct-audio" && outcome != "detail-clicked" {
                            await self.requestStart(in: readyView)
                            guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                        }
                        await self.sample()
                        self.replenishHotSpareSoon(for: account.id, providerID: provider)
                    }
                }
                return
            }
            Task { @MainActor [weak self, weak readyView] in
                guard let self, let readyView, readyView === self.webView,
                      self.selectionID == gen, !self.pausedByUser else { return }
                self.mediaSuspended = false
                await self.ensureMediaUnsuspended(readyView)
                guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                let outcome = (try? await readyView.evaluateJavaScript(promoteJS)) as? String ?? "kicked"
                Self.trace("promoteJS outcome=\(outcome) url=\(readyView.url?.absoluteString ?? "-")")
                guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                self.startPolling()
                if outcome != "direct-audio" && outcome != "detail-clicked" {
                    await self.requestStart(in: readyView)
                    guard readyView === self.webView, self.selectionID == gen, !self.pausedByUser else { return }
                }
                await self.sample()
                self.replenishHotSpareSoon(for: account.id, providerID: provider)
            }
            return
        }

        // FAST PATH 2: Cold miss — grab a pre-spawned Hot-Spare Blank WebView (0 ms process spawn).
        let activeView: OnlineWebView
        if isUnusedView, let existing = webView as? OnlineWebView {
            activeView = existing
            telemetry.lastTier = .hotSpareCold
        } else if let spare = takeHotSpare(for: account.id) {
            activeView = spare.webView
            webView = activeView
            telemetry.lastTier = .hotSpareCold
        } else {
            activeView = makeWebView(for: account.id, allowInitialPlay: true, prewarmMode: false)
            webView = activeView
            telemetry.lastTier = .fullCold
        }
        Self.trace("play COLD(\(telemetry.lastTier.rawValue)) song=\(song.title) url=\(song.url) hitRate=\(telemetry.hitRatePercent)%")

        accountID = account.id
        mediaSuspended = false
        syncContentBlockerForActiveView()
        let playGen = selectionID
        let startNavigation: @MainActor () -> Void = { [weak self, weak activeView] in
            guard let self, let activeView, activeView === self.webView, self.selectionID == playGen else { return }
            if PlatformSessionKeeper.shared.isRestored(accountID: account.id) {
                self.pendingNavigation = self.loadPage(activeView, URLRequest(url: url))
                self.startPolling()
                self.replenishHotSpareSoon(for: account.id, providerID: provider)
            } else {
                Task { @MainActor [weak self, weak activeView] in
                    guard let self, let activeView, activeView === self.webView, self.selectionID == playGen else { return }
                    await PlatformSessionKeeper.shared.restore(into: activeView.configuration.websiteDataStore, accountID: account.id)
                    guard activeView === self.webView, self.selectionID == playGen else { return }
                    self.pendingNavigation = self.loadPage(activeView, URLRequest(url: url))
                    self.startPolling()
                    self.replenishHotSpareSoon(for: account.id, providerID: provider)
                }
            }
        }
        skipCoalescer.scheduleColdNavigation(action: startNavigation)
    }

    /// Eagerly warms up the entire online playback pipeline right at app launch:
    /// 1. Compiles native WKContentRuleList (C++ ad/tracker/font/image blocker).
    /// 2. Pre-connects DNS + TLS sockets to QQ Music & NetEase hosts.
    /// 3. Pre-restores signed-in cookies so first play fires synchronously (0 ms async wait).
    /// 4. Spawns a Hot-Spare blank WKWebView and speculatively buffers the first favorite song.
    func warmUpPipeline() {
        guard !pipelineWarmedUp else { return }
        pipelineWarmedUp = true
        PlaybackNetworkPrewarmer.preconnect()
        Task { @MainActor [weak self] in
            guard let self else { return }
            async let rulesTask: Void = { _ = await PlaybackContentBlocker.shared.prepare() }()
            async let cookiesTask: Void = PlatformSessionKeeper.shared.prewarmRestoresForConnectedAccounts()
            _ = await (rulesTask, cookiesTask)
            self.syncContentBlockerForActiveView()
            self.speculateFirstIfIdle()
        }
    }

    /// Speculatively warms the first favorite song if playback hasn't started yet
    /// (called after launch warmup and after async QQ Music library refresh).
    func speculateFirstIfIdle() {
        guard let primary = MusicAccounts.shared.accounts.first(where: {
            ($0.providerID == "qq" || $0.providerID == "netease") && !$0.importedSongs.isEmpty
        }) else { return }
        if !active, let firstSong = primary.importedSongs.first {
            speculate(firstSong, account: primary, queue: primary.importedSongs, position: 0, immediate: true)
            replenishHotSpareSoon(for: primary.id, providerID: primary.providerID)
        } else {
            warmUpIfNeeded(for: primary)
        }
    }

    /// Pre-creates a single Hot-Spare WKWebView before the user clicks a track
    /// so cold jumps skip WebKit process startup (~1.5-2.5s) without competing WebViews.
    func warmUpIfNeeded(for account: MusicAccount) {
        guard account.providerID == "qq" || account.providerID == "netease" else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await PlaybackContentBlocker.shared.prepare()
            await PlatformSessionKeeper.shared.restore(
                into: WKWebsiteDataStore(forIdentifier: account.id),
                accountID: account.id
            )
            self.ensureHotSpare(for: account.id, providerID: account.providerID)
        }
    }

    /// Speculatively prewarms a song the user is hovering/focusing on (e.g., CoverFlow or 3D Vinyl Room).
    /// Debounced by 180 ms by default so fast scrolling never wastes bandwidth.
    func speculate(_ song: AccountSong, account: MusicAccount, queue: [AccountSong]? = nil, position: Int? = nil, immediate: Bool = false) {
        let provider = account.providerID
        guard provider == "qq" || provider == "netease" else { return }
        guard current?.id != song.id || !active else { return }
        guard !showSource else { return }
        guard !warmDecks.contains(where: { $0.songID == song.id && $0.accountID == account.id && $0.providerID == provider }) else { return }
        guard let url = playbackURL(for: song, provider: provider),
              url.scheme == "https", ["music.163.com", "y.qq.com"].contains(url.host) else { return }

        speculateTask?.cancel()
        speculateTask = Task { @MainActor [weak self] in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(180))
            }
            guard !Task.isCancelled, let self, !self.showSource else { return }
            guard self.current?.id != song.id || !self.active else { return }
            guard !self.warmDecks.contains(where: { $0.songID == song.id && $0.accountID == account.id && $0.providerID == provider }) else { return }
            self.launchWarmDeck(
                song: song,
                url: url,
                accountID: account.id,
                providerID: provider,
                role: .speculativeFocus,
                position: position
            )
        }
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

    private func makeWebView(for accountID: UUID, allowInitialPlay: Bool = true, prewarmMode: Bool = false) -> OnlineWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: accountID)
        // Playback is initiated only by a native play/skip gesture.
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Allow QQ Music /songDetail -> window.open('/player') to route into our createWebViewWith delegate.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        if !showSource {
            PlaybackContentBlocker.shared.attach(to: configuration.userContentController)
        }
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: Self.makeMediaHookScript(allowInitialPlay: allowInitialPlay, prewarmMode: prewarmMode),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
        )
        configuration.userContentController.add(self, name: "meltMediaEnded")
        configuration.userContentController.add(self, name: "meltMediaStarted")
        configuration.userContentController.add(self, name: "meltMediaClock")
        configuration.userContentController.add(self, name: "meltMediaBuffered")
        configuration.userContentController.add(self, name: "meltAudioSpectrum")
        let view = OnlineWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 600), configuration: configuration)
        view.navigationDelegate = self; view.uiDelegate = self
        return view
    }

    private func reconfigureUserScript(on view: WKWebView, allowInitialPlay: Bool, prewarmMode: Bool) {
        let ucc = view.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(
            WKUserScript(
                source: Self.makeMediaHookScript(allowInitialPlay: allowInitialPlay, prewarmMode: prewarmMode),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
        )
    }

    private static func makeMediaHookScript(allowInitialPlay: Bool, prewarmMode: Bool) -> String {
        let initialAllow = allowInitialPlay ? "true" : "false"
        let initialUserPaused = (allowInitialPlay || prewarmMode) ? "false" : "true"
        let initialPrewarm = prewarmMode ? "true" : "false"
        return """
        (() => {
          if (window.__meltMediaHooked) return;
          window.__meltMediaHooked = true;
          window.__meltTabStorage = true;
          if (typeof window.__meltPrewarmMode === 'undefined') { window.__meltPrewarmMode = \(initialPrewarm); }
          if (typeof window.__meltAllowPlay === 'undefined') { window.__meltAllowPlay = \(initialAllow); }
          if (typeof window.__meltUserPaused === 'undefined') { window.__meltUserPaused = \(initialUserPaused); }
        """ + #"""
          // Preserve platform localStorage (which holds QQ Music login/token state!)
          // and only clear stale player queue keys in sessionStorage so tracks never collide.
          if (location.hostname === 'y.qq.com' && /\/(songDetail\/|player(?:\/|$))/.test(location.pathname)) {
            try {
              window.sessionStorage.removeItem('y_player_list');
              window.sessionStorage.removeItem('player_list');
            } catch (_) {}
          }
          // Route QQ Music's two-step window.open("", "QQMusicPlayer") -> window.open("/n/ryqq_v2/player", "QQMusicPlayer")
          // cleanly in-place inside the active playback deck (while leaving OAuth login popups untouched).
          if (location.hostname.includes('y.qq.com') && !window.__meltOpenWrapped) {
            const origOpen = window.open;
            window.open = function(url, target, features) {
              const u = typeof url === 'string' ? url.trim() : '';
              const t = typeof target === 'string' ? target : '';
              const isOAuth = /weixin|ptlogin|graph\.qq|ssl\.ptlogin|connect\.qq|oauth/i.test(u);
              const isQQPlayer = !isOAuth && (
                t === 'QQMusicPlayer' ||
                /\/player(?:[/?#]|$)/.test(u) ||
                (u === '' && location.pathname.includes('/songDetail/'))
              );
              if (isQQPlayer) {
                if (u && u !== 'about:blank') {
                  try { window.location.href = u; } catch (_) {}
                }
                let stubHref = (u && u !== 'about:blank') ? u : 'about:blank';
                return {
                  closed: false,
                  focus() {},
                  close() {},
                  postMessage() {},
                  location: {
                    get href() { return stubHref; },
                    set href(v) { if (v && v !== 'about:blank') { stubHref = v; window.location.href = v; } },
                    replace(v) { if (v && v !== 'about:blank') { stubHref = v; window.location.replace(v); } },
                    assign(v) { if (v && v !== 'about:blank') { stubHref = v; window.location.assign(v); } },
                  }
                };
              }
              return origOpen ? origOpen.apply(this, arguments) : null;
            };
            window.__meltOpenWrapped = true;
          }
          const list = (window.__meltMedia = []);
          // Same-origin frames share the active element. An old paused element,
          // a background video, or a second player must never end our song.
          const owner = (() => { try { return top.document ? top : window; } catch (_) { return window; } })();
          const isPrewarming = () => !!(window.__meltPrewarmMode || owner.__meltPrewarmMode);
          window.__meltPrimary = (elements) => {
            const audio = elements.filter(e => e && e.tagName === 'AUDIO');
            const active = owner.__meltPlayingAudio;
            if (active && !active.paused && !active.ended) return active;
            if (active && audio.includes(active) && !audio.some(e => !e.paused && !e.ended)) return active;
            return audio.find(e => !e.paused && !e.ended)
              || audio.find(e => e.readyState >= 1 && !e.ended)
              || audio.find(e => e.currentSrc || e.src);
          };
          const enforcePrewarmSilence = el => {
            if (!el || el.tagName !== 'AUDIO') return;
            if (!isPrewarming()) return;
            try {
              if (!el.muted) el.muted = true;
              if (el.volume !== 0) el.volume = 0;
              if (el.preload !== 'auto') el.preload = 'auto';
            } catch (_) {}
          };
          const markPrewarmBuffered = el => {
            if (!isPrewarming() || !el || el.tagName !== 'AUDIO') return;
            enforcePrewarmSilence(el);
            if (el.readyState < 2 && el.currentTime <= 0) return;
            try {
              el.pause();
              if (el.currentTime > 0.05) el.currentTime = 0;
            } catch (_) {}
            owner.__meltPlayingAudio = el;
            owner.__meltBuffered = true;
            owner.__meltIgniterDone = true;
            if (!owner.__meltBufferedNotified) {
              owner.__meltBufferedNotified = true;
              try {
                window.webkit.messageHandlers.meltMediaBuffered.postMessage({
                  duration: Number.isFinite(el.duration) ? el.duration : 0,
                  readyState: el.readyState || 0,
                  src: el.currentSrc || el.src || ''
                });
              } catch (_) {}
            }
          };
          const silenceOtherAudios = (keep) => {
            const docs = [document];
            for (const f of document.querySelectorAll('iframe')) {
              try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
            }
            for (const d of docs) {
              const w = d.defaultView;
              const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio')];
              for (const other of all) {
                if (!other || other === keep || other.tagName !== 'AUDIO') continue;
                try {
                  if (!other.paused) other.pause();
                  other.muted = true;
                } catch (_) {}
              }
            }
          };
          const rejectPlayback = el => {
            if (isPrewarming()) {
              enforcePrewarmSilence(el);
              return true;
            }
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
            if (isPrewarming()) {
              enforcePrewarmSilence(el);
              try { el.pause(); } catch (_) {}
              markPrewarmBuffered(el);
              return;
            }
            if (rejectPlayback(el)) { el.muted = true; el.pause(); return; }
            if (el.tagName !== 'AUDIO' || window.__meltUserPaused || owner.__meltUserPaused) return;
            const previous = owner.__meltPlayingAudio;
            if (!previous || previous.paused || previous.ended) owner.__meltPlayingAudio = el;
            silenceOtherAudios(owner.__meltPlayingAudio);
            owner.__meltStarted = true;
            if (owner.__meltPlayingAudio === el && owner.__meltToken && owner.__meltNotified !== owner.__meltToken) {
              owner.__meltNotified = owner.__meltToken;
              try { window.webkit.messageHandlers.meltMediaStarted.postMessage(owner.__meltToken); } catch (_) {}
            }
            try { owner.__meltSyncElementFX?.(el); } catch (_) {}
          };
          const reg = (el) => {
            try {
              if (!el || typeof el !== 'object') return el;
              if (!list.includes(el)) {
                list.push(el);
                if (list.length > 16) list.shift();
                enforcePrewarmSilence(el);
                try {
                  el.addEventListener('volumechange', () => {
                    if (isPrewarming()) enforcePrewarmSilence(el);
                  });
                  el.addEventListener('loadeddata', () => {
                    if (isPrewarming()) markPrewarmBuffered(el);
                  });
                  el.addEventListener('canplay', () => {
                    if (isPrewarming()) markPrewarmBuffered(el);
                  });
                  el.addEventListener('timeupdate', () => {
                    if (isPrewarming()) {
                      markPrewarmBuffered(el);
                      return;
                    }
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
                    if (isPrewarming()) {
                      enforcePrewarmSilence(el);
                      if (owner.__meltBuffered) { try { el.pause(); } catch (_) {} }
                      return;
                    }
                    if (rejectPlayback(el)) {
                      try { el.pause(); } catch (_) {}
                    }
                  });
                  el.addEventListener('playing', () => notePlaying(el));
                  el.addEventListener('pause', () => {
                    try { owner.__meltUpdateOverlayCrackle?.(); } catch (_) {}
                  });
                  el.addEventListener('ended', () => {
                    if (isPrewarming() || owner.__meltHold || owner.__meltPlayingAudio !== el || !el.ended || el.seeking ||
                        owner.__meltUserPaused || !owner.__meltAllowPlay || !owner.__meltToken) return;
                    const dur = el.duration, cur = el.currentTime;
                    const minEnd = Math.max(0, Math.min(dur - 2.5, dur * 0.96));
                    if (!Number.isFinite(dur) || dur <= 0 || !Number.isFinite(cur) || cur < minEnd) return;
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
            if (isPrewarming()) {
              enforcePrewarmSilence(this);
              if (this.tagName === 'AUDIO' && !owner.__meltBuffered) {
                if (this.readyState >= 2) {
                  markPrewarmBuffered(this);
                } else if ((this.currentSrc || this.src) && this.readyState < 1 && !this.__meltPreloadTriggered) {
                  this.__meltPreloadTriggered = true;
                  try { this.load(); } catch (_) {}
                }
              }
              try { this.pause(); } catch (_) {}
              return Promise.resolve();
            }
            if (rejectPlayback(this)) {
              try { this.muted = true; this.pause(); } catch (_) {}
              return Promise.resolve();
            }
            if (this.tagName === 'AUDIO') {
              silenceOtherAudios(this);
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
          // Track Web Audio API contexts so pause/resume/teardown AND 8D/9D Harman DSP control WebAudio streams too.
          const audioContexts = (window.__meltAudioContexts = []);
          const wrapAudioCtx = (key) => {
            const Orig = window[key];
            if (typeof Orig !== 'function' || Orig.__meltWrapped) return;
            const Wrapped = function(...args) {
              const ctx = new Orig(...args);
              try {
                audioContexts.push(ctx);
                if (audioContexts.length > 8) audioContexts.shift();
                if (window.__meltUserPaused || owner.__meltUserPaused || isPrewarming()) {
                  ctx.suspend?.().catch(() => {});
                }
                if (!window.__meltInternalCtxCreating && typeof owner.__meltInstallCtxRack === 'function') {
                  owner.__meltInstallCtxRack(ctx);
                }
              } catch (_) {}
              return ctx;
            };
            Wrapped.prototype = Orig.prototype;
            Wrapped.__meltWrapped = true;
            try { window[key] = Wrapped; } catch (_) {}
          };
          wrapAudioCtx('AudioContext');
          wrapAudioCtx('webkitAudioContext');

          // Intercept AudioNode.prototype.connect so any platform AudioContext playing directly to
          // ctx.destination automatically passes through our Harman + 8D/9D + Reverb DSP rack!
          if (!AudioNode.prototype.__meltConnectWrapped) {
            const origConnect = AudioNode.prototype.connect;
            AudioNode.prototype.connect = function(dest, ...rest) {
              try {
                if (dest && this.context && dest === this.context.destination && !this.__meltBypassRack) {
                  const rack = this.context.__meltMasterRack;
                  if (rack && rack.input && this !== rack.output && this !== rack.activeComp && this !== rack.bypassComp) {
                    return origConnect.call(this, rack.input, ...rest);
                  }
                }
              } catch (_) {}
              return origConnect.call(this, dest, ...rest);
            };
            AudioNode.prototype.__meltConnectWrapped = true;
          }

          // Track & rate-control AudioBufferSourceNodes (makes Slowed 0.85x & Nightcore 1.18x work on QQ Music AudioContext!)
          const BaseCtx = window.BaseAudioContext || window.AudioContext;
          if (BaseCtx && BaseCtx.prototype && !BaseCtx.prototype.__meltBufSrcWrapped) {
            const origCreateBufSrc = BaseCtx.prototype.createBufferSource;
            BaseCtx.prototype.createBufferSource = function(...args) {
              const src = origCreateBufSrc.apply(this, args);
              try {
                if (!window.__meltCreatingCrackle && !owner.__meltCreatingCrackle) {
                  if (!this.__meltLiveSources) this.__meltLiveSources = new Set();
                  this.__meltLiveSources.add(src);
                  const rate = Math.max(0.65, Math.min(1.35, Number(owner.__meltFXConfig?.playbackRate) || 1.0));
                  try { src.playbackRate.value = rate; } catch (_) {}
                  src.addEventListener?.('ended', () => {
                    try { this.__meltLiveSources?.delete(src); } catch (_) {}
                  }, { once: true });
                }
              } catch (_) {}
              return src;
            };
            BaseCtx.prototype.__meltBufSrcWrapped = true;
          }

          // Real-Time Harman Kardon, 8D/9D Immersion, EQ & Loudness WebAudio Engine
          if (window === owner) {
            const FX_FREQS = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
            owner.__meltAllRacks = owner.__meltAllRacks || [];
            owner.__meltFXConfig = owner.__meltFXConfig || {
              atmospherePreset: 'off',
              surroundMode: 'off',
              orbitSpeed: 0.9,
              orbitRadius: 0.9,
              elevationDepth: 0.85,
              manualAngleDeg: 0,
              manualElevation: 0,
              playbackRate: 1.0,
              preservePitch: true,
              reverbMix: 0,
              reverbRoom: 'hall',
              vinylCrackle: 0,
              bassPunch: 0,
              stereoWidth: 0,
              harmanTone: false,
              autoLoudness: true,
              eqBands: [0,0,0,0,0,0,0,0,0,0],
              spatialDistance: 0.42,
              roomSize: 0.55,
              wallReflection: 0.50,
              earlyReflection: 0.35
            };

            const buildImpulse = (ctx, room, roomSize = 0.55, wallRefl = 0.50) => {
              const sr = ctx.sampleRate || 44100;
              const specs = {
                studio:      { sec: 0.65, decay: 4.2, bright: 0.28 },
                smallRoom:   { sec: 1.05, decay: 3.4, bright: 0.42 },
                hall:        { sec: 2.2,  decay: 3.1, bright: 0.48 },
                opera:       { sec: 2.7,  decay: 2.8, bright: 0.52 },
                stadium:     { sec: 3.5,  decay: 2.2, bright: 0.58 },
                cinema:      { sec: 1.45, decay: 3.3, bright: 0.36 },
                underground: { sec: 2.4,  decay: 2.3, bright: 0.68 },
                plaza:       { sec: 1.9,  decay: 2.9, bright: 0.60 },
                bathroom:    { sec: 1.2,  decay: 2.4, bright: 0.72 },
                vinyl:       { sec: 0.85, decay: 3.8, bright: 0.30 },
                cosmos:      { sec: 2.8,  decay: 2.6, bright: 0.56 }
              };
              const sp = specs[room] || specs.hall;
              const sizeScale = 0.55 + Math.max(0.15, Math.min(1, Number(roomSize) || 0.55)) * 0.95;
              const effSec = Math.max(0.42, Math.min(4.0, sp.sec * sizeScale));
              const effBright = Math.max(0.15, Math.min(0.85, sp.bright * 0.5 + (0.18 + Math.max(0, Math.min(1, Number(wallRefl) || 0.5)) * 0.62) * 0.5));
              const len = Math.max(1024, Math.floor(sr * effSec));
              const buf = ctx.createBuffer(2, len, sr);
              // Smooth velvet diffused stereo hall (zero metallic comb spikes, zero harshness)
              const preDelay = Math.floor((0.012 + Math.max(0.15, Math.min(1, Number(roomSize) || 0.55)) * 0.026) * sr);
              for (let ch = 0; ch < 2; ch++) {
                const data = buf.getChannelData(ch);
                let lp1 = 0, lp2 = 0;
                for (let i = preDelay; i < len; i++) {
                  const t = (i - preDelay) / Math.max(1, len - preDelay);
                  // Soft fade-in over 35ms prevents harsh slap/comb; silky exponential tail
                  const fadeIn = Math.min(1, (i - preDelay) / (0.032 * sr));
                  const env = fadeIn * Math.pow(1 - t, sp.decay);
                  const w = (Math.random() * 2 - 1);
                  lp1 += effBright * (w - lp1);
                  lp2 += (effBright * 0.65) * (lp1 - lp2);
                  data[i] = lp2 * env * 0.42;
                }
              }
              return buf;
            };

            const createRackOnContext = (ctx) => {
              const input = ctx.createGain();
              // Upmix mono before the mid/side splitter so both ears get a source.
              input.channelCountMode = 'explicit';
              input.channelCount = 2;
              // Clean headroom trim so stacked EQ + Harman + 360° NEVER clips or pumps
              const headroom = ctx.createGain();
              headroom.gain.value = 0.82;
              input.connect(headroom);

              const eqNodes = FX_FREQS.map(f => {
                const bq = ctx.createBiquadFilter();
                bq.type = 'peaking';
                bq.frequency.value = f;
                bq.Q.value = 1.25;
                bq.gain.value = 0;
                return bq;
              });

              // Burmester / Harman Reference Mastering Contour (silky, tight, zero mud, zero harshness)
              const subShelf = ctx.createBiquadFilter();
              subShelf.type = 'lowshelf';
              subShelf.frequency.value = 58;
              subShelf.gain.value = 0;

              const punchPeak = ctx.createBiquadFilter();
              punchPeak.type = 'peaking';
              punchPeak.frequency.value = 92;
              punchPeak.Q.value = 0.95;
              punchPeak.gain.value = 0;

              const mudCut = ctx.createBiquadFilter();
              mudCut.type = 'peaking';
              mudCut.frequency.value = 260;
              mudCut.Q.value = 1.0;
              mudCut.gain.value = 0;

              const presence = ctx.createBiquadFilter();
              presence.type = 'peaking';
              presence.frequency.value = 2800;
              presence.Q.value = 0.9;
              presence.gain.value = 0;

              const crystalAir = ctx.createBiquadFilter();
              crystalAir.type = 'highshelf';
              crystalAir.frequency.value = 11000;
              crystalAir.gain.value = 0;

              let preChain = headroom;
              for (const bq of eqNodes) { preChain.connect(bq); preChain = bq; }
              preChain.connect(subShelf); subShelf.connect(punchPeak); punchPeak.connect(mudCut);
              mudCut.connect(presence); presence.connect(crystalAir);

              // === SILKY LOGIC-7 MID-SIDE PANORAMIC WIDENER (phase-coherent, zero hollowness) ===
              const msSplitter = ctx.createChannelSplitter(2);
              const msMerger = ctx.createChannelMerger(2);
              const mSum = ctx.createGain(); mSum.gain.value = 0.5;
              const sDiffL = ctx.createGain(); sDiffL.gain.value = 0.5;
              const sDiffR = ctx.createGain(); sDiffR.gain.value = -0.5;
              const sideBoost = ctx.createGain(); sideBoost.gain.value = 1.0;
              const sideInv = ctx.createGain(); sideInv.gain.value = -1.0;
              const msOut = ctx.createGain();
              crystalAir.connect(msSplitter);
              msSplitter.connect(mSum, 0); msSplitter.connect(mSum, 1);
              msSplitter.connect(sDiffL, 0); msSplitter.connect(sDiffR, 1);
              sDiffL.connect(sideBoost); sDiffR.connect(sideBoost);
              sideBoost.connect(sideInv);
              mSum.connect(msMerger, 0, 0); sideBoost.connect(msMerger, 0, 0);
              mSum.connect(msMerger, 0, 1); sideInv.connect(msMerger, 0, 1);
              msMerger.connect(msOut);

              // === PHASE-COHERENT DIRECT STAGE + NATURAL CROSSFEED (NEVER empties one ear!) ===
              // Direct foundation keeps vocals & bass rich, solid, and effortless
              const directAnchorGain = ctx.createGain();
              directAnchorGain.gain.value = 1.0;

              // Gentle HRTF stage panner (SINGLE panner — never double-stacked with StereoPanner!)
              const rearLpf = ctx.createBiquadFilter();
              rearLpf.type = 'lowpass'; rearLpf.frequency.value = 20000; rearLpf.Q.value = 0.6;
              const elevShelf = ctx.createBiquadFilter();
              elevShelf.type = 'highshelf'; elevShelf.frequency.value = 9500; elevShelf.gain.value = 0;

              const panner = ctx.createPanner();
              panner.panningModel = 'HRTF';
              panner.distanceModel = 'inverse';
              panner.refDistance = 1.2;
              panner.maxDistance = 10;
              panner.rolloffFactor = 0.35;
              panner.positionX.value = 0; panner.positionY.value = 0; panner.positionZ.value = -1.2;
              const pannerGain = ctx.createGain();
              pannerGain.gain.value = 0.0;

              msOut.connect(directAnchorGain);
              msOut.connect(rearLpf); rearLpf.connect(elevShelf); elevShelf.connect(panner); panner.connect(pannerGain);

              // === 360° VELVET CONCERT DOME HALO (Cleanly diffused enveloping sky/rear ambience) ===
              // High-passed at 240Hz so bass punch stays crystal-tight while silky ambience wraps 360° around & above!
              const revSendHP = ctx.createBiquadFilter();
              revSendHP.type = 'highpass'; revSendHP.frequency.value = 240; revSendHP.Q.value = 0.7;
              const revSendLP = ctx.createBiquadFilter();
              revSendLP.type = 'lowpass'; revSendLP.frequency.value = 11500; revSendLP.Q.value = 0.7;
              const convolver = ctx.createConvolver();
              convolver.buffer = buildImpulse(ctx, 'cosmos');

              // Slow-breathing 3D Dome HRTF Panner on the diffused hall halo (wraps softly overhead & behind!)
              const domePanner = ctx.createPanner();
              domePanner.panningModel = 'HRTF';
              domePanner.distanceModel = 'inverse';
              domePanner.refDistance = 1.5;
              domePanner.maxDistance = 12;
              domePanner.rolloffFactor = 0.25;
              domePanner.positionX.value = 0; domePanner.positionY.value = 1.8; domePanner.positionZ.value = -0.8;

              const wetDirectGain = ctx.createGain(); wetDirectGain.gain.value = 0.0;
              const wetDomeGain = ctx.createGain(); wetDomeGain.gain.value = 0.0;

              // Stereo early wall reflections for Spatial Studio
              const erDelayL = ctx.createDelay(0.12); erDelayL.delayTime.value = 0.016;
              const erDelayR = ctx.createDelay(0.12); erDelayR.delayTime.value = 0.022;
              const erWallLpf = ctx.createBiquadFilter(); erWallLpf.type = 'lowpass'; erWallLpf.frequency.value = 6200;
              const erMerger = ctx.createChannelMerger(2);
              const erGain = ctx.createGain(); erGain.gain.value = 0.0;
              msOut.connect(erWallLpf);
              erWallLpf.connect(erDelayL);
              erWallLpf.connect(erDelayR);
              erDelayL.connect(erMerger, 0, 0);
              erDelayR.connect(erMerger, 0, 1);
              erMerger.connect(erGain);

              msOut.connect(revSendHP); revSendHP.connect(revSendLP); revSendLP.connect(convolver);
              convolver.connect(wetDirectGain);
              convolver.connect(domePanner); domePanner.connect(wetDomeGain);

              // Transparent Reference Mastering Bus (gentle 18ms attack keeps bass impact effortless & clean)
              const stageSum = ctx.createGain();
              directAnchorGain.connect(stageSum);
              // Apply an extra far-ear shadow only to the moving signal.
              // Independent gains retain the HRTF timing and leave the bass centered.
              const ears = ctx.createChannelSplitter(2);
              const earSum = ctx.createChannelMerger(2);
              const earL = ctx.createGain();
              const earR = ctx.createGain();
              pannerGain.connect(ears);
              ears.connect(earL, 0); ears.connect(earR, 1);
              earL.connect(earSum, 0, 0); earR.connect(earSum, 0, 1);
              earSum.connect(stageSum);

              // Pulse Infinity splits out the low band before the moving HRTF stage.
              // Both sends are silent for all other modes.
              const pulseLow = ctx.createBiquadFilter();
              pulseLow.type = 'lowpass'; pulseLow.frequency.value = 140; pulseLow.Q.value = -6;
              const lowSubtract = ctx.createGain();
              const pulseCenter = ctx.createGain();
              lowSubtract.gain.value = pulseCenter.gain.value = 0;
              pulseCenter.channelCount = 1;
              pulseCenter.channelCountMode = 'explicit';
              msOut.connect(pulseLow);
              pulseLow.connect(lowSubtract); lowSubtract.connect(rearLpf);
              pulseLow.connect(pulseCenter); pulseCenter.connect(stageSum);
              wetDirectGain.connect(stageSum);
              wetDomeGain.connect(stageSum);
              erGain.connect(stageSum);

              const comp = ctx.createDynamicsCompressor();
              comp.threshold.value = -10;
              comp.knee.value = 18;
              comp.ratio.value = 2.0;
              comp.attack.value = 0.018;
              comp.release.value = 0.24;

              // Real-time 32-band perceptual FFT telemetry analyser attached to final stage bus
              const analyser = ctx.createAnalyser();
              analyser.fftSize = 256;
              analyser.smoothingTimeConstant = 0.66;
              analyser.minDecibels = -86;
              analyser.maxDecibels = -12;
              stageSum.connect(analyser);
              const freqBuf = new Uint8Array(analyser.frequencyBinCount);

              const activeComp = ctx.createGain();
              const bypassComp = ctx.createGain();
              activeComp.__meltBypassRack = true;
              bypassComp.__meltBypassRack = true;
              stageSum.connect(comp);
              comp.connect(activeComp);
              stageSum.connect(bypassComp);
              activeComp.connect(ctx.destination);
              bypassComp.connect(ctx.destination);

              const rack = {
                ctx, input, headroom, eqNodes, subShelf, punchPeak, mudCut, presence, crystalAir,
                sideBoost, directAnchorGain, rearLpf, elevShelf, panner, pannerGain,
                convolver, domePanner, wetDirectGain, wetDomeGain,
                erDelayL, erDelayR, erWallLpf, erGain,
                lowSubtract, pulseCenter, earL, earR, infinityPhase: 0,
                activeComp, bypassComp, analyser, freqBuf, room: 'cosmos', roomSig: 'cosmos|55|50', phase: 0, lastTs: performance.now()
              };
              owner.__meltAllRacks.push(rack);
              if (owner.__meltAllRacks.length > 6) owner.__meltAllRacks.shift();
              return rack;
            };

            const applyParamsToRack = (g, cfg) => {
              if (!g || !g.ctx) return;
              const now = g.ctx.currentTime;
              const bands = Array.isArray(cfg.eqBands) ? cfg.eqBands : [];
              let maxBandBoost = 0;
              for (let i = 0; i < g.eqNodes.length; i++) {
                const db = Math.max(-12, Math.min(12, Number(bands[i]) || 0));
                if (db > maxBandBoost) maxBandBoost = db;
                g.eqNodes[i].gain.setTargetAtTime(db, now, 0.04);
              }
              const bp = Math.max(0, Math.min(1, Number(cfg.bassPunch) || 0));
              const sw = Math.max(0, Math.min(1, Number(cfg.stereoWidth) || 0));
              const hm = !!cfg.harmanTone;
              const mode = cfg.surroundMode || 'off';
              const rate = Math.max(0.65, Math.min(1.35, Number(cfg.playbackRate) || 1.0));
              if (g.ctx.__meltLiveSources) {
                g.ctx.__meltLiveSources.forEach(s => {
                  try { s.playbackRate.setTargetAtTime(rate, now, 0.04); } catch (_) {}
                });
              }

              // Dynamic headroom trim: prevents mud/pumping even when user combines Midnight EQ + Bass Punch!
              const totalBoostDB = maxBandBoost * 0.45 + bp * 4.8 + (hm ? 1.5 : 0);
              const trim = Math.max(0.56, Math.min(0.95, Math.pow(10, -totalBoostDB / 28)));
              g.headroom.gain.setTargetAtTime(trim, now, 0.06);

              // Burmester / Harman Silky Reference Contour (tight deep bass, clean mids, velvet air — ZERO piercing!)
              g.subShelf.gain.setTargetAtTime(bp * 6.0, now, 0.06);
              g.punchPeak.gain.setTargetAtTime(bp * 2.8, now, 0.06);
              g.mudCut.gain.setTargetAtTime(-(bp * 2.0 + (hm ? 1.2 : 0)), now, 0.06);
              g.presence.gain.setTargetAtTime(hm ? 1.4 : 0, now, 0.06);
              g.crystalAir.gain.setTargetAtTime(hm ? 2.6 : 0, now, 0.06);

              // Logic-7 Panoramic Width (luxurious wide stage without phase hollowness: 1.0x -> 1.52x)
              g.sideBoost.gain.setTargetAtTime(1.0 + sw * 0.52, now, 0.06);

              const infinity = mode === 'infinity';
              const strength = Math.min(1, Math.max(0, Number(cfg.infinityStrength ?? 0.92)));
              g.lowSubtract.gain.setTargetAtTime(infinity ? -1 : 0, now, 0.04);
              if (!infinity) {
                g.pulseCenter.gain.setTargetAtTime(0, now, 0.04);
                g.earL.gain.setTargetAtTime(1, now, 0.04);
                g.earR.gain.setTargetAtTime(1, now, 0.04);
              }

              // Mode-specific Direct vs HRTF Balance (ALWAYS natural ear balance — NEVER painfully hollow!)
              if (mode === 'off') {
                g.directAnchorGain.gain.setTargetAtTime(1.0, now, 0.08);
                g.pannerGain.gain.setTargetAtTime(0.0, now, 0.08);
              } else if (infinity) {
                g.directAnchorGain.gain.setTargetAtTime(1 - 0.98 * strength, now, 0.04);
                g.pannerGain.gain.setTargetAtTime(strength, now, 0.04);
              } else if (mode === '360') {
                // 360° Sovereign Concert Hall: lush grounded direct core + silky gentle 3D HRTF wrap + overhead dome!
                g.directAnchorGain.gain.setTargetAtTime(0.68, now, 0.08);
                g.pannerGain.gain.setTargetAtTime(0.42, now, 0.08);
              } else if (mode === '9d') {
                // 9D Smooth Spherical Dome: balanced crossfeed anchor + silky 3D dome sweep
                g.directAnchorGain.gain.setTargetAtTime(0.46, now, 0.08);
                g.pannerGain.gain.setTargetAtTime(0.64, now, 0.08);
              } else if (mode === 'manual') {
                // Spatial Studio 3D Manual Positioning: crisp HRTF directional accuracy + real distance law
                const dist = Math.max(0.12, Math.min(1.0, Number(cfg.spatialDistance) || 0.42));
                const directScale = Math.max(0.10, 0.26 - dist * 0.12);
                const panScale = Math.max(0.55, 0.96 - dist * 0.24);
                g.directAnchorGain.gain.setTargetAtTime(directScale, now, 0.05);
                g.pannerGain.gain.setTargetAtTime(panScale, now, 0.05);
              } else {
                // 8D Orbit: clear ear-to-ear orbit with comfortable 30% warm room anchor
                g.directAnchorGain.gain.setTargetAtTime(0.32, now, 0.08);
                g.pannerGain.gain.setTargetAtTime(0.78, now, 0.08);
              }

              const room = cfg.reverbRoom || 'hall';
              const rSize = Math.max(0.15, Math.min(1.0, Number(cfg.roomSize) || 0.55));
              const wRefl = Math.max(0.0, Math.min(1.0, Number(cfg.wallReflection) || 0.50));
              const eRefl = Math.max(0.0, Math.min(1.0, Number(cfg.earlyReflection) || 0.35));
              const roomSig = `${room}|${Math.round(rSize * 12)}|${Math.round(wRefl * 12)}`;
              if (g.roomSig !== roomSig) {
                g.room = room;
                g.roomSig = roomSig;
                try { g.convolver.buffer = buildImpulse(g.ctx, room, rSize, wRefl); } catch (_) {}
              }
              const mix = Math.max(0, Math.min(1, Number(cfg.reverbMix) || 0));
              if (infinity) {
                g.wetDirectGain.gain.setTargetAtTime(mix * 0.52, now, 0.06);
                g.wetDomeGain.gain.setTargetAtTime(0, now, 0.06);
                g.erDelayL.delayTime.setTargetAtTime(0.013, now, 0.05);
                g.erDelayR.delayTime.setTargetAtTime(0.021, now, 0.05);
                g.erWallLpf.frequency.setTargetAtTime(6500, now, 0.05);
                g.erGain.gain.setTargetAtTime(0.07 * strength, now, 0.05);
              } else if (mode === '360' || mode === '9d') {
                // Enveloping 360° velvet dome ambience
                g.wetDirectGain.gain.setTargetAtTime(mix * 0.34, now, 0.06);
                const domeFloor = mode === '9d' ? 0.24 * Math.min(1, mix / 0.34) : 0.24;
                g.wetDomeGain.gain.setTargetAtTime(Math.max(domeFloor, mix * 0.58), now, 0.06);
                g.erGain.gain.setTargetAtTime(0.0, now, 0.06);
              } else if (mode === 'manual') {
                const dist = Math.max(0.12, Math.min(1.0, Number(cfg.spatialDistance) || 0.42));
                g.wetDirectGain.gain.setTargetAtTime(Math.min(0.88, (mix + dist * 0.22) * (0.42 + wRefl * 0.35)), now, 0.05);
                g.wetDomeGain.gain.setTargetAtTime(0.0, now, 0.06);
                const baseSec = 0.008 + rSize * 0.028;
                g.erDelayL.delayTime.setTargetAtTime(baseSec * 0.85, now, 0.05);
                g.erDelayR.delayTime.setTargetAtTime(baseSec * 1.18, now, 0.05);
                g.erWallLpf.frequency.setTargetAtTime(1800 + wRefl * 9200, now, 0.05);
                g.erGain.gain.setTargetAtTime(eRefl * (0.18 + wRefl * 0.22) * (0.6 + dist * 0.5), now, 0.05);
              } else {
                g.wetDirectGain.gain.setTargetAtTime(mix * 0.52, now, 0.06);
                g.wetDomeGain.gain.setTargetAtTime(0.0, now, 0.06);
                g.erGain.gain.setTargetAtTime(0.0, now, 0.06);
              }

              const autoL = cfg.autoLoudness !== false;
              g.activeComp.gain.setTargetAtTime(autoL ? 1.0 : 0.0, now, 0.06);
              g.bypassComp.gain.setTargetAtTime(autoL ? 0.0 : 1.0, now, 0.06);

              if (mode === 'off') {
                g.rearLpf.frequency.setTargetAtTime(20000, now, 0.08);
                g.elevShelf.gain.setTargetAtTime(0, now, 0.08);
                g.panner.positionX.setTargetAtTime(0, now, 0.08);
                g.panner.positionY.setTargetAtTime(0, now, 0.08);
                g.panner.positionZ.setTargetAtTime(-1.2, now, 0.08);
              }
            };

            owner.__meltInstallCtxRack = (ctx) => {
              if (!ctx || ctx.__meltMasterRack) return;
              try {
                const rack = createRackOnContext(ctx);
                ctx.__meltMasterRack = rack;
                applyParamsToRack(rack, owner.__meltFXConfig);
                if (owner.__meltFXConfig?.surroundMode && owner.__meltFXConfig.surroundMode !== 'off') {
                  startOrbitLoop();
                }
              } catch (_) {}
              if (!owner.__meltSpectrumTimer) {
                owner.__meltSpectrumTimer = setInterval(() => {
                  try {
                    if (owner.__meltUserPaused || isPrewarming()) {
                      if (owner.__meltSpectrumActive) {
                        owner.__meltSpectrumActive = false;
                        window.webkit?.messageHandlers?.meltAudioSpectrum?.postMessage(new Array(32).fill(0));
                      }
                      return;
                    }
                    const racks = owner.__meltAllRacks || [];
                    let activeRack = null;
                    for (let i = racks.length - 1; i >= 0; i--) {
                      const r = racks[i];
                      if (r && r.ctx && r.ctx.state === 'running' && r.analyser && r.freqBuf) {
                        activeRack = r;
                        break;
                      }
                    }
                    if (!activeRack) {
                      if (owner.__meltSpectrumActive) {
                        owner.__meltSpectrumActive = false;
                        window.webkit?.messageHandlers?.meltAudioSpectrum?.postMessage(new Array(32).fill(0));
                      }
                      return;
                    }
                    activeRack.analyser.getByteFrequencyData(activeRack.freqBuf);
                    const buf = activeRack.freqBuf;
                    const bands = new Array(32);
                    let peak = 0;
                    for (let b = 0; b < 32; b++) {
                      const f0 = Math.floor(1 + Math.pow(b / 32, 1.85) * 108);
                      const f1 = Math.max(f0 + 1, Math.floor(1 + Math.pow((b + 1) / 32, 1.85) * 108));
                      let sum = 0;
                      let cnt = 0;
                      for (let k = f0; k < f1 && k < buf.length; k++) {
                        sum += buf[k];
                        cnt++;
                      }
                      const raw = cnt > 0 ? (sum / cnt) / 255 : 0;
                      const comp = Math.min(1, raw * (0.95 + (b / 31) * 0.45));
                      const v = Math.round(comp * 100) / 100;
                      bands[b] = v;
                      if (v > peak) peak = v;
                    }
                    if (peak > 0.004 || owner.__meltSpectrumActive) {
                      owner.__meltSpectrumActive = peak > 0.004;
                      window.webkit?.messageHandlers?.meltAudioSpectrum?.postMessage(bands);
                    }
                  } catch (_) {}
                }, 40);
              }
            };

            const ensureCrackleLoop = (ctx, graph) => {
              if (graph.crackleGain) return;
              const sr = ctx.sampleRate || 44100;
              const len = sr * 4;
              const buf = ctx.createBuffer(2, len, sr);
              for (let ch = 0; ch < 2; ch++) {
                const d = buf.getChannelData(ch);
                let pink = 0;
                for (let i = 0; i < len; i++) {
                  const r = Math.random() * 2 - 1;
                  pink = pink * 0.92 + r * 0.08;
                  let v = pink * 0.014;
                  if (Math.random() > 0.99965) v += (Math.random() * 2 - 1) * 0.16;
                  d[i] = v;
                }
              }
              owner.__meltCreatingCrackle = true;
              const src = ctx.createBufferSource();
              owner.__meltCreatingCrackle = false;
              src.buffer = buf;
              src.loop = true;
              const g = ctx.createGain();
              g.__meltBypassRack = true;
              g.gain.value = 0;
              src.connect(g);
              g.connect(ctx.destination);
              try { src.start(0); } catch (_) {}
              graph.crackleSrc = src;
              graph.crackleGain = g;
            };

            const applyPlaybackRateTo = (el, cfg) => {
              if (!el || el.tagName !== 'AUDIO') return;
              const rate = Math.max(0.65, Math.min(1.35, Number(cfg.playbackRate) || 1.0));
              const preserve = cfg.preservePitch !== false;
              try {
                if ('preservesPitch' in el) el.preservesPitch = preserve;
                if ('webkitPreservesPitch' in el) el.webkitPreservesPitch = preserve;
                if (Math.abs((el.playbackRate || 1.0) - rate) > 0.002) {
                  el.playbackRate = rate;
                }
              } catch (_) {}
            };

            const updateOverlayCrackle = (cfg) => {
              const activeCfg = cfg || owner.__meltFXConfig;
              const amt = Math.max(0, Math.min(0.6, Number(activeCfg?.vinylCrackle) || 0));
              const activeEl = owner.__meltPlayingAudio;
              const hasRunningRack = (owner.__meltAllRacks || []).some(r => r && r.ctx && r.ctx.state === 'running');
              const shouldPlay = amt > 0.01 && !owner.__meltUserPaused && !isPrewarming() &&
                ((activeEl && !activeEl.paused && !activeEl.ended && !activeEl.__meltDSPMuted) || hasRunningRack);
              if (!shouldPlay) {
                if (owner.__meltCrackleGraph?.crackleGain) {
                  try { owner.__meltCrackleGraph.crackleGain.gain.setTargetAtTime(0, owner.__meltCrackleGraph.ctx.currentTime, 0.04); } catch (_) {}
                }
                return;
              }
              const Ctx = window.AudioContext || window.webkitAudioContext;
              if (!Ctx) return;
              if (!owner.__meltCrackleGraph) {
                try {
                  window.__meltInternalCtxCreating = true;
                  const ctx = new Ctx();
                  window.__meltInternalCtxCreating = false;
                  owner.__meltCrackleGraph = { ctx };
                  ensureCrackleLoop(ctx, owner.__meltCrackleGraph);
                } catch (_) { window.__meltInternalCtxCreating = false; return; }
              }
              const g = owner.__meltCrackleGraph;
              try {
                if (g.ctx.state === 'suspended') g.ctx.resume().catch(() => {});
                g.crackleGain.gain.setTargetAtTime(amt * 0.42, g.ctx.currentTime, 0.08);
              } catch (_) {}
            };
            owner.__meltUpdateOverlayCrackle = () => updateOverlayCrackle(owner.__meltFXConfig);

            const canSafelyRouteWebAudio = (el) => {
              const src = el.currentSrc || el.src || '';
              if (!src) return false;
              if (src.startsWith('blob:') || src.startsWith('data:')) return true;
              try {
                const u = new URL(src, location.href);
                if (u.origin === location.origin) return true;
                return el.crossOrigin === 'anonymous';
              } catch (_) {
                return false;
              }
            };

            const attachFullGraph = (el) => {
              if (!el || el.__meltDSPGraph || el.__meltDSPUnsupported) return;
              if (!canSafelyRouteWebAudio(el)) {
                el.__meltDSPUnsupported = true;
                return;
              }
              const Ctx = window.AudioContext || window.webkitAudioContext;
              if (!Ctx) return;
              try {
                window.__meltInternalCtxCreating = true;
                const ctx = new Ctx();
                window.__meltInternalCtxCreating = false;
                const src = ctx.createMediaElementSource(el);
                const rack = createRackOnContext(ctx);
                src.connect(rack.input);
                el.__meltDSPGraph = rack;
              } catch (_) {
                window.__meltInternalCtxCreating = false;
                el.__meltDSPUnsupported = true;
              }
            };

            const updateGraphParams = (el, cfg) => {
              const g = el?.__meltDSPGraph;
              if (!g) return;
              if (g.ctx.state === 'suspended' && !el.paused && !owner.__meltUserPaused) {
                g.ctx.resume().catch(() => {});
              }
              applyParamsToRack(g, cfg);
            };

            const startOrbitLoop = () => {
              if (owner.__meltOrbitRaf) return;
              const tick = (ts) => {
                owner.__meltOrbitRaf = requestAnimationFrame(tick);
                const cfg = owner.__meltFXConfig;
                if (!cfg || cfg.surroundMode === 'off') return;
                const racks = (owner.__meltAllRacks || []).filter(r => r && r.ctx && r.ctx.state === 'running');
                if (!racks.length) return;
                const rad = Math.max(0.15, Math.min(1.0, Number(cfg.orbitRadius) || 0.78));
                const elevDepth = Math.max(0, Math.min(1.0, Number(cfg.elevationDepth ?? 0.72)));
                const mode = cfg.surroundMode;
                for (const g of racks) {
                  const dt = Math.min(0.1, Math.max(0.001, (ts - (g.lastTs || ts)) / 1000));
                  g.lastTs = ts;
                  let theta = 0, elev = 0;
                  const infinity = mode === 'infinity';
                  if (infinity) {
                    const period = Math.min(16, Math.max(4, Number(cfg.infinityPeriod ?? 7.2)));
                    g.infinityPhase = (g.infinityPhase + dt * 2 * Math.PI / period) % (2 * Math.PI);
                    const sweep = Math.sin(2 * g.infinityPhase);
                    theta = g.infinityPhase + 0.18 * sweep;
                    elev = 1.03 * sweep;
                    const lateral = Math.sin(theta);
                    g.earL.gain.setTargetAtTime(1 - 0.85 * Math.max(0, lateral), g.ctx.currentTime, 0.03);
                    g.earR.gain.setTargetAtTime(1 + 0.85 * Math.min(0, lateral), g.ctx.currentTime, 0.03);
                    const impact = Math.pow(lateral, 18);
                    const bass = 1 + Number(cfg.infinityPulse ?? 0.88) * (0.74 * impact - 0.20);
                    g.pulseCenter.gain.setTargetAtTime(0.9 * Number(cfg.infinityStrength ?? 0.92) * bass, g.ctx.currentTime, 0.03);
                  } else if (mode === 'manual') {
                    theta = ((Number(cfg.manualAngleDeg) || 0) * Math.PI) / 180;
                    elev = (Number(cfg.manualElevation) || 0) * 1.1;
                  } else {
                    // Graceful, hypnotic slow-breathing luxury orbit (~10.5s/rev — zero motion sickness!)
                    const speed = Math.max(0.2, Math.min(2.5, Number(cfg.orbitSpeed) || 0.72));
                    g.phase = (g.phase + dt * Math.PI * 2 * 0.095 * speed) % (Math.PI * 200);
                    theta = g.phase;
                    if (mode === '360' || mode === '9d') {
                      elev = Math.sin(g.phase * 1.25) * elevDepth * 1.05;
                    } else {
                      elev = 0;
                    }
                  }
                  const sinT = Math.sin(theta);
                  const cosT = Math.cos(theta);
                  const upAmt = Math.max(0, elev);
                  const now = g.ctx.currentTime;

                  // Single natural HRTF stage (in manual mode uses real spatialDistance 0.7m..7.8m!)
                  const dist = Math.max(0.12, Math.min(1.0, Number(cfg.spatialDistance) || 0.42));
                  const sphereR = infinity ? 1.2 + 2.0 * cosT * cosT : mode === 'manual'
                    ? (0.70 + dist * 6.8)
                    : (1.2 + rad * (mode === '360' ? 1.5 : 2.1));
                  const horizR = sphereR * Math.cos(elev * (infinity || mode === '9d' ? 1 : mode === 'manual' ? 0.85 : 0.45));
                  g.panner.positionX.setTargetAtTime(sinT * horizR, now, 0.035);
                  g.panner.positionY.setTargetAtTime(Math.sin(elev) * sphereR * (infinity || mode === 'manual' || mode === '9d' ? 1.0 : 0.85), now, 0.035);
                  g.panner.positionZ.setTargetAtTime(-cosT * horizR, now, 0.035);

                  // Gentle, silky psychoacoustic cues (warm rear air, elevation pinna shelf, distance air absorption)
                  const rearAmt = Math.max(0, -cosT) * (infinity || mode === 'manual' ? 1.0 : rad);
                  const distCut = mode === 'manual' ? Math.max(0, dist - 0.25) * 6500 : 0;
                  g.rearLpf.frequency.setTargetAtTime(Math.max(3200, 19000 - rearAmt * 9800 - distCut), now, 0.05);
                  const elevGain = infinity || mode === 'manual' ? (elev >= 0 ? elev * 3.0 : elev * 2.2) : (upAmt * 2.2);
                  g.elevShelf.gain.setTargetAtTime(elevGain, now, 0.05);

                  // Velvet 360° Hall Ambience Dome smoothly floats overhead and wraps behind you!
                  if (mode === '360' || mode === '9d') {
                    const theta2 = -theta * 0.65 + Math.PI * 0.4;
                    const elev2 = 0.55 + Math.cos(theta * 0.85) * 0.55 * elevDepth;
                    const dR = 2.2;
                    g.domePanner.positionX.setTargetAtTime(Math.sin(theta2) * dR, now, 0.06);
                    g.domePanner.positionY.setTargetAtTime(Math.sin(elev2) * dR * 1.15, now, 0.06);
                    g.domePanner.positionZ.setTargetAtTime(-Math.cos(theta2) * dR, now, 0.06);
                  }
                }
              };
              owner.__meltOrbitRaf = requestAnimationFrame(tick);
            };

            owner.__meltSyncElementFX = (el) => {
              const cfg = owner.__meltFXConfig;
              if (!cfg || !el) return;
              applyPlaybackRateTo(el, cfg);
              attachFullGraph(el);
              updateGraphParams(el, cfg);
              updateOverlayCrackle(cfg);
              if (cfg.surroundMode && cfg.surroundMode !== 'off') startOrbitLoop();
            };

            owner.__meltApplyAudioFX = (cfg) => {
              if (!cfg || typeof cfg !== 'object') return;
              owner.__meltFXConfig = cfg;
              for (const r of (owner.__meltAllRacks || [])) {
                applyParamsToRack(r, cfg);
              }
              const docs = [document];
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
              }
              for (const d of docs) {
                const w = d.defaultView;
                const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio')];
                for (const el of all) {
                  if (el && el.tagName === 'AUDIO') {
                    applyPlaybackRateTo(el, cfg);
                    if (!el.paused || el === owner.__meltPlayingAudio) {
                      attachFullGraph(el);
                      updateGraphParams(el, cfg);
                    }
                  }
                }
              }
              updateOverlayCrackle(cfg);
              if (cfg.surroundMode && cfg.surroundMode !== 'off') startOrbitLoop();
            };
          }

          // Zero-latency event-driven DOM Auto-Igniter (MutationObserver).
          // Eliminates polling & didFinish wait by clicking play / arming audio
          // the exact millisecond the platform button or <audio> mounts.
          if (window === owner) {
            const tryIgnite = () => {
              if (owner.__meltIgniterDone) return true;
              const prewarm = isPrewarming();
              if (!prewarm && (!window.__meltAllowPlay || window.__meltUserPaused)) return false;
              if (prewarm && owner.__meltBuffered) { owner.__meltIgniterDone = true; return true; }
              const path = location.pathname || '';
              const host = location.hostname || '';
              const visible = e => e && !e.disabled && e.getClientRects && e.getClientRects().length > 0 &&
                !e.closest('aside,[class*="recommend"],.mod_other,.songlist__item,[class*="playlist__item"]');

              if (host.includes('y.qq.com') && path.includes('/songDetail/')) {
                // QQ Music shares player queue/localStorage across all tabs in the same data store.
                // Keep QQ prewarm decks strictly parked on /songDetail/ so they never hijack the active /player!
                if (prewarm) return true;
                if (Date.now() - (owner.__meltDetailClickAt || 0) < 1400) return false;
                const green = [...document.querySelectorAll('.mod_btn_green, [class*="btn_green"]')].find(visible);
                if (green) {
                  owner.__meltDetailClickAt = Date.now();
                  green.click();
                  return false;
                }
                return false;
              }
              if (host.includes('y.qq.com') && path.includes('/player')) {
                if (prewarm) return true;
                if (document.querySelector('.btn_big_play--pause, .btn_play--pause')) {
                  owner.__meltIgniterDone = true;
                  return true;
                }
                const audio = window.__meltPrimary?.([...(window.__meltMedia || []), ...document.querySelectorAll('audio')]);
                if (audio && (audio.currentSrc || audio.src) && !audio.ended) {
                  if (!audio.paused) { owner.__meltIgniterDone = true; return true; }
                  try { audio.play().catch(() => {}); owner.__meltIgniterDone = true; return true; } catch (_) {}
                }
                const timeTxt = (document.querySelector('.player_music__time, #time_show')?.textContent || '').trim();
                const playerHydrated = /\d{1,3}:\d{2}\s*\/\s*\d{1,3}:\d{2}/.test(timeTxt) || document.readyState === 'complete';
                const bar = document.querySelector('.btn_big_play:not(.btn_big_play--pause), .btn_play:not(.btn_play--pause), .player__btn--play');
                if (playerHydrated && bar && visible(bar) && (Date.now() - (owner.__meltPlayerClickAt || 0) >= 2000)) {
                  owner.__meltPlayerClickAt = Date.now();
                  bar.click();
                  return false;
                }
                return false;
              }
              if (host.includes('music.163.com') && path.includes('/outchain/player')) {
                const audio = window.__meltPrimary?.([...(window.__meltMedia || []), ...document.querySelectorAll('audio')]);
                if (prewarm && audio && audio.readyState >= 2) {
                  markPrewarmBuffered(audio);
                  return true;
                }
                if (Date.now() - (owner.__meltNeteaseClickAt || 0) >= 900) {
                  const playBtn = document.querySelector('#play, .play-sm, [data-action="play"]');
                  if (playBtn) {
                    owner.__meltNeteaseClickAt = Date.now();
                    playBtn.click();
                    return false;
                  }
                }
                return false;
              }
              return false;
            };
            let scheduled = false;
            let observer = null;
            const kick = () => {
              if (owner.__meltIgniterDone) { observer?.disconnect(); return; }
              if (scheduled) return;
              scheduled = true;
              setTimeout(() => {
                scheduled = false;
                if (tryIgnite()) observer?.disconnect();
              }, 10);
            };
            window.__meltKickIgniter = () => {
              owner.__meltIgniterDone = false;
              if (!observer && document.documentElement) {
                observer = new MutationObserver(kick);
                observer.observe(document.documentElement, { childList: true, subtree: true });
                setTimeout(() => observer?.disconnect(), 14000);
              }
              kick();
            };
            const attachObserver = () => {
              if (tryIgnite()) return;
              if (!document.documentElement) return;
              observer = new MutationObserver(kick);
              observer.observe(document.documentElement, { childList: true, subtree: true });
              setTimeout(() => observer?.disconnect(), 14000);
            };
            if (document.readyState === 'loading') {
              document.addEventListener('DOMContentLoaded', attachObserver, { once: true });
            } else {
              attachObserver();
            }
          }
        })();
        """#
    }

    private func syncContentBlockerForActiveView() {
        guard let activeView = webView else { return }
        let ucc = activeView.configuration.userContentController
        if showSource {
            PlaybackContentBlocker.shared.detach(from: ucc)
        } else {
            PlaybackContentBlocker.shared.attach(to: ucc)
        }
    }

    private func ensureMediaUnsuspended(_ view: WKWebView) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            view.setAllMediaPlaybackSuspended(false) {
                cont.resume()
            }
        }
    }

    // MARK: Predictive Multi-Slot Warm Deck Pool

    private func syncWarmDeckViews() {
        warmDeckViews = warmDecks.map { $0.webView }
        preloadWebView = warmDecks.first(where: { $0.role == .nextLookahead })?.webView ?? warmDecks.first?.webView
    }

    private func resolvePlannedNextIndex() -> Int? {
        guard !queue.isEmpty else { return nil }
        if shuffle && queue.count > 1 {
            if let planned = plannedNextIndex, queue.indices.contains(planned),
               planned != index, queue[planned].id == plannedNextSongID {
                return planned
            }
            var candidate = Int.random(in: 0..<queue.count)
            if candidate == index { candidate = (candidate + 1) % queue.count }
            plannedNextIndex = candidate
            plannedNextSongID = queue[candidate].id
            return candidate
        }
        if queue.indices.contains(index + 1) { return index + 1 }
        if repeatAll && queue.count > 1 { return 0 }
        return nil
    }

    /// Schedules predictive lookahead prewarming for the next track (works in sequential, shuffle, AND repeat-all modes!).
    private func scheduleLookaheadPrewarm() {
        guard active, !pausedByUser, !showSource, localPlayer?.stepUnified == nil,
              let accID = accountID,
              let nextIdx = resolvePlannedNextIndex(),
              queue.indices.contains(nextIdx) else { return }
        let nextSong = queue[nextIdx]
        guard nextSong.id != current?.id,
              let url = playbackURL(for: nextSong, provider: providerID),
              url.scheme == "https", ["music.163.com", "y.qq.com"].contains(url.host) else { return }

        if let existing = warmDecks.first(where: { $0.songID == nextSong.id && $0.accountID == accID && $0.providerID == providerID }) {
            existing.role = .nextLookahead
            existing.queuePosition = nextIdx
            existing.lastTouchedAt = Date()
            return
        }
        preloadAttempt = selectionID
        launchWarmDeck(
            song: nextSong,
            url: url,
            accountID: accID,
            providerID: providerID,
            role: .nextLookahead,
            position: nextIdx
        )
    }

    private func launchWarmDeck(
        song: AccountSong,
        url: URL,
        accountID: UUID,
        providerID: String,
        role: WarmDeckRole,
        position: Int?
    ) {
        // Evict any stale slot in the same role (keep max 2 song decks + 1 blank hot-spare).
        for slot in warmDecks where slot.role == role {
            discardWarmDeck(slot)
        }
        let activeSongSlots = warmDecks.filter { $0.stage != .blankHotSpare }
        if activeSongSlots.count >= 2,
           let victim = activeSongSlots
            .filter({ $0.role != .nextLookahead })
            .min(by: { $0.lastTouchedAt < $1.lastTouchedAt })
            ?? activeSongSlots.min(by: { $0.lastTouchedAt < $1.lastTouchedAt }) {
            discardWarmDeck(victim)
        }

        let view = makeWebView(for: accountID, allowInitialPlay: false, prewarmMode: true)
        let slot = WarmDeckSlot(
            accountID: accountID,
            providerID: providerID,
            webView: view,
            role: role,
            stage: .loading
        )
        slot.songID = song.id
        slot.songTitle = song.title
        slot.queuePosition = position
        warmDecks.append(slot)
        syncWarmDeckViews()

        Self.trace("prewarm START role=\(role.rawValue) song=\(song.title)")
        _ = loadPage(view, URLRequest(url: url))

        // Safety timeout: if track hasn't buffered within 11 s (e.g., VIP/unplayable),
        // suspend its WebKit media pipeline so it consumes 0 % background CPU.
        let slotID = slot.id
        prewarmTimeouts[slotID]?.cancel()
        prewarmTimeouts[slotID] = Task { @MainActor [weak self, weak slot] in
            try? await Task.sleep(for: .seconds(11))
            guard !Task.isCancelled, let self, let slot,
                  self.warmDecks.contains(where: { $0.id == slotID }) else { return }
            self.prewarmTimeouts.removeValue(forKey: slotID)
            if slot.stage != .audioBuffered && slot.providerID != "qq" {
                slot.webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            }
        }
    }

    private func takeWarmDeck(songID: String, accountID: UUID, providerID: String) -> WarmDeckSlot? {
        guard let idx = warmDecks.firstIndex(where: {
            $0.stage != .blankHotSpare && $0.songID == songID && $0.accountID == accountID && $0.providerID == providerID
        }) else { return nil }
        let slot = warmDecks.remove(at: idx)
        prewarmTimeouts.removeValue(forKey: slot.id)?.cancel()
        syncWarmDeckViews()
        return slot
    }

    private func takeHotSpare(for accountID: UUID) -> WarmDeckSlot? {
        guard let idx = warmDecks.firstIndex(where: {
            $0.stage == .blankHotSpare && $0.accountID == accountID
        }) else { return nil }
        let slot = warmDecks.remove(at: idx)
        syncWarmDeckViews()
        return slot
    }

    private func ensureHotSpare(for accountID: UUID, providerID: String) {
        guard !warmDecks.contains(where: { $0.stage == .blankHotSpare && $0.accountID == accountID }) else { return }
        for spare in warmDecks where spare.stage == .blankHotSpare {
            discardWarmDeck(spare)
        }
        let view = makeWebView(for: accountID, allowInitialPlay: true, prewarmMode: false)
        let slot = WarmDeckSlot(
            accountID: accountID,
            providerID: providerID,
            webView: view,
            role: .hotSpare,
            stage: .blankHotSpare
        )
        warmDecks.append(slot)
        syncWarmDeckViews()
    }

    private func replenishHotSpareSoon(for accountID: UUID, providerID: String) {
        hotSpareReplenishTask?.cancel()
        hotSpareReplenishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            self.ensureHotSpare(for: accountID, providerID: providerID)
        }
    }

    private func demoteActiveToPreviousSlot(
        _ view: OnlineWebView,
        song: AccountSong,
        accountID: UUID,
        providerID: String,
        position: Int
    ) {
        // Evict any existing previousRetained slot and cap warm song decks to max 2.
        for existing in warmDecks where existing.role == .previousRetained {
            discardWarmDeck(existing)
        }
        let activeSongSlots = warmDecks.filter { $0.stage != .blankHotSpare }
        if activeSongSlots.count >= 2,
           let victim = activeSongSlots
            .filter({ $0.role != .nextLookahead })
            .min(by: { $0.lastTouchedAt < $1.lastTouchedAt })
            ?? activeSongSlots.min(by: { $0.lastTouchedAt < $1.lastTouchedAt }) {
            discardWarmDeck(victim)
        }
        let parkJS = #"""
        (() => {
          const park = (w, d) => {
            if (!w || !d) return;
            w.__meltPrewarmMode = true;
            w.__meltAllowPlay = false;
            w.__meltUserPaused = true;
            w.__meltBuffered = true;
            w.__meltBufferedNotified = true;
            w.__meltToken = 'parked';
            const all = [...(w.__meltMedia || []), ...d.querySelectorAll('audio,video')];
            for (const e of all) {
              try { e.muted = true; e.volume = 0; e.pause(); if (e.currentTime > 0.2) e.currentTime = 0; } catch (_) {}
            }
          };
          park(window, document);
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentWindow && f.contentDocument) park(f.contentWindow, f.contentDocument); } catch (_) {}
          }
        })()
        """#
        view.evaluateJavaScript(parkJS, completionHandler: nil)
        view.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        view.pauseAllMediaPlayback(completionHandler: nil)

        let slot = WarmDeckSlot(
            accountID: accountID,
            providerID: providerID,
            webView: view,
            role: .previousRetained,
            stage: .audioBuffered
        )
        slot.songID = song.id
        slot.songTitle = song.title
        slot.queuePosition = position
        warmDecks.append(slot)
        syncWarmDeckViews()
    }

    private func teardownWebView(_ view: WKWebView) {
        let disarmOld = #"""
        (() => {
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            if (w) {
              w.__meltPrewarmMode = false;
              w.__meltUserPaused = true;
              w.__meltAllowPlay = false;
              w.__meltToken = 'stale';
              for (const ctx of (w.__meltAudioContexts || [])) {
                try { ctx.close?.().catch(() => {}); } catch (_) {}
              }
            }
            const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
            for (const e of all) {
              try { e.muted = true; e.volume = 0; e.pause(); e.removeAttribute('src'); e.load?.(); } catch (_) {}
            }
          }
        })()
        """#
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
        view.evaluateJavaScript(disarmOld, completionHandler: nil)
        view.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        view.pauseAllMediaPlayback(completionHandler: nil)
        // Unload document completely so WebKit destroys any detached Audio/WebAudio nodes immediately.
        view.loadHTMLString("", baseURL: nil)
        let ucc = view.configuration.userContentController
        ucc.removeScriptMessageHandler(forName: "meltMediaStarted")
        ucc.removeScriptMessageHandler(forName: "meltMediaClock")
        ucc.removeScriptMessageHandler(forName: "meltMediaEnded")
        ucc.removeScriptMessageHandler(forName: "meltMediaBuffered")
        ucc.removeScriptMessageHandler(forName: "meltAudioSpectrum")
    }

    private func discardWarmDeck(_ slot: WarmDeckSlot) {
        prewarmTimeouts.removeValue(forKey: slot.id)?.cancel()
        warmDecks.removeAll { $0.id == slot.id }
        teardownWebView(slot.webView)
        syncWarmDeckViews()
    }

    private func discardPreload() {
        speculateTask?.cancel()
        speculateTask = nil
        let all = warmDecks
        warmDecks.removeAll()
        for (_, task) in prewarmTimeouts { task.cancel() }
        prewarmTimeouts.removeAll()
        for slot in all {
            teardownWebView(slot.webView)
        }
        syncWarmDeckViews()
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
                    && (self?.progress ?? 0) >= (self?.duration ?? 0) - 4
                let isLoading = self?.loading == true
                let interval: Duration = isLoading
                    ? .milliseconds(90)
                    : ((self?.playing == true)
                        ? (nearEnd ? .milliseconds(120) : .milliseconds(180))
                        : .milliseconds(350))
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.sample()
                guard !Task.isCancelled, self.active, !self.pausedByUser else { continue }
                if self.playing, self.clockHasMoved, self.reconnectTask == nil, self.endHandledFor == nil {
                    let idleFor = Date().timeIntervalSince(self.lastMovingAt)
                    let spectrumSilent = Date().timeIntervalSince(self.lastSpectrumAudioAt) > 1.2
                    if self.duration > 5, self.lastProgress >= self.duration - 2.0, idleFor > 1.8, spectrumSilent {
                        self.finishCurrent()
                    } else if idleFor > 9 {
                        if self.duration > 5, self.lastProgress >= self.duration - 2.5 {
                            self.finishCurrent()
                        } else {
                            self.reconnect()
                        }
                    }
                }
            }
        }
    }

    func skip(_ delta: Int, local: Player, automatic: Bool = false) {
        if !automatic, local.stepUnified?(delta) == true { return }
        guard !queue.isEmpty, let id = accountID,
              let account = MusicAccounts.shared.accounts.first(where: { $0.id == id && (sourceAccount == nil || $0.providerID == sourceAccount?.providerID) }) else { return }
        let targetIndex: Int
        if shuffle && delta > 0 && queue.count > 1 {
            if let planned = resolvePlannedNextIndex() {
                targetIndex = planned
                plannedNextIndex = nil
                plannedNextSongID = nil
            } else {
                var candidate = Int.random(in: 0..<queue.count)
                if candidate == index { candidate = (candidate + 1) % queue.count }
                targetIndex = candidate
            }
        } else {
            let raw = index + delta
            if queue.indices.contains(raw) {
                targetIndex = raw
            } else if repeatAll && !queue.isEmpty {
                targetIndex = raw >= queue.count ? 0 : (queue.count - 1)
            } else {
                if automatic {
                    playing = false
                    progress = duration
                }
                return
            }
        }
        Self.trace("skip delta=\(delta) auto=\(automatic) index=\(index) current=\(current?.title ?? "-") target=\(queue[targetIndex].title)")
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
        lastAudioStartedAt = .distantPast
        let captured = progress > 0 ? progress : lastProgress
        if captured > 0 { pausedAtTime = captured }
        sampleID = nil
        loading = false
        // Suspend WebKit media playback at the exact current timestamp (covers
        // cross-origin iframes, detached Audio objects, and Web Audio contexts),
        // click the platform's own pause control (essential for QQ ryqq_v2), and
        // pause all accessible media elements + AudioContexts in JS.
        let freeze = #"""
        (() => {
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            if (w) {
              w.__meltUserPaused = true;
              w.__meltAllowPlay = false;
              for (const ctx of (w.__meltAudioContexts || [])) {
                try { ctx.suspend?.().catch(() => {}); } catch (_) {}
              }
            }
            const all = [...(((w && w.__meltMedia) || [])), ...d.querySelectorAll('audio,video')];
            for (const e of all) { try { e.pause(); } catch (_) {} }
          }
          const qqPause = document.querySelector('.btn_big_play--pause, .btn_play--pause, .player__btn--pause');
          if (qqPause) { try { qqPause.click(); } catch (_) {} }
        })()
        """#
        poll?.cancel()
        if let view = webView {
            // Pause the element & platform player before freezing WebKit media.
            view.evaluateJavaScript(freeze, completionHandler: nil)
            if providerID == "netease" {
                view.evaluateJavaScript(Self.neteasePauseScript, completionHandler: nil)
            }
            view.pauseAllMediaPlayback(completionHandler: nil)
            if !mediaSuspended {
                mediaSuspended = true
                view.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            }
        }
        dspMirrorPlayer?.pause()
        lastSpectrumAudioAt = .distantPast
        playing = false
    }

    func stopForLocal() {
        teardownDSPMirror(unmuteWebView: false)
        skipCoalescer.cancel()
        speculateTask?.cancel()
        speculateTask = nil
        hotSpareReplenishTask?.cancel()
        hotSpareReplenishTask = nil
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
        if dspMirrorActive, let mirror = dspMirrorPlayer {
            let resumeAt = pausedAtTime ?? progress
            pausedAtTime = nil
            pausedByUser = false
            lastMovingAt = Date()
            progress = resumeAt
            lastProgress = resumeAt
            playing = true
            loading = false
            startPolling()
            if resumeAt > 0.4 {
                mirror.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            mirror.volume = Float(volume)
            mirror.playImmediately(atRate: Float(currentFXConfig.playbackRate))
            return
        }
        // A pending pause invalidates in-flight probes and end messages.
        let generation = selectionID
        mediaToken = UUID().uuidString
        resumeGeneration = UUID()
        let resumeToken = resumeGeneration
        sampleID = nil
        pausedByUser = false
        loading = true
        startPolling()
        let resumeAt = pausedAtTime ?? progress
        pausedAtTime = nil
        // Lock the visible clock to the point we are resuming so no stale poll
        // tick can mistake the tail of the song for a natural end.
        progress = resumeAt
        lastProgress = resumeAt
        seekTarget = resumeAt
        seekLockUntil = Date().addingTimeInterval(1.2)
        let script = Self.makeResumeScript(targetTime: resumeAt, volume: volume)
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
            if played, self.dspMirrorActive, let mirror = self.dspMirrorPlayer {
                if resumeAt > 0.4 {
                    await mirror.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
                mirror.volume = Float(self.volume)
                mirror.playImmediately(atRate: Float(self.currentFXConfig.playbackRate))
            } else if played, self.currentFXConfig.needsOnlineNativeDSP {
                self.syncDSPMirrorIfNeeded()
            }
            await self.sample()
            guard played, valid() else { return }
            try? await Task.sleep(for: .milliseconds(320))
            guard valid(), !Task.isCancelled else { return }
            _ = try? await webView.evaluateJavaScript(Self.recoverStalledResumeScript)
        }
    }

    func setVolume(_ value: Double) {
        volume = min(1, max(0, value))
        dspMirrorPlayer?.volume = Float(volume)
        let effective = autoLoudnessEnabled ? min(1.0, volume * 0.86) : volume
        let volScript = """
        (() => {
          const v = \(effective);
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

    func applyAudioFX(_ config: AudioFXConfig) {
        currentFXConfig = config
        autoLoudnessEnabled = config.autoLoudness
        if let data = try? JSONSerialization.data(withJSONObject: config.toDictionary()),
           let json = String(data: data, encoding: .utf8) {
            currentFXJSON = json
            if let view = webView { pushFX(to: view) }
            for slot in warmDecks { pushFX(to: slot.webView) }
        }
        if dspMirrorActive, let mirror = dspMirrorPlayer {
            let algo: AVAudioTimePitchAlgorithm = config.preservePitch ? .timeDomain : .varispeed
            mirror.currentItem?.audioTimePitchAlgorithm = algo
            if active && !pausedByUser && playing {
                mirror.rate = Float(config.playbackRate)
            }
        }
        if active {
            setVolume(volume)
            syncDSPMirrorIfNeeded()
        }
    }

    private func teardownDSPMirror(unmuteWebView: Bool) {
        dspMirrorTask?.cancel()
        dspMirrorTask = nil
        if let obs = dspMirrorEndObserver {
            NotificationCenter.default.removeObserver(obs)
            dspMirrorEndObserver = nil
        }
        let resumeTime = dspMirrorPlayer?.currentTime().seconds ?? progress
        if let mirror = dspMirrorPlayer {
            mirror.pause()
            mirror.replaceCurrentItem(with: nil)
        }
        dspMirrorPlayer = nil
        dspMirrorURL = nil
        if let tmp = dspMirrorTempFile {
            try? FileManager.default.removeItem(at: tmp)
            dspMirrorTempFile = nil
        }
        dspEngineLabel = ""
        let wasActive = dspMirrorActive
        dspMirrorActive = false
        if unmuteWebView && wasActive, let view = webView {
            let eff = autoLoudnessEnabled ? min(1.0, volume * 0.86) : volume
            let safeT = resumeTime.isFinite && resumeTime > 0 ? resumeTime : 0
            let unmuteJS = """
            (() => {
              const docs = [document];
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
              }
              for (const d of docs) {
                const w = d.defaultView;
                const all = [...((w && w.__meltMedia) || []), ...d.querySelectorAll('audio')];
                for (const e of all) {
                  if (e && e.__meltDSPMuted) {
                    try {
                      delete e.__meltDSPMuted;
                      e.muted = false;
                      e.volume = \(eff);
                      if (\(safeT) > 0.4 && (!Number.isFinite(e.duration) || \(safeT) < e.duration - 0.5)) {
                        e.currentTime = \(safeT);
                      }
                      if (e.paused) e.play().catch(() => {});
                    } catch (_) {}
                  }
                }
              }
            })()
            """
            view.evaluateJavaScript(unmuteJS, completionHandler: nil)
        }
    }

    private func syncDSPMirrorIfNeeded() {
        guard active, !pausedByUser, currentFXConfig.needsOnlineNativeDSP else {
            teardownDSPMirror(unmuteWebView: active && !pausedByUser)
            return
        }
        guard !dspMirrorActive, dspMirrorTask == nil, let view = webView else { return }
        if Date().timeIntervalSince(dspMirrorLastAttemptAt) < 1.8 { return }
        dspMirrorLastAttemptAt = Date()
        let gen = selectionID
        dspMirrorTask = Task { @MainActor [weak self, weak view] in
            defer { self?.dspMirrorTask = nil }
            guard let self, let view,
                  self.active, !self.pausedByUser, self.selectionID == gen,
                  self.currentFXConfig.needsOnlineNativeDSP else { return }

            let probeJS = #"""
            (() => {
              const docs = [document];
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
              }
              const all = [];
              for (const d of docs) {
                const w = d.defaultView;
                all.push(...((w && w.__meltMedia) || []), ...d.querySelectorAll('audio'));
              }
              const a = window.__meltPrimary?.(all);
              const rackCount = (window.__meltAllRacks || []).filter(r => r && r.ctx && r.ctx.state === 'running').length;
              if (!a) return { src: '', time: 0, paused: true, rackCount };
              return {
                src: a.currentSrc || a.src || '',
                time: Number.isFinite(a.currentTime) ? a.currentTime : 0,
                paused: !!a.paused,
                rackCount
              };
            })()
            """#
            guard let info = (try? await view.evaluateJavaScript(probeJS)) as? [String: Any] else {
                Self.logDSP("probeJS returned nil")
                return
            }
            let src = (info["src"] as? String) ?? ""
            let rackCount = (info["rackCount"] as? Int) ?? 0
            if src.isEmpty {
                if rackCount > 0 {
                    if self.dspEngineLabel != "webaudio" {
                        self.dspEngineLabel = "webaudio"
                        Self.logDSP("WebAudio AudioContext rack LIVE (rackCount=\(rackCount))")
                    }
                } else {
                    Self.logDSP("probeJS empty src rackCount=0")
                }
                return
            }
            if src.hasPrefix("blob:") || src.hasPrefix("data:") {
                Self.logDSP("probeJS blob/data src rackCount=\(rackCount)")
                self.dspEngineLabel = rackCount > 0 ? "webaudio" : ""
                return
            }
            guard (src.hasPrefix("https://") || src.hasPrefix("http://")),
                  let streamURL = URL(string: src) else {
                Self.logDSP("probeJS unsupported scheme: \(src.prefix(32))")
                return
            }

            let host = (streamURL.host ?? "").lowercased()
            Self.logDSP("syncDSP start host=\(host) scheme=\(streamURL.scheme ?? "-") ext=\(streamURL.pathExtension) mode=\(self.currentFXConfig.surroundMode) preset=\(self.currentFXConfig.atmospherePreset)")

            // Collect platform cookies & headers so AVURLAsset / URLSession streams with VIP/session auth
            let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
            let matching = cookies.filter { c in
                let d = c.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                return host == d || host.hasSuffix("." + d)
            }
            var headers = HTTPCookie.requestHeaderFields(with: matching)
            headers["Referer"] = view.url?.absoluteString ?? (self.providerID == "netease" ? "https://music.163.com/" : "https://y.qq.com/")
            headers["User-Agent"] = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

            // Attempt 1: Direct streaming AVURLAsset with audioMix mounted BEFORE playback starts
            var readyItem: AVPlayerItem?
            var usedCachedFile: URL?
            let directAsset = AVURLAsset(url: streamURL, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            let directItem = AVPlayerItem(asset: directAsset)
            directItem.audioTimePitchAlgorithm = self.currentFXConfig.preservePitch ? .timeDomain : .varispeed
            let attachedDirect = await SoundLabDSP.shared.attachAndWait(to: directItem)
            if attachedDirect && directItem.status != .failed {
                readyItem = directItem
                Self.logDSP("direct AVURLAsset tap attached OK host=\(host)")
            } else {
                Self.logDSP("direct AVURLAsset failed (err=\(directItem.error?.localizedDescription ?? "no-tracks")), trying URLSession local cache...")
                // Attempt 2: Download via URLSession into local temp file so MTAudioProcessingTap ALWAYS works!
                var req = URLRequest(url: streamURL)
                for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
                req.timeoutInterval = 12
                if let (tmpDownload, resp) = try? await URLSession.shared.download(for: req),
                   !Task.isCancelled {
                    let mime = (resp as? HTTPURLResponse)?.mimeType?.lowercased() ?? ""
                    let rawExt = streamURL.pathExtension.lowercased()
                    let ext: String
                    if ["m4a", "mp3", "mp4", "aac", "wav", "flac", "aiff"].contains(rawExt) {
                        ext = rawExt
                    } else if mime.contains("mpeg") || mime.contains("mp3") {
                        ext = "mp3"
                    } else if mime.contains("flac") {
                        ext = "flac"
                    } else {
                        ext = "m4a"
                    }
                    let dest = FileManager.default.temporaryDirectory
                        .appendingPathComponent("claibum-dsp-\(UUID().uuidString).\(ext)")
                    try? FileManager.default.removeItem(at: dest)
                    if (try? FileManager.default.moveItem(at: tmpDownload, to: dest)) != nil {
                        let localAsset = AVURLAsset(url: dest)
                        let localItem = AVPlayerItem(asset: localAsset)
                        localItem.audioTimePitchAlgorithm = self.currentFXConfig.preservePitch ? .timeDomain : .varispeed
                        if await SoundLabDSP.shared.attachAndWait(to: localItem), localItem.status != .failed {
                            readyItem = localItem
                            usedCachedFile = dest
                            Self.logDSP("URLSession cached tap attached OK ext=\(ext)")
                        } else {
                            Self.logDSP("cached localItem failed err=\(localItem.error?.localizedDescription ?? "nil")")
                            try? FileManager.default.removeItem(at: dest)
                        }
                    }
                } else {
                    Self.logDSP("URLSession download failed for host=\(host)")
                }
            }

            guard let item = readyItem,
                  !Task.isCancelled,
                  self.active, !self.pausedByUser, self.selectionID == gen,
                  self.webView === view,
                  self.currentFXConfig.needsOnlineNativeDSP else {
                if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                return
            }

            let mirror = AVPlayer(playerItem: item)
            mirror.automaticallyWaitsToMinimizeStalling = false
            mirror.volume = Float(self.volume)

            for _ in 0..<80 {
                if Task.isCancelled {
                    if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                    return
                }
                if item.status == .readyToPlay { break }
                if item.status == .failed {
                    Self.logDSP("mirror item became failed: \(item.error?.localizedDescription ?? "nil")")
                    if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                    return
                }
                try? await Task.sleep(for: .milliseconds(40))
            }
            guard !Task.isCancelled,
                  item.status == .readyToPlay,
                  self.active, !self.pausedByUser, self.selectionID == gen,
                  self.webView === view,
                  self.currentFXConfig.needsOnlineNativeDSP else {
                if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                return
            }

            // Atomically grab exact WebView playback time and park WebView <audio>
            let handoffJS = #"""
            (() => {
              const docs = [document];
              for (const f of document.querySelectorAll('iframe')) {
                try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
              }
              const all = [];
              for (const d of docs) {
                const w = d.defaultView;
                all.push(...((w && w.__meltMedia) || []), ...d.querySelectorAll('audio'));
              }
              const a = window.__meltPrimary?.(all);
              if (!a) return -1;
              const t = Number.isFinite(a.currentTime) ? a.currentTime : 0;
              a.__meltDSPMuted = true;
              a.muted = true;
              try { a.pause(); } catch (_) {}
              return t;
            })()
            """#
            let liveTime = ((try? await view.evaluateJavaScript(handoffJS)) as? Double) ?? self.progress
            guard liveTime >= 0 else {
                if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                return
            }

            if liveTime > 0.1 {
                await mirror.seek(to: CMTime(seconds: liveTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            guard !Task.isCancelled,
                  self.active, !self.pausedByUser, self.selectionID == gen,
                  self.currentFXConfig.needsOnlineNativeDSP else {
                if let usedCachedFile { try? FileManager.default.removeItem(at: usedCachedFile) }
                self.teardownDSPMirror(unmuteWebView: true)
                return
            }
            if let oldObs = self.dspMirrorEndObserver {
                NotificationCenter.default.removeObserver(oldObs)
            }
            self.dspMirrorEndObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.dspMirrorActive, !self.pausedByUser, self.selectionID == gen else { return }
                    self.finishCurrent()
                }
            }
            self.dspMirrorPlayer = mirror
            self.dspMirrorURL = src
            self.dspMirrorTempFile = usedCachedFile
            self.dspMirrorActive = true
            self.dspEngineLabel = usedCachedFile != nil ? "native-cached" : "native-stream"
            self.playing = true
            self.loading = false
            self.message = nil
            mirror.volume = Float(self.volume)
            mirror.playImmediately(atRate: Float(self.currentFXConfig.playbackRate))
            Self.logDSP("LIVE HANDOFF SUCCESS engine=\(self.dspEngineLabel) liveTime=\(String(format: "%.2f", liveTime)) audioMix=\(item.audioMix != nil)")
        }
    }

    private func pushFX(to view: WKWebView) {
        guard !currentFXJSON.isEmpty else { return }
        let js = "if (typeof window.__meltApplyAudioFX === 'function') { window.__meltApplyAudioFX(\(currentFXJSON)); }"
        view.evaluateJavaScript(js, completionHandler: nil)
    }

    func seek(_ value: Double) {
        guard value.isFinite else { return }
        let target = duration > 0 ? min(duration, max(0, value)) : max(0, value)
        lastMovingAt = Date()
        if needsReload || resumeOffset != nil { resumeOffset = target }
        if pausedByUser { pausedAtTime = target }
        let knownDuration = duration > 0 ? duration : 0
        // Paint the thumb and clocks immediately; lock briefly so stale polling
        // ticks cannot snap progress backward while WebKit seeks.
        sampleID = nil
        mediaToken = UUID().uuidString
        let token = mediaToken
        observedClockRunning = false
        lastProgress = target
        if target < duration { endHandledFor = nil }
        seekTarget = target
        seekLockUntil = Date().addingTimeInterval(1.4)
        progress = target
        if dspMirrorActive, let mirror = dspMirrorPlayer {
            mirror.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            return
        }
        let script = """
        (() => {
          const target = \(target);
          const knownDuration = \(knownDuration);
          window.__meltToken = '\(token)';
          const docs = [document];
          for (const frame of document.querySelectorAll('iframe')) {
            try {
              if (frame.contentWindow) frame.contentWindow.__meltToken = '\(token)';
              if (frame.contentDocument) docs.push(frame.contentDocument);
            } catch (_) {}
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
        if !pausedByUser {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(120))
                guard let self, self.mediaToken == token, !self.pausedByUser else { return }
                await self.sample()
            }
        }
    }

    /// Arm playback the instant navigation commits (HTML headers arrive) so the
    /// platform's very first audio.play() is NEVER blocked waiting for slow
    /// images/trackers in didFinish.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            guard slot.stage != .blankHotSpare else { return }
            if slot.stage == .loading { slot.stage = .pageReady }
            slot.lastTouchedAt = Date()
            Self.trace("prewarm didCommit url=\(webView.url?.absoluteString ?? "-") song=\(slot.songTitle ?? "-")")
            let titleJSON = (try? JSONEncoder().encode(slot.songTitle ?? "")).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
            let stampWarm = """
            (() => {
              window.__meltPrewarmMode = true;
              window.__meltAllowPlay = false;
              window.__meltUserPaused = false;
              window.__meltExpectedTitle = \(titleJSON);
              if (typeof window.__meltKickIgniter === 'function' && !window.__meltBuffered) {
                window.__meltKickIgniter();
              }
            })()
            """
            webView.evaluateJavaScript(stampWarm) { _, _ in }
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
          window.__meltPrewarmMode = false;
          window.__meltBuffered = false;
          window.__meltToken = '\(token)';
          window.__meltAllowPlay = \(allowFlag);
          window.__meltUserPaused = \(userPausedFlag);
          window.__meltExpectedTitle = \(expectedTitleJSON);
          for (const f of document.querySelectorAll('iframe')) {
            try {
              if (f.contentWindow) {
                f.contentWindow.__meltPrewarmMode = false;
                f.contentWindow.__meltBuffered = false;
                f.contentWindow.__meltToken = '\(token)';
                f.contentWindow.__meltAllowPlay = \(allowFlag);
                f.contentWindow.__meltUserPaused = \(userPausedFlag);
                f.contentWindow.__meltExpectedTitle = \(expectedTitleJSON);
              }
            } catch (_) {}
          }
          if (\(allowFlag) && typeof window.__meltKickIgniter === 'function') {
            window.__meltKickIgniter();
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
        if let accID = accountID {
            let store = webView.configuration.websiteDataStore
            Task { @MainActor in
                await PlatformSessionKeeper.shared.capture(from: store, accountID: accID)
            }
        }
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            Self.trace("prewarm didFinish url=\(webView.url?.absoluteString ?? "-") stage=\(slot.stage.rawValue) song=\(slot.songTitle ?? "-")")
            if slot.stage != .audioBuffered {
                webView.evaluateJavaScript("if (typeof window.__meltKickIgniter === 'function' && !window.__meltBuffered) window.__meltKickIgniter();", completionHandler: nil)
            } else {
                webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
            }
            return
        }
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
        if message.name == "meltAudioSpectrum" {
            guard message.webView === webView, active, !pausedByUser, !mediaSuspended,
                  let arr = message.body as? [NSNumber], arr.count >= 16 else { return }
            var bands = [Float](repeating: 0, count: 32)
            var peak: Float = 0
            for i in 0..<min(32, arr.count) {
                let v = max(0, min(1, arr[i].floatValue))
                bands[i] = v
                if v > peak { peak = v }
            }
            if peak > 0.012 && !mutedForWrongSong && endHandledFor == nil {
                lastSpectrumAudioAt = Date()
                if !playing { playing = true }
                if loading { loading = false }
                if self.message != nil { self.message = nil }
            }
            onSpectrumUpdate?(bands)
            return
        }
        if message.name == "meltMediaClock" {
            guard message.webView === webView, active, navigationCommitted, !pausedByUser,
                  !mediaSuspended, !mutedForWrongSong, endHandledFor == nil,
                  let body = message.body as? [String: Any], body["token"] as? String == mediaToken,
                  let time = body["time"] as? Double, time.isFinite, time >= 0,
                  Date() >= seekLockUntil || abs(time - seekTarget) <= 1.5 else { return }
            if Date() < seekLockUntil && abs(time - seekTarget) <= 1.5 {
                seekLockUntil = .distantPast
            }
            if let length = body["duration"] as? Double, length.isFinite, length > 0, duration != length {
                duration = length
            }
            if lastAudioStartedAt == .distantPast { lastAudioStartedAt = Date() }
            if !playing { playing = true }
            if loading { loading = false }
            if self.message != nil { self.message = nil }
            if progress != time {
                progress = time
                lastMovingAt = Date()
                if time > 0 && (duration <= 0 || time < duration) {
                    observedClockRunning = true
                    clockHasMoved = true
                    lastClock = time
                }
                if time > lastProgress {
                    lastProgress = time
                }
            }
            if time > 2.0 { scheduleLookaheadPrewarm() }
            prepareGaplessHandoffIfNearEnd(time: time, length: duration)
            if dspMirrorActive, let mirror = dspMirrorPlayer {
                let mTime = mirror.currentTime().seconds
                if mTime.isFinite, abs(mTime - time) > 0.65 {
                    mirror.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
            } else if currentFXConfig.needsOnlineNativeDSP && dspMirrorTask == nil {
                syncDSPMirrorIfNeeded()
            }
            return
        }
        if message.name == "meltMediaBuffered" {
            if let senderView = message.webView,
               let slot = warmDecks.first(where: { $0.webView === senderView }) {
                slot.stage = .audioBuffered
                slot.lastTouchedAt = Date()
                prewarmTimeouts.removeValue(forKey: slot.id)?.cancel()
                senderView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
                let elapsedMs = Int(Date().timeIntervalSince(slot.createdAt) * 1000)
                Self.trace("prewarm BUFFERED role=\(slot.role.rawValue) song=\(slot.songTitle ?? "-") in \(elapsedMs)ms")
            }
            return
        }
        if message.name == "meltMediaStarted" {
            guard let view = message.webView, view === webView, let token = message.body as? String,
                  token == mediaToken, !pausedByUser, active, navigationCommitted else { return }
            telemetry.lastStartToAudioMs = Int(Date().timeIntervalSince(loadStartedAt) * 1000)
            Self.trace("AUDIO_READY tier=\(telemetry.lastTier.rawValue) ms=\(telemetry.lastStartToAudioMs) hitRate=\(telemetry.hitRatePercent)% song=\(current?.title ?? "-")")
            lastAudioStartedAt = Date()
            lastMovingAt = Date()
            if !playing { playing = true }
            if loading { loading = false }
            pushFX(to: view)
            syncDSPMirrorIfNeeded()
            // Sample the real clock after the first audio frames, without waiting for the UI timer.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(35))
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
        let minEnd = max(0, min(reportedDuration - 2.5, reportedDuration * 0.96))
        guard active, navigationCommitted, token == mediaToken,
              reportedDuration.isFinite, reportedDuration > 0, reportedTime.isFinite,
              reportedTime >= minEnd, !mutedForWrongSong else { return }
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
        let hasSuccessor = queue.indices.contains(index + 1) || (repeatAll && queue.count > 1) || (shuffle && queue.count > 1)
        guard hasSuccessor else {
            pause()
            return
        }
        skip(1, local: localPlayer, automatic: true)
        if endHandledFor != nil { pause() } // unavailable account or invalid successor
    }

    /// True gapless handoff coordinator:
    /// - At remaining <= 3.0s: silently pre-unsuspend the already-buffered `.nextLookahead`
    ///   WebView (kept paused & muted at 0:00) so the handoff skips async WebKit IPC latency.
    /// - At remaining <= 0.35s: if the next track is already `.audioBuffered` & `preUnsuspended`,
    ///   commit `finishCurrent()` immediately so track B starts with ~0 ms gap!
    private func prepareGaplessHandoffIfNearEnd(time: Double, length: Double) {
        guard providerID == "netease",
              active, playing, !pausedByUser, endHandledFor == nil,
              length.isFinite, length > 10, time.isFinite,
              observedClockRunning, Date() >= seekLockUntil else { return }
        let remaining = length - time
        guard remaining <= 3.5 else { return }

        scheduleLookaheadPrewarm()

        guard let nextIdx = resolvePlannedNextIndex(),
              queue.indices.contains(nextIdx),
              let accID = accountID else { return }
        let nextSong = queue[nextIdx]
        guard let slot = warmDecks.first(where: {
            $0.stage == .audioBuffered && $0.songID == nextSong.id && $0.accountID == accID && $0.providerID == providerID
        }) else { return }

        if !slot.preUnsuspended {
            slot.preUnsuspended = true
            slot.webView.setAllMediaPlaybackSuspended(false, completionHandler: nil)
        }
        if remaining <= 0.35 {
            finishCurrent()
        }
    }

    private func checkEnd(_ snapshot: [String: Any], time: Double, length: Double, running: Bool, previousProgress: Double) -> Bool {
        guard !pausedByUser, length.isFinite, length > 0, time.isFinite else { return false }
        if running {
            prepareGaplessHandoffIfNearEnd(time: time, length: length)
            if endHandledFor != nil { return true }
        }
        let wrappedToStart = observedClockRunning && Date() >= seekLockUntil && length > 5 &&
            previousProgress >= length - 2.5 && time <= 1.5
        if wrappedToStart {
            finishCurrent()
            return true
        }
        if running, time > 0, time < length {
            observedClockRunning = true
            if !clockHasMoved || abs(time - lastClock) > 0.01 {
                lastClock = time
                lastMovingAt = Date()
                clockHasMoved = true
            }
        }
        let hasAudio = snapshot["hasAudio"] as? Bool == true
        let minEnd = max(0, min(length - 2.5, length * 0.96))
        let endedFlag = snapshot["ended"] as? Bool == true
        if observedClockRunning && Date() >= seekLockUntil && length > 5 && endedFlag && time >= minEnd {
            finishCurrent()
            return true
        }
        let silentAtExactEnd = observedClockRunning && Date() >= seekLockUntil && length > 10 &&
            time >= length - 0.35 &&
            Date().timeIntervalSince(lastSpectrumAudioAt) > 0.6 &&
            Date().timeIntervalSince(lastMovingAt) >= 0.45
        if silentAtExactEnd {
            finishCurrent()
            return true
        }
        let stoppedAtEnd = observedClockRunning && !running && Date() >= seekLockUntil && length > 5 &&
            (time >= length - 1.5 || (previousProgress >= length - 2.5 && time <= 1.5))
        let atEnd = hasAudio
            ? ((endedFlag && time >= minEnd) || stoppedAtEnd)
            : (observedClockRunning && !running && Date() >= seekLockUntil && (time >= length - 0.5 || (previousProgress >= length - 2.0 && time <= 1.5)))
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
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            if (error as NSError).code != NSURLErrorCancelled {
                discardWarmDeck(slot)
            }
            return
        }
        guard webView === self.webView, pendingNavigation == nil || pendingNavigation === navigation else { return }
        if (error as NSError).code != NSURLErrorCancelled {
            pendingNavigation = nil
            if recoverNetworkError(error) { return }
            loading = false
            message = nil
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            if (error as NSError).code != NSURLErrorCancelled {
                discardWarmDeck(slot)
            }
            return
        }
        guard webView === self.webView, pendingNavigation == nil || pendingNavigation === navigation else { return }
        if (error as NSError).code != NSURLErrorCancelled {
            pendingNavigation = nil
            if recoverNetworkError(error) { return }
            loading = false
            message = nil
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            discardWarmDeck(slot)
            return
        }
        guard webView === self.webView else { return }
        guard active else { return }
        needsReload = true
        if !pausedByUser { reconnect() }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url,
              (url.scheme == "https" || url.scheme == "http"),
              Self.isAllowedPlatformHost(url.host) else { return nil }
        // Never let QQ Music warm prewarm decks navigate into /player (shared data store would hijack active playback).
        if let slot = warmDecks.first(where: { $0.webView === webView }) {
            if slot.providerID == "qq" { return nil }
            Self.trace("prewarm createWebViewWith url=\(url.absoluteString) song=\(slot.songTitle ?? "-")")
            guard !Self.isOAuthPopupHost(url.host), slot.stage != .audioBuffered else { return nil }
            webView.load(navigationAction.request)
            return nil
        }
        guard webView === self.webView, active, !pausedByUser else { return nil }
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
        let isManagedDeck = webView === self.webView || warmDecks.contains(where: { $0.webView === webView })
        if !isManagedDeck {
            if let accID = accountID {
                let store = webView.configuration.websiteDataStore
                Task { @MainActor in
                    await PlatformSessionKeeper.shared.capture(from: store, accountID: accID)
                }
            }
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
        guard sampleID == nil, !pausedByUser, endHandledFor == nil, active else { return }
        if dspMirrorActive, let mirror = dspMirrorPlayer {
            let mTime = mirror.currentTime().seconds
            if let mDur = mirror.currentItem?.duration.seconds, mDur.isFinite, mDur > 0, duration != mDur {
                duration = mDur
            }
            let mPlaying = !pausedByUser && (mirror.timeControlStatus == .playing || mirror.rate > 0)
            if playing != mPlaying { playing = mPlaying }
            if loading { loading = false }
            if message != nil { message = nil }
            if mTime.isFinite && mTime >= 0 {
                if Date() < seekLockUntil && abs(mTime - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = mTime
                }
                if mTime > 0 {
                    lastMovingAt = Date()
                    observedClockRunning = true
                    clockHasMoved = true
                    lastClock = mTime
                    if mTime > lastProgress { lastProgress = mTime }
                }
                if mPlaying && mTime > 1.0 { scheduleLookaheadPrewarm() }
                prepareGaplessHandoffIfNearEnd(time: mTime, length: duration)
                if duration > 1, mTime >= duration - 0.15 {
                    finishCurrent()
                }
            }
            return
        }
        guard let webView, let song = current else { return }
        if playing && currentFXConfig.needsOnlineNativeDSP && !dspMirrorActive && dspEngineLabel != "webaudio" && dspMirrorTask == nil {
            syncDSPMirrorIfNeeded()
        }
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
            if artworkURL(for: song.id) == nil,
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
                    let endedFlag = (result["ended"] as? Bool) == true
                    let clockAdvanced = mediaTime > lastProgress + 0.01
                    if clockAdvanced {
                        lastMovingAt = Date()
                        clockHasMoved = true
                    }
                    let liveSpectrumNow = Date().timeIntervalSince(lastSpectrumAudioAt) < 1.3
                    let recentMotion = clockHasMoved && Date().timeIntervalSince(lastMovingAt) < 2.2
                    let effectivePlaying = !pausedByUser && !endedFlag && (reportedPlaying || clockAdvanced || liveSpectrumNow || (playing && recentMotion))
                    if playing != effectivePlaying { playing = effectivePlaying }
                    if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                        progress = seekTarget
                    } else {
                        if Date() < seekLockUntil { seekLockUntil = .distantPast }
                        progress = mediaTime
                    }
                    if mediaTime > 0 || effectivePlaying {
                        if loading { loading = false }
                        playerStarted = true
                        if message != nil { message = nil }
                    }
                    let prevProgress = lastProgress
                    lastProgress = mediaTime
                    if checkEnd(result, time: mediaTime, length: mediaDuration, running: effectivePlaying, previousProgress: prevProgress) { return }
                    if playing && mediaTime > 2.0 { scheduleLookaheadPrewarm() }
                }
                if result["playable"] as? Bool == true, mediaTime <= 0, result["playing"] as? Bool != true {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                if Date().timeIntervalSince(loadStartedAt) > 14, loading {
                    loading = false
                    message = nil
                }
                return
            }
            guard path.contains("/player") || result["hasAudio"] as? Bool == true else {
                if Date().timeIntervalSince(loadStartedAt) > 10, loading {
                    loading = false
                    message = nil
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
                if observedClockRunning && duration > 5 && lastProgress >= duration - 3.5 && Date() >= seekLockUntil {
                    finishCurrent()
                    return
                }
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
                    message = nil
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
            let endedFlag = (result["ended"] as? Bool) == true
            if let measured = result["duration"] as? Double, measured != duration { duration = measured }
            let clockJustAdvanced = time > lastProgress + 0.01
            if clockJustAdvanced {
                lastMovingAt = Date()
                clockHasMoved = true
            }
            let liveSpectrumNow = Date().timeIntervalSince(lastSpectrumAudioAt) < 1.3
            let atTrackEnd = observedClockRunning && duration > 10 && time >= duration - 1.5
            let recentClockMotion = !atTrackEnd && clockHasMoved && Date().timeIntervalSince(lastMovingAt) < 2.2
            let recentAudioStart = !atTrackEnd && Date().timeIntervalSince(lastAudioStartedAt) < 1.5
            let effectivePlaying = !pausedByUser && !endedFlag && (reportedPlaying || clockJustAdvanced || liveSpectrumNow || recentClockMotion || recentAudioStart)
            if playing != effectivePlaying { playing = effectivePlaying }
            if !playerStarted { playerStarted = true; setVolume(volume) }
            if !playing && time <= 0.05 {
                await requestStart(in: webView)
                guard sampleID == probe else { return }
            }
            if Date() < seekLockUntil && abs(time - seekTarget) > 1.5 {
                progress = seekTarget
            } else {
                if Date() < seekLockUntil { seekLockUntil = .distantPast }
                progress = time
            }
            if time > lastProgress || time > 0.05 || (playing && duration > 0) || liveSpectrumNow {
                if message != nil { message = nil }
                if loading { loading = false }
                idleTicks = 0
            } else if !playing && progress <= 0.05 {
                idleTicks += 1
            }
            if !loading && playing && time > 2.0 { scheduleLookaheadPrewarm() }
            let prevProgress = lastProgress
            lastProgress = time
            let loginGateVisible = (result["login"] as? Bool) == true
            if !playing && progress <= 0.05 && loginGateVisible && idleTicks >= 5 {
                loading = false
                playing = false
                let providerName = providerID == "netease" ? tr("网易云音乐", "NetEase") : tr("QQ 音乐", "QQ Music")
                message = tr(
                    "\(providerName)登录凭证已过期，请重新扫码登录",
                    "\(providerName) session expired — please sign in again"
                )
                if loginPromptedForSelection != selectionID {
                    loginPromptedForSelection = selectionID
                    let p = providerID
                    onLoginRequired?(p)
                }
                pause()
                return
            }
            if loading && (idleTicks > 32 || (Date().timeIntervalSince(loadStartedAt) > 12 && progress <= 0.05)) {
                loading = false
                message = nil
            }
            if let rawLyrics = result["lyrics"] as? [String], !rawLyrics.isEmpty, domLyrics != rawLyrics {
                domLyrics = rawLyrics
            }
            if let lIdx = result["lyricIndex"] as? Int, domLyricIndex != lIdx {
                domLyricIndex = lIdx
            }
            _ = checkEnd(result, time: time, length: duration, running: playing, previousProgress: prevProgress)
        } catch {
            guard sampleID == probe else { return }
            Self.trace("js error \(error.localizedDescription)")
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
          window.__meltPrewarmMode = false;
          window.__meltBuffered = false;
          window.__meltToken = '\(mediaToken)';
          window.__meltUserPaused = false;
          window.__meltAllowPlay = true;
          window.__meltExpectedTitle = \(expectedTitleJSON);
          for (const f of document.querySelectorAll('iframe')) {
            try {
              if (f.contentWindow) {
                f.contentWindow.__meltPrewarmMode = false;
                f.contentWindow.__meltBuffered = false;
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
        if let outcome, outcome != "none", outcome != "debounced" {
            startIssued = true
            Self.trace("requestStart outcome=\(outcome)")
        }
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
                let endedFlag = (result["ended"] as? Bool) == true
                let clockAdvanced = mediaTime > lastProgress + 0.01
                if clockAdvanced {
                    lastMovingAt = Date()
                    clockHasMoved = true
                }
                let liveSpectrumNow = Date().timeIntervalSince(lastSpectrumAudioAt) < 1.3
                let recentMotion = clockHasMoved && Date().timeIntervalSince(lastMovingAt) < 2.2
                let effectivePlaying = !pausedByUser && !endedFlag && (mediaPlaying || reported || clockAdvanced || liveSpectrumNow || (playing && recentMotion))
                if playing != effectivePlaying { playing = effectivePlaying }
                if Date() < seekLockUntil && abs(mediaTime - seekTarget) > 1.5 {
                    progress = seekTarget
                } else {
                    progress = mediaTime
                }
                let prevProgress = lastProgress
                lastProgress = mediaTime
                if loading { loading = false }
                if message != nil, progress > 0 { message = nil }
                if playing && mediaTime > 1.0 { scheduleLookaheadPrewarm() }
                if !effectivePlaying, mediaTime <= 0 {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                _ = checkEnd(result, time: mediaTime, length: mediaDur, running: effectivePlaying, previousProgress: prevProgress)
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
                let prevProgress = lastProgress
                lastProgress = computed
                loading = false
                if message != nil, progress > 0 { message = nil }
                if playing && computed > 1.0 { scheduleLookaheadPrewarm() }
                if !reported, remaining == duration {
                    await requestStart(in: webView)
                    guard sampleID == probe else { return }
                }
                _ = checkEnd(result, time: computed, length: duration, running: reported, previousProgress: prevProgress)
                return
            }

            await requestStart(in: webView)
            guard sampleID == probe else { return }
            if Date().timeIntervalSince(loadStartedAt) > 11, loading {
                loading = false
                message = nil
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
      if (Date.now() - (window.__meltNeteaseClickAt || 0) < 1800) return 'debounced';
      const play = document.querySelector('#play, .play-sm, [data-action="play"]');
      if (play) { window.__meltNeteaseClickAt = Date.now(); play.click(); return 'play' }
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
    private static func makeResumeScript(targetTime: Double, volume: Double) -> String {
        let clampedTime = targetTime.isFinite && targetTime > 0 ? targetTime : 0
        let clampedVol = min(1, max(0, volume))
        return """
        (() => {
          const targetTime = \(clampedTime);
          const vol = \(clampedVol);
          const docs = [document];
          for (const f of document.querySelectorAll('iframe')) {
            try { if (f.contentDocument) docs.push(f.contentDocument); } catch (_) {}
          }
          for (const d of docs) {
            const w = d.defaultView;
            for (const ctx of ((w && w.__meltAudioContexts) || [])) {
              try { ctx.resume?.().catch(() => {}); } catch (_) {}
            }
          }
          const elements = docs.flatMap(d => [...(d.defaultView?.__meltMedia || []), ...d.querySelectorAll('audio')]);
          const audio = window.__meltPrimary?.(elements);
          if (audio && (audio.currentSrc || audio.src)) {
            for (const other of elements) {
              if (other && other !== audio) {
                try { other.muted = true; other.pause(); } catch (_) {}
              }
            }
            const dur = Number.isFinite(audio.duration) ? audio.duration : 0;
            if (audio.ended && targetTime <= 0.4) {
              audio.currentTime = 0;
            } else if (targetTime > 0.4 && (dur <= 0 || targetTime < dur - 0.5)) {
              if (Math.abs((audio.currentTime || 0) - targetTime) > 1.0) {
                try { audio.currentTime = targetTime; } catch (_) {}
              }
            }
            if (!audio.__meltDSPMuted) audio.muted = false;
            audio.volume = vol;
            window.__meltPlayingAudio = audio;
            const anchorTime = targetTime > 0.4 ? targetTime : (audio.currentTime || 0);
            window.__meltResume = { audio, token: window.__meltToken, src: audio.currentSrc, time: anchorTime };
            if (audio.paused) audio.play().catch(() => {});
            return true;
          }
          const alreadyPlaying = !!document.querySelector('.btn_big_play--pause, .btn_play--pause, .player__btn--pause');
          if (!alreadyPlaying) {
            const button = document.querySelector('#play, .play-sm, [data-action="play"], .btn_big_play:not(.btn_big_play--pause), .btn_play:not(.btn_play--pause)');
            if (button) button.click();
          }
          return true;
        })()
        """
    }

    // A seek immediately followed by suspension can leave WebKit reporting
    // playing + HAVE_ENOUGH_DATA while the clock never moves, or a platform player
    // can snap currentTime back to 0 on resume. Restore the exact paused position once.
    private static let recoverStalledResumeScript = #"""
    (() => {
      const saved = window.__meltResume;
      if (!saved || window.__meltUserPaused || !window.__meltAllowPlay || window.__meltToken !== saved.token) return;
      delete window.__meltResume;
      const e = saved.audio;
      if (!e || window.__meltPlayingAudio !== e || e.currentSrc !== saved.src || e.ended || e.seeking) return;
      if (saved.time > 3.0 && (e.currentTime || 0) < 1.5 && (!Number.isFinite(e.duration) || saved.time < e.duration - 0.5)) {
        try { e.currentTime = saved.time; } catch (_) {}
        if (e.paused) e.play().catch(() => {});
        return;
      }
      if (e.paused || e.readyState < 3 || e.playbackRate <= 0 || Math.abs(e.currentTime - saved.time) > 0.001) return;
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
      // Never click a play/pause toggle if audio is already playing or the player button is already in pause state!
      const isDetail = location.pathname.includes('/songDetail/');
      if (!isDetail && document.querySelector('.btn_big_play--pause, .btn_play--pause')) {
        return 'already-playing';
      }
      if (window.__meltStarted || allMedia.some(e => e?.tagName === 'AUDIO' && !e.paused && !e.ended)) {
        return 'already-playing';
      }
      const visible = e => e && !e.disabled && e.getClientRects().length > 0 &&
        !e.closest('aside,[class*="recommend"],.mod_other,.songlist__item,[class*="playlist__item"]');
      const norm = e => (e.textContent || '').replace(/\s+/g, '');
      if (isDetail) {
        if (Date.now() - (window.__meltDetailClickAt || 0) < 1400) return 'debounced';
        const green = [...document.querySelectorAll('.mod_btn_green, [class*="btn_green"]')].find(visible);
        if (green && visible(green)) { window.__meltDetailClickAt = Date.now(); green.click(); return 'green'; }
      } else {
        const audio = window.__meltPrimary?.(allMedia);
        if (audio && (audio.currentSrc || audio.src) && !audio.ended) {
          try { audio.play().catch(() => {}); return 'media-direct'; } catch (_) {}
        }
        if (Date.now() - (window.__meltPlayerClickAt || 0) < 2000) return 'debounced';
        const timeTxt = (document.querySelector('.player_music__time, #time_show')?.textContent || '').trim();
        const playerHydrated = /\d{1,3}:\d{2}\s*\/\s*\d{1,3}:\d{2}/.test(timeTxt) || document.readyState === 'complete';
        if (!playerHydrated) return 'none';
        const bar = document.querySelector('.btn_big_play:not(.btn_big_play--pause), .btn_play:not(.btn_play--pause), .player__btn--play');
        if (bar && visible(bar)) { window.__meltPlayerClickAt = Date.now(); bar.click(); return 'class'; }
        return 'none';
      }
      const wants = ['开始播放', '立即播放', '继续播放', '播放'];
      const clickables = [...document.querySelectorAll('a,button,[role="button"]')]
        .filter(e => visible(e) && wants.includes(norm(e)));
      const btn = clickables.find(e => norm(e) === '开始播放')
        || clickables.find(e => norm(e) === '立即播放')
        || clickables[clickables.length - 1];
      if (btn) {
        if (isDetail) window.__meltDetailClickAt = Date.now(); else window.__meltPlayerClickAt = Date.now();
        btn.click();
        return 'text:' + norm(btn);
      }
      const bar = document.querySelector('.btn_big_play:not(.btn_big_play--pause), .btn_play:not(.btn_play--pause), .player__btn--play, [class*="btn_play"]:not([class*="pause"]), [class*="play_btn"]:not([class*="pause"])');
      if (bar && visible(bar)) { window.__meltPlayerClickAt = Date.now(); bar.click(); return 'class'; }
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
      } else if (location.pathname.includes('/player')) {
        const gates = [...document.querySelectorAll('.popup_login, .mod_popup, [class*="popup"], [class*="dialog"], [class*="modal"]')];
        const activeGate = gates.find(g => g && g.getClientRects().length > 0 && /QQ登录|微信登录|扫码登录|请先登录/.test(g.textContent || ''));
        login = !!activeGate;
      }
      let time = 0, duration = 0, playing = false;
      const ended = !!media?.ended && !media.seeking && media === window.__meltPlayingAudio;
      const spectrumLive = !!window.__meltSpectrumActive;
      const mainPlayBtn = document.querySelector('.btn_big_play, .btn_play, .player__btn--play, .player__btn--pause');
      const mainPlayBtnShowsPause = !!mainPlayBtn && (/pause/i.test(mainPlayBtn.className || '') || /暂停/.test((mainPlayBtn.title || '') + ' ' + (mainPlayBtn.getAttribute('aria-label') || '') + ' ' + (mainPlayBtn.textContent || '')));
      const pauseActive = mainPlayBtnShowsPause || !!document.querySelector(
        '.btn_big_play--pause, .btn_play--pause, .player__btn--pause, [class*="btn_big_play--pause"], [class*="btn_play--pause"], a[title="暂停"], button[title="暂停"], [aria-label="暂停"]'
      );
      const mediaActuallyPlaying = !!media && !!(media.currentSrc || media.src) && !media.paused && !ended;
      const mediaHasRealClock = !!media && !!(media.currentSrc || media.src) &&
        (mediaActuallyPlaying || (!spectrumLive && !pauseActive && ((Number.isFinite(media.duration) && media.duration > 0) || (media.currentTime || 0) > 0)));
      if (mediaHasRealClock) {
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
          }
        }
        playing = !ended && (pauseActive || spectrumLive);
      } else if (spectrumLive || pauseActive) {
        playing = !ended;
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
      const hasLiveWebAudio = (window.__meltAllRacks || []).some(r => r && r.ctx && r.ctx.state === 'running');
      return { matches: liveMatches, songID, nowPlaying: metaTitle, artwork: cache.art, ready: cache.ready, playable, login, time, duration, playing, hasAudio: !!(mediaHasRealClock || hasLiveWebAudio || (!detail && duration > 0)), ended, sameStream, lyrics: cache.lyrics || [], lyricIndex };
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

/// Hosts both the active and all silently prewarmed WKWebViews inside a live
/// window-attached NSView container so every warm deck gets real layout
/// geometry (getClientRects > 0) and swaps to front with zero detach/reattach.
struct OnlineDeckSurface: NSViewRepresentable {
    let activeWebView: WKWebView?
    let preloadWebView: WKWebView?
    var warmWebViews: [WKWebView] = []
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
        var backgroundViews: [WKWebView] = []
        for v in warmWebViews where v !== activeWebView && !backgroundViews.contains(where: { $0 === v }) {
            backgroundViews.append(v)
        }
        if let pre = preloadWebView, pre !== activeWebView, !backgroundViews.contains(where: { $0 === pre }) {
            backgroundViews.append(pre)
        }
        let desired: [WKWebView] = backgroundViews + [activeWebView].compactMap { $0 }
        for sub in host.subviews where !desired.contains(where: { $0 === sub }) {
            sub.removeFromSuperview()
        }
        let targetBounds = host.bounds.width > 10 && host.bounds.height > 10
            ? host.bounds
            : NSRect(x: 0, y: 0, width: 960, height: 600)
        for pre in backgroundViews {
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
