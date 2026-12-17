import SwiftUI
import AppKit
import WebKit
import Combine
import CryptoKit
import CoreAudio
import UniformTypeIdentifiers

// MARK: - CoreAudio Output Device Enumeration

private enum CrystalAudioDevices {
    static func listOutputDevices() -> (devices: [[String: String]], defaultUID: String) {
        var result: [[String: String]] = [["value": "", "label": tr("跟随系统默认输出", "System Default Output")]]

        var defaultID = AudioDeviceID(kAudioObjectUnknown)
        var defAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defAddr, 0, nil, &defSize, &defaultID)
        let defaultUID = stringProperty(deviceID: defaultID, selector: kAudioDevicePropertyDeviceUID) ?? ""

        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return (result, defaultUID)
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &dataSize, &ids) == noErr else {
            return (result, defaultUID)
        }

        for id in ids {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize) == noErr,
                  streamSize > 0 else { continue }
            guard let uid = stringProperty(deviceID: id, selector: kAudioDevicePropertyDeviceUID),
                  !uid.isEmpty,
                  let name = stringProperty(deviceID: id, selector: kAudioObjectPropertyName),
                  !name.isEmpty else { continue }
            let suffix = (uid == defaultUID) ? tr(" · 当前默认", " · Default") : ""
            result.append(["value": uid, "label": name + suffix])
        }
        return (result, defaultUID)
    }

    private static func stringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        guard deviceID != kAudioObjectUnknown else { return nil }
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfStr) == noErr else { return nil }
        return cfStr?.takeRetainedValue() as String?
    }
}

// MARK: - Custom URL Scheme Handler (serves local WebUI + same-origin artwork for WebGL2)

private struct SendableSchemeTask: @unchecked Sendable {
    let raw: any WKURLSchemeTask
}

private final class ArtworkSchemeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stoppedTasks = Set<ObjectIdentifier>()
    private var activeTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var remoteCache: [URL: (Data, String)] = [:]

    private static let diskCacheDir: URL? = {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = caches.appendingPathComponent("CrystalArtwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func clearStopped(_ key: ObjectIdentifier) {
        lock.withLock { _ = stoppedTasks.remove(key) }
    }

    func markStopped(_ key: ObjectIdentifier) -> Task<Void, Never>? {
        lock.withLock {
            stoppedTasks.insert(key)
            return activeTasks.removeValue(forKey: key)
        }
    }

    func isStopped(_ key: ObjectIdentifier) -> Bool {
        lock.withLock { stoppedTasks.contains(key) }
    }

    func markCleaned(_ key: ObjectIdentifier) {
        lock.withLock {
            stoppedTasks.remove(key)
            activeTasks.removeValue(forKey: key)
        }
    }

    func setActiveTask(_ key: ObjectIdentifier, task: Task<Void, Never>) {
        lock.withLock { activeTasks[key] = task }
    }

    func getRemote(_ url: URL) -> (Data, String)? {
        lock.withLock { remoteCache[url] }
    }

    func setRemote(_ url: URL, value: (Data, String)) {
        lock.withLock {
            if remoteCache.count > 800 {
                // Evict half instead of wiping all cached covers on sync/scroll
                let keysToDrop = Array(remoteCache.keys.prefix(400))
                for k in keysToDrop { remoteCache.removeValue(forKey: k) }
            }
            remoteCache[url] = value
        }
    }

    static func isValidImageData(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return true } // JPEG
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return true } // PNG
        if data.starts(with: [0x52, 0x49, 0x46, 0x46]) { return true } // WebP
        if data.starts(with: [0x47, 0x49, 0x46, 0x38]) { return true } // GIF
        return false
    }

    func clearAll() {
        lock.withLock { remoteCache.removeAll() }
        if let dir = Self.diskCacheDir {
            try? FileManager.default.removeItem(at: dir)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    var count: Int { lock.withLock { remoteCache.count } }

    func diskStats() -> (bytes: Int64, files: Int) {
        guard let dir = Self.diskCacheDir,
              let items = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return (0, count)
        }
        var total: Int64 = 0
        for item in items {
            let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return (total, max(items.count, count))
    }

    static func diskFile(for remoteURL: URL) -> URL? {
        guard let dir = diskCacheDir else { return nil }
        let digest = SHA256.hash(data: Data(remoteURL.absoluteString.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(hex)
    }

    static func sniffImageMime(_ data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.starts(with: [0x52, 0x49, 0x46, 0x46]) { return "image/webp" }
        return "image/jpeg"
    }
}

// MARK: - Custom Background Image Storage

enum CustomBackgroundStore {
    static var fileURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("CLAibum", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("custom-bg.img")
    }

    static var exists: Bool {
        guard let url = fileURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func loadData() -> Data? {
        guard let url = fileURL else { return nil }
        return try? Data(contentsOf: url)
    }

    static func loadImage() -> NSImage? {
        guard let data = loadData() else { return nil }
        return NSImage(data: data)
    }

    static func save(from sourceURL: URL) -> Bool {
        guard let dest = fileURL,
              let data = try? Data(contentsOf: sourceURL),
              !data.isEmpty else { return false }
        do {
            try data.write(to: dest, options: .atomic)
            let nextVer = UserDefaults.standard.integer(forKey: "crystal.customBgVersion") + 1
            UserDefaults.standard.set(nextVer, forKey: "crystal.customBgVersion")
            return true
        } catch {
            return false
        }
    }

    static func clear() {
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        let nextVer = UserDefaults.standard.integer(forKey: "crystal.customBgVersion") + 1
        UserDefaults.standard.set(nextVer, forKey: "crystal.customBgVersion")
    }
}

// MARK: - Legacy macOS (13–16) Auto Performance Simplification

enum LegacyMacPerf {
    static let modeKey = "crystal.legacyPerfMode"

    static var osVersion: OperatingSystemVersion {
        ProcessInfo.processInfo.operatingSystemVersion
    }

    static var majorVersion: Int {
        osVersion.majorVersion
    }

    static var versionLabel: String {
        let v = osVersion
        if v.patchVersion > 0 {
            return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        }
        return "macOS \(v.majorVersion).\(v.minorVersion)"
    }

    /// Only macOS 13, 14, 15, and 16 trigger automatic effect simplification.
    static var isLegacyMacOS: Bool {
        majorVersion >= 13 && majorVersion <= 16
    }

    static var mode: String {
        let raw = UserDefaults.standard.string(forKey: modeKey) ?? "auto"
        return (raw == "simplified" || raw == "full") ? raw : "auto"
    }

    static var isSimplifiedActive: Bool {
        switch mode {
        case "simplified": return true
        case "full": return false
        default: return isLegacyMacOS
        }
    }

    /// Applies the recommended effect defaults for the current macOS version.
    @discardableResult
    static func applyAutoProfile() -> Bool {
        let defaults = UserDefaults.standard
        defaults.set("auto", forKey: modeKey)
        let simplify = isLegacyMacOS
        if simplify {
            defaults.set("off", forKey: "crystal.particleStyle")
            defaults.set(false, forKey: "crystal.particleAudioReactive")
            defaults.set(4, forKey: "crystal.bgBlur")
            defaults.set(false, forKey: "vinyl3DShowRings")
            defaults.set(false, forKey: "vinyl3DParticles")
            defaults.set("lite", forKey: "ignitionMode")
        } else {
            defaults.set("starlight", forKey: "crystal.particleStyle")
            defaults.set(true, forKey: "crystal.particleAudioReactive")
            defaults.set(12, forKey: "crystal.bgBlur")
            defaults.set(true, forKey: "vinyl3DShowRings")
            defaults.set(true, forKey: "vinyl3DParticles")
            defaults.set("full", forKey: "ignitionMode")
        }
        return simplify
    }
}

final class CrystalSchemeHandler: NSObject, WKURLSchemeHandler, @unchecked Sendable {
    var lookupLocalArtwork: (@MainActor (String) -> Data?)?
    var lookupRemoteArtworkURL: (@MainActor (String) -> URL?)?

    private let box = ArtworkSchemeBox()

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let taskKey = ObjectIdentifier(urlSchemeTask)
        box.clearStopped(taskKey)

        guard let url = urlSchemeTask.request.url else {
            finishWithError(urlSchemeTask, code: 400)
            return
        }

        if url.path == "/artwork" {
            handleArtwork(url: url, task: urlSchemeTask, taskKey: taskKey)
            return
        }

        if url.path == "/custom-bg" {
            if let data = CustomBackgroundStore.loadData(), !data.isEmpty {
                let mime = ArtworkSchemeBox.sniffImageMime(data)
                respond(task: urlSchemeTask, url: url, data: data, mime: mime, noCache: true)
            } else {
                finishWithError(urlSchemeTask, code: 404)
            }
            return
        }

        handleStaticFile(url: url, task: urlSchemeTask)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        let taskKey = ObjectIdentifier(urlSchemeTask)
        box.markStopped(taskKey)?.cancel()
    }

    private func handleStaticFile(url: URL, task: any WKURLSchemeTask) {
        guard let webRoot = Bundle.main.resourceURL?.appendingPathComponent("WebUI").standardizedFileURL else {
            finishWithError(task, code: 404)
            return
        }

        var rel = url.path
        if rel.isEmpty || rel == "/" {
            rel = "/index.html"
        }
        let cleanRel = rel.hasPrefix("/") ? String(rel.dropFirst()) : rel
        let candidate = webRoot.appendingPathComponent(cleanRel).standardizedFileURL
        guard candidate.path.hasPrefix(webRoot.path),
              let data = try? Data(contentsOf: candidate) else {
            finishWithError(task, code: 404)
            return
        }

        respond(task: task, url: url, data: data, mime: mimeType(for: candidate.pathExtension))
    }

    func clearRemoteCache() {
        box.clearAll()
    }

    var remoteCacheCount: Int {
        box.count
    }

    func diskStats() -> (bytes: Int64, files: Int) {
        box.diskStats()
    }

    private func handleArtwork(url: URL, task: any WKURLSchemeTask, taskKey: ObjectIdentifier) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let id = components.queryItems?.first(where: { $0.name == "id" })?.value else {
            finishWithError(task, code: 404)
            return
        }

        let wrapped = SendableSchemeTask(raw: task)
        let localLookup = lookupLocalArtwork
        let remoteLookup = lookupRemoteArtworkURL
        let box = self.box

        let fetchTask = Task.detached(priority: .userInitiated) { [weak self] in
            defer { box.markCleaned(taskKey) }
            if box.isStopped(taskKey) { return }

            let localData = await MainActor.run { localLookup?(id) }
            if let localData, !localData.isEmpty {
                let mime = ArtworkSchemeBox.sniffImageMime(localData)
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.respond(task: wrapped.raw, url: url, data: localData, mime: mime)
                    }
                }
                return
            }

            guard let remoteURL = await MainActor.run(body: { remoteLookup?(id) }) else {
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.finishWithError(wrapped.raw, code: 404)
                    }
                }
                return
            }

            if let cached = box.getRemote(remoteURL) {
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.respond(task: wrapped.raw, url: url, data: cached.0, mime: cached.1)
                    }
                }
                return
            }

            if let fileURL = ArtworkSchemeBox.diskFile(for: remoteURL),
               let diskData = try? Data(contentsOf: fileURL),
               ArtworkSchemeBox.isValidImageData(diskData) {
                let mime = ArtworkSchemeBox.sniffImageMime(diskData)
                box.setRemote(remoteURL, value: (diskData, mime))
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.respond(task: wrapped.raw, url: url, data: diskData, mime: mime)
                    }
                }
                return
            }

            var candidates: [URL] = [remoteURL]
            if remoteURL.absoluteString.contains("T002R500x500M000"),
               let fallback = URL(string: remoteURL.absoluteString.replacingOccurrences(of: "T002R500x500M000", with: "T002R300x300M000")) {
                candidates.append(fallback)
            }

            for candidate in candidates {
                if box.isStopped(taskKey) || Task.isCancelled { return }
                var req = URLRequest(url: candidate, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 12)
                if let host = candidate.host?.lowercased() {
                    if host.contains("qq.com") {
                        req.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
                    } else if host.contains("126.net") || host.contains("163.com") {
                        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
                    }
                }
                req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
                do {
                    let (data, response) = try await URLSession.shared.data(for: req)
                    if box.isStopped(taskKey) || Task.isCancelled { return }
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                    guard (200..<300).contains(status), ArtworkSchemeBox.isValidImageData(data) else { continue }
                    let mime = ArtworkSchemeBox.sniffImageMime(data)
                    box.setRemote(remoteURL, value: (data, mime))
                    if let fileURL = ArtworkSchemeBox.diskFile(for: remoteURL) {
                        try? data.write(to: fileURL, options: .atomic)
                    }
                    await MainActor.run {
                        if !box.isStopped(taskKey) {
                            self?.respond(task: wrapped.raw, url: url, data: data, mime: mime)
                        }
                    }
                    return
                } catch {
                    continue
                }
            }

            await MainActor.run {
                if !box.isStopped(taskKey) {
                    self?.finishWithError(wrapped.raw, code: 404)
                }
            }
        }
        box.setActiveTask(taskKey, task: fetchTask)
    }

    private func respond(task: any WKURLSchemeTask, url: URL, data: Data, mime: String, noCache: Bool = false) {
        let headers: [String: String] = [
            "Content-Type": mime,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": noCache ? "no-cache, no-store, must-revalidate" : "public, max-age=3600",
        ]
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        ) else {
            finishWithError(task, code: 500)
            return
        }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    private func finishWithError(_ task: any WKURLSchemeTask, code: Int) {
        let url = task.request.url ?? URL(string: "crystal-ui://app/")!
        if let response = HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: nil) {
            task.didReceive(response)
        }
        task.didFinish()
    }

    private func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "svg": return "image/svg+xml"
        case "json": return "application/json; charset=utf-8"
        case "woff2": return "font/woff2"
        case "webp": return "image/webp"
        default: return "application/octet-stream"
        }
    }
}

// MARK: - Native Bridge Coordinator

@MainActor
final class CrystalWebBridge: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var webView: WKWebView?
    let schemeHandler = CrystalSchemeHandler()

    var player: Player
    var online: OnlinePlayback
    var apple: AppleMusicSyncManager
    var accounts: MusicAccounts
    var voice: VoiceInput
    var latestTracks: [Track] = []
    var onImportMusic: () -> Void
    var onRescanLocal: () async -> Int
    var onLoadDemo: () -> Void
    var onOpenService: (MusicProvider, MusicAccount) -> Void
    var onOpenApple: () -> Void
    var onOpenVinyl3D: () -> Void
    var onSetAppearance: (Bool) -> Void
    var onVoiceQuery: (String) -> Void

    let unified: UnifiedPlaylist
    var selectedPlaylistId: String = ""
    @Published var showVinyl3D: Bool = false
    private var jsReady = false
    private var localTrackCache: [String: Track] = [:]
    private var onlineSongCache: [String: (song: AccountSong, account: MusicAccount)] = [:]
    private var currentOnlineQueue: [AccountSong] = []
    private var fetchingPlaylists = Set<String>()
    private var syncingServices = Set<String>()
    private var didLaunchAutoScan = false
    private var failedPlaylist: String?
    private var lastTickSignature: String = ""
    private var lastSentLyricsKey: String = ""
    private var lastSpectrumNonZero = false
    private var cachedAudioDevices: [[String: String]] = []
    private var cachedDiskStats: (bytes: Int64, files: Int) = (0, 0)
    private var lastDiskStatsAt: Date = .distantPast
    private var pendingAutoPlayDemo = false

    func invalidateAudioDevicesCache() {
        cachedAudioDevices = []
    }
    private var cancellables = Set<AnyCancellable>()
    private var tickTask: Task<Void, Never>?
    private var appearanceTask: Task<Void, Never>?
    private var voicePollTask: Task<Void, Never>?
    private var lastVoiceSignature: String = ""
    private var observersStarted = false
    private var didAutoCheckUpdates = false
    private var updateTask: Task<Void, Never>?
    private var updateInstallTask: Task<Void, Never>?
    private var autoUpdateLoopTask: Task<Void, Never>?
    private static let artworkIDAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    private static func artworkURLString(for id: String) -> String? {
        guard let encoded = id.addingPercentEncoding(withAllowedCharacters: artworkIDAllowed) else { return nil }
        return "crystal-ui://app/artwork?id=\(encoded)"
    }

    init(
        player: Player,
        online: OnlinePlayback,
        apple: AppleMusicSyncManager,
        accounts: MusicAccounts,
        voice: VoiceInput,
        onImportMusic: @escaping () -> Void,
        onRescanLocal: @escaping () async -> Int = { 0 },
        onLoadDemo: @escaping () -> Void,
        onOpenService: @escaping (MusicProvider, MusicAccount) -> Void,
        onOpenApple: @escaping () -> Void,
        onOpenVinyl3D: @escaping () -> Void = {},
        onSetAppearance: @escaping (Bool) -> Void,
        onVoiceQuery: @escaping (String) -> Void
    ) {
        self.player = player
        self.online = online
        self.apple = apple
        self.unified = UnifiedPlaylist(player: player, online: online, apple: apple, accounts: accounts)
        self.accounts = accounts
        self.voice = voice
        self.onImportMusic = onImportMusic
        self.onRescanLocal = onRescanLocal
        self.onLoadDemo = onLoadDemo
        self.onOpenService = onOpenService
        self.onOpenApple = onOpenApple
        self.onOpenVinyl3D = onOpenVinyl3D
        self.onSetAppearance = onSetAppearance
        self.onVoiceQuery = onVoiceQuery
        super.init()

        unified.lookupLocal = { [weak self] in self?.localTrackCache[$0] }
        unified.notice = { [weak self] in self?.pushNotice($0) }
        unified.changed = { [weak self] in self?.pushLibrarySync() }
        schemeHandler.lookupLocalArtwork = { [weak self] id in
            self?.localTrackCache[id]?.artwork ?? self?.apple.artworkData(for: id)
        }
        schemeHandler.lookupRemoteArtworkURL = { [weak self] id in
            self?.online.artworkURL(for: id)
        }
        let ud = UserDefaults.standard
        if !ud.bool(forKey: "crystal.ultraV3CleanApplied") {
            ud.set("off", forKey: "crystal.ultraStageVisualizer")
            ud.set(0.32, forKey: "crystal.ultraEdgeAura")
            ud.set(true, forKey: "crystal.ultraV3CleanApplied")
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pushLibrarySync()
    }

    func startObserving() {
        guard !observersStarted else { return }
        observersStarted = true
        PlatformSessionKeeper.shared.startKeepAliveLoop()

        #if !MELT_PORTABLE
        CrystalDesktopCenter.shared.onOpenVinyl3D = { [weak self] in
            self?.onOpenVinyl3D()
        }
        #endif
        SoundLabEngine.shared.onTickNotify = { [weak self] in
            self?.pushPlaybackTick(force: true)
        }
        online.onSpectrumUpdate = { [weak self] bands in
            self?.pushSpectrumToWeb(bands)
        }
        online.onLoginRequired = { [weak self] provider in
            guard let self else { return }
            let name = provider == "netease" ? tr("网易云音乐", "NetEase") : tr("QQ 音乐", "QQ Music")
            self.pushNotice(tr(
                "\(name)登录已过期，无法播放。已为你打开登录窗口，请重新扫码。",
                "\(name) session expired and blocked playback. Opening sign-in window."
            ))
            let cardID = provider == "netease" ? "netease" : "qq-music"
            self.handleOpenService(rawID: cardID)
        }
        Timer.publish(every: 0.04, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, self.jsReady else { return }
                if self.online.active {
                    if !self.online.playing {
                        self.pushSpectrumToWeb([Float](repeating: 0, count: 32))
                    }
                } else if self.player.playing {
                    self.pushSpectrumToWeb(SoundLabDSP.shared.snapshotSpectrum())
                } else {
                    self.pushSpectrumToWeb([Float](repeating: 0, count: 32))
                }
            }
            .store(in: &cancellables)
        player.configureAudioMix = { item in
            SoundLabDSP.shared.attach(to: item)
        }
        SoundLabEngine.shared.onFXChanged = { [weak self] cfg in
            guard let self else { return }
            self.player.applyPlaybackSettings(rate: cfg.playbackRate, preservePitch: cfg.preservePitch)
            self.online.applyAudioFX(cfg)
            self.apple.applyAudioFX(cfg)
        }
        // Apply persisted Atmosphere / 8D-9D / Loudness settings on startup
        let initialFX = SoundLabEngine.shared.fxConfig
        player.applyPlaybackSettings(rate: initialFX.playbackRate, preservePitch: initialFX.preservePitch)
        online.applyAudioFX(initialFX)

        accounts.$accounts
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.pushLibrarySync() }
            .store(in: &cancellables)

        online.$artwork
            .debounce(for: .milliseconds(1200), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.pushLibrarySync() }
            .store(in: &cancellables)

        apple.$revision
            .sink { [weak self] _ in self?.pushLibrarySync() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(180), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.pushLibrarySync() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .meltToggleImmersive)
            .sink { [weak self] _ in self?.sendCommand("immersive") }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .meltOpenQuickSwitch)
            .sink { [weak self] _ in self?.sendCommand("search") }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .meltServiceLoggedIn)
            .sink { [weak self] note in
                guard let self,
                      let providerID = note.userInfo?["providerID"] as? String else { return }
                self.handleSyncService(rawID: providerID, silentIfUnchanged: false, isLoginTrigger: true)
            }
            .store(in: &cancellables)

        appearanceTask?.cancel()
        appearanceTask = Task { @MainActor [weak self] in
            var lastMode = self?.appearanceModeValue()
            var lastDark = self?.currentAppearanceIsDark()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled, let self else { return }
                let mode = self.appearanceModeValue()
                let dark = self.currentAppearanceIsDark()
                if mode != lastMode || dark != lastDark {
                    lastMode = mode
                    lastDark = dark
                    self.pushAppearance()
                }
            }
        }

        tickTask?.cancel()
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let running = self?.player.playing == true || self?.online.playing == true || self?.apple.playing == true
                try? await Task.sleep(for: .milliseconds(running ? 100 : 350))
                guard !Task.isCancelled, let self else { return }
                // Send the final pause transition too. Unchanged snapshots are deduplicated.
                self.pushPlaybackTick()
            }
        }

        if !didAutoCheckUpdates {
            didAutoCheckUpdates = true
            autoUpdateLoopTask?.cancel()
            autoUpdateLoopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4))
                while !Task.isCancelled {
                    guard let self else { return }
                    let stillEnabled = (UserDefaults.standard.object(forKey: "crystal.autoCheckUpdates") as? Bool) ?? true
                    if stillEnabled && self.updateInstallTask == nil {
                        self.performUpdateCheck(manual: false)
                    }
                    try? await Task.sleep(for: .seconds(7200))
                }
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "ready":
            jsReady = true
            pushLibrarySync()
            triggerLaunchAutoScanIfNeeded()

        case "startWindowDrag":
            if let event = NSApp.currentEvent, let window = webView?.window {
                window.performDrag(with: event)
            }

        case "setHScrollHover":
            CrystalDesktopCenter.shared.isHorizontalScrollHovered = (body["active"] as? Bool) ?? false

        case "selectPlaylist":
            if let id = body["playlistId"] as? String {
                failedPlaylist = nil
                selectedPlaylistId = id
                UserDefaults.standard.set(id, forKey: "homeMusicSource")
                pushLibrarySync()
            }

        case "toggleUnified":
            guard let id = body["trackId"] as? String else { return }
            if let existing = unified.entries.first(where: { $0.id == id }) {
                unified.toggle(existing)
            } else if let local = localTrackCache[id] {
                unified.toggle(unified.entry(for: local))
            } else if let entry = onlineSongCache[id] {
                unified.toggle(.init(song: entry.song, provider: entry.account.providerID, accountID: entry.account.id))
            }

        case "moveUnified":
            if let id = body["trackId"] as? String, let delta = body["delta"] as? Int, delta == 1 || delta == -1 {
                unified.move(id, by: delta)
            }

        case "playTrack":
            if let id = body["trackId"] as? String {
                playTrack(id: id, position: (body["queueIndex"] as? NSNumber)?.intValue)
            }

        case "speculateTrack":
            if let id = body["trackId"] as? String {
                speculateTrack(id: id, position: (body["queueIndex"] as? NSNumber)?.intValue)
            }

        case "togglePlay":
            if apple.active {
                apple.toggle()
            } else if online.active {
                online.toggle()
            } else if player.current != nil || !player.queue.isEmpty {
                player.toggle()
            } else if let id = body["trackId"] as? String, !id.isEmpty {
                playTrack(id: id, position: (body["queueIndex"] as? NSNumber)?.intValue)
            } else if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
            pushPlaybackTick(force: true)

        case "next":
            if apple.active {
                apple.skip(1, localPlayer: player)
            } else if online.active {
                online.skip(1, local: player)
            } else if player.current != nil || !player.queue.isEmpty {
                player.next()
            } else if let id = body["trackId"] as? String, !id.isEmpty {
                playTrack(id: id, position: (body["queueIndex"] as? NSNumber)?.intValue)
            } else if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
            pushPlaybackTick(force: true)

        case "prev":
            if apple.active {
                apple.skip(-1, localPlayer: player)
            } else if online.active {
                online.skip(-1, local: player)
            } else if player.current != nil || !player.queue.isEmpty {
                player.previous()
            } else if let id = body["trackId"] as? String, !id.isEmpty {
                playTrack(id: id, position: (body["queueIndex"] as? NSNumber)?.intValue)
            } else if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
            pushPlaybackTick(force: true)

        case "seek":
            let liveID = apple.active ? apple.currentSong?.id : (online.active ? online.current?.id : player.current?.id)
            if let id = body["trackId"] as? String, !id.isEmpty, let liveID, !liveID.isEmpty, id != liveID {
                pushPlaybackTick(force: true)
                return
            }
            if let sec = (body["seconds"] as? NSNumber)?.doubleValue {
                if apple.active {
                    apple.seek(sec)
                    pushPlaybackTick(force: true)
                } else if online.active {
                    online.seek(sec)
                    pushPlaybackTick(force: true)
                } else if player.current != nil {
                    player.seek(sec)
                    pushPlaybackTick(force: true)
                }
            }

        case "setVolume":
            if let value = body["value"] as? Double {
                player.volume = value
                online.setVolume(value)
                apple.setVolume(value)
                pushPlaybackTick(force: true)
            }

        case "setShuffle":
            if let value = body["value"] as? Bool {
                player.shuffle = value
                online.shuffle = value
                apple.shuffle = value
                pushPlaybackTick(force: true)
            }

        case "setRepeat":
            if let value = body["value"] as? Bool {
                player.state.repeatMode = value ? .all : .off
                online.repeatAll = value
                apple.repeatAll = value
                pushPlaybackTick(force: true)
            }

        case "setAudioOutputDevice":
            let deviceId = (body["deviceId"] as? String) ?? ""
            UserDefaults.standard.set(deviceId, forKey: "audioOutputDeviceUID")
            player.outputDeviceUID = deviceId.isEmpty ? nil : deviceId
            pushLibrarySync()

        case "setCrossfade":
            if let seconds = body["seconds"] as? Double {
                let clamped = max(0, min(12, seconds))
                UserDefaults.standard.set(clamped, forKey: "crossfadeSeconds")
                player.crossfadeSeconds = clamped
            }

        case "configureIsland":
            PlaybackIsland.shared.configure(body)
            if body["preview"] as? Bool != true {
                // A slider drag should never re-send the library or reset the playing track.
                pushFields(["islandDisplays": PlaybackIsland.shared.settings])
            }

        case "setSetting":
            if let key = body["key"] as? String, let val = body["value"] {
                if [
                    "ignitionEnabled", "ignitionSound", "ignitionMode", "ignitionSpeed",
                    "ignitionTheme", "ignitionStyle", "ignitionSpotlight", "ignitionParticles",
                    "ignitionVolume", "ignitionGlass"
                ].contains(key) {
                    UserDefaults.standard.set(val, forKey: key)
                } else if key == "vinyl3DScale" || key == "spaceVinylScale" {
                    UserDefaults.standard.set(val, forKey: "spaceVinylScale")
                    NotificationCenter.default.post(name: Notification.Name("CLAibumVinylStyleDidChange"), object: nil)
                } else if [
                    "vinyl3DStyle", "vinyl3DForm", "vinyl3DParticleForm", "vinyl3DSpectrumStyle",
                    "vinyl3DRingCount", "vinyl3DShardCount",
                    "vinyl3DCustomPrimary", "vinyl3DCustomSecondary", "vinyl3DCustomAccent",
                    "vinyl3DSpinSpeed", "vinyl3DParticles",
                    "vinyl3DShowRings", "vinyl3DGlow"
                ].contains(key) {
                    UserDefaults.standard.set(val, forKey: key)
                    NotificationCenter.default.post(name: Notification.Name("CLAibumVinylStyleDidChange"), object: nil)
                } else if key == "showIsland", let visible = val as? Bool {
                    PlaybackIsland.shared.setEnabled(visible)
                } else if key == "showMenuBarStatus", let visible = val as? Bool {
                    CrystalDesktopCenter.shared.setMenuBarVisible(visible)
                } else if key == "skipInterval", let sec = (val as? NSNumber)?.doubleValue {
                    CrystalDesktopCenter.shared.setSkipInterval(sec)
                } else if [
                    "dynamicAura", "exclusiveMode", "preloadLossless", "showGrid",
                    "themeAccentKey", "autoCheckUpdates", "updateChannel",
                    "autoPauseOnDisconnect", "autoPauseOnSleep",
                    "trackpadSwipeEnabled", "pinchToTheater",
                    "bgPreset", "bgBlur", "bgDim",
                    "particleStyle", "particleDensity", "particleSpeed", "particleAudioReactive",
                    "legacyPerfMode"
                ].contains(key) {
                    UserDefaults.standard.set(val, forKey: "crystal.\(key)")
                    if key == "legacyPerfMode" {
                        pushLibrarySync()
                    }
                }
            }

        case "pickBackgroundImage":
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff]
            panel.message = tr("选择一张高清图片作为 CLAibum 自定义背景", "Choose an image as your custom CLAibum backdrop")
            if panel.runModal() == .OK, let url = panel.url {
                if CustomBackgroundStore.save(from: url) {
                    UserDefaults.standard.set("custom", forKey: "crystal.bgPreset")
                    pushLibrarySync()
                    pushNotice(tr("已应用自定义背景图片", "Custom background applied"))
                } else {
                    pushNotice(tr("无法读取所选图片，请重试", "Could not read selected image"))
                }
            }

        case "clearBackgroundImage":
            CustomBackgroundStore.clear()
            UserDefaults.standard.set("none", forKey: "crystal.bgPreset")
            pushLibrarySync()
            pushNotice(tr("已恢复默认空间背景", "Restored default spatial backdrop"))

        case "setLanguage":
            if let lang = body["language"] as? String, lang == "zh" || lang == "en" {
                UserDefaults.standard.set(lang, forKey: "language")
                pushLibrarySync()
            }

        case "replayIgnition":
            if let overrideStyle = body["style"] as? String, MeltIgnitionStyle(rawValue: overrideStyle) != nil {
                UserDefaults.standard.set(overrideStyle, forKey: "ignitionStyle")
            }
            let rawMode = (body["mode"] as? String) ?? UserDefaults.standard.string(forKey: "ignitionMode") ?? "full"
            let rawSpeed = UserDefaults.standard.string(forKey: "ignitionSpeed") ?? "standard"
            var mode = MeltIgnitionMode(rawValue: rawMode) ?? .full
            if mode == .direct { mode = .full }
            if LegacyMacPerf.isSimplifiedActive && mode == .full { mode = .lite }
            let speed = MeltIgnitionSpeed(rawValue: rawSpeed) ?? .standard
            MeltIgnitionRunner.shared.begin(mode: mode, speed: speed)

        case "refreshAudioDevices":
            cachedAudioDevices = CrystalAudioDevices.listOutputDevices().devices
            pushLibrarySync()
            pushNotice(tr("已刷新音频输出设备列表", "Audio output devices refreshed"))

        case "checkForUpdates":
            performUpdateCheck(manual: true)

        case "installUpdate":
            if let raw = body["downloadUrl"] as? String, !raw.isEmpty {
                let ver = (body["version"] as? String) ?? ""
                installUpdate(from: raw, version: ver)
            }

        case "toggleDesktopLyrics":
            if let visible = body["visible"] as? Bool {
                DesktopLyricsController.shared.setVisible(visible)
            } else {
                DesktopLyricsController.shared.toggle()
            }
            pushPlaybackTick(force: true)
            pushLibrarySync()
            pushNotice(DesktopLyricsController.shared.isVisible
                ? tr("已开启桌面悬浮液态歌词", "Desktop floating lyrics enabled")
                : tr("已关闭桌面悬浮歌词", "Desktop floating lyrics hidden"))

        case "setEqPreset":
            if let preset = body["preset"] as? String {
                SoundLabEngine.shared.applyPreset(preset)
                pushLibrarySync()
            }

        case "setEqBands":
            if let bands = body["bands"] as? [Double], bands.count == 10 {
                SoundLabEngine.shared.setBands(bands)
                pushLibrarySync()
            }

        case "setAtmospherePreset":
            if let preset = body["preset"] as? String {
                SoundLabEngine.shared.applyAtmospherePreset(preset)
                pushLibrarySync()
            }

        case "setSoundLabFX":
            let fx = (body["fx"] as? [String: Any]) ?? body
            SoundLabEngine.shared.updateFX(from: fx)
            if (body["live"] as? Bool) != true {
                pushFields(["soundLabFX": SoundLabEngine.shared.fxDictionary])
            }

        case "setProConfig":
            let ud = UserDefaults.standard
            if let v = body["enabled"] as? Bool { ud.set(v, forKey: "crystal.proEnabled") }
            if let v = body["finish"] as? String { ud.set(v, forKey: "crystal.ultraFinish") }
            if let v = body["discMaterial"] as? String { ud.set(v, forKey: "crystal.ultraDiscMaterial") }
            if let v = body["islandGlow"] as? Bool { ud.set(v, forKey: "crystal.proIslandGlow") }
            if let v = body["timeKey"] as? Bool { ud.set(v, forKey: "crystal.proTimeKey") }
            if let v = body["customColors"] as? [String], v.count == 3 { ud.set(v, forKey: "crystal.ultraCustomColors") }
            if let v = body["edgeAura"] as? Double { ud.set(v, forKey: "crystal.ultraEdgeAura") }
            if let v = body["stageVisualizer"] as? String { ud.set(v, forKey: "crystal.ultraStageVisualizer") }
            ProAppearanceStore.shared.reload()
            NotificationCenter.default.post(name: Notification.Name("CLAibumVinylStyleDidChange"), object: nil)
            pushLibrarySync()

        case "setSleepTimer":
            let mins = (body["minutes"] as? Int) ?? Int((body["minutes"] as? Double) ?? 0)
            SoundLabEngine.shared.setSleepTimer(minutes: mins)
            pushPlaybackTick(force: true)
            pushLibrarySync()
            if mins > 0 {
                pushNotice(tr("已开启睡眠定时：\(mins) 分钟后渐弱暂停", "Sleep timer set for \(mins) min"))
            } else {
                pushNotice(tr("已取消睡眠定时", "Sleep timer cancelled"))
            }

        case "savePosterImage":
            if let b64 = body["base64"] as? String {
                let name = (body["filename"] as? String) ?? "CLAibum-Vinyl-Poster.png"
                SoundLabEngine.shared.savePosterPNG(base64: b64, suggestedName: name) { [weak self] ok, savedName in
                    Task { @MainActor in
                        if ok, let savedName {
                            self?.pushNotice(tr("海报已保存：\(savedName)", "Poster saved: \(savedName)"))
                        }
                    }
                }
            }

        case "openExternalURL":
            if let raw = body["url"] as? String,
               let url = URL(string: raw),
               url.scheme == "https" {
                NSWorkspace.shared.open(url)
            }

        case "resetSettings":
            let defaults = UserDefaults.standard
            for k in [
                "crystal.dynamicAura", "crystal.exclusiveMode", "crystal.preloadLossless",
                "crystal.showGrid", "crystal.themeAccentKey", "crystal.autoCheckUpdates",
                "crystal.updateChannel", "audioOutputDeviceUID", "crossfadeSeconds",
                "ignitionEnabled", "ignitionSound",
                "crystal.autoPauseOnDisconnect", "crystal.autoPauseOnSleep",
                "crystal.showMenuBarStatus", "crystal.trackpadSwipeEnabled",
                "crystal.pinchToTheater", "crystal.skipInterval",
                "crystal.legacyPerfMode"
            ] {
                defaults.removeObject(forKey: k)
            }
            player.outputDeviceUID = nil
            player.crossfadeSeconds = 0
            PlaybackIsland.shared.reset()
            CrystalDesktopCenter.shared.setMenuBarVisible(true)
            CrystalDesktopCenter.shared.setSkipInterval(15)
            pushLibrarySync()
            pushNotice(tr("已恢复默认设置", "Settings restored to defaults"))

        case "runLegacyPerfScript":
            let simplified = LegacyMacPerf.applyAutoProfile()
            pushLibrarySync()
            if simplified {
                pushNotice(tr(
                    "检测到 \(LegacyMacPerf.versionLabel)（13–16），已自动应用老机简化特效",
                    "Detected \(LegacyMacPerf.versionLabel) (13–16): applied simplified effects"
                ))
            } else {
                pushNotice(tr(
                    "检测到 \(LegacyMacPerf.versionLabel)，无需简化，已保持完整特效",
                    "Detected \(LegacyMacPerf.versionLabel): keeping full visual effects"
                ))
            }

        case "setServiceAutoSync":
            let rawID = (body["providerId"] as? String) ?? ""
            let mapped = mapProviderID(rawID)
            if let enabled = body["enabled"] as? Bool {
                UserDefaults.standard.set(enabled, forKey: "serviceAutoSync.\(mapped)")
                pushLibrarySync()
                if enabled {
                    handleSyncService(rawID: mapped, silentIfUnchanged: false)
                }
            }

        case "loadDemo":
            let autoPlay = (body["autoPlay"] as? Bool) ?? false
            pendingAutoPlayDemo = autoPlay
            selectedPlaylistId = "local"
            UserDefaults.standard.set("local", forKey: "homeMusicSource")
            onLoadDemo()
            DispatchQueue.main.async { [weak self] in
                self?.pushLibrarySync()
            }

        case "openService":
            handleOpenService(rawID: (body["providerId"] as? String) ?? "")

        case "syncService":
            handleSyncService(rawID: (body["providerId"] as? String) ?? "")

        case "scanAllServices":
            handleScanAllServices(silentIfUnchanged: false)

        case "importMusic":
            onImportMusic()

        case "toggleMiniPlayer":
            MeltMiniPlayerController.shared.toggle(player: player)

        case "toggleVoice":
            voice.toggle { [weak self] spoken in
                guard let self else { return }
                self.onVoiceQuery(spoken)
                if let encoded = try? JSONSerialization.data(withJSONObject: [spoken]),
                   let json = String(data: encoded, encoding: .utf8) {
                    let arg = String(json.dropFirst().dropLast())
                    self.webView?.evaluateJavaScript("window.__crystalVoiceResult && window.__crystalVoiceResult(\(arg))", completionHandler: nil)
                }
                self.pushVoiceState(force: true)
            }
            pushVoiceState(force: true)
            if voice.listening {
                startVoicePolling()
            } else {
                voicePollTask?.cancel()
                voicePollTask = nil
            }

        case "cancelVoice":
            voice.cancel()
            voicePollTask?.cancel()
            voicePollTask = nil
            pushVoiceState(force: true)

        case "clearCache":
            schemeHandler.clearRemoteCache()
            cachedDiskStats = (0, 0)
            lastDiskStatsAt = Date()
            pushLibrarySync()

        case "setAppearance":
            if let dark = body["darkMode"] as? Bool {
                onSetAppearance(dark)
                pushAppearance()
            }

        case "setAppearanceMode":
            if let mode = body["mode"] as? String, ["system", "light", "dark"].contains(mode) {
                UserDefaults.standard.set(mode, forKey: "appearance")
                pushAppearance()
            }

        case "setVinylProfile":
            if let rpm = body["rpm"] as? String {
                UserDefaults.standard.set(rpm, forKey: "crystal.vinyl.rpm")
            }
            if let stageWidth = body["stageWidth"] as? Double {
                UserDefaults.standard.set(stageWidth, forKey: "crystal.vinyl.stageWidth")
            }
            if let reverb = body["reverb"] as? Double {
                UserDefaults.standard.set(reverb, forKey: "crystal.vinyl.reverb")
            }
            if let subBass = body["subBass"] as? Double {
                UserDefaults.standard.set(subBass, forKey: "crystal.vinyl.subBass")
            }

        case "openPlaybackPage":
            online.showSource = true

        case "openVinyl3D":
            withAnimation(.easeOut(duration: 0.25)) {
                showVinyl3D = true
            }
            onOpenVinyl3D()

        default:
            break
        }
    }

    private func mapProviderID(_ rawID: String) -> String {
        switch rawID {
        case "qq-music", "qq": return "qq"
        case "apple-music", "apple": return "apple"
        case "netease": return "netease"
        case "kugou": return "kugou"
        case "soda": return "soda"
        case "nas-local", "local": return "local"
        default: return rawID
        }
    }

    private func handleOpenService(rawID: String) {
        let mappedID = mapProviderID(rawID)
        if mappedID == "local" {
            onImportMusic()
            return
        }
        if mappedID == "apple" {
            onOpenApple()
            return
        }
        if let provider = MusicProvider.all.first(where: { $0.id == mappedID }) {
            let account = accounts.current(provider.id) ?? accounts.add(provider.id)
            onOpenService(provider, account)
        }
    }

    private func triggerLaunchAutoScanIfNeeded() {
        guard !didLaunchAutoScan else { return }
        didLaunchAutoScan = true
        Task { @MainActor [weak self] in
            // Give first-track playback and WebKit pipeline warmup full network/CPU priority
            // before launching background playlist auto-scans.
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self else { return }
            while self.online.loading {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
            }
            self.handleScanAllServices(silentIfUnchanged: true)
        }
    }

    private func serviceCardID(for mappedProviderID: String) -> String {
        switch mappedProviderID {
        case "qq": return "qq-music"
        case "apple": return "apple-music"
        case "netease": return "netease"
        case "local": return "nas-local"
        default: return mappedProviderID
        }
    }

    private func setServiceSyncing(_ cardID: String, active: Bool) {
        if active {
            syncingServices.insert(cardID)
        } else {
            syncingServices.remove(cardID)
        }
        pushLibrarySync()
    }

    private func handleScanAllServices(silentIfUnchanged: Bool) {
        var targets: [String] = []
        if let qq = accounts.current("qq"),
           qq.nickname != nil || !qq.playlists.isEmpty || !qq.songs.isEmpty,
           (UserDefaults.standard.object(forKey: "serviceAutoSync.qq") as? Bool ?? true) {
            targets.append("qq")
        }
        if let ne = accounts.current("netease"),
           ne.nickname != nil || !ne.playlists.isEmpty || !ne.songs.isEmpty,
           (UserDefaults.standard.object(forKey: "serviceAutoSync.netease") as? Bool ?? true) {
            targets.append("netease")
        }
        if let ap = accounts.current("apple"),
           ap.nickname != nil || !ap.playlists.isEmpty || !ap.songs.isEmpty,
           (UserDefaults.standard.object(forKey: "serviceAutoSync.apple") as? Bool ?? true) {
            targets.append("apple")
        }
        if !latestTracks.isEmpty && (UserDefaults.standard.object(forKey: "serviceAutoSync.local") as? Bool ?? true) {
            targets.append("local")
        }

        guard !targets.isEmpty else {
            if !silentIfUnchanged {
                pushNotice(tr("当前没有已连接的音源，请先接入音乐平台或导入本地曲目。", "No connected services to scan yet."))
            }
            return
        }

        if !silentIfUnchanged {
            pushNotice(tr("正在重新扫描所有已连接音源的最新收藏专辑…", "Scanning all connected services for new favorite albums…"))
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            var totalAdded = 0
            for provider in targets {
                totalAdded += await self.performServiceScan(mappedID: provider, silentIfUnchanged: true, isLoginTrigger: false, allowPrompt: false)
            }
            self.pushLibrarySync()
            self.online.speculateFirstIfIdle()
            if totalAdded > 0 {
                self.pushNotice(tr("扫描完成：新增 \(totalAdded) 首收藏曲目并已更新专辑墙", "Scan complete: \(totalAdded) new favorite tracks added"))
            } else if !silentIfUnchanged {
                self.pushNotice(tr("扫描完成：全部音源均已是最新收藏", "Scan complete: all connected libraries are up to date"))
            }
        }
    }

    private func handleSyncService(rawID: String, silentIfUnchanged: Bool = false, isLoginTrigger: Bool = false) {
        let mappedID = mapProviderID(rawID)
        let cardID = serviceCardID(for: mappedID)
        guard !syncingServices.contains(cardID) else { return }

        if mappedID == "local" {
            let hasUserLocal = latestTracks.contains { !$0.path.contains("/Resources/Demo/") }
            if !hasUserLocal && !silentIfUnchanged {
                onImportMusic()
                return
            }
        }

        if !silentIfUnchanged {
            let label: String
            switch mappedID {
            case "qq": label = tr("QQ 音乐", "QQ Music")
            case "netease": label = tr("网易云音乐", "NetEase Cloud Music")
            case "apple": label = "Apple Music"
            case "local": label = tr("本地无损曲库", "Local Lossless Library")
            default: label = mappedID
            }
            pushNotice(isLoginTrigger
                ? tr("登录成功，正在自动扫描 \(label) 最新收藏专辑…", "Signed in — scanning \(label) for latest favorite albums…")
                : tr("正在扫描 \(label) 最新收藏专辑…", "Scanning \(label) for new favorite albums…"))
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.performServiceScan(
                mappedID: mappedID,
                silentIfUnchanged: silentIfUnchanged,
                isLoginTrigger: isLoginTrigger,
                allowPrompt: !silentIfUnchanged
            )
        }
    }

    @discardableResult
    private func performServiceScan(
        mappedID: String,
        silentIfUnchanged: Bool,
        isLoginTrigger: Bool,
        allowPrompt: Bool
    ) async -> Int {
        let cardID = serviceCardID(for: mappedID)
        guard !syncingServices.contains(cardID) else { return 0 }
        setServiceSyncing(cardID, active: true)
        defer { setServiceSyncing(cardID, active: false) }

        switch mappedID {
        case "local":
            let added = await onRescanLocal()
            pushLibrarySync()
            if !silentIfUnchanged {
                if added > 0 {
                    pushNotice(tr("本地曲库扫描完成：新增 \(added) 首曲目", "Local scan complete: \(added) new tracks added"))
                } else {
                    pushNotice(tr("本地曲库扫描完成：已是最新（共 \(latestTracks.count) 首）", "Local library is up to date (\(latestTracks.count) tracks)"))
                }
            }
            return added

        case "apple":
            let beforeIDs = Set(accounts.current("apple")?.importedSongs.map(\.id) ?? [])
            await apple.syncAll(allowMusicAppPrompt: allowPrompt)
            pushLibrarySync()
            let afterSongs = accounts.current("apple")?.importedSongs ?? []
            let added = afterSongs.filter { !beforeIDs.contains($0.id) }.count
            if !silentIfUnchanged {
                if added > 0 {
                    pushNotice(tr("Apple Music 扫描完成：新增 \(added) 首喜爱曲目（共 \(afterSongs.count) 首）", "Apple Music scanned: +\(added) favorites (\(afterSongs.count) total)"))
                } else {
                    pushNotice(apple.status)
                }
            }
            return added

        case "qq":
            let account = accounts.current("qq") ?? accounts.add("qq")
            let beforeCanon = Set(account.importedSongs.map { OnlinePlayback.canonicalArtworkKey(for: $0.id) ?? $0.id })
            let localOK = await QQMusicLocal.importIntoAsync(accountID: account.id)
            let webFavOK = await PlaylistImportService.shared.syncQQFavoritesFromWeb(accountID: account.id)
            let webRes = await PlaylistImportService.shared.importMissingAsync(accountID: account.id, force: true)
            pushLibrarySync()
            online.speculateFirstIfIdle()
            let refreshed = accounts.accounts.first(where: { $0.id == account.id })
            let afterSongs = refreshed?.importedSongs ?? []
            let added = afterSongs.filter { !beforeCanon.contains(OnlinePlayback.canonicalArtworkKey(for: $0.id) ?? $0.id) }.count
            let ok = localOK || webFavOK || webRes.done > 0
            if !silentIfUnchanged {
                if ok {
                    if added > 0 {
                        pushNotice(tr("QQ 音乐扫描完成：发现 \(added) 首新收藏（共 \(afterSongs.count) 首）", "QQ Music scanned: +\(added) new favorites (\(afterSongs.count) total)"))
                    } else {
                        pushNotice(tr("QQ 音乐扫描完成：已是最新收藏（共 \(afterSongs.count) 首）", "QQ Music is up to date (\(afterSongs.count) favorites)"))
                    }
                } else if !isLoginTrigger, let provider = MusicProvider.all.first(where: { $0.id == "qq" }) {
                    pushNotice(tr("请先登录 QQ 音乐账号后重试扫描", "Please sign in to QQ Music first"))
                    onOpenService(provider, account)
                }
            }
            return added

        case "netease":
            let account = accounts.current("netease") ?? accounts.add("netease")
            let beforeCanon = Set(account.importedSongs.map { OnlinePlayback.canonicalArtworkKey(for: $0.id) ?? $0.id })
            let ok = await PlaylistImportService.shared.syncAccountFromWeb(accountID: account.id)
            pushLibrarySync()
            online.speculateFirstIfIdle()
            let refreshed = accounts.accounts.first(where: { $0.id == account.id })
            let afterSongs = refreshed?.importedSongs ?? []
            let added = afterSongs.filter { !beforeCanon.contains(OnlinePlayback.canonicalArtworkKey(for: $0.id) ?? $0.id) }.count
            if !silentIfUnchanged {
                if ok {
                    if added > 0 {
                        pushNotice(tr("网易云音乐扫描完成：发现 \(added) 首新收藏（共 \(afterSongs.count) 首）", "NetEase scanned: +\(added) new favorites (\(afterSongs.count) total)"))
                    } else {
                        pushNotice(tr("网易云音乐扫描完成：已是最新收藏（共 \(afterSongs.count) 首）", "NetEase is up to date (\(afterSongs.count) favorites)"))
                    }
                } else if !isLoginTrigger, let provider = MusicProvider.all.first(where: { $0.id == "netease" }) {
                    pushNotice(tr("请先登录网易云音乐账号", "Please sign in to NetEase Cloud Music first"))
                    onOpenService(provider, account)
                }
            }
            return added

        default:
            if !silentIfUnchanged, let provider = MusicProvider.all.first(where: { $0.id == mappedID }) {
                let account = accounts.current(provider.id) ?? accounts.add(provider.id)
                onOpenService(provider, account)
            }
            return 0
        }
    }

    func sendCommand(_ command: String) {
        guard jsReady, let webView else { return }
        webView.evaluateJavaScript("window.__crystalCommand && window.__crystalCommand('\(command)')", completionHandler: nil)
    }

    func pushNotice(_ text: String) {
        guard jsReady, let webView,
              let data = try? JSONSerialization.data(withJSONObject: [text]),
              let arr = String(data: data, encoding: .utf8) else { return }
        let arg = String(arr.dropFirst().dropLast())
        webView.evaluateJavaScript("window.__crystalNotice && window.__crystalNotice(\(arg))", completionHandler: nil)
    }

    private func appearanceModeValue() -> String {
        let raw = UserDefaults.standard.string(forKey: "appearance") ?? "system"
        return raw == "light" || raw == "dark" ? raw : "system"
    }

    private func currentAppearanceIsDark() -> Bool {
        switch appearanceModeValue() {
        case "light": return false
        case "dark": return true
        default:
            return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
    }

    func pushAppearance() {
        pushFields(["darkMode": currentAppearanceIsDark(), "appearanceMode": appearanceModeValue()])
    }

    private func pushFields(_ fields: [String: Any]) {
        guard jsReady, let webView,
              let data = try? JSONSerialization.data(withJSONObject: fields),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__crystalSync && window.__crystalSync(\(json))", completionHandler: nil)
    }

    private func pushUpdateState(_ payload: [String: Any]) {
        guard jsReady, let webView,
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__crystalUpdateState && window.__crystalUpdateState(\(json))", completionHandler: nil)
    }

    private static func isVersion(_ remote: String, newerThan current: String) -> Bool {
        let a = remote.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").compactMap { Int($0) }
        let b = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").compactMap { Int($0) }
        for i in 0..<max(a.count, b.count) {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    func performUpdateCheck(manual: Bool) {
        updateTask?.cancel()
        let shortVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
        let buildNum = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "2"
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = fmt.string(from: Date())

        if manual {
            pushUpdateState([
                "status": "checking",
                "currentVersion": shortVersion,
                "build": buildNum,
                "message": tr("正在检查更新…", "Checking for updates…"),
            ])
        }

        let feedStr = (Bundle.main.infoDictionary?["CrystalUpdateFeedURL"] as? String)
            ?? UserDefaults.standard.string(forKey: "crystal.updateFeedURL")
            ?? ""

        updateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(stamp, forKey: "crystal.lastUpdateCheck")

            if let url = URL(string: feedStr), url.scheme == "https" {
                var req = URLRequest(url: url, timeoutInterval: 8)
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                do {
                    let (data, response) = try await URLSession.shared.data(for: req)
                    if Task.isCancelled { return }
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(code),
                          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let tag = obj["tag_name"] as? String else {
                        self.pushUpdateState([
                            "status": "error",
                            "currentVersion": shortVersion,
                            "build": buildNum,
                            "lastChecked": stamp,
                            "message": tr("暂时无法解析更新信息，请稍后重试", "Unable to parse update feed"),
                        ])
                        if manual { self.pushNotice(tr("检查更新失败，请稍后重试", "Update check failed")) }
                        self.pushLibrarySync()
                        return
                    }
                    let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                    let htmlURL = (obj["html_url"] as? String) ?? ""
                    let rawNotes = ((obj["body"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let releaseNotes = rawNotes.count > 1200 ? String(rawNotes.prefix(1200)) + "…" : rawNotes
                    let assets = (obj["assets"] as? [[String: Any]]) ?? []
                    #if arch(arm64)
                    let archToken = "arm64"
                    #else
                    let archToken = "x86_64"
                    #endif
                    func findAssetURL(_ predicate: (String) -> Bool) -> String? {
                        for asset in assets {
                            guard let name = (asset["name"] as? String)?.lowercased(),
                                  let urlStr = asset["browser_download_url"] as? String,
                                  !urlStr.isEmpty else { continue }
                            if predicate(name) { return urlStr }
                        }
                        return nil
                    }
                    let downloadURL =
                        findAssetURL { $0.hasSuffix(".zip") && $0.contains(archToken) }
                        ?? findAssetURL { $0.hasSuffix(".zip") && $0.contains("claibum") }
                        ?? findAssetURL { $0.hasSuffix(".dmg") && $0.contains(archToken) }
                        ?? findAssetURL { $0.hasSuffix(".dmg") }
                        ?? ""
                    if Self.isVersion(latest, newerThan: shortVersion) {
                        self.pushUpdateState([
                            "status": "available",
                            "currentVersion": shortVersion,
                            "latestVersion": latest,
                            "build": buildNum,
                            "releaseUrl": htmlURL,
                            "downloadUrl": downloadURL,
                            "releaseNotes": releaseNotes,
                            "lastChecked": stamp,
                            "message": tr("发现新版本 v\(latest)", "Update available: v\(latest)"),
                        ])
                        if manual { self.pushNotice(tr("发现新版本 v\(latest)", "New version v\(latest) available")) }
                    } else {
                        self.pushUpdateState([
                            "status": "upToDate",
                            "currentVersion": shortVersion,
                            "latestVersion": shortVersion,
                            "build": buildNum,
                            "lastChecked": stamp,
                            "message": tr("当前已是最新版本 v\(shortVersion)", "You're up to date: v\(shortVersion)"),
                        ])
                        if manual { self.pushNotice(tr("当前已是最新版本 v\(shortVersion)", "Already on latest v\(shortVersion)")) }
                    }
                    self.pushLibrarySync()
                    return
                } catch {
                    if Task.isCancelled { return }
                    self.pushUpdateState([
                        "status": "error",
                        "currentVersion": shortVersion,
                        "build": buildNum,
                        "lastChecked": stamp,
                        "message": tr("网络连接失败，请稍后重试", "Network error while checking updates"),
                    ])
                    if manual { self.pushNotice(tr("检查更新失败，请检查网络连接", "Update check failed")) }
                    self.pushLibrarySync()
                    return
                }
            }

            if manual {
                try? await Task.sleep(for: .milliseconds(420))
                if Task.isCancelled { return }
            }
            self.pushUpdateState([
                "status": "upToDate",
                "currentVersion": shortVersion,
                "latestVersion": shortVersion,
                "build": buildNum,
                "lastChecked": stamp,
                "message": tr("当前已是最新版本 v\(shortVersion)", "Up to date: v\(shortVersion)"),
            ])
            if manual {
                self.pushNotice(tr("当前已是最新版本 v\(shortVersion)", "Already up to date (v\(shortVersion))"))
            }
            self.pushLibrarySync()
        }
    }

    func installUpdate(from rawURL: String, version: String) {
        guard updateInstallTask == nil else { return }
        guard let url = URL(string: rawURL),
              url.scheme == "https",
              let host = url.host?.lowercased(),
              (host == "github.com" || host.hasSuffix(".github.com") || host.hasSuffix(".githubusercontent.com")) else {
            pushUpdateState([
                "status": "error",
                "latestVersion": version,
                "message": tr("更新下载地址无效", "Invalid update download URL"),
            ])
            return
        }

        let shortVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
        let buildNum = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "2"
        let targetAppPath = Bundle.main.bundlePath

        pushUpdateState([
            "status": "downloading",
            "currentVersion": shortVersion,
            "latestVersion": version,
            "build": buildNum,
            "downloadUrl": rawURL,
            "progress": 1,
            "message": tr("正在连接更新服务器…", "Connecting to update server…"),
        ])

        updateInstallTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.updateInstallTask = nil }

            let fm = FileManager.default
            let workDir = URL(fileURLWithPath: "/tmp/claibum-update-\(UUID().uuidString)", isDirectory: true)
            let isZip = url.path.lowercased().hasSuffix(".zip")
            let archiveURL = workDir.appendingPathComponent(isZip ? "update.zip" : "update.dmg")

            do {
                try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
                var req = URLRequest(url: url, timeoutInterval: 300)
                req.setValue("CLAibum/\(shortVersion)", forHTTPHeaderField: "User-Agent")
                let (asyncBytes, response) = try await URLSession.shared.bytes(for: req)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw NSError(domain: "CLAibumUpdate", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("下载更新失败（服务器返回异常）", "Download failed (invalid HTTP status)")])
                }
                let expectedBytes = http.expectedContentLength
                fm.createFile(atPath: archiveURL.path, contents: nil)
                let handle = try FileHandle(forWritingTo: archiveURL)
                defer { try? handle.close() }

                var buffer = Data()
                buffer.reserveCapacity(65536)
                var downloaded: Int64 = 0
                var lastReportedPct = -1
                var lastReportTime = Date.distantPast

                for try await byte in asyncBytes {
                    if Task.isCancelled { return }
                    buffer.append(byte)
                    if buffer.count >= 65536 {
                        handle.write(buffer)
                        downloaded += Int64(buffer.count)
                        buffer.removeAll(keepingCapacity: true)

                        let now = Date()
                        let pct = expectedBytes > 0 ? min(99, max(1, Int((Double(downloaded) / Double(expectedBytes)) * 100.0))) : min(95, max(5, Int(downloaded / 524288) * 5))
                        if pct != lastReportedPct && now.timeIntervalSince(lastReportTime) >= 0.18 {
                            lastReportedPct = pct
                            lastReportTime = now
                            let mb = String(format: "%.1f MB", Double(downloaded) / 1048576.0)
                            self.pushUpdateState([
                                "status": "downloading",
                                "currentVersion": shortVersion,
                                "latestVersion": version,
                                "build": buildNum,
                                "downloadUrl": rawURL,
                                "progress": pct,
                                "message": tr("正在下载更新 \(pct)% (\(mb))", "Downloading update \(pct)% (\(mb))"),
                            ])
                        }
                    }
                }
                if !buffer.isEmpty {
                    handle.write(buffer)
                    downloaded += Int64(buffer.count)
                    buffer.removeAll()
                }
                try handle.close()

                self.pushUpdateState([
                    "status": "installing",
                    "currentVersion": shortVersion,
                    "latestVersion": version,
                    "build": buildNum,
                    "downloadUrl": rawURL,
                    "progress": 100,
                    "message": tr("正在解压并校验安装包…", "Extracting and verifying update…"),
                ])

                let stageDir = workDir.appendingPathComponent("stage", isDirectory: true)
                try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
                let stagedAppPath: String = try await Task.detached(priority: .userInitiated) {
                    func runTool(_ path: String, _ args: [String]) throws {
                        let proc = Process()
                        proc.executableURL = URL(fileURLWithPath: path)
                        proc.arguments = args
                        proc.standardOutput = Pipe()
                        proc.standardError = Pipe()
                        try proc.run()
                        proc.waitUntilExit()
                        guard proc.terminationStatus == 0 else {
                            throw NSError(domain: "CLAibumUpdate", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "Command failed: \(path)"])
                        }
                    }

                    if isZip {
                        try runTool("/usr/bin/ditto", ["-x", "-k", archiveURL.path, stageDir.path])
                    } else {
                        let mountDir = workDir.appendingPathComponent("mnt", isDirectory: true)
                        try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)
                        try runTool("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-mountpoint", mountDir.path, archiveURL.path])
                        defer { try? runTool("/usr/bin/hdiutil", ["detach", "-force", mountDir.path]) }
                        let items = try FileManager.default.contentsOfDirectory(atPath: mountDir.path)
                        guard let appName = items.first(where: { $0.hasSuffix(".app") }) else {
                            throw NSError(domain: "CLAibumUpdate", code: 2, userInfo: [NSLocalizedDescriptionKey: "No .app bundle found in DMG"])
                        }
                        try runTool("/usr/bin/ditto", [mountDir.appendingPathComponent(appName).path, stageDir.appendingPathComponent(appName).path])
                    }

                    let stageItems = try FileManager.default.contentsOfDirectory(atPath: stageDir.path)
                    guard let appName = stageItems.first(where: { $0.hasSuffix(".app") }) else {
                        throw NSError(domain: "CLAibumUpdate", code: 3, userInfo: [NSLocalizedDescriptionKey: "No .app bundle found in update archive"])
                    }
                    let appURL = stageDir.appendingPathComponent(appName)
                    let execExists = FileManager.default.isExecutableFile(atPath: appURL.appendingPathComponent("Contents/MacOS/MELT").path)
                    let plistExists = FileManager.default.fileExists(atPath: appURL.appendingPathComponent("Contents/Info.plist").path)
                    guard execExists && plistExists else {
                        throw NSError(domain: "CLAibumUpdate", code: 4, userInfo: [NSLocalizedDescriptionKey: "Update bundle verification failed"])
                    }
                    return appURL.path
                }.value

                self.pushUpdateState([
                    "status": "installing",
                    "currentVersion": shortVersion,
                    "latestVersion": version,
                    "build": buildNum,
                    "downloadUrl": rawURL,
                    "progress": 100,
                    "message": tr("校验通过，正在安装并重启 CLAibum…", "Verified. Installing and relaunching CLAibum…"),
                ])

                let pid = ProcessInfo.processInfo.processIdentifier
                let scriptURL = URL(fileURLWithPath: "/tmp/claibum-self-update-\(UUID().uuidString).sh")
                let safeTarget = targetAppPath.replacingOccurrences(of: "'", with: "'\\''")
                let safeStaged = stagedAppPath.replacingOccurrences(of: "'", with: "'\\''")
                let safeWork = workDir.path.replacingOccurrences(of: "'", with: "'\\''")
                let safeScript = scriptURL.path.replacingOccurrences(of: "'", with: "'\\''")
                let script = """
#!/bin/zsh
PID=\(pid)
TARGET_APP='\(safeTarget)'
STAGED_APP='\(safeStaged)'
WORK_DIR='\(safeWork)'
SELF_SCRIPT='\(safeScript)'
for i in {1..120}; do
  kill -0 "$PID" 2>/dev/null || break
  sleep 0.25
done
PARENT_DIR="$(dirname "$TARGET_APP")"
if [ -w "$PARENT_DIR" ]; then
  rm -rf "$TARGET_APP" && /usr/bin/ditto "$STAGED_APP" "$TARGET_APP"
else
  /usr/bin/osascript -e "do shell script \"rm -rf '$TARGET_APP' && /usr/bin/ditto '$STAGED_APP' '$TARGET_APP'\" with administrator privileges"
fi
/usr/bin/xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
rm -rf "$WORK_DIR" "$SELF_SCRIPT"
/usr/bin/open -n "$TARGET_APP"
"""
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/zsh")
                launcher.arguments = ["-c", "nohup '\(safeScript)' >/dev/null 2>&1 &"]
                try launcher.run()
                launcher.waitUntilExit()

                try? await Task.sleep(for: .milliseconds(250))
                NSApp.terminate(nil)
            } catch {
                try? fm.removeItem(at: workDir)
                self.pushUpdateState([
                    "status": "error",
                    "currentVersion": shortVersion,
                    "latestVersion": version,
                    "build": buildNum,
                    "downloadUrl": rawURL,
                    "message": tr("自动更新失败：\(error.localizedDescription)", "Auto-update failed: \(error.localizedDescription)"),
                ])
                self.pushNotice(tr("自动更新失败，请点击前往 GitHub 下载", "Auto-update failed. Please download from GitHub."))
            }
        }
    }

    func pushVoiceState(force: Bool = false) {
        guard jsReady, let webView else { return }
        let level = voice.listening ? min(1, max(0, voice.level)) : 0
        let transcript = voice.listening ? voice.transcript : ""
        let sig = "\(voice.listening)|\(Int((level * 100).rounded()))|\(transcript)"
        if !force && sig == lastVoiceSignature { return }
        lastVoiceSignature = sig
        let payload: [String: Any] = [
            "listening": voice.listening,
            "level": level,
            "transcript": transcript,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__crystalVoiceState && window.__crystalVoiceState(\(json))", completionHandler: nil)
    }

    private func startVoicePolling() {
        voicePollTask?.cancel()
        voicePollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled, let self else { return }
                self.pushVoiceState()
                if !self.voice.listening {
                    if let msg = self.voice.message, !msg.isEmpty {
                        self.pushNotice(msg)
                    }
                    self.pushVoiceState(force: true)
                    break
                }
            }
        }
    }

    private var activeQueueIndex: Int {
        unified.position ?? (apple.active ? apple.index : (online.active ? online.index : player.state.index))
    }

    private func speculateTrack(id: String, position: Int? = nil) {
        guard let entry = onlineSongCache[id],
              entry.account.providerID == "qq" || entry.account.providerID == "netease" else { return }
        let queue = currentOnlineQueue.isEmpty ? entry.account.importedSongs : currentOnlineQueue
        let occurrence = position.flatMap { queue.indices.contains($0) && queue[$0].id == id ? $0 : nil }
        online.speculate(entry.song, account: entry.account, queue: queue, position: occurrence)
    }

    private func playTrack(id: String, position: Int? = nil) {
        if selectedPlaylistId == "unified", unified.entries.contains(where: { $0.id == id }) {
            unified.play(id)
            pushPlaybackTick(force: true)
            return
        }
        if let local = localTrackCache[id] {
            let occurrence = position.flatMap { latestTracks.indices.contains($0) && latestTracks[$0].id == id ? $0 : nil }
            if player.stepUnified == nil, !apple.active, !online.active, player.current?.id == local.id,
               occurrence == nil || occurrence == player.state.index {
                if !player.playing { player.resume() }
                pushPlaybackTick(force: true)
                return
            }
            apple.stopPlayback()
            online.stopForLocal()
            player.play(local, in: latestTracks, position: occurrence)
            pushPlaybackTick(force: true)
            return
        }
        if let entry = onlineSongCache[id] {
            let liveAccount = accounts.accounts.first(where: { $0.id == entry.account.id && $0.providerID == entry.account.providerID }) ?? entry.account
            let queue = currentOnlineQueue.isEmpty ? liveAccount.importedSongs : currentOnlineQueue
            let occurrence = position.flatMap { queue.indices.contains($0) && queue[$0].id == id ? $0 : nil }
            if liveAccount.providerID == "apple" {
                if player.stepUnified == nil, apple.active, apple.currentSong?.id == entry.song.id, queue == apple.queue,
                   occurrence == nil || occurrence == apple.index {
                    apple.resume()
                    pushPlaybackTick(force: true)
                    return
                }
                apple.play(entry.song, queue: queue, localPlayer: player, position: occurrence)
            } else {
                if player.stepUnified == nil, online.active, online.currentAccountID == liveAccount.id,
                   online.current?.id == entry.song.id,
                   occurrence == nil || occurrence == online.index || queue != online.queue {
                    if online.playing {
                        pushPlaybackTick(force: true)
                        return
                    }
                    if online.loading && online.loadElapsedSeconds < 5.0 {
                        pushPlaybackTick(force: true)
                        return
                    }
                    if online.progress > 0.1 {
                        online.resume()
                        pushPlaybackTick(force: true)
                        return
                    }
                    // Previous load stalled/failed or hit login gate at 0:00 — fall through to cleanly reload & play.
                }
                apple.stopPlayback()
                online.play(entry.song, account: liveAccount, local: player, queue: queue, position: occurrence)
            }
            pushPlaybackTick(force: true)
        }
    }

    private static func providerDisplayPrefix(_ providerID: String) -> String {
        switch providerID {
        case "qq": return tr("QQ 音乐", "QQ Music")
        case "netease": return tr("网易云", "NetEase")
        case "apple": return "Apple Music"
        case "kugou": return tr("酷狗", "Kugou")
        case "soda": return tr("汽水", "Soda")
        default: return providerID
        }
    }

    private func resolvedSourceSongs() -> (songs: [AccountSong], account: MusicAccount?, isRealSelection: Bool) {
        if selectedPlaylistId == "local" {
            return ([], nil, true)
        }

        // Parse "pl:<uuid>::<playlistURL>"
        if selectedPlaylistId.hasPrefix("pl:") {
            let rest = String(selectedPlaylistId.dropFirst(3))
            if let sep = rest.range(of: "::") {
                let accUUID = String(rest[..<sep.lowerBound])
                let plURL = String(rest[sep.upperBound...])
                if let account = accounts.accounts.first(where: { $0.id.uuidString == accUUID }) {
                    let songs = account.playlistSongs?[plURL] ?? []
                    if songs.isEmpty,
                       let pl = account.playlists.first(where: { $0.id == plURL }),
                       pl.url.hasPrefix("https://"),
                       failedPlaylist != selectedPlaylistId, !fetchingPlaylists.contains(selectedPlaylistId) {
                        let key = selectedPlaylistId
                        fetchingPlaylists.insert(key)
                        pushNotice(tr("正在同步歌单「\(pl.title)」…", "Syncing playlist \"\(pl.title)\"…"))
                        Task { [weak self] in
                            let fetched = await PlaylistImportService.shared.fetch(pl, account: account)
                            self?.fetchingPlaylists.remove(key)
                            guard MusicAccounts.shared.matches(account) else { return }
                            if MusicAccounts.shared.storePlaylistSongs(fetched, playlist: pl, expected: account) {
                                self?.pushNotice(tr("已同步「\(pl.title)」· \(fetched.count) 首歌", "Synced \"\(pl.title)\" · \(fetched.count) songs"))
                            } else {
                                self?.failedPlaylist = key
                                self?.pushNotice(tr("未能读取歌单「\(pl.title)」，请确认已登录对应平台账号", "Could not read playlist \"\(pl.title)\""))
                            }
                            self?.pushLibrarySync()
                        }
                    }
                    return (songs, account, true)
                }
            }
        }

        // Parse "all:<uuid>" or legacy bare "<uuid>"
        let targetUUID = selectedPlaylistId.hasPrefix("all:")
            ? String(selectedPlaylistId.dropFirst(4))
            : selectedPlaylistId
        if let account = accounts.accounts.first(where: { $0.id.uuidString == targetUUID }) {
            let songs = account.importedSongs
            return (songs, account, true)
        }

        return ([], nil, false)
    }

    /// Sends lightweight playback clock / status updates (never resets tracks/albums or triggers DOM snapshot).
    func pushPlaybackTick(force: Bool = false) {
        guard jsReady, let webView else { return }

        let activeEngine: String
        let activeTrackID: String
        let isPlaying: Bool
        let prog: Double
        let dur: Double
        let vol: Double
        var statusMsg: String? = nil

        if apple.active {
            activeEngine = "apple"
            activeTrackID = apple.currentSong?.id ?? ""
            isPlaying = apple.playing
            prog = apple.progress
            dur = apple.duration
            vol = apple.volume
            statusMsg = apple.error
        } else if online.active {
            activeEngine = "online"
            activeTrackID = online.current?.id ?? ""
            isPlaying = online.playing
            prog = online.progress
            dur = online.duration
            vol = online.volume
            if let msg = online.message, !msg.isEmpty { statusMsg = msg }
        } else {
            activeEngine = "local"
            activeTrackID = player.current?.id ?? ""
            isPlaying = player.playing
            prog = player.progress
            dur = player.duration
            vol = player.volume
        }

        let safeProg = prog.isFinite ? prog : 0
        let safeDur = dur.isFinite ? dur : 0
        let roundedProg = Int((safeProg * 10).rounded())
        let roundedVol = Int((vol * 100).rounded())
        let isShuffle = apple.active ? apple.shuffle : (online.active ? online.shuffle : player.shuffle)
        let isRepeat = apple.active ? apple.repeatAll : (online.active ? online.repeatAll : (player.state.repeatMode != .off))
        let lyrics = LyricsEngine.shared
        let lIdx = lyrics.trackID == activeTrackID ? lyrics.activeIndex : -1
        let lyricsKey = "\(activeTrackID)|\(lyrics.revision)"
        let sleepSec = SoundLabEngine.shared.sleepRemainingSec
        let desktopLyricsOn = DesktopLyricsController.shared.isVisible
        var activeArtURL: String? = nil
        if !activeTrackID.isEmpty {
            let hasArt = localTrackCache[activeTrackID]?.artwork != nil
                || apple.artworkData(for: activeTrackID) != nil
                || online.artwork[activeTrackID] != nil
            if hasArt {
                activeArtURL = Self.artworkURLString(for: activeTrackID)
            }
        }
        let sig = "\(activeEngine)|\(activeTrackID)|\(activeQueueIndex)|\(isPlaying)|\(roundedProg)|\(Int(safeDur.rounded()))|\(roundedVol)|\(isShuffle)|\(isRepeat)|\(statusMsg ?? "")|\(lIdx)|\(lyricsKey)|\(activeArtURL ?? "")|\(sleepSec)|\(desktopLyricsOn)"
        if !force && sig == lastTickSignature {
            return
        }
        lastTickSignature = sig

        var payload: [String: Any] = [
            "activeTrackId": activeTrackID,
            "activeQueueIndex": activeQueueIndex,
            "playing": isPlaying,
            "progressSec": safeProg,
            "durationSec": safeDur,
            "volume": vol,
            "shuffle": isShuffle,
            "repeat": isRepeat,
            "desktopLyricsVisible": desktopLyricsOn,
            "sleepTimerRemainingSec": sleepSec,
        ]
        if let activeArtURL {
            payload["activeArtworkUrl"] = activeArtURL
        }
        if let statusMsg {
            payload["statusMessage"] = statusMsg
        } else {
            payload["statusMessage"] = NSNull()
        }
        payload["lyricIndex"] = lIdx
        if lyricsKey != lastSentLyricsKey {
            lastSentLyricsKey = lyricsKey
            payload["lyricCues"] = lyrics.cues(for: activeTrackID)
        }

        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }

        webView.evaluateJavaScript("window.__crystalTick && window.__crystalTick(\(json))", completionHandler: nil)
    }

    private func pushSpectrumToWeb(_ bands: [Float]) {
        guard jsReady, let webView else { return }
        let maxVal = bands.max() ?? 0
        if maxVal < 0.003 {
            guard lastSpectrumNonZero else { return }
            lastSpectrumNonZero = false
            webView.evaluateJavaScript("window.__crystalSpectrum && window.__crystalSpectrum([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])", completionHandler: nil)
            return
        }
        lastSpectrumNonZero = true
        var csv = ""
        csv.reserveCapacity(160)
        for i in 0..<min(32, bands.count) {
            if i > 0 { csv.append(",") }
            let v = max(0, min(1, bands[i]))
            csv.append(String(format: "%.2f", v))
        }
        webView.evaluateJavaScript("window.__crystalSpectrum && window.__crystalSpectrum([\(csv)])", completionHandler: nil)
    }

    /// Steps the home Cover Flow album. Swipes on other sections are ignored.
    func stepAlbum(_ delta: Int) {
        // WebUI owns the page guard: it only steps Cover Flow when the visible page is home,
        // so we can fire immediately instead of waiting for an evaluateJavaScript round trip.
        sendCommand(delta > 0 ? "albumNext" : "albumPrev")
    }

    /// Streams one trackpad delta to the WebUI Cover Flow. The covers stay pinned
    /// during the gesture; the accumulated distance only decides the single step
    /// taken when the gesture ends.
    func albumScroll(_ delta: CGFloat, ended: Bool) {
        guard jsReady, let webView else { return }
        let payload: [String: Any] = ["delta": Double(delta), "ended": ended]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__crystalAlbumScroll && window.__crystalAlbumScroll(\(json))",
                                   completionHandler: nil)
    }

    /// Moves the WebUI one page left/right. Used by two-finger trackpad swipes and ⌘[ / ⌘].
    func navigateSection(step: Int) {
        let cmd = step > 0 ? "navNext" : "navPrev"
        sendCommand(cmd)
    }

    /// Handles Mac media key fallback when no playback engine has started yet.
    func triggerNativeTransport(_ action: String) {
        if selectedPlaylistId == "unified" {
            if let first = unified.entries.first { unified.play(first.id) }
            return
        }
        switch action {
        case "togglePlay":
            if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
        case "next":
            if currentOnlineQueue.count > 1 {
                playTrack(id: currentOnlineQueue[1].id)
            } else if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
        case "prev":
            if let first = currentOnlineQueue.first {
                playTrack(id: first.id)
            } else if let firstLocal = latestTracks.first {
                playTrack(id: firstLocal.id)
            }
        default:
            break
        }
    }

    func pushLibrarySync() {
        guard jsReady, let webView else { return }

        let localTracks = latestTracks
        localTrackCache = Dictionary(uniqueKeysWithValues: localTracks.map { ($0.id, $0) })

        var playlists: [[String: Any]] = []
        var firstOnlineOption: String? = nil

        for acc in accounts.accounts where acc.providerID != "local" {
            var prefix = Self.providerDisplayPrefix(acc.providerID)
            if accounts.accounts.contains(where: { $0.providerID == acc.providerID && $0.id != acc.id }) {
                prefix += " · " + (acc.nickname ?? acc.label)
            }
            let imported = acc.importedSongs
            let hasAnyContent = !imported.isEmpty || !acc.playlists.isEmpty
            guard hasAnyContent else { continue }

            if !imported.isEmpty {
                let allID = "all:\(acc.id.uuidString)"
                if firstOnlineOption == nil { firstOnlineOption = allID }
                playlists.append([
                    "value": allID,
                    "label": "\(prefix) · \(tr("全部歌曲", "All Songs")) · \(imported.count)",
                    "count": imported.count,
                ])
            }
            for pl in acc.playlists {
                let count = acc.importedCount(for: pl)
                let plID = "pl:\(acc.id.uuidString)::\(pl.id)"
                if firstOnlineOption == nil && count > 0 { firstOnlineOption = plID }
                let label = count > 0
                    ? "\(prefix) · \(libraryTitle(pl.title)) · \(count)"
                    : "\(prefix) · \(libraryTitle(pl.title)) (\(tr("点击同步", "Sync")))"
                playlists.append([
                    "value": plID,
                    "label": label,
                    "count": count,
                ])
            }
        }

        playlists.append([
            "value": "local",
            "label": "\(tr("本地音乐", "Local Music")) · \(localTracks.count)",
            "count": localTracks.count,
        ])

        playlists.insert([
            "value": "unified",
            "label": "\(tr("统一歌单", "Unified Playlist")) · \(unified.entries.count)",
            "count": unified.entries.count,
        ], at: 0)

        // Upgrade legacy bare UUID homeMusicSource -> "all:<uuid>"
        if selectedPlaylistId.isEmpty {
            var saved = UserDefaults.standard.string(forKey: "homeMusicSource") ?? ""
            if !saved.isEmpty && !saved.hasPrefix("all:") && !saved.hasPrefix("pl:") && saved != "local" && saved != "unified" {
                saved = "all:\(saved)"
            }
            if playlists.contains(where: { ($0["value"] as? String) == saved }) {
                selectedPlaylistId = saved
            } else if let firstOnline = firstOnlineOption {
                selectedPlaylistId = firstOnline
            } else {
                selectedPlaylistId = "local"
            }
        } else if !playlists.contains(where: { ($0["value"] as? String) == selectedPlaylistId }) {
            selectedPlaylistId = firstOnlineOption ?? "local"
        }

        onlineSongCache.removeAll()
        currentOnlineQueue = []
        var trackPayloads: [[String: Any]] = []

        let source = resolvedSourceSongs()
        if selectedPlaylistId == "unified" {
            for (idx, entry) in unified.entries.enumerated() {
                let song = entry.song
                let track = localTrackCache[song.id]
                var item: [String: Any] = [
                    "id": song.id, "rawId": song.id, "index": idx + 1,
                    "source": entry.provider, "title": song.title, "artist": song.artist, "album": song.album,
                    "durationSec": track?.duration ?? 0,
                ]
                if let account = entry.accountID { item["accountId"] = account.uuidString }
                if track?.artwork != nil || apple.artworkData(for: song.id) != nil || online.artworkURL(for: song.id) != nil {
                    item["artworkUrl"] = Self.artworkURLString(for: song.id)
                }
                trackPayloads.append(item)
            }
        } else if selectedPlaylistId != "local", let selectedAccount = source.account {
            let visibleOnline = source.songs
            currentOnlineQueue = visibleOnline
            if ProcessInfo.processInfo.environment["MELT_TRACE_PLAY"] != nil {
                let head = visibleOnline.prefix(6).map { $0.title }.joined(separator: " -> ")
                FileHandle.standardError.write("[melt] queue head: \(head)\n".data(using: .utf8)!)
            }
            for (idx, song) in visibleOnline.enumerated() {
                onlineSongCache[song.id] = (song, selectedAccount)
                var item: [String: Any] = [
                    "id": song.id,
                    "rawId": song.id,
                    "source": selectedAccount.providerID,
                    "accountId": selectedAccount.id.uuidString,
                    "index": idx + 1,
                    "title": song.title,
                    "artist": song.artist,
                    "album": song.album,
                    "durationSec": (online.current?.id == song.id && online.duration > 0) ? online.duration : 210,
                ]
                let hasLocalArt = apple.artworkData(for: song.id) != nil
                if (hasLocalArt || online.artworkURL(for: song.id) != nil),
                   let artURL = Self.artworkURLString(for: song.id) {
                    item["artworkUrl"] = artURL
                }
                trackPayloads.append(item)
            }
        } else {
            for (idx, t) in localTracks.prefix(500).enumerated() {
                var item: [String: Any] = [
                    "id": t.id,
                    "rawId": t.id,
                    "source": t.source,
                    "index": idx + 1,
                    "title": t.title,
                    "artist": t.artist,
                    "album": t.album,
                    "durationSec": max(1, t.duration),
                ]
                if t.artwork != nil,
                   let artURL = Self.artworkURLString(for: t.id) {
                    item["artworkUrl"] = artURL
                }
                trackPayloads.append(item)
            }
        }

        func connectedAccount(_ provider: String) -> MusicAccount? {
            guard let account = accounts.current(provider),
                  account.nickname != nil || !account.songs.isEmpty || !account.playlists.isEmpty else { return nil }
            return account
        }
        let qqAcc = connectedAccount("qq")
        let qqSongs = qqAcc?.importedSongs.count ?? 0
        let qqLists = qqAcc?.playlists.count ?? 0
        let qqConnected = qqAcc != nil

        let neteaseAcc = connectedAccount("netease")
        let neSongs = neteaseAcc?.importedSongs.count ?? 0
        let neLists = neteaseAcc?.playlists.count ?? 0
        let neteaseConnected = neteaseAcc != nil

        let appleAcc = connectedAccount("apple")
        let apSongs = appleAcc?.importedSongs.count ?? 0
        let apLists = appleAcc?.playlists.count ?? 0
        let appleConnected = appleAcc != nil

        let qqAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.qq") as? Bool ?? qqConnected
        let apAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.apple") as? Bool ?? appleConnected
        let neAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.netease") as? Bool ?? neteaseConnected
        let localAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.local") as? Bool ?? true

        let servicePayloads: [[String: Any]] = [
            [
                "id": "qq-music",
                "name": tr("QQ 音乐", "QQ Music"),
                "subtitle": syncingServices.contains("qq-music")
                    ? tr("正在扫描最新「我喜欢」收藏专辑…", "Scanning latest Favorites…")
                    : (qqAcc?.status ?? tr("臻品母带 · 个人歌单与本地曲库同步", "Hi-Res · Personal playlists & local library sync")),
                "badge": "Hi-Res",
                "badgeClass": "bg-emerald-600 text-white",
                "auraGradient": "radial-gradient(circle at 24% 20%, rgba(16, 185, 129, 0.46), rgba(56, 189, 248, 0.18) 58%, transparent 80%)",
                "tracksCount": qqConnected ? "\(playlistsLabel(qqLists)) · \(songsLabel(qqSongs))" : tr("等待登录连接", "Sign in to connect"),
                "connected": qqConnected,
                "autoSync": qqAutoSync,
                "syncing": syncingServices.contains("qq-music"),
            ],
            [
                "id": "apple-music",
                "name": "Apple Music",
                "subtitle": (syncingServices.contains("apple-music") || apple.busy)
                    ? apple.status
                    : (appleAcc?.status ?? tr("空间音频 · 系统音乐与资料库同步", "Spatial Audio · System Music & library sync")),
                "badge": appleConnected ? "Synced" : "Spatial",
                "badgeClass": appleConnected ? "bg-rose-600 text-white" : "bg-rose-500/75 text-white",
                "auraGradient": "radial-gradient(circle at 75% 22%, rgba(244, 63, 94, 0.44), rgba(168, 85, 247, 0.22) 58%, transparent 80%)",
                "tracksCount": appleConnected ? "\(playlistsLabel(apLists)) · \(songsLabel(apSongs))" : tr("点击接入或同步", "Click to connect or sync"),
                "connected": appleConnected,
                "autoSync": apAutoSync,
                "syncing": syncingServices.contains("apple-music") || apple.busy,
            ],
            [
                "id": "netease",
                "name": tr("网易云音乐", "NetEase Cloud Music"),
                "subtitle": syncingServices.contains("netease")
                    ? tr("正在扫描最新「喜欢的音乐」…", "Scanning latest Favorites…")
                    : (neteaseAcc?.status ?? tr("云盘收藏 · 黑胶歌单与个人主页同步", "Cloud library · Playlists & profile sync")),
                "badge": "Cloud",
                "badgeClass": "bg-violet-600 text-white",
                "auraGradient": "radial-gradient(circle at 28% 76%, rgba(139, 92, 246, 0.46), rgba(99, 102, 241, 0.22) 58%, transparent 80%)",
                "tracksCount": neteaseConnected ? "\(playlistsLabel(neLists)) · \(songsLabel(neSongs))" : tr("待授权登录", "Sign in required"),
                "connected": neteaseConnected,
                "autoSync": neAutoSync,
                "syncing": syncingServices.contains("netease"),
            ],
            [
                "id": "nas-local",
                "name": tr("本地无损音乐库", "Local Lossless Library"),
                "subtitle": syncingServices.contains("nas-local")
                    ? tr("正在重新扫描本地音乐目录…", "Scanning local music folders…")
                    : tr("FLAC / WAV / ALAC 本地母带直读", "Direct local FLAC / WAV / ALAC playback"),
                "badge": "Local",
                "badgeClass": "bg-sky-600 text-white",
                "auraGradient": "radial-gradient(circle at 76% 74%, rgba(14, 165, 233, 0.46), rgba(45, 212, 191, 0.20) 58%, transparent 80%)",
                "tracksCount": "\(localTracks.count) \(tr("首本地曲目", localTracks.count == 1 ? "local track" : "local tracks"))",
                "connected": true,
                "autoSync": localAutoSync,
                "syncing": syncingServices.contains("nas-local") || player.importing,
            ],
        ]

        let activeTrackID: String
        let isPlaying: Bool
        let prog: Double
        let dur: Double
        let vol: Double
        var statusMsg: String? = nil

        if apple.active {
            activeTrackID = apple.currentSong?.id ?? ""
            isPlaying = apple.playing
            prog = apple.progress
            dur = apple.duration
            vol = apple.volume
            statusMsg = apple.error
        } else if online.active {
            activeTrackID = online.current?.id ?? ""
            isPlaying = online.playing
            prog = online.progress
            dur = online.duration
            vol = online.volume
            if let m = online.message, !m.isEmpty { statusMsg = m }
        } else {
            activeTrackID = player.current?.id ?? ""
            isPlaying = player.playing
            prog = player.progress
            dur = player.duration
            vol = player.volume
        }

        let dark = currentAppearanceIsDark()
        if cachedAudioDevices.isEmpty {
            cachedAudioDevices = CrystalAudioDevices.listOutputDevices().devices
        }
        let selectedAudio = UserDefaults.standard.string(forKey: "audioOutputDeviceUID") ?? ""
        if Date().timeIntervalSince(lastDiskStatsAt) > 30 {
            cachedDiskStats = schemeHandler.diskStats()
            lastDiskStatsAt = Date()
        }
        let disk = cachedDiskStats
        let formattedSize = ByteCountFormatter.string(fromByteCount: disk.bytes, countStyle: .file)
        let cacheLabel = "\(formattedSize) · \(disk.files) \(tr("张高清封面", disk.files == 1 ? "cover" : "covers"))"

        var payload: [String: Any] = [
            "language": MeltLocale.isEnglish ? "en" : "zh",
            "playlists": playlists,
            "selectedPlaylistId": selectedPlaylistId,
            "unifiedTrackIds": unified.entries.map(\.id),
            "hasRealTracks": selectedPlaylistId == "unified" || (selectedPlaylistId == "local" ? !localTracks.isEmpty : source.isRealSelection),
            "tracks": trackPayloads,
            "activeTrackId": activeTrackID,
            "activeQueueIndex": activeQueueIndex,
            "playing": isPlaying,
            "progressSec": prog.isFinite ? prog : 0,
            "durationSec": dur.isFinite ? dur : 0,
            "volume": vol,
            "shuffle": player.shuffle,
            "repeat": player.state.repeatMode != .off,
            "services": servicePayloads,
            "darkMode": dark,
            "appearanceMode": appearanceModeValue(),
            "cacheCount": disk.files,
            "cacheLabel": cacheLabel,
            "audioDevices": cachedAudioDevices,
            "selectedAudioDevice": selectedAudio,
            "crossfade": UserDefaults.standard.double(forKey: "crossfadeSeconds"),
            "dynamicAura": (UserDefaults.standard.object(forKey: "crystal.dynamicAura") as? Bool) ?? true,
            "exclusiveMode": (UserDefaults.standard.object(forKey: "crystal.exclusiveMode") as? Bool) ?? false,
            "preloadLossless": (UserDefaults.standard.object(forKey: "crystal.preloadLossless") as? Bool) ?? true,
            "appVersion": (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0",
            "appBuild": (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "2",
            "autoCheckUpdates": (UserDefaults.standard.object(forKey: "crystal.autoCheckUpdates") as? Bool) ?? true,
            "updateChannel": UserDefaults.standard.string(forKey: "crystal.updateChannel") ?? "stable",
            "lastUpdateCheck": UserDefaults.standard.string(forKey: "crystal.lastUpdateCheck") ?? "",
            "ignitionEnabled": (UserDefaults.standard.object(forKey: "ignitionEnabled") as? Bool) ?? true,
            "ignitionSound": (UserDefaults.standard.object(forKey: "ignitionSound") as? Bool) ?? true,
            "ignitionMode": UserDefaults.standard.string(forKey: "ignitionMode") ?? "full",
            "ignitionSpeed": UserDefaults.standard.string(forKey: "ignitionSpeed") ?? "standard",
            "ignitionTheme": UserDefaults.standard.string(forKey: "ignitionTheme") ?? "orbital",
            "ignitionStyle": UserDefaults.standard.string(forKey: "ignitionStyle") ?? MeltIgnitionStyle.grandOdyssey.rawValue,
            "ignitionSpotlight": (UserDefaults.standard.object(forKey: "ignitionSpotlight") as? Double) ?? 1.0,
            "ignitionParticles": (UserDefaults.standard.object(forKey: "ignitionParticles") as? Double) ?? 0.65,
            "ignitionVolume": (UserDefaults.standard.object(forKey: "ignitionVolume") as? Double) ?? 0.72,
            "vinyl3DStyle": UserDefaults.standard.string(forKey: "vinyl3DStyle") ?? "arcane",
            "vinyl3DForm": UserDefaults.standard.string(forKey: "vinyl3DForm") ?? "vinyl",
            "vinyl3DParticleForm": UserDefaults.standard.string(forKey: "vinyl3DParticleForm") ?? "stardust",
            "vinyl3DSpectrumStyle": UserDefaults.standard.string(forKey: "vinyl3DSpectrumStyle") ?? "bars",
            "vinyl3DRingCount": (UserDefaults.standard.object(forKey: "vinyl3DRingCount") as? Int) ?? 2,
            "vinyl3DShardCount": (UserDefaults.standard.object(forKey: "vinyl3DShardCount") as? Int) ?? 12,
            "vinyl3DCustomPrimary": UserDefaults.standard.string(forKey: "vinyl3DCustomPrimary") ?? "#60a5fa",
            "vinyl3DCustomSecondary": UserDefaults.standard.string(forKey: "vinyl3DCustomSecondary") ?? "#a855f7",
            "vinyl3DCustomAccent": UserDefaults.standard.string(forKey: "vinyl3DCustomAccent") ?? "#f472b6",
            "vinyl3DScale": (UserDefaults.standard.object(forKey: "spaceVinylScale") as? Double) ?? 1.0,
            "vinyl3DSpinSpeed": (UserDefaults.standard.object(forKey: "vinyl3DSpinSpeed") as? Double) ?? 1.0,
            "vinyl3DParticles": (UserDefaults.standard.object(forKey: "vinyl3DParticles") as? Bool) ?? true,
            "vinyl3DShowRings": (UserDefaults.standard.object(forKey: "vinyl3DShowRings") as? Bool) ?? true,
            "vinyl3DGlow": (UserDefaults.standard.object(forKey: "vinyl3DGlow") as? Double) ?? 1.0,
            "hasCustomBg": CustomBackgroundStore.exists,
            "customBgVersion": UserDefaults.standard.integer(forKey: "crystal.customBgVersion"),
            "bgPreset": UserDefaults.standard.string(forKey: "crystal.bgPreset") ?? (CustomBackgroundStore.exists ? "custom" : "none"),
            "bgBlur": (UserDefaults.standard.object(forKey: "crystal.bgBlur") as? Double) ?? (LegacyMacPerf.isSimplifiedActive ? 4 : 18),
            "bgDim": (UserDefaults.standard.object(forKey: "crystal.bgDim") as? Double) ?? 55,
            "particleStyle": UserDefaults.standard.string(forKey: "crystal.particleStyle") ?? (LegacyMacPerf.isSimplifiedActive ? "off" : "starlight"),
            "particleDensity": (UserDefaults.standard.object(forKey: "crystal.particleDensity") as? Double) ?? 55.0,
            "particleSpeed": (UserDefaults.standard.object(forKey: "crystal.particleSpeed") as? Double) ?? 1.0,
            "particleAudioReactive": (UserDefaults.standard.object(forKey: "crystal.particleAudioReactive") as? Bool) ?? !LegacyMacPerf.isSimplifiedActive,
            "macOSMajorVersion": LegacyMacPerf.majorVersion,
            "macOSVersionLabel": LegacyMacPerf.versionLabel,
            "isLegacyMacOS": LegacyMacPerf.isLegacyMacOS,
            "legacyPerfMode": LegacyMacPerf.mode,
            "legacyPerfActive": LegacyMacPerf.isSimplifiedActive,
            "autoPauseOnDisconnect": (UserDefaults.standard.object(forKey: "crystal.autoPauseOnDisconnect") as? Bool) ?? true,
            "autoPauseOnSleep": (UserDefaults.standard.object(forKey: "crystal.autoPauseOnSleep") as? Bool) ?? true,
            "showIsland": PlaybackIsland.shared.enabled,
            "islandDisplays": PlaybackIsland.shared.settings,
            "showMenuBarStatus": (UserDefaults.standard.object(forKey: "crystal.showMenuBarStatus") as? Bool) ?? true,
            "trackpadSwipeEnabled": (UserDefaults.standard.object(forKey: "crystal.trackpadSwipeEnabled") as? Bool) ?? true,
            "pinchToTheater": (UserDefaults.standard.object(forKey: "crystal.pinchToTheater") as? Bool) ?? true,
            "skipInterval": (UserDefaults.standard.double(forKey: "crystal.skipInterval") >= 5 ? UserDefaults.standard.double(forKey: "crystal.skipInterval") : 15),
            "desktopLyricsVisible": DesktopLyricsController.shared.isVisible,
            "eqPreset": SoundLabEngine.shared.eqPreset,
            "eqBands": SoundLabEngine.shared.eqBands,
            "soundLabFX": SoundLabEngine.shared.fxDictionary,
            "proConfig": [
                "enabled": (UserDefaults.standard.object(forKey: "crystal.proEnabled") as? Bool) ?? true,
                "finish": UserDefaults.standard.string(forKey: "crystal.ultraFinish") ?? "iridescent",
                "discMaterial": UserDefaults.standard.string(forKey: "crystal.ultraDiscMaterial") ?? "holoPrism",
                "islandGlow": (UserDefaults.standard.object(forKey: "crystal.proIslandGlow") as? Bool) ?? true,
                "timeKey": (UserDefaults.standard.object(forKey: "crystal.proTimeKey") as? Bool) ?? true,
                "customColors": UserDefaults.standard.stringArray(forKey: "crystal.ultraCustomColors") ?? ["#8b5cf6", "#06b6d4", "#ec4899"],
                "edgeAura": (UserDefaults.standard.object(forKey: "crystal.ultraEdgeAura") as? Double) ?? 0.35,
                "stageVisualizer": UserDefaults.standard.string(forKey: "crystal.ultraStageVisualizer") ?? "off",
            ],
            "sleepTimerRemainingSec": SoundLabEngine.shared.sleepRemainingSec,
        ]
        if let statusMsg {
            payload["statusMessage"] = statusMsg
        } else {
            payload["statusMessage"] = NSNull()
        }
        let lyrics = LyricsEngine.shared
        payload["lyricCues"] = lyrics.cues(for: activeTrackID)
        payload["lyricIndex"] = lyrics.trackID == activeTrackID ? lyrics.activeIndex : -1

        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }

        webView.evaluateJavaScript("window.__crystalSync && window.__crystalSync(\(json))", completionHandler: nil)

        if pendingAutoPlayDemo, !localTracks.isEmpty {
            pendingAutoPlayDemo = false
            playTrack(id: localTracks[0].id)
        }
    }

    // Backwards compatibility alias
    func pushSync() { pushLibrarySync() }
}

// MARK: - NSViewRepresentable WKWebView

/// WKWebView otherwise advertises its current page as an intrinsic size, which
/// makes SwiftUI keep the whole window at the previous larger width after a
/// resize. Reporting no intrinsic size keeps the stage tied to the real window.
final class FlexibleWebView: WKWebView {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    /// The page itself is always exactly the window size; any vertical bounce
    /// only exposes a grey strip above/below the artwork. Kill elasticity on
    /// the internal scroll view instead of letting the whole UI look unstuck.
    func pinViewport() {
        pinScrollViews(in: self)
    }

    private func pinScrollViews(in view: NSView) {
        if let scroll = view as? NSScrollView {
            scroll.verticalScrollElasticity = .none
            scroll.horizontalScrollElasticity = .none
            scroll.hasVerticalScroller = false
            scroll.hasHorizontalScroller = false
            scroll.drawsBackground = false
            scroll.backgroundColor = .clear
        }
        for subview in view.subviews { pinScrollViews(in: subview) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        pinViewport()
    }
}

struct CrystalWebView: NSViewRepresentable {
    @ObservedObject var bridge: CrystalWebBridge
    var isHidden: Bool

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(bridge.schemeHandler, forURLScheme: "crystal-ui")
        config.userContentController.add(bridge, name: "crystal")
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        let webView = FlexibleWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = bridge
        webView.setValue(false, forKey: "drawsBackground")
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor(red: 0.031, green: 0.035, blue: 0.071, alpha: 1.0).cgColor
        webView.isHidden = isHidden
        bridge.webView = webView

        if let url = URL(string: "crystal-ui://app/index.html") {
            webView.load(URLRequest(url: url))
        }
        DispatchQueue.main.async { webView.pinViewport() }
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.isHidden != isHidden {
            nsView.isHidden = isHidden
        }
        (nsView as? FlexibleWebView)?.pinViewport()
    }
}

// MARK: - Full-App Native Host Container

private struct ServiceSheetSelection: Identifiable {
    let id = UUID()
    let provider: MusicProvider
    let account: MusicAccount
}

struct CrystalWebHostRoot: View {
    @Bindable var player: Player
    @ObservedObject var online: OnlinePlayback
    @ObservedObject var accounts: MusicAccounts
    @ObservedObject private var apple = AppleMusicSyncManager.shared
    var voice: VoiceInput
    let tracks: [Track]
    let onImportMusic: () -> Void
    let onRescanLocal: () async -> Int
    let onLoadDemo: () -> Void
    let onSetAppearance: (Bool) -> Void

    @StateObject private var bridge: CrystalWebBridge
    @State private var serviceSheet: ServiceSheetSelection?
    @State private var showAppleSheet = false

    init(
        player: Player,
        online: OnlinePlayback,
        accounts: MusicAccounts,
        voice: VoiceInput,
        tracks: [Track],
        onImportMusic: @escaping () -> Void,
        onRescanLocal: @escaping () async -> Int = { 0 },
        onLoadDemo: @escaping () -> Void,
        onSetAppearance: @escaping (Bool) -> Void
    ) {
        self.player = player
        self.online = online
        self.accounts = accounts
        self.voice = voice
        self.tracks = tracks
        self.onImportMusic = onImportMusic
        self.onRescanLocal = onRescanLocal
        self.onLoadDemo = onLoadDemo
        self.onSetAppearance = onSetAppearance

        let b = CrystalWebBridge(
            player: player,
            online: online,
            apple: AppleMusicSyncManager.shared,
            accounts: accounts,
            voice: voice,
            onImportMusic: onImportMusic,
            onRescanLocal: onRescanLocal,
            onLoadDemo: onLoadDemo,
            onOpenService: { _, _ in },
            onOpenApple: {},
            onSetAppearance: onSetAppearance,
            onVoiceQuery: { _ in }
        )
        b.latestTracks = tracks
        _bridge = StateObject(wrappedValue: b)
    }

    var body: some View {
        mainStage
            .frame(
                minWidth: WindowSizePolicy.minimumContentSize.width,
                minHeight: WindowSizePolicy.minimumContentSize.height
            )
            .modifier(CrystalHostSyncModifier(
                bridge: bridge,
                player: player,
                online: online,
                accounts: accounts,
                apple: apple,
                tracks: tracks,
                onOpenService: { provider, account in
                    serviceSheet = ServiceSheetSelection(provider: provider, account: account)
                },
                onOpenApple: { showAppleSheet = true },
                onOpenVinyl3D: {
                    withAnimation(.easeOut(duration: 0.25)) {
                        bridge.showVinyl3D = true
                    }
                }
            ))
            .sheet(item: $serviceSheet, onDismiss: { bridge.pushLibrarySync() }) { sheet in
                ServiceBrowser(provider: sheet.provider, account: sheet.account)
                    .frame(minWidth: 1140, idealWidth: 1200, minHeight: 720, idealHeight: 760)
            }
            .sheet(isPresented: $showAppleSheet, onDismiss: { bridge.pushLibrarySync() }) {
                AppleMusicLibraryView(localPlayer: player)
            }
    }

    @ViewBuilder
    private var mainStage: some View {
        let showOnlineSource = online.showSource
        ZStack(alignment: .bottom) {
            // Hidden or expandable WebKit playback surface for QQ Music / NetEase real audio.
            // IMPORTANT: Keep real non-zero geometry (960x600) without 0x0 clipping even when
            // hidden behind the opaque stage, so macOS WebKit never throttles JS/React hydration
            // or media decoding inside the background deck.
            if online.webView != nil || online.preloadWebView != nil || !online.warmDeckViews.isEmpty {
                VStack(spacing: 0) {
                    if showOnlineSource {
                        HStack(spacing: 8) {
                            Text(tr("平台播放页（支持点击「微信登录」扫码，或清除后重新登录）", "Platform Player (Supports WeChat QR sign-in)"))
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Button(tr("切换微信登录 / 清除登录", "Switch Account / Clear Login")) {
                                online.clearSessionAndReload()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button(tr("收起", "Hide")) { online.showSource = false }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                    }
                    OnlineDeckSurface(
                        activeWebView: online.webView,
                        preloadWebView: online.preloadWebView,
                        warmWebViews: online.warmDeckViews,
                        interactive: showOnlineSource
                    )
                        .frame(width: showOnlineSource ? nil : 960, height: showOnlineSource ? 380 : 600)
                        .opacity(showOnlineSource ? 1 : 0.02)
                        .allowsHitTesting(showOnlineSource)
                        .accessibilityHidden(!showOnlineSource)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(showOnlineSource ? 18 : 0)
                .shadow(color: showOnlineSource ? .black.opacity(0.45) : .clear, radius: 24, y: 10)
                .allowsHitTesting(showOnlineSource)
                .zIndex(showOnlineSource ? 35 : -1)
            }

            GeometryReader { proxy in
                CrystalWebView(bridge: bridge, isHidden: bridge.showVinyl3D)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .allowsHitTesting(!bridge.showVinyl3D)
            }
            .ignoresSafeArea()
            .zIndex(1)

            if bridge.showVinyl3D {
                ZStack {
                    Color(red: 0.031, green: 0.035, blue: 0.071)
                        .ignoresSafeArea()
                    if let bgImg = CustomBackgroundStore.loadImage() {
                        let bgBlur = (UserDefaults.standard.object(forKey: "crystal.bgBlur") as? Double) ?? 18.0
                        let bgDim = (UserDefaults.standard.object(forKey: "crystal.bgDim") as? Double) ?? 55.0
                        GeometryReader { bgGeo in
                            Image(nsImage: bgImg)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: bgGeo.size.width, height: bgGeo.size.height)
                                .clipped()
                                .blur(radius: bgBlur * 0.65)
                                .overlay(Color.black.opacity(min(0.88, max(0.20, bgDim / 100.0))))
                        }
                        .ignoresSafeArea()
                    }
                    RadialGradient(
                        colors: [
                            Color(red: 0.42, green: 0.30, blue: 0.90).opacity(0.28),
                            Color(red: 0.16, green: 0.56, blue: 0.92).opacity(0.12),
                            .clear
                        ],
                        center: .center,
                        startRadius: 60,
                        endRadius: 620
                    )
                    .ignoresSafeArea()
                    VinylPage(player: player, tracks: tracks) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            bridge.showVinyl3D = false
                        }
                        bridge.pushPlaybackTick(force: true)
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity)
                .zIndex(20)
            }
        }
    }
}

private struct CrystalHostSyncModifier: ViewModifier {
    @ObservedObject var bridge: CrystalWebBridge
    @Bindable var player: Player
    @ObservedObject var online: OnlinePlayback
    @ObservedObject var accounts: MusicAccounts
    @ObservedObject var apple: AppleMusicSyncManager
    let tracks: [Track]
    let onOpenService: (MusicProvider, MusicAccount) -> Void
    let onOpenApple: () -> Void
    let onOpenVinyl3D: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear {
                let weakBridge = bridge
                weakBridge.latestTracks = tracks
                CrystalDesktopCenter.shared.navigate = { [weak weakBridge] step in
                    weakBridge?.navigateSection(step: step)
                }
                CrystalDesktopCenter.shared.stepAlbum = { [weak weakBridge] step in
                    weakBridge?.stepAlbum(step)
                }
                CrystalDesktopCenter.shared.albumScroll = { [weak weakBridge] delta, ended in
                    weakBridge?.albumScroll(delta, ended: ended)
                }
                CrystalDesktopCenter.shared.toggleImmersive = { [weak weakBridge] in
                    weakBridge?.sendCommand("immersive")
                }
                CrystalDesktopCenter.shared.setImmersive = { [weak weakBridge] enter in
                    weakBridge?.sendCommand(enter ? "enterImmersive" : "exitImmersive")
                }
                CrystalDesktopCenter.shared.onBridgeTransport = { [weak weakBridge] action in
                    weakBridge?.triggerNativeTransport(action)
                }
                CrystalDesktopCenter.shared.onPlaybackStateChanged = { [weak weakBridge] in
                    weakBridge?.pushPlaybackTick(force: true)
                }
                CrystalDesktopCenter.shared.onAudioDevicesChanged = { [weak weakBridge] notice in
                    weakBridge?.invalidateAudioDevicesCache()
                    weakBridge?.pushLibrarySync()
                    if let notice, !notice.isEmpty {
                        weakBridge?.pushNotice(notice)
                    }
                }
                CrystalDesktopCenter.shared.isVinyl3DActive = { [weak weakBridge] in
                    weakBridge?.showVinyl3D ?? false
                }
                weakBridge.onOpenService = onOpenService
                weakBridge.onOpenApple = onOpenApple
                weakBridge.onOpenVinyl3D = onOpenVinyl3D
                PlaybackIsland.shared.playlist = weakBridge.unified
                weakBridge.startObserving()
                weakBridge.pushLibrarySync()
                online.warmUpPipeline()
            }
            .onChange(of: tracks.count) { _, _ in
                bridge.latestTracks = tracks
                bridge.pushLibrarySync()
            }
            .onChange(of: player.playing) { _, _ in playbackChanged() }
            .onChange(of: player.current?.id) { _, _ in playbackChanged() }
            .onChange(of: online.playing) { _, _ in playbackChanged() }
            .onChange(of: online.current?.id) { _, _ in playbackChanged() }
            .onChange(of: online.message) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: apple.playing) { _, _ in playbackChanged() }
            .onChange(of: apple.currentSong?.id) { _, _ in playbackChanged() }
    }

    private func playbackChanged() {
        bridge.pushPlaybackTick(force: true)
        CrystalDesktopCenter.shared.notifyPlaybackUpdated()
    }
}
