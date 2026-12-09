import SwiftUI
import AppKit
import WebKit
import Combine
import CryptoKit
import CoreAudio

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
            if remoteCache.count > 260 { remoteCache.removeAll() }
            remoteCache[url] = value
        }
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
               !diskData.isEmpty {
                let mime = ArtworkSchemeBox.sniffImageMime(diskData)
                box.setRemote(remoteURL, value: (diskData, mime))
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.respond(task: wrapped.raw, url: url, data: diskData, mime: mime)
                    }
                }
                return
            }

            let req = URLRequest(url: remoteURL, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 12)
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                if box.isStopped(taskKey) || Task.isCancelled { return }
                guard !data.isEmpty else {
                    await MainActor.run {
                        if !box.isStopped(taskKey) {
                            self?.finishWithError(wrapped.raw, code: 404)
                        }
                    }
                    return
                }
                let mime = (response as? HTTPURLResponse)?.mimeType ?? ArtworkSchemeBox.sniffImageMime(data)
                box.setRemote(remoteURL, value: (data, mime))
                if let fileURL = ArtworkSchemeBox.diskFile(for: remoteURL) {
                    try? data.write(to: fileURL, options: .atomic)
                }
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.respond(task: wrapped.raw, url: url, data: data, mime: mime)
                    }
                }
            } catch {
                await MainActor.run {
                    if !box.isStopped(taskKey) {
                        self?.finishWithError(wrapped.raw, code: 404)
                    }
                }
            }
        }
        box.setActiveTask(taskKey, task: fetchTask)
    }

    private func respond(task: any WKURLSchemeTask, url: URL, data: Data, mime: String) {
        let headers: [String: String] = [
            "Content-Type": mime,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=3600",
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
    var onLoadDemo: () -> Void
    var onOpenService: (MusicProvider, MusicAccount) -> Void
    var onOpenApple: () -> Void
    var onSetAppearance: (Bool) -> Void
    var onVoiceQuery: (String) -> Void

    var selectedPlaylistId: String = ""
    private var jsReady = false
    private var localTrackCache: [String: Track] = [:]
    private var onlineSongCache: [String: (song: AccountSong, account: MusicAccount)] = [:]
    private var currentOnlineQueue: [AccountSong] = []
    private var fetchingPlaylists = Set<String>()
    private var lastTickSignature: String = ""
    private var pendingAutoPlayDemo = false

    init(
        player: Player,
        online: OnlinePlayback,
        apple: AppleMusicSyncManager,
        accounts: MusicAccounts,
        voice: VoiceInput,
        onImportMusic: @escaping () -> Void,
        onLoadDemo: @escaping () -> Void,
        onOpenService: @escaping (MusicProvider, MusicAccount) -> Void,
        onOpenApple: @escaping () -> Void,
        onSetAppearance: @escaping (Bool) -> Void,
        onVoiceQuery: @escaping (String) -> Void
    ) {
        self.player = player
        self.online = online
        self.apple = apple
        self.accounts = accounts
        self.voice = voice
        self.onImportMusic = onImportMusic
        self.onLoadDemo = onLoadDemo
        self.onOpenService = onOpenService
        self.onOpenApple = onOpenApple
        self.onSetAppearance = onSetAppearance
        self.onVoiceQuery = onVoiceQuery
        super.init()

        schemeHandler.lookupLocalArtwork = { [weak self] id in
            self?.localTrackCache[id]?.artwork ?? self?.apple.artworkData(for: id)
        }
        schemeHandler.lookupRemoteArtworkURL = { [weak self] id in
            self?.online.artwork[id]
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pushLibrarySync()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "ready":
            jsReady = true
            pushLibrarySync()

        case "startWindowDrag":
            if let event = NSApp.currentEvent, let window = webView?.window {
                window.performDrag(with: event)
            }

        case "selectPlaylist":
            if let id = body["playlistId"] as? String {
                selectedPlaylistId = id
                UserDefaults.standard.set(id, forKey: "homeMusicSource")
                pushLibrarySync()
            }

        case "playTrack":
            if let id = body["trackId"] as? String {
                playTrack(id: id)
            }

        case "togglePlay":
            if apple.active {
                apple.toggle()
            } else if online.active {
                online.toggle()
            } else {
                player.toggle()
            }
            pushPlaybackTick(force: true)

        case "next":
            if apple.active {
                apple.skip(1, localPlayer: player)
            } else if online.active {
                online.skip(1, local: player)
            } else {
                player.next()
            }
            pushPlaybackTick(force: true)

        case "prev":
            if apple.active {
                apple.skip(-1, localPlayer: player)
            } else if online.active {
                online.skip(-1, local: player)
            } else {
                player.previous()
            }
            pushPlaybackTick(force: true)

        case "seek":
            if let sec = body["seconds"] as? Double {
                if apple.active {
                    apple.seek(sec)
                } else if online.active {
                    online.seek(sec)
                } else {
                    player.seek(sec)
                }
                pushPlaybackTick(force: true)
            }

        case "setVolume":
            if let value = body["value"] as? Double {
                player.volume = value
                online.setVolume(value)
                apple.setVolume(value)
            }

        case "setShuffle":
            if let value = body["value"] as? Bool {
                player.shuffle = value
                online.shuffle = value
                apple.shuffle = value
            }

        case "setRepeat":
            if let value = body["value"] as? Bool {
                player.state.repeatMode = value ? .all : .off
                online.repeatAll = value
                apple.repeatAll = value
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

        case "setSetting":
            if let key = body["key"] as? String,
               ["dynamicAura", "exclusiveMode", "preloadLossless", "showGrid", "themeAccentKey"].contains(key),
               let val = body["value"] {
                UserDefaults.standard.set(val, forKey: "crystal.\(key)")
            }

        case "setServiceAutoSync":
            let rawID = (body["providerId"] as? String) ?? ""
            let mapped = mapProviderID(rawID)
            if let enabled = body["enabled"] as? Bool {
                UserDefaults.standard.set(enabled, forKey: "serviceAutoSync.\(mapped)")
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

        case "importMusic":
            onImportMusic()

        case "toggleVoice":
            voice.toggle { [weak self] spoken in
                guard let self else { return }
                self.onVoiceQuery(spoken)
                if let encoded = try? JSONSerialization.data(withJSONObject: [spoken]),
                   let json = String(data: encoded, encoding: .utf8) {
                    let arg = String(json.dropFirst().dropLast())
                    self.webView?.evaluateJavaScript("window.__crystalVoiceResult && window.__crystalVoiceResult(\(arg))", completionHandler: nil)
                }
            }

        case "clearCache":
            schemeHandler.clearRemoteCache()
            pushLibrarySync()

        case "setAppearance":
            if let dark = body["darkMode"] as? Bool {
                onSetAppearance(dark)
            }

        case "openPlaybackPage":
            online.showSource = true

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

    private func handleSyncService(rawID: String) {
        let mappedID = mapProviderID(rawID)
        switch mappedID {
        case "local":
            onImportMusic()
        case "apple":
            pushNotice(tr("正在同步 Apple Music 歌单…", "Syncing Apple Music playlists…"))
            Task { [weak self] in
                guard let self else { return }
                await self.apple.syncAll(allowMusicAppPrompt: true)
                self.pushLibrarySync()
                self.pushNotice(self.apple.status)
            }
        case "qq":
            let account = accounts.current("qq") ?? accounts.add("qq")
            pushNotice(tr("正在同步 QQ 音乐本地与个人歌单…", "Syncing QQ Music playlists…"))
            Task { [weak self] in
                guard let self else { return }
                let localOK = await QQMusicLocal.importIntoAsync(accountID: account.id)
                PlaylistImportService.shared.importMissing(accountID: account.id, force: true)
                self.pushLibrarySync()
                if localOK {
                    let count = self.accounts.accounts.first(where: { $0.id == account.id })?.playlists.count ?? 0
                    self.pushNotice(tr("QQ 音乐同步已触发（\(count) 个歌单）", "QQ Music sync started (\(count) playlists)"))
                } else if let provider = MusicProvider.all.first(where: { $0.id == "qq" }) {
                    self.onOpenService(provider, account)
                }
            }
        case "netease":
            let account = accounts.current("netease") ?? accounts.add("netease")
            pushNotice(tr("正在检查网易云登录状态并同步歌单…", "Syncing NetEase Cloud Music playlists…"))
            Task { [weak self] in
                guard let self else { return }
                let ok = await PlaylistImportService.shared.syncAccountFromWeb(accountID: account.id)
                self.pushLibrarySync()
                if ok {
                    let count = self.accounts.accounts.first(where: { $0.id == account.id })?.playlists.count ?? 0
                    self.pushNotice(tr("已读取 \(count) 个网易云歌单，正在同步曲目", "Loaded \(count) NetEase playlists"))
                } else if let provider = MusicProvider.all.first(where: { $0.id == "netease" }) {
                    self.pushNotice(tr("请先登录网易云音乐账号", "Please sign in to NetEase Cloud Music first"))
                    self.onOpenService(provider, account)
                }
            }
        default:
            if let provider = MusicProvider.all.first(where: { $0.id == mappedID }) {
                let account = accounts.current(provider.id) ?? accounts.add(provider.id)
                onOpenService(provider, account)
            }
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

    private func playTrack(id: String) {
        if let local = localTrackCache[id] {
            apple.stopPlayback()
            online.stopForLocal()
            player.play(local, in: latestTracks)
            pushPlaybackTick(force: true)
            return
        }
        if let entry = onlineSongCache[id] {
            let queue = currentOnlineQueue.isEmpty ? entry.account.importedSongs : currentOnlineQueue
            if entry.account.providerID == "apple" {
                apple.play(entry.song, queue: queue, localPlayer: player)
            } else {
                apple.stopPlayback()
                online.play(entry.song, account: entry.account, local: player, queue: queue)
            }
            pushPlaybackTick(force: true)
        }
    }

    private static func providerDisplayPrefix(_ providerID: String) -> String {
        switch providerID {
        case "qq": return "QQ 音乐"
        case "netease": return "网易云"
        case "apple": return "Apple Music"
        case "kugou": return "酷狗"
        case "soda": return "汽水"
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
                       !fetchingPlaylists.contains(selectedPlaylistId) {
                        let key = selectedPlaylistId
                        fetchingPlaylists.insert(key)
                        pushNotice(tr("正在同步歌单「\(pl.title)」…", "Syncing playlist \"\(pl.title)\"…"))
                        Task { [weak self] in
                            let fetched = await PlaylistImportService.shared.fetch(pl, account: account)
                            if !fetched.isEmpty {
                                MusicAccounts.shared.storePlaylistSongs(fetched, playlist: pl, accountID: account.id)
                                self?.pushNotice(tr("已同步「\(pl.title)」· \(fetched.count) 首歌", "Synced \"\(pl.title)\" · \(fetched.count) songs"))
                            } else {
                                self?.pushNotice(tr("未能读取歌单「\(pl.title)」，请确认已登录对应平台账号", "Could not read playlist \"\(pl.title)\""))
                            }
                            self?.fetchingPlaylists.remove(key)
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
        let roundedProg = Int(safeProg.rounded())
        let lIdx = online.active ? online.domLyricIndex : -1
        let sig = "\(activeEngine)|\(activeTrackID)|\(isPlaying)|\(roundedProg)|\(Int(safeDur.rounded()))|\(statusMsg ?? "")|\(lIdx)|\(online.domLyrics.count)"
        if !force && sig == lastTickSignature {
            return
        }
        lastTickSignature = sig

        var payload: [String: Any] = [
            "activeTrackId": activeTrackID,
            "playing": isPlaying,
            "progressSec": safeProg,
            "durationSec": safeDur,
            "volume": vol,
        ]
        if let statusMsg {
            payload["statusMessage"] = statusMsg
        } else {
            payload["statusMessage"] = NSNull()
        }
        if online.active, !online.domLyrics.isEmpty {
            payload["lyrics"] = online.domLyrics
            payload["lyricIndex"] = online.domLyricIndex
        }

        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }

        webView.evaluateJavaScript("window.__crystalTick && window.__crystalTick(\(json))", completionHandler: nil)
    }

    /// Moves the WebUI one page left/right. Used by two-finger trackpad swipes and ⌘[ / ⌘].
    func navigateSection(step: Int) {
        let cmd = step > 0 ? "navNext" : "navPrev"
        sendCommand(cmd)
    }

    func pushLibrarySync() {
        guard jsReady, let webView else { return }

        let localTracks = latestTracks
        localTrackCache = Dictionary(uniqueKeysWithValues: localTracks.map { ($0.id, $0) })

        var playlists: [[String: Any]] = []
        var firstOnlineOption: String? = nil

        for acc in accounts.accounts where acc.providerID != "local" {
            let prefix = Self.providerDisplayPrefix(acc.providerID)
            let imported = acc.importedSongs
            let hasAnyContent = !imported.isEmpty || !acc.playlists.isEmpty
            guard hasAnyContent else { continue }

            if !imported.isEmpty {
                let allID = "all:\(acc.id.uuidString)"
                if firstOnlineOption == nil { firstOnlineOption = allID }
                playlists.append([
                    "value": allID,
                    "label": "\(prefix) · 全部歌曲 · \(imported.count)",
                    "count": imported.count,
                ])
            }
            for pl in acc.playlists {
                let count = acc.importedCount(for: pl)
                let plID = "pl:\(acc.id.uuidString)::\(pl.id)"
                if firstOnlineOption == nil && count > 0 { firstOnlineOption = plID }
                let label = count > 0
                    ? "\(prefix) · \(pl.title) · \(count)"
                    : "\(prefix) · \(pl.title) (点击同步)"
                playlists.append([
                    "value": plID,
                    "label": label,
                    "count": count,
                ])
            }
        }

        playlists.append([
            "value": "local",
            "label": "本地音乐 · \(localTracks.count)",
            "count": localTracks.count,
        ])

        // Upgrade legacy bare UUID homeMusicSource -> "all:<uuid>"
        if selectedPlaylistId.isEmpty {
            var saved = UserDefaults.standard.string(forKey: "homeMusicSource") ?? ""
            if !saved.isEmpty && !saved.hasPrefix("all:") && !saved.hasPrefix("pl:") && saved != "local" {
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
        if selectedPlaylistId != "local", let selectedAccount = source.account {
            currentOnlineQueue = source.songs
            for (idx, song) in source.songs.prefix(240).enumerated() {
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
                if (hasLocalArt || online.artwork[song.id] != nil),
                   let encodedID = song.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    item["artworkUrl"] = "crystal-ui://app/artwork?id=\(encodedID)"
                }
                trackPayloads.append(item)
            }
        } else {
            for (idx, t) in localTracks.prefix(240).enumerated() {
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
                   let encodedID = t.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    item["artworkUrl"] = "crystal-ui://app/artwork?id=\(encodedID)"
                }
                trackPayloads.append(item)
            }
        }

        let qqAcc = accounts.accounts.first(where: { $0.providerID == "qq" && ($0.nickname != nil || !$0.importedSongs.isEmpty || !$0.playlists.isEmpty) })
        let qqSongs = qqAcc?.importedSongs.count ?? 0
        let qqLists = qqAcc?.playlists.count ?? 0
        let qqConnected = qqAcc != nil

        let neteaseAcc = accounts.accounts.first(where: { $0.providerID == "netease" && ($0.nickname != nil || !$0.importedSongs.isEmpty || !$0.playlists.isEmpty) })
        let neSongs = neteaseAcc?.importedSongs.count ?? 0
        let neLists = neteaseAcc?.playlists.count ?? 0
        let neteaseConnected = neteaseAcc != nil

        let appleAcc = accounts.accounts.first(where: { $0.providerID == "apple" && ($0.nickname != nil || !$0.importedSongs.isEmpty || !$0.playlists.isEmpty) })
        let apSongs = appleAcc?.importedSongs.count ?? 0
        let apLists = appleAcc?.playlists.count ?? 0
        let appleConnected = appleAcc != nil

        let qqAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.qq") as? Bool ?? qqConnected
        let apAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.apple") as? Bool ?? appleConnected
        let neAutoSync = UserDefaults.standard.object(forKey: "serviceAutoSync.netease") as? Bool ?? neteaseConnected

        let servicePayloads: [[String: Any]] = [
            [
                "id": "qq-music",
                "name": "QQ 音乐",
                "subtitle": qqAcc?.status ?? "臻品母带 · 个人歌单与本地曲库同步",
                "badge": "Hi-Res",
                "badgeClass": "bg-emerald-600 text-white",
                "auraGradient": "radial-gradient(circle at 24% 20%, rgba(16, 185, 129, 0.46), rgba(56, 189, 248, 0.18) 58%, transparent 80%)",
                "tracksCount": qqConnected ? "\(qqLists) 歌单 · \(qqSongs) 首" : "等待登录连接",
                "connected": qqConnected,
                "autoSync": qqAutoSync,
            ],
            [
                "id": "apple-music",
                "name": "Apple Music",
                "subtitle": appleAcc?.status ?? (apple.busy ? apple.status : "空间音频 · 系统音乐与资料库同步"),
                "badge": "Synced",
                "badgeClass": "bg-rose-600 text-white",
                "auraGradient": "radial-gradient(circle at 75% 22%, rgba(244, 63, 94, 0.44), rgba(168, 85, 247, 0.22) 58%, transparent 80%)",
                "tracksCount": appleConnected ? "\(apLists) 歌单 · \(apSongs) 首" : "点击接入或同步",
                "connected": appleConnected,
                "autoSync": apAutoSync,
            ],
            [
                "id": "netease",
                "name": "网易云音乐",
                "subtitle": neteaseAcc?.status ?? "云盘收藏 · 黑胶歌单与个人主页同步",
                "badge": "Cloud",
                "badgeClass": "bg-violet-600 text-white",
                "auraGradient": "radial-gradient(circle at 28% 76%, rgba(139, 92, 246, 0.46), rgba(99, 102, 241, 0.22) 58%, transparent 80%)",
                "tracksCount": neteaseConnected ? "\(neLists) 歌单 · \(neSongs) 首" : "待授权登录",
                "connected": neteaseConnected,
                "autoSync": neAutoSync,
            ],
            [
                "id": "nas-local",
                "name": "本地无损音乐库",
                "subtitle": "FLAC / WAV / ALAC 本地母带直读",
                "badge": "Local",
                "badgeClass": "bg-sky-600 text-white",
                "auraGradient": "radial-gradient(circle at 76% 74%, rgba(14, 165, 233, 0.46), rgba(45, 212, 191, 0.20) 58%, transparent 80%)",
                "tracksCount": "\(localTracks.count) 首本地曲目",
                "connected": true,
                "autoSync": true,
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

        let dark = (UserDefaults.standard.string(forKey: "appearance") ?? "dark") != "light"
        let audioInfo = CrystalAudioDevices.listOutputDevices()
        let selectedAudio = UserDefaults.standard.string(forKey: "audioOutputDeviceUID") ?? ""
        let disk = schemeHandler.diskStats()
        let formattedSize = ByteCountFormatter.string(fromByteCount: disk.bytes, countStyle: .file)
        let cacheLabel = "\(formattedSize) · \(disk.files) 张高清封面"

        var payload: [String: Any] = [
            "playlists": playlists,
            "selectedPlaylistId": selectedPlaylistId,
            "hasRealTracks": (selectedPlaylistId == "local" ? !localTracks.isEmpty : source.isRealSelection),
            "tracks": trackPayloads,
            "activeTrackId": activeTrackID,
            "playing": isPlaying,
            "progressSec": prog.isFinite ? prog : 0,
            "durationSec": dur.isFinite ? dur : 0,
            "volume": vol,
            "shuffle": player.shuffle,
            "repeat": player.state.repeatMode != .off,
            "services": servicePayloads,
            "darkMode": dark,
            "cacheCount": disk.files,
            "cacheLabel": cacheLabel,
            "audioDevices": audioInfo.devices,
            "selectedAudioDevice": selectedAudio,
            "crossfade": UserDefaults.standard.double(forKey: "crossfadeSeconds"),
            "dynamicAura": (UserDefaults.standard.object(forKey: "crystal.dynamicAura") as? Bool) ?? true,
            "exclusiveMode": (UserDefaults.standard.object(forKey: "crystal.exclusiveMode") as? Bool) ?? false,
            "preloadLossless": (UserDefaults.standard.object(forKey: "crystal.preloadLossless") as? Bool) ?? true,
        ]
        if let statusMsg {
            payload["statusMessage"] = statusMsg
        } else {
            payload["statusMessage"] = NSNull()
        }
        if online.active, !online.domLyrics.isEmpty {
            payload["lyrics"] = online.domLyrics
            payload["lyricIndex"] = online.domLyricIndex
        }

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

struct CrystalWebView: NSViewRepresentable {
    @ObservedObject var bridge: CrystalWebBridge

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(bridge.schemeHandler, forURLScheme: "crystal-ui")
        config.userContentController.add(bridge, name: "crystal")
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = bridge
        webView.setValue(false, forKey: "drawsBackground")
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor(red: 0.031, green: 0.035, blue: 0.071, alpha: 1.0).cgColor
        bridge.webView = webView

        if let url = URL(string: "crystal-ui://app/index.html") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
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
        onLoadDemo: @escaping () -> Void,
        onSetAppearance: @escaping (Bool) -> Void
    ) {
        self.player = player
        self.online = online
        self.accounts = accounts
        self.voice = voice
        self.tracks = tracks
        self.onImportMusic = onImportMusic
        self.onLoadDemo = onLoadDemo
        self.onSetAppearance = onSetAppearance

        let b = CrystalWebBridge(
            player: player,
            online: online,
            apple: AppleMusicSyncManager.shared,
            accounts: accounts,
            voice: voice,
            onImportMusic: onImportMusic,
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
            .frame(minWidth: 1050, minHeight: 680)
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
                onOpenApple: { showAppleSheet = true }
            ))
            .sheet(item: $serviceSheet, onDismiss: { bridge.pushLibrarySync() }) { sheet in
                ServiceBrowser(provider: sheet.provider, account: sheet.account)
                    .frame(minWidth: 960, minHeight: 660)
            }
            .sheet(isPresented: $showAppleSheet, onDismiss: { bridge.pushLibrarySync() }) {
                AppleMusicLibraryView(localPlayer: player)
            }
    }

    @ViewBuilder
    private var mainStage: some View {
        ZStack(alignment: .bottom) {
            CrystalWebView(bridge: bridge)
                .ignoresSafeArea()

            // Hidden or expandable WebKit playback surface for QQ Music / NetEase real audio.
            // Keep non-trivial dimensions when hidden so WebKit does not throttle media timers.
            if let webView = online.webView {
                VStack(spacing: 0) {
                    if online.showSource {
                        HStack {
                            Text("平台播放页（登录后即可继续播放）")
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Button("收起") { online.showSource = false }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                    }
                    OnlineSurface(webView: webView)
                        .frame(width: online.showSource ? nil : 320, height: online.showSource ? 320 : 180)
                        .opacity(online.showSource ? 1 : 0.001)
                        .allowsHitTesting(online.showSource)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(online.showSource ? 18 : 0)
            }

            if voice.listening {
                VoiceDock(level: voice.level, transcript: voice.transcript, palette: .siri) {
                    voice.stop()
                }
                .padding(.bottom, 128)
                .transition(.move(edge: .bottom).combined(with: .opacity))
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

    func body(content: Content) -> some View {
        content
            .onAppear {
                bridge.latestTracks = tracks
                CrystalDesktopCenter.shared.navigate = { [weak bridge] step in
                    bridge?.navigateSection(step: step)
                }
                CrystalDesktopCenter.shared.toggleImmersive = { [weak bridge] in
                    bridge?.sendCommand("immersive")
                }
                bridge.onOpenService = onOpenService
                bridge.onOpenApple = onOpenApple
                bridge.pushLibrarySync()
                if let qq = accounts.current("qq"),
                   qq.nickname != nil || !qq.playlists.isEmpty,
                   (UserDefaults.standard.object(forKey: "serviceAutoSync.qq") as? Bool ?? true) {
                    Task {
                        _ = await QQMusicLocal.importIntoAsync(accountID: qq.id)
                    }
                }
            }
            .onChange(of: tracks.count) { _, _ in
                bridge.latestTracks = tracks
                bridge.pushLibrarySync()
            }
            .onChange(of: player.current?.id) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: player.playing) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: online.current?.id) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: online.playing) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: online.active) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: online.message) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: apple.currentSong?.id) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: apple.playing) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onChange(of: apple.active) { _, _ in bridge.pushPlaybackTick(force: true) }
            .onReceive(accounts.$accounts.debounce(for: .milliseconds(250), scheduler: RunLoop.main)) { _ in
                bridge.pushLibrarySync()
            }
            .onReceive(online.$artwork.debounce(for: .milliseconds(400), scheduler: RunLoop.main)) { _ in
                bridge.pushLibrarySync()
            }
            .onReceive(apple.$revision) { _ in
                bridge.pushLibrarySync()
            }
            .onReceive(NotificationCenter.default.publisher(for: .meltToggleImmersive)) { _ in
                bridge.sendCommand("immersive")
            }
            .onReceive(NotificationCenter.default.publisher(for: .meltOpenQuickSwitch)) { _ in
                bridge.sendCommand("search")
            }
            .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
                if player.playing || online.playing || apple.playing {
                    bridge.pushPlaybackTick()
                }
            }
    }
}
