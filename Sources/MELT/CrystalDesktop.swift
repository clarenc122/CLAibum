import AppKit
import CoreAudio
import MediaPlayer
import SwiftUI

/// MediaPlayer asks for cover JPEGs on its own access queue, outside the main
/// actor. Hand it immutable bytes and a fresh NSImage instead of a MainActor-
/// isolated closure, otherwise Swift 6 traps on the executor assertion.
private func nowPlayingArtwork(_ image: NSImage) -> MPMediaItemArtwork {
    let data = image.tiffRepresentation
    let size = image.size
    return MPMediaItemArtwork(boundsSize: size) { @Sendable _ in
        if let data, let image = NSImage(data: data) { return image }
        return NSImage(size: size)
    }
}

/// CoreAudio device helpers for hot-plug detection, headphone unplug detection,
/// and human-readable output device names.
private enum MacAudioMonitorHelper {
    static func defaultOutputDeviceID() -> AudioDeviceID {
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr else {
            return AudioDeviceID(kAudioObjectUnknown)
        }
        return id
    }

    static func stringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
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

    static func transportType(deviceID: AudioDeviceID) -> UInt32 {
        guard deviceID != kAudioObjectUnknown else { return 0 }
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &transport) == noErr else { return 0 }
        return transport
    }

    static func allOutputDeviceUIDs() -> Set<String> {
        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return [] }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        var uids = Set<String>()
        for id in ids {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize) == noErr,
                  streamSize > 0 else { continue }
            if let uid = stringProperty(deviceID: id, selector: kAudioDevicePropertyDeviceUID), !uid.isEmpty {
                uids.insert(uid)
            }
        }
        return uids
    }

    static func isExternalHeadphoneLike(deviceID: AudioDeviceID, name: String) -> Bool {
        let t = transportType(deviceID: deviceID)
        if t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE || t == kAudioDeviceTransportTypeUSB {
            return true
        }
        let lower = name.lowercased()
        return lower.contains("airpods") || lower.contains("headphone") || lower.contains("ear") || lower.contains("耳机") || lower.contains("beats")
    }

    static func isBuiltInSpeaker(deviceID: AudioDeviceID, name: String) -> Bool {
        let t = transportType(deviceID: deviceID)
        let lower = name.lowercased()
        return t == kAudioDeviceTransportTypeBuiltIn && (lower.contains("speaker") || lower.contains("扬声器"))
    }
}

/// One place where the native desktop shell — menu bar live activity, media
/// keys, CoreAudio device hot-plug, volume controls, and trackpad gestures —
/// talks to whichever playback engine owns the sound right now.
@MainActor
final class CrystalDesktopCenter: NSObject {
    static let shared = CrystalDesktopCenter()

    private weak var player: Player?
    private let online: OnlinePlayback
    private let apple: AppleMusicSyncManager

    init(player: Player? = nil, online: OnlinePlayback = .shared, apple: AppleMusicSyncManager = .shared) {
        self.player = player
        self.online = online
        self.apple = apple
        super.init()
    }

    /// Set by the WebUI host: moves the on-screen page by ±1.
    var navigate: ((Int) -> Void)?
    /// Set by the WebUI host: steps the Cover Flow album by ±1 (home only).
    var stepAlbum: ((Int) -> Void)?
    /// Set by the WebUI host: streams a horizontal trackpad delta to the WebUI
    /// (Home Cover Flow scrub, Theater/Vinyl track switch, or page flip).
    var albumScroll: ((CGFloat, Bool) -> Void)?
    /// Set by the app shell.
    var toggleImmersive: (() -> Void)?
    /// Set by the WebUI host: explicitly enter or exit immersive theater (pinch gesture).
    var setImmersive: ((Bool) -> Void)?
    /// Set by the WebUI host: handles transport fallback when no engine has started yet.
    var onBridgeTransport: ((String) -> Void)?
    /// Set by the WebUI host: push immediate playback tick after native media key / volume change.
    var onPlaybackStateChanged: (() -> Void)?
    /// Set by the WebUI host: notify UI when macOS audio output devices change.
    var onAudioDevicesChanged: ((String?) -> Void)?
    /// Set by the WebUI host: returns true when 3D Vinyl Room is covering the window.
    var isVinyl3DActive: (() -> Bool)?
    /// Set by the WebUI host: opens 3D Vinyl Room from the Menu Bar mini player.
    var onOpenVinyl3D: (() -> Void)?

    // MARK: Menu bar

    private var statusItem: NSStatusItem?
    private var lastMenuSignature = ""
    private var lastNonZeroVolume: Double = 0.74

    // MARK: Input monitors

    private var scrollMonitor: Any?
    private var magnifyMonitor: Any?
    private var keyMonitor: Any?
    private var scrollEndWork: DispatchWorkItem?
    private var scrollGestureActive = false
    private var scrollGestureCommitted = false
    private var lastPageFlip = Date.distantPast
    private var magnifyAccum: CGFloat = 0
    private var lastMagnifyTrigger = Date.distantPast

    // MARK: Audio & Workspace observers

    private var audioListenersInstalled = false
    private var lastDefaultDeviceID: AudioDeviceID = AudioDeviceID(kAudioObjectUnknown)
    private var lastDefaultDeviceName: String = ""
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    func attach(player: Player) {
        self.player = player
        wireV19Engines()
        installMenuBarIfNeeded()
        installMediaKeysIfNeeded()
        installInputMonitorsIfNeeded()
        installAudioDeviceListenersIfNeeded()
        installSleepWakeObserversIfNeeded()
        startClock()
    }

    private func wireV19Engines() {
        let lyrics = DesktopLyricsController.shared
        lyrics.onTogglePlay = { [weak self] in self?.playPause() }
        lyrics.onPrevious = { [weak self] in self?.previous() }
        lyrics.onNext = { [weak self] in self?.next() }

        let mini = MenuBarMiniPlayerController.shared
        mini.onTogglePlay = { [weak self] in self?.playPause() }
        mini.onPrevious = { [weak self] in self?.previous() }
        mini.onNext = { [weak self] in self?.next() }
        mini.onSeek = { [weak self] sec in self?.seek(to: sec) }
        mini.onVolumeChange = { [weak self] vol in self?.setVolume(vol) }
        mini.onOpenMainWindow = { [weak self] in self?.menuShowApp() }
        mini.onOpenVinyl3D = { [weak self] in
            self?.menuShowApp()
            self?.onOpenVinyl3D?()
        }
        mini.onQuit = { NSApp.terminate(nil) }

        let lab = SoundLabEngine.shared
        lab.onSleepPause = { [weak self] in self?.pause() }
        lab.onSetVolume = { [weak self] vol in self?.setVolume(vol) }
        lab.onGetVolume = { [weak self] in
            guard let self else { return 0.75 }
            if self.appleActive { return self.apple.volume }
            if self.onlineActive { return self.online.volume }
            return self.player?.volume ?? 0.75
        }
    }

    /// Publish the first real frame immediately instead of leaving the system
    /// paused until the next timer tick. The signature coalesces observations.
    func notifyPlaybackUpdated() {
        refresh()
    }

    // MARK: - Transport

    private var appleActive: Bool { apple.active }
    private var onlineActive: Bool { online.active }
    private var anyEngineHasTrack: Bool {
        appleActive || onlineActive || player?.current != nil || !(player?.queue.isEmpty ?? true)
    }

    private var now: (engine: String, title: String, artist: String, album: String, playing: Bool, progress: Double, duration: Double, artworkData: Data?, artworkURL: URL?) {
        if appleActive, let song = apple.currentSong {
            return ("apple", song.title, song.artist, song.album, apple.playing, apple.progress, apple.duration, apple.artworkData(for: song.id), nil)
        }
        if onlineActive, let song = online.current {
            return ("online", song.title, song.artist, song.album, online.playing, online.progress, online.duration,
                    nil, online.artwork[song.id])
        }
        let track = player?.current
        return ("local", track?.title ?? tr("尚未播放", "Nothing playing"),
                track?.artist ?? "CLAibum", track?.album ?? "CLAibum",
                player?.playing ?? false,
                player?.progress ?? 0, player?.duration ?? 0, track?.artwork, nil)
    }

    var currentVolume: Double {
        if appleActive { return apple.volume }
        if onlineActive { return online.volume }
        return player?.volume ?? 0.8
    }

    func setVolume(_ value: Double) {
        let clamped = min(1.0, max(0.0, value))
        if clamped > 0.01 { lastNonZeroVolume = clamped }
        player?.volume = clamped
        online.setVolume(clamped)
        apple.setVolume(clamped)
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func adjustVolume(delta: Double) {
        setVolume(currentVolume + delta)
    }

    func toggleMute() {
        if currentVolume > 0.01 {
            lastNonZeroVolume = currentVolume
            setVolume(0)
        } else {
            setVolume(max(0.15, lastNonZeroVolume))
        }
    }

    func play() {
        if !anyEngineHasTrack {
            onBridgeTransport?("togglePlay")
            refresh(force: true)
            return
        }
        if appleActive { apple.resume() }
        else if onlineActive { online.resume() }
        else if player?.playing != true { player?.resume() }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func pause() {
        if appleActive { apple.pause() }
        else if onlineActive { online.pause() }
        else { player?.pause() }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func playPause() {
        if !anyEngineHasTrack {
            onBridgeTransport?("togglePlay")
            refresh(force: true)
            return
        }
        if appleActive { apple.toggle() }
        else if onlineActive { online.toggle() }
        else { player?.toggle() }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func next() {
        if !anyEngineHasTrack {
            onBridgeTransport?("next")
            refresh(force: true)
            return
        }
        guard let player else { return }
        if appleActive { apple.skip(1, localPlayer: player) }
        else if onlineActive { online.skip(1, local: player) }
        else { player.next() }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func previous() {
        if !anyEngineHasTrack {
            onBridgeTransport?("prev")
            refresh(force: true)
            return
        }
        guard let player else { return }
        if appleActive { apple.skip(-1, localPlayer: player) }
        else if onlineActive { online.skip(-1, local: player) }
        else { player.previous() }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func seek(to seconds: Double) {
        if appleActive { apple.seek(seconds) }
        else if onlineActive { online.seek(seconds) }
        else { player?.seek(seconds) }
        onPlaybackStateChanged?()
        refresh(force: true)
    }

    func skipBy(_ deltaSeconds: Double) {
        let info = now
        let target = max(0, min(info.duration > 0 ? info.duration : info.progress + deltaSeconds, info.progress + deltaSeconds))
        seek(to: target)
    }

    func flipPage(_ step: Int) {
        guard Date().timeIntervalSince(lastPageFlip) > 0.28 else { return }
        lastPageFlip = Date()
        navigate?(step)
    }

    // MARK: - CoreAudio Hot-Plug & Sleep/Wake

    private func installAudioDeviceListenersIfNeeded() {
        guard !audioListenersInstalled else { return }
        audioListenersInstalled = true

        let defaultID = MacAudioMonitorHelper.defaultOutputDeviceID()
        lastDefaultDeviceID = defaultID
        lastDefaultDeviceName = MacAudioMonitorHelper.stringProperty(deviceID: defaultID, selector: kAudioObjectPropertyName) ?? ""

        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(systemObject, &defaultAddr, DispatchQueue.main) { [weak self] _, _ in
            Task { @MainActor in self?.handleAudioHardwareChange(defaultChanged: true) }
        }

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(systemObject, &devicesAddr, DispatchQueue.main) { [weak self] _, _ in
            Task { @MainActor in self?.handleAudioHardwareChange(defaultChanged: false) }
        }
    }

    private func handleAudioHardwareChange(defaultChanged: Bool) {
        let newDefaultID = MacAudioMonitorHelper.defaultOutputDeviceID()
        let newDefaultName = MacAudioMonitorHelper.stringProperty(deviceID: newDefaultID, selector: kAudioObjectPropertyName) ?? ""

        // If the user explicitly pinned an output device that was just unplugged,
        // fall back cleanly to the macOS system default output so audio never goes silent.
        if let pinnedUID = player?.outputDeviceUID, !pinnedUID.isEmpty {
            let liveUIDs = MacAudioMonitorHelper.allOutputDeviceUIDs()
            if !liveUIDs.contains(pinnedUID) {
                UserDefaults.standard.set("", forKey: "audioOutputDeviceUID")
                player?.outputDeviceUID = nil
            }
        }

        var notice: String? = nil
        if defaultChanged, newDefaultID != lastDefaultDeviceID, newDefaultID != kAudioObjectUnknown {
            let wasHeadphones = MacAudioMonitorHelper.isExternalHeadphoneLike(deviceID: lastDefaultDeviceID, name: lastDefaultDeviceName)
            let nowBuiltInSpeaker = MacAudioMonitorHelper.isBuiltInSpeaker(deviceID: newDefaultID, name: newDefaultName)
            let pauseOnDisconnect = (UserDefaults.standard.object(forKey: "crystal.autoPauseOnDisconnect") as? Bool) ?? true
            if pauseOnDisconnect && wasHeadphones && nowBuiltInSpeaker && now.playing {
                pause()
                notice = tr("耳机已断开，已自动暂停播放", "Headphones disconnected — playback paused")
            } else if !newDefaultName.isEmpty {
                notice = tr("音频输出已切换至 \(newDefaultName)", "Audio output switched to \(newDefaultName)")
            }
            lastDefaultDeviceID = newDefaultID
            lastDefaultDeviceName = newDefaultName
        }

        onAudioDevicesChanged?(notice)
    }

    private func installSleepWakeObserversIfNeeded() {
        guard sleepObserver == nil else { return }
        let ws = NSWorkspace.shared.notificationCenter
        sleepObserver = ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                let pauseOnSleep = (UserDefaults.standard.object(forKey: "crystal.autoPauseOnSleep") as? Bool) ?? true
                guard pauseOnSleep, let self, self.now.playing else { return }
                self.pause()
            }
        }
        wakeObserver = ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.onAudioDevicesChanged?(nil)
                self?.refresh(force: true)
            }
        }
    }

    // MARK: - Menu bar live activity

    private func installMenuBarIfNeeded() {
        let visible = (UserDefaults.standard.object(forKey: "crystal.showMenuBarStatus") as? Bool) ?? true
        guard visible else { return }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.title = ""
            button.image = Self.statusIcon()
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.setAccessibilityLabel(tr("CLAibum 迷你播放器", "CLAibum Mini Player"))
            button.toolTip = tr("CLAibum 迷你播放器", "CLAibum Mini Player")
            button.target = self
            button.action = #selector(toggleMenuBarPopover(_:))
        }
        statusItem = item
    }

    @objc private func toggleMenuBarPopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        refresh(force: true)
        MenuBarMiniPlayerController.shared.toggle(relativeTo: button)
    }

    func setMenuBarVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: "crystal.showMenuBarStatus")
        if visible {
            installMenuBarIfNeeded()
            refresh(force: true)
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func setSkipInterval(_ seconds: Double) {
        let clamped = max(5, min(60, seconds))
        UserDefaults.standard.set(clamped, forKey: "crystal.skipInterval")
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: clamped)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: clamped)]
    }

    private var cachedMPArtworkKey = ""
    private var cachedMPArtwork: MPMediaItemArtwork?
    private lazy var brandArtwork = Bundle.main.image(forResource: "BrandIcon").map(nowPlayingArtwork)

    static func statusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.white.cgColor)
            context.addPath(BrandBarsShape().path(in: rect.insetBy(dx: -2, dy: 0)).cgPath)
            context.fillPath()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "CLAibum"
        return image
    }

    private func startClock() {
        guard clock == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
        refresh(force: true)
    }
    private var clock: Timer?

    // Remote cover handoff for the system Now Playing module.
    private var nowPlayingArtworkURL: URL?
    private var nowPlayingArtworkTask: Task<Void, Never>?

    private func clockText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let value = Int(seconds.rounded())
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private func refresh(force: Bool = false) {
        // Only the attached desktop publishes metadata or creates UI.
        guard clock != nil else { return }
        let info = now
        let elapsed = clockText(info.progress)
        let total = clockText(info.duration)
        if let button = statusItem?.button {
            let detail = "\(info.title) — \(info.artist) · \(elapsed) / \(total)"
            if button.toolTip != detail {
                button.toolTip = detail
                button.setAccessibilityValue(detail)
            }
        }

        let vol: Double = appleActive ? apple.volume : (onlineActive ? online.volume : (player?.volume ?? 0.74))
        MenuBarMiniPlayerController.shared.state.update(
            title: info.title,
            artist: info.artist,
            album: info.album,
            playing: info.playing,
            progress: info.progress,
            duration: info.duration,
            volume: vol,
            usesLocalSpectrum: info.engine == "local",
            artworkData: info.artworkData,
            artworkURL: info.artworkURL,
            sleepRemainingSec: SoundLabEngine.shared.sleepRemainingSec
        )

        PlaybackIsland.shared.update(hasTrack: appleActive || onlineActive || player?.current != nil)
        LyricsEngine.shared.updatePlayback(
            trackID: (appleActive ? apple.currentSong?.id : (onlineActive ? online.current?.id : player?.current?.id)) ?? "",
            title: info.title,
            artist: info.artist,
            album: info.album,
            filePath: info.engine == "local" ? player?.current?.path : nil,
            time: info.progress,
            duration: info.duration,
            playing: info.playing,
            domLyrics: onlineActive ? online.domLyrics : [],
            domIndex: onlineActive ? online.domLyricIndex : -1
        )

        // Only push MPNowPlayingInfoCenter when track, playback state, or duration changes (or on forced seek/update).
        // macOS extrapolates elapsed time automatically via playbackRate, avoiding 1Hz TIFF encoding on the main thread.
        let identity = appleActive ? apple.currentSong?.id : (onlineActive ? online.current?.id : player?.current?.id)
        guard let identity else {
            if !lastMenuSignature.isEmpty {
                lastMenuSignature = ""
                nowPlayingArtworkTask?.cancel()
                nowPlayingArtworkTask = nil
                MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
                MPNowPlayingInfoCenter.default().playbackState = .stopped
            }
            return
        }
        let signature = "\(info.engine)|\(identity)|\(info.title)|\(info.artist)|\(info.playing)|\(Int(info.duration.rounded()))|\(info.artworkURL?.absoluteString ?? "")"
        if force || signature != lastMenuSignature {
            lastMenuSignature = signature
            updateNowPlayingInfo(info)
        }
    }

    private func updateNowPlayingInfo(_ info: (engine: String, title: String, artist: String, album: String, playing: Bool, progress: Double, duration: Double, artworkData: Data?, artworkURL: URL?)) {
        var payload: [String: Any] = [
            MPMediaItemPropertyTitle: info.title,
            MPMediaItemPropertyArtist: info.artist,
            MPMediaItemPropertyAlbumTitle: info.album.isEmpty ? "CLAibum" : info.album,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: info.progress,
            MPNowPlayingInfoPropertyPlaybackRate: info.playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        ]
        if info.duration > 0 { payload[MPMediaItemPropertyPlaybackDuration] = info.duration }

        if info.artworkURL != nowPlayingArtworkURL {
            nowPlayingArtworkURL = info.artworkURL
            nowPlayingArtworkTask?.cancel()
            nowPlayingArtworkTask = nil
        }
        let artKey = "\(info.engine)|\(info.album)|\(info.artist)|\(info.title)|\(info.artworkURL?.absoluteString ?? "")|\(info.artworkData?.count ?? 0)"
        var pendingArtworkURL: URL?
        if artKey == cachedMPArtworkKey, let cached = cachedMPArtwork {
            payload[MPMediaItemPropertyArtwork] = cached
        } else if let data = info.artworkData, let image = NSImage(data: data) {
            let mpArt = nowPlayingArtwork(image)
            cachedMPArtworkKey = artKey
            cachedMPArtwork = mpArt
            payload[MPMediaItemPropertyArtwork] = mpArt
        } else if let url = info.artworkURL, let image = ArtworkStore.shared.cached(url) {
            let mpArt = nowPlayingArtwork(image)
            cachedMPArtworkKey = artKey
            cachedMPArtwork = mpArt
            payload[MPMediaItemPropertyArtwork] = mpArt
        } else if let url = info.artworkURL {
            cachedMPArtworkKey = ""
            cachedMPArtwork = nil
            pendingArtworkURL = url
        } else {
            cachedMPArtworkKey = ""
            cachedMPArtwork = nil
        }

        if payload[MPMediaItemPropertyArtwork] == nil, let brandArtwork {
            payload[MPMediaItemPropertyArtwork] = brandArtwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = payload
        MPNowPlayingInfoCenter.default().playbackState = info.playing ? .playing : .paused

        if let url = pendingArtworkURL, nowPlayingArtworkTask == nil {
            nowPlayingArtworkTask = Task { [weak self] in
                guard let image = await ArtworkStore.shared.image(for: url, maxPixel: 720) else { return }
                guard !Task.isCancelled, let self, self.nowPlayingArtworkURL == url else { return }
                let mpArt = nowPlayingArtwork(image)
                self.cachedMPArtworkKey = artKey
                self.cachedMPArtwork = mpArt
                var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                current[MPMediaItemPropertyArtwork] = mpArt
                MPNowPlayingInfoCenter.default().nowPlayingInfo = current
            }
        }
    }

    private func menuTitle(_ text: String, bold: Bool = false, enabled: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = enabled
        if bold {
            item.attributedTitle = NSAttributedString(
                string: text,
                attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
            )
        }
        return item
    }

    @objc private func menuToggle() { playPause() }
    @objc private func menuNext() { next() }
    @objc private func menuPrevious() { previous() }
    @objc private func menuVolumeUp() { adjustVolume(delta: 0.08) }
    @objc private func menuVolumeDown() { adjustVolume(delta: -0.08) }
    @objc private func menuToggleMute() { toggleMute() }
    @objc private func menuShowApp() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - Media keys (macOS F7/F8/F9, AirPods, Bluetooth, Touch Bar, Control Center)

    private var mediaKeysReady = false

    private func installMediaKeysIfNeeded() {
        guard !mediaKeysReady else { return }
        mediaKeysReady = true
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.play() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.pause() }
            return .success
        }

        center.stopCommand.isEnabled = true
        center.stopCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.playPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.next() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.previous() }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { @Sendable [weak self] event in
            guard let position = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let seconds = position.positionTime
            DispatchQueue.main.async { self?.seek(to: seconds) }
            return .success
        }

        let savedSkip = UserDefaults.standard.double(forKey: "crystal.skipInterval")
        let initialSkip = savedSkip >= 5 ? savedSkip : 15

        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: initialSkip)]
        center.skipForwardCommand.addTarget { @Sendable [weak self] event in
            let stored = UserDefaults.standard.double(forKey: "crystal.skipInterval")
            let fallback = stored >= 5 ? stored : 15
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? fallback
            DispatchQueue.main.async { self?.skipBy(interval) }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: initialSkip)]
        center.skipBackwardCommand.addTarget { @Sendable [weak self] event in
            let stored = UserDefaults.standard.double(forKey: "crystal.skipInterval")
            let fallback = stored >= 5 ? stored : 15
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? fallback
            DispatchQueue.main.async { self?.skipBy(-interval) }
            return .success
        }
    }

    // MARK: - Trackpad gestures & macOS keyboard shortcuts

    private func installInputMonitorsIfNeeded() {
        guard scrollMonitor == nil else { return }

        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, event.hasPreciseScrollingDeltas else { return event }
            let swipeEnabled = (UserDefaults.standard.object(forKey: "crystal.trackpadSwipeEnabled") as? Bool) ?? true
            guard swipeEnabled else { return event }
            // Let 3D Vinyl Room and modal sheets own their own trackpad scroll gestures.
            if self.isVinyl3DActive?() == true { return event }
            if let win = event.window, win.isSheet || !win.canBecomeMain { return event }

            let blocked = !event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            if blocked { return event }

            let isEnd = event.phase == .ended || event.phase == .cancelled
            if isEnd, self.scrollGestureActive {
                if !self.scrollGestureCommitted {
                    self.albumScroll?(0, true)
                    self.scrollGestureCommitted = true
                }
                self.scrollGestureActive = false
                self.scrollEndWork?.cancel()
                self.scrollEndWork = nil
                return nil
            }

            if !event.momentumPhase.isEmpty {
                return self.scrollGestureCommitted ? nil : event
            }

            let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) * 1.15
            if horizontal {
                if event.phase == .began || event.phase == .mayBegin ||
                    (event.phase == .changed && !self.scrollGestureActive) {
                    self.scrollGestureActive = true
                    self.scrollGestureCommitted = false
                }
                guard self.scrollGestureActive, !self.scrollGestureCommitted else { return nil }

                let delta = event.scrollingDeltaX
                if delta != 0 { self.albumScroll?(delta, false) }

                self.scrollEndWork?.cancel()
                let end = DispatchWorkItem { [weak self] in
                    guard let self, self.scrollGestureActive, !self.scrollGestureCommitted else { return }
                    self.albumScroll?(0, true)
                    self.scrollGestureCommitted = true
                    self.scrollGestureActive = false
                }
                self.scrollEndWork = end
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: end)
                return nil
            }
            return event
        }

        // Trackpad pinch-to-zoom: pinch out enters Immersive Theater, pinch in exits it.
        magnifyMonitor = NSEvent.addLocalMonitorForEvents(matching: .magnify) { [weak self] event in
            guard let self else { return event }
            let pinchEnabled = (UserDefaults.standard.object(forKey: "crystal.pinchToTheater") as? Bool) ?? true
            guard pinchEnabled else { return event }
            if self.isVinyl3DActive?() == true { return event }
            if let win = event.window, win.isSheet || !win.canBecomeMain { return event }

            if event.phase == .began {
                self.magnifyAccum = 0
            }
            self.magnifyAccum += event.magnification
            if event.phase == .ended || event.phase == .cancelled {
                self.magnifyAccum = 0
                return event
            }
            guard Date().timeIntervalSince(self.lastMagnifyTrigger) > 0.55 else { return event }
            if self.magnifyAccum > 0.16 {
                self.lastMagnifyTrigger = Date()
                self.magnifyAccum = 0
                self.setImmersive?(true)
                return nil
            } else if self.magnifyAccum < -0.16 {
                self.lastMagnifyTrigger = Date()
                self.magnifyAccum = 0
                self.setImmersive?(false)
                return nil
            }
            return event
        }

        // Standard macOS keyboard shortcuts (Media keys are handled cleanly by
        // MPRemoteCommandCenter without duplicate .systemDefined double-firing).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            guard let responder = NSApp.keyWindow?.firstResponder,
                  !(responder is NSTextView) else { return event }

            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if mods == [.command] {
                switch event.keyCode {
                case 30: Task { @MainActor in self.flipPage(1) }; return nil        // ⌘]
                case 33: Task { @MainActor in self.flipPage(-1) }; return nil       // ⌘[
                case 126: Task { @MainActor in self.adjustVolume(delta: 0.08) }; return nil  // ⌘↑
                case 125: Task { @MainActor in self.adjustVolume(delta: -0.08) }; return nil // ⌘↓
                default: break
                }
            } else if mods == [.command, .option], event.keyCode == 125 {
                // ⌥⌘↓ (Apple Music standard mute/unmute shortcut on macOS)
                Task { @MainActor in self.toggleMute() }
                return nil
            }
            return event
        }
    }
}

extension CrystalDesktopCenter: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        let info = now
        let elapsed = clockText(info.progress)
        let total = clockText(info.duration)
        let volPct = Int((currentVolume * 100).rounded())
        let deviceName = MeltAudioDeviceReader.defaultOutputDeviceName()

        menu.removeAllItems()
        menu.addItem(menuTitle(info.title, bold: true))
        menu.addItem(menuTitle("\(info.artist) · \(elapsed) / \(total)"))
        menu.addItem(menuTitle(info.playing ? tr("正在播放", "Playing") : tr("已暂停", "Paused")))

        menu.addItem(.separator())
        let toggle = NSMenuItem(title: info.playing ? tr("暂停", "Pause") : tr("播放", "Play"),
                                action: #selector(menuToggle), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let prev = NSMenuItem(title: tr("上一首", "Previous"), action: #selector(menuPrevious), keyEquivalent: "")
        prev.target = self
        menu.addItem(prev)

        let next = NSMenuItem(title: tr("下一首", "Next"), action: #selector(menuNext), keyEquivalent: "")
        next.target = self
        menu.addItem(next)

        menu.addItem(.separator())
        menu.addItem(menuTitle(tr("输出：\(deviceName)", "Output: \(deviceName)")))
        let volUp = NSMenuItem(title: tr("调大音量 (\(volPct)%)", "Volume Up (\(volPct)%)"), action: #selector(menuVolumeUp), keyEquivalent: "")
        volUp.target = self
        menu.addItem(volUp)
        let volDown = NSMenuItem(title: tr("调小音量", "Volume Down"), action: #selector(menuVolumeDown), keyEquivalent: "")
        volDown.target = self
        menu.addItem(volDown)
        let muteItem = NSMenuItem(title: volPct == 0 ? tr("取消静音", "Unmute") : tr("静音", "Mute"), action: #selector(menuToggleMute), keyEquivalent: "")
        muteItem.target = self
        menu.addItem(muteItem)

        menu.addItem(.separator())
        let show = NSMenuItem(title: tr("打开 CLAibum", "Open CLAibum"), action: #selector(menuShowApp), keyEquivalent: "")
        show.target = self
        menu.addItem(show)
        let quit = NSMenuItem(title: tr("退出 CLAibum", "Quit CLAibum"), action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }
}
