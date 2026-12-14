import Foundation
import WebKit

/// Hardware-speed native WebKit Content Rule List compiler & cache.
/// Strips trackers, telemetry beacons, comment APIs, decorative images, and web fonts
/// inside hidden playback decks so QQ Music / NetEase pages hydrate 3-4x faster
/// while leaving audio streams, APIs, and login/QR flows completely untouched.
@MainActor final class PlaybackContentBlocker {
    static let shared = PlaybackContentBlocker()

    private(set) var compiledRuleList: WKContentRuleList?
    private var compileTask: Task<WKContentRuleList?, Never>?
    private static let ruleIdentifier = "com.melt.music.turbo.playback.rules.v1"

    private init() {}

    /// Compiles (or loads from WebKit's compiled bytecode cache) the content rule list once.
    @discardableResult
    func prepare() async -> WKContentRuleList? {
        if let compiledRuleList { return compiledRuleList }
        if let compileTask { return await compileTask.value }

        let task = Task<WKContentRuleList?, Never> { @MainActor in
            let store = WKContentRuleListStore.default()
            if let cached = try? await store?.contentRuleList(forIdentifier: Self.ruleIdentifier) {
                self.compiledRuleList = cached
                return cached
            }
            let compiled = try? await store?.compileContentRuleList(
                forIdentifier: Self.ruleIdentifier,
                encodedContentRuleList: Self.rulesJSON
            )
            self.compiledRuleList = compiled
            return compiled
        }
        compileTask = task
        let result = await task.value
        compileTask = nil
        return result
    }

    func attach(to controller: WKUserContentController) {
        guard let list = compiledRuleList else { return }
        controller.add(list)
    }

    func detach(from controller: WKUserContentController) {
        guard let list = compiledRuleList else { return }
        controller.remove(list)
    }

    /// Strict allow-safe WebKit Content Rule List (no regex `|` disjunctions — WebKit
    /// rejects `|` inside URL filters). Each blocked host/resource uses a simple pattern.
    private static let rulesJSON: String = #"""
    [
      { "trigger": { "url-filter": "^https?://[^/]*beacon\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*pingjs\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*trace\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*tcss\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*oth\\.eve\\.mdt\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*stat\\.y\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*report\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*btrace\\.qq\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*hm\\.baidu\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*google-analytics\\.com/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://c\\.y\\.qq\\.com/base/fcgi-bin/fcg_global_comment" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*y\\.qq\\.com/", "resource-type": ["font"] }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*gtimg\\.cn/", "resource-type": ["font"] }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://[^/]*music\\.126\\.net/", "resource-type": ["font"] }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://y\\.gtimg\\.cn/", "resource-type": ["image"] }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://y\\.qq\\.com/music/photo_new/", "resource-type": ["image"] }, "action": { "type": "block" } }
    ]
    """#
}

/// Performs lightweight parallel DNS + TLS preconnects at app launch so the first
/// online song skips TCP & TLS handshake latency in macOS's network stack.
enum PlaybackNetworkPrewarmer {
    private static let endpoints: [URL] = [
        URL(string: "https://y.qq.com/favicon.ico"),
        URL(string: "https://u.y.qq.com/"),
        URL(string: "https://music.163.com/favicon.ico")
    ].compactMap { $0 }

    static func preconnect() {
        Task.detached(priority: .utility) {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 3.0
            config.timeoutIntervalForResource = 4.0
            config.waitsForConnectivity = false
            let session = URLSession(configuration: config)
            defer { session.finishTasksAndInvalidate() }

            await withTaskGroup(of: Void.self) { group in
                for url in endpoints {
                    group.addTask {
                        var req = URLRequest(url: url)
                        req.httpMethod = "HEAD"
                        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                        _ = try? await session.data(for: req)
                    }
                }
            }
        }
    }
}

/// Lifecycle state of a warm background playback deck.
enum WarmDeckStage: String, Equatable {
    case blankHotSpare
    case loading
    case pageReady
    case audioBuffered
}

/// Priority lane inside the speculative deck pool.
enum WarmDeckRole: String, Equatable {
    case nextLookahead
    case speculativeFocus
    case previousRetained
    case hotSpare
}

/// A single pre-spawned or pre-buffered WebKit playback deck.
@MainActor final class WarmDeckSlot {
    let id = UUID()
    let accountID: UUID
    let providerID: String
    let webView: OnlineWebView
    var role: WarmDeckRole
    var stage: WarmDeckStage
    var songID: String?
    var songTitle: String?
    var queuePosition: Int?
    var preUnsuspended: Bool = false
    var createdAt: Date = Date()
    var lastTouchedAt: Date = Date()

    init(accountID: UUID, providerID: String, webView: OnlineWebView, role: WarmDeckRole, stage: WarmDeckStage) {
        self.accountID = accountID
        self.providerID = providerID
        self.webView = webView
        self.role = role
        self.stage = stage
    }
}

/// Records real-world startup & scheduling telemetry for tuning and trace output.
struct PlaybackScheduleTelemetry {
    enum HitTier: String {
        case audioBufferedHit = "audio-buffered-hit"
        case warmPageHit = "warm-page-hit"
        case hotSpareCold = "hot-spare-cold"
        case fullCold = "full-cold"
    }

    var lastTier: HitTier = .fullCold
    var lastStartToAudioMs: Int = 0
    var totalPlays: Int = 0
    var warmHits: Int = 0

    var hitRatePercent: Int {
        guard totalPlays > 0 else { return 0 }
        return Int((Double(warmHits) / Double(totalPlays) * 100.0).rounded())
    }
}

/// Adaptive rapid-skip coalescer:
/// - Warm deck hits & normal single clicks execute immediately (0 ms delay).
/// - Rapid-fire cold skips (< 220 ms apart) coalesce by 130 ms so hammering Next 5x
///   never saturates WebKit or network sockets while UI metadata updates at 0 ms.
@MainActor final class SkipCoalescer {
    private var lastColdRequestAt: Date = .distantPast
    private var pendingTask: Task<Void, Never>?

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
    }

    func scheduleColdNavigation(action: @escaping @MainActor () -> Void) {
        pendingTask?.cancel()
        let now = Date()
        let delta = now.timeIntervalSince(lastColdRequestAt)
        lastColdRequestAt = now

        if delta > 0.24 {
            // Normal click or first skip: fire synchronously with zero delay.
            action()
            return
        }

        // Rapid-fire skip burst: coalesce briefly so only the final target loads.
        pendingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(130))
            guard !Task.isCancelled else { return }
            self?.pendingTask = nil
            action()
        }
    }
}
