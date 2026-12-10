import AppKit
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

/// One place where the native desktop shell — menu bar live activity, media
/// keys and trackpad paging — talks to whichever playback engine owns the
/// sound right now. The WebUI remains the face; this is the Mac body around it.
@MainActor
final class CrystalDesktopCenter: NSObject {
    static let shared = CrystalDesktopCenter()

    private weak var player: Player?
    private var online: OnlinePlayback { .shared }
    private var apple: AppleMusicSyncManager { .shared }

    /// Set by the WebUI host: moves the on-screen page by ±1.
    var navigate: ((Int) -> Void)?
    /// Set by the WebUI host: steps the Cover Flow album by ±1 (home only).
    var stepAlbum: ((Int) -> Void)?
    /// Set by the WebUI host: streams a horizontal trackpad delta to the home
    /// Cover Flow so it follows the fingers, then settles once the gesture ends.
    var albumScroll: ((CGFloat, Bool) -> Void)?
    /// Set by the app shell.
    var toggleImmersive: (() -> Void)?

    // MARK: Menu bar

    private var statusItem: NSStatusItem?
    private var lastMenuSignature = ""

    // Floating live-activity capsule pinned under the menu bar.
    private var activityPanel: NSPanel?
    private var activityTitle: NSTextField?
    private var activityTime: NSTextField?
    private var activityPlay: NSButton?

    // MARK: Input monitors

    private var scrollMonitor: Any?
    private var keyMonitor: Any?
    private var scrollEndWork: DispatchWorkItem?
    private var scrollGestureActive = false
    private var scrollGestureCommitted = false
    private var lastPageFlip = Date.distantPast

    func attach(player: Player) {
        self.player = player
        installMenuBarIfNeeded()
        installMediaKeysIfNeeded()
        installInputMonitorsIfNeeded()
        startClock()
    }

    // MARK: - Transport

    private var appleActive: Bool { apple.active }
    private var onlineActive: Bool { online.active }

    private var now: (engine: String, title: String, artist: String, playing: Bool, progress: Double, duration: Double, artworkData: Data?, artworkURL: URL?) {
        if appleActive, let song = apple.currentSong {
            return ("apple", song.title, song.artist, apple.playing, apple.progress, apple.duration, nil, nil)
        }
        if onlineActive, let song = online.current {
            return ("online", song.title, song.artist, online.playing, online.progress, online.duration,
                    nil, online.artwork[song.id])
        }
        let track = player?.current
        return ("local", track?.title ?? tr("尚未播放", "Nothing playing"),
                track?.artist ?? "CRYSTAL", player?.playing ?? false,
                player?.progress ?? 0, player?.duration ?? 0, track?.artwork, nil)
    }

    func play() {
        if appleActive { if !apple.playing { apple.toggle() } }
        else if onlineActive { if !online.playing { online.toggle() } }
        else { player?.resume() }
        refresh(force: true)
    }

    func pause() {
        if appleActive { apple.pause() }
        else if onlineActive { online.pause() }
        else { player?.pause() }
        refresh(force: true)
    }

    func playPause() {
        if appleActive { apple.toggle() }
        else if onlineActive { online.toggle() }
        else { player?.toggle() }
        refresh(force: true)
    }

    func next() {
        guard let player else { return }
        if appleActive { apple.skip(1, localPlayer: player) }
        else if onlineActive { online.skip(1, local: player) }
        else { player.next() }
        refresh(force: true)
    }

    func previous() {
        guard let player else { return }
        if appleActive { apple.skip(-1, localPlayer: player) }
        else if onlineActive { online.skip(-1, local: player) }
        else { player.previous() }
        refresh(force: true)
    }

    func seek(to seconds: Double) {
        if appleActive { apple.seek(seconds) }
        else if onlineActive { online.seek(seconds) }
        else { player?.seek(seconds) }
        refresh(force: true)
    }

    func flipPage(_ step: Int) {
        guard Date().timeIntervalSince(lastPageFlip) > 0.28 else { return }
        lastPageFlip = Date()
        navigate?(step)
    }

    // MARK: - Menu bar live activity

    private func installMenuBarIfNeeded() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = statusIcon()
            button.imagePosition = .imageLeft
            button.imageScaling = .scaleProportionallyDown
            button.font = .systemFont(ofSize: 11, weight: .medium)
            button.toolTip = tr("CRYSTAL 实时播放", "CRYSTAL now playing")
        }
        NSLog("CRYSTAL status installed length=%d", Int(item.length))
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
    }

    private func statusAttributed(_ text: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        if let icon = statusIcon() {
            let attachment = NSTextAttachment()
            attachment.image = icon
            attachment.bounds = CGRect(x: 0, y: -2, width: 14, height: 14)
            result.append(NSAttributedString(attachment: attachment))
            result.append(NSAttributedString(string: "  "))
        }
        result.append(NSAttributedString(
            string: text,
            attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]
        ))
        return result
    }

    private func statusIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "BrandIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            let copy = image.copy() as? NSImage
            copy?.size = NSSize(width: 14, height: 14)
            return copy
        }
        return NSImage(systemSymbolName: "waveform", accessibilityDescription: "CRYSTAL")
    }

    private func installActivityPanelIfNeeded() {
        guard activityPanel == nil, let screen = NSScreen.main else { return }
        let width: CGFloat = 340
        let height: CGFloat = 46
        let frame = NSRect(
            x: screen.visibleFrame.maxX - width - 14,
            y: screen.visibleFrame.maxY - height - 8,
            width: width,
            height: height
        )
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false

        let glass = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glass.wantsLayer = true
        glass.layer?.backgroundColor = NSColor(red: 0.06, green: 0.045, blue: 0.12, alpha: 0.94).cgColor
        glass.layer?.cornerRadius = height / 2
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor

        let icon = NSImageView(frame: NSRect(x: 14, y: 11, width: 24, height: 24))
        icon.image = statusIcon()
        icon.imageScaling = .scaleProportionallyUpOrDown
        glass.addSubview(icon)

        let title = NSTextField(labelWithString: tr("尚未播放", "Nothing playing"))
        title.frame = NSRect(x: 46, y: 22, width: 176, height: 17)
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .white
        title.lineBreakMode = .byTruncatingTail
        glass.addSubview(title)
        activityTitle = title

        let time = NSTextField(labelWithString: "0:00 / 0:00")
        time.frame = NSRect(x: 46, y: 7, width: 176, height: 14)
        time.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        time.textColor = NSColor.white.withAlphaComponent(0.62)
        glass.addSubview(time)
        activityTime = time

        func button(_ symbol: String, _ x: CGFloat, _ action: Selector) -> NSButton {
            let b = NSButton(frame: NSRect(x: x, y: 11, width: 24, height: 24))
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            b.isBordered = false
            b.contentTintColor = .white
            b.target = self
            b.action = action
            glass.addSubview(b)
            return b
        }
        _ = button("backward.fill", 230, #selector(menuPrevious))
        activityPlay = button("pause.fill", 262, #selector(menuToggle))
        _ = button("forward.fill", 294, #selector(menuNext))

        panel.contentView = glass
        panel.orderFrontRegardless()
        activityPanel = panel
    }

    private func refreshActivityPanel(_ info: (engine: String, title: String, artist: String, playing: Bool, progress: Double, duration: Double, artwork: Data?)) {
        let elapsed = clockText(info.progress)
        let total = clockText(info.duration)
        activityTitle?.stringValue = info.title
        activityTime?.stringValue = "\(elapsed) / \(total)  ·  \(info.artist)"
        activityPlay?.image = NSImage(systemSymbolName: info.playing ? "pause.fill" : "play.fill", accessibilityDescription: nil)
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

    // Remote cover handoff for the system Now Playing module. The module shows a
    // generic speaker unless MPNowPlayingInfoCenter receives real artwork.
    private var nowPlayingArtworkURL: URL?
    private var nowPlayingArtworkTask: Task<Void, Never>?

    private func clockText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let value = Int(seconds.rounded())
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private func refresh(force: Bool = false) {
        guard let item = statusItem, let button = item.button else { return }
        let info = now
        let elapsed = clockText(info.progress)
        let total = clockText(info.duration)
        let mark = info.playing ? "▶︎" : "❚❚"
        let shortTitle = info.title.count > 18 ? String(info.title.prefix(18)) + "…" : info.title
        button.image = nil
        button.attributedTitle = statusAttributed("\(mark) \(shortTitle) · \(elapsed)")
        button.toolTip = "\(info.title) — \(info.artist) · \(elapsed) / \(total)"

        if force, let window = button.window {
            NSLog("CRYSTAL status frame=%@ visible=%d title=%@", NSStringFromRect(window.frame), window.isVisible ? 1 : 0, button.title)
        }
        let signature = "\(info.engine)|\(info.title)|\(info.artist)|\(info.playing)|\(elapsed)"
        if force || signature != lastMenuSignature {
            lastMenuSignature = signature
            updateNowPlayingInfo(info)
        }
        if let menu = item.menu, menu.numberOfItems > 0, !force {
            // Titles are refreshed lazily when the menu opens.
        }
    }

    private func updateNowPlayingInfo(_ info: (engine: String, title: String, artist: String, playing: Bool, progress: Double, duration: Double, artworkData: Data?, artworkURL: URL?)) {
        var payload: [String: Any] = [
            MPMediaItemPropertyTitle: info.title,
            MPMediaItemPropertyArtist: info.artist,
            MPMediaItemPropertyAlbumTitle: "CLAibum",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: info.progress,
            MPNowPlayingInfoPropertyPlaybackRate: info.playing ? 1.0 : 0.0,
        ]
        if info.duration > 0 { payload[MPMediaItemPropertyPlaybackDuration] = info.duration }

        // The system module needs an image, not a URL. Local tracks already carry
        // embedded data; streaming covers are downloaded through the shared cache.
        if info.artworkURL != nowPlayingArtworkURL {
            nowPlayingArtworkURL = info.artworkURL
            nowPlayingArtworkTask?.cancel()
            nowPlayingArtworkTask = nil
        }
        var pendingArtworkURL: URL?
        if let data = info.artworkData, let image = NSImage(data: data) {
            payload[MPMediaItemPropertyArtwork] = nowPlayingArtwork(image)
        } else if let url = info.artworkURL, let image = ArtworkStore.shared.cached(url) {
            payload[MPMediaItemPropertyArtwork] = nowPlayingArtwork(image)
        } else if let url = info.artworkURL {
            pendingArtworkURL = url
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = payload
        MPNowPlayingInfoCenter.default().playbackState = info.playing ? .playing : .paused

        if let url = pendingArtworkURL, nowPlayingArtworkTask == nil {
            nowPlayingArtworkTask = Task { [weak self] in
                guard let image = await ArtworkStore.shared.image(for: url, maxPixel: 720) else { return }
                guard !Task.isCancelled, let self, self.nowPlayingArtworkURL == url else { return }
                var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                current[MPMediaItemPropertyArtwork] = nowPlayingArtwork(image)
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
    @objc private func menuShowApp() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - Media keys

    private var mediaKeysReady = false

    private func installMediaKeysIfNeeded() {
        guard !mediaKeysReady else { return }
        mediaKeysReady = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let position = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: position.positionTime) }
            return .success
        }
    }

    // MARK: - Trackpad & keys

    private func installInputMonitorsIfNeeded() {
        guard scrollMonitor == nil else { return }

        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            if ProcessInfo.processInfo.environment["MELT_TRACE_SCROLL"] != nil {
                let line = "dx=\(event.scrollingDeltaX) dy=\(event.scrollingDeltaY) precise=\(event.hasPreciseScrollingDeltas) phase=\(event.phase.rawValue) momentum=\(event.momentumPhase.rawValue)\n"
                if let data = line.data(using: .utf8) {
                    let url = URL(fileURLWithPath: "/tmp/claibum_scroll.log")
                    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
                    else { try? data.write(to: url) }
                }
            }
            guard let self, event.hasPreciseScrollingDeltas else { return event }
            let blocked = !event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            if blocked { return event }

            // Trackpad gestures arrive in phases. Commit on finger-up instead of
            // waiting out the momentum tail, otherwise the switch feels delayed
            // by most of a second after the hand has already left the trackpad.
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

            // Inertia is consumed but never stepped: it would otherwise queue
            // extra albums after the release that was already committed.
            if !event.momentumPhase.isEmpty { return nil }

            let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            // Consume horizontal trackpad motion so the web view never rubber-bands sideways
            // (that sideways bounce is what produced the grey horizontal scrollbar and the
            // strip of clipped UI at the edge of the window).
            if horizontal {
                if event.phase == .began || event.phase == .mayBegin ||
                    (event.phase == .changed && !self.scrollGestureActive) {
                    self.scrollGestureActive = true
                    self.scrollGestureCommitted = false
                }
                guard self.scrollGestureActive, !self.scrollGestureCommitted else { return nil }

                let delta = event.scrollingDeltaX
                if delta != 0 { self.albumScroll?(delta, false) }

                // Devices (or synthetic events) that never deliver `.ended` still
                // settle quickly: 90ms after the last horizontal delta.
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

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .systemDefined]) { [weak self] event in
            guard let self else { return event }
            if event.type == .systemDefined, event.subtype.rawValue == 8 {
                let keyCode = Int((event.data1 & 0xFFFF0000) >> 16)
                let keyState = (event.data1 & 0x0000FF00) >> 8
                if keyState == 0x0A {
                    switch keyCode {
                    case 16: Task { @MainActor in self.playPause() }; return nil
                    case 17: Task { @MainActor in self.next() }; return nil
                    case 18: Task { @MainActor in self.previous() }; return nil
                    default: break
                    }
                }
            }
            if event.type == .keyDown,
               event.modifierFlags.contains(.command),
               let responder = NSApp.keyWindow?.firstResponder,
               !(responder is NSTextView) {
                switch event.keyCode {
                case 30: Task { @MainActor in self.flipPage(1) }; return nil   // ⌘]
                case 33: Task { @MainActor in self.flipPage(-1) }; return nil  // ⌘[
                default: break
                }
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
        let show = NSMenuItem(title: tr("打开 CRYSTAL", "Open CRYSTAL"), action: #selector(menuShowApp), keyEquivalent: "")
        show.target = self
        menu.addItem(show)
        let quit = NSMenuItem(title: tr("退出 CRYSTAL", "Quit CRYSTAL"), action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }
}
