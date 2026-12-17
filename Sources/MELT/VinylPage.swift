import AppKit
import SwiftUI
import Combine

struct VinylSceneView: NSViewRepresentable {
    @ObservedObject var controller: VinylSceneController

    func makeNSView(context: Context) -> VinylSCNView { controller.view }
    func updateNSView(_ nsView: VinylSCNView, context: Context) {}
}

struct VinylPage: View {
    @Bindable var player: Player
    let tracks: [Track]
    let onExit: () -> Void

    @ObservedObject private var online = OnlinePlayback.shared
    @ObservedObject private var apple = AppleMusicSyncManager.shared
    @ObservedObject private var accounts = MusicAccounts.shared
    @StateObject private var lyricsStore = MeltLyricsStore.shared
    @StateObject private var controller = VinylSceneController()
    @State private var layout: VinylLayout = .carousel
    @State private var hasLoaded = false
    @Environment(\.colorScheme) private var scheme
    @State private var compactToolbar = false
    @State private var hoveredSpace: VinylLayout?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragPointerX: CGFloat?
    private var isSlidingSpace: Bool { dragPointerX != nil }
    @State private var isTravellingSpace = false
    @State private var spaceFrames: [VinylLayout: CGRect] = [:]
    @State private var shuffleSpinCount = 0
    @State private var formBounceCount = 0
    @State private var isShuffle = false
    @State private var isRepeat = false
    @State private var volumeValue: Double = 0.74
    @State private var lastNonZeroVolume: Double = 0.74
    @State private var draggingSeekFraction: Double?
    @State private var isDraggingVolume = false
    @State private var coverArtwork: NSImage?
    @State private var coverArtworkAlbumID: String?
    @State private var frontCoverArtwork: NSImage?
    @State private var frontCoverArtworkAlbumID: String?
    @State private var showCustomizer = false
    @State private var showTutorial = false
    @State private var lastAutoStartedAlbumID: String?

    // Auto-hide HUD states (AppKit mouse monitor + hover wakes instantly; leaving hides smoothly)
    @State private var isTopHUDHovered = false
    @State private var isBottomHUDHovered = false
    @State private var topHUDVisible = true
    @State private var bottomHUDVisible = true
    @State private var topHideTask: Task<Void, Never>?
    @State private var bottomHideTask: Task<Void, Never>?
    @State private var mouseMonitor: Any?

    @AppStorage("vinyl3DStyle") private var vinyl3DStyle = "arcane"
    @AppStorage("vinyl3DForm") private var vinyl3DForm = Vinyl3DForm.vinyl.rawValue
    @AppStorage("vinyl3DSpectrumStyle") private var vinyl3DSpectrumStyle = Vinyl3DSpectrumStyle.bars.rawValue
    @AppStorage("vinyl3DRingCount") private var vinyl3DRingCount = 2
    @AppStorage("vinyl3DShardCount") private var vinyl3DShardCount = 12
    @AppStorage("vinyl3DCustomPrimary") private var vinyl3DCustomPrimary = "#60a5fa"
    @AppStorage("vinyl3DCustomSecondary") private var vinyl3DCustomSecondary = "#a855f7"
    @AppStorage("vinyl3DCustomAccent") private var vinyl3DCustomAccent = "#f472b6"
    @AppStorage("vinyl3DParticleForm") private var vinyl3DParticleForm = VinylParticleForm.stardust.rawValue
    @AppStorage("vinyl3DParticleLyrics") private var vinyl3DParticleLyrics = true
    @AppStorage("vinyl3DAutoHideHUD") private var vinyl3DAutoHideHUD = true
    @AppStorage("spaceVinylScale") private var spaceVinylScale = 1.0
    @AppStorage("vinyl3DSpinSpeed") private var vinyl3DSpinSpeed = 1.0
    @AppStorage("vinyl3DParticles") private var vinyl3DParticles = true
    @AppStorage("vinyl3DShowRings") private var vinyl3DShowRings = true
    @AppStorage("vinyl3DGlow") private var vinyl3DGlow = 1.0

    private var activeParticleForm: VinylParticleForm {
        VinylParticleForm(rawValue: vinyl3DParticleForm) ?? .stardust
    }
    private var activeBackdropAlbum: VinylAlbum? {
        controller.selected ?? controller.albums.first
    }
    private var activeBackdropArtwork: NSImage? {
        if let sel = controller.selected {
            return coverArtworkAlbumID == sel.id ? coverArtwork : nil
        }
        if let front = controller.albums.first {
            return frontCoverArtworkAlbumID == front.id ? frontCoverArtwork : nil
        }
        return nil
    }
    private var activeParticleLyricText: String {
        guard controller.phase.isPlaybackStage else { return "" }
        let isOnlineTrack = selected != nil && selected?.providerID != "local" && selected?.providerID != "apple"
        let resolved = lyricsStore.activeIndex(
            at: progress,
            duration: max(1, duration),
            domLyrics: isOnlineTrack ? online.domLyrics : [],
            domIndex: isOnlineTrack ? online.domLyricIndex : -1
        )
        if resolved.index >= 0, resolved.index < resolved.lines.count {
            return resolved.lines[resolved.index].text
        }
        return currentTrack?.title ?? selected?.title ?? ""
    }

    private var selected: VinylAlbum? { controller.selected }
    private var currentTrack: VinylTrack? {
        guard let selected, selected.tracks.indices.contains(controller.trackIndex) else { return selected?.primaryTrack }
        return selected.tracks[controller.trackIndex]
    }
    private var isPlaying: Bool {
        guard let selected, let currentTrack else { return false }
        if selected.providerID == "local" {
            return player.playing && player.current?.id == currentTrack.id
        }
        if selected.providerID == "apple" {
            return apple.playing && apple.currentSong?.id == currentTrack.id
        }
        return online.playing && online.current?.id == currentTrack.id
    }
    private var isLoadingCurrentTrack: Bool {
        guard let selected, let currentTrack, selected.providerID != "local", selected.providerID != "apple" else {
            return false
        }
        return online.active && online.loading && online.current?.id == currentTrack.id
    }

    private var progress: Double {
        if selected?.providerID == "local" { return player.progress }
        if selected?.providerID == "apple" { return apple.progress }
        return online.progress
    }
    private var duration: Double {
        if selected?.providerID == "local" { return player.duration }
        if selected?.providerID == "apple" { return apple.duration }
        return online.duration
    }
    private var progressFraction: Double {
        if let dragging = draggingSeekFraction { return dragging }
        guard duration > 0 else { return 0 }
        return min(1, max(0, progress / duration))
    }
    private var displayedProgress: Double {
        if let dragging = draggingSeekFraction, duration > 0 { return dragging * duration }
        return progress
    }

    private var effectiveTopHUDVisible: Bool {
        !vinyl3DAutoHideHUD || topHUDVisible || isTopHUDHovered || showCustomizer || showTutorial || isSlidingSpace
    }
    private var effectiveBottomHUDVisible: Bool {
        !vinyl3DAutoHideHUD || !controller.phase.isPlaybackStage || bottomHUDVisible || isBottomHUDHovered || draggingSeekFraction != nil || isDraggingVolume || showCustomizer || showTutorial
    }

    var body: some View {
        ZStack {
            VinylSpatialBackdropView(
                artwork: activeBackdropArtwork,
                albumKey: activeBackdropAlbum?.id ?? "default",
                form: activeParticleForm,
                isPlaying: isPlaying,
                isPlaybackStage: controller.phase.isPlaybackStage,
                showParticleLyrics: vinyl3DParticleLyrics,
                lyricText: activeParticleLyricText,
                intensity: vinyl3DGlow
            )

            VinylSceneView(controller: controller)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top bar with subtle wake pill when auto-hidden + full Liquid Glass controls when hovered
                ZStack(alignment: .topTrailing) {
                    topBar
                        .opacity(effectiveTopHUDVisible ? 1.0 : 0.0)
                        .offset(y: effectiveTopHUDVisible ? 0 : -10)
                        .allowsHitTesting(effectiveTopHUDVisible)
                        .animation(.spring(response: 0.34, dampingFraction: 0.76), value: effectiveTopHUDVisible)

                    if !effectiveTopHUDVisible {
                        Button {
                            wakeTopHUD()
                            scheduleTopHUDHide(delay: 4.5)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(.white.opacity(0.76))
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .vinylToolbarGlass(radius: 14)
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                        .padding(.top, 28)
                        .padding(.trailing, 24)
                        .transition(.opacity)
                        .help(tr("移动鼠标至右上角显示全部控制按钮", "Hover top-right to reveal all controls"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .onHover { hovering in
                    isTopHUDHovered = hovering
                    if hovering {
                        wakeTopHUD()
                    } else {
                        scheduleTopHUDHide()
                    }
                }

                Spacer(minLength: 0)

                // Bottom Home-style QQ-bouncy Liquid Glass player dock (auto-hides smoothly on mouse leave)
                ZStack(alignment: .bottom) {
                    bottomPanel
                        .padding(.horizontal, 24)
                        .padding(.bottom, 22)
                        .opacity(effectiveBottomHUDVisible ? 1.0 : 0.0)
                        .offset(y: effectiveBottomHUDVisible ? 0 : 46)
                        .scaleEffect(
                            x: effectiveBottomHUDVisible ? 1.0 : 0.94,
                            y: effectiveBottomHUDVisible ? 1.0 : 0.84,
                            anchor: .bottom
                        )
                        .allowsHitTesting(effectiveBottomHUDVisible)
                        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.50), value: effectiveBottomHUDVisible)

                    if !effectiveBottomHUDVisible && controller.phase.isPlaybackStage {
                        Button {
                            wakeBottomHUD()
                            scheduleBottomHUDHide(delay: 3.2)
                        } label: {
                            Capsule(style: .continuous)
                                .fill(.white.opacity(0.32))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(.white.opacity(0.48), lineWidth: 0.5)
                                }
                                .frame(width: 60, height: 5)
                                .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                                .padding(.horizontal, 44)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(LiquidPressButtonStyle())
                        .padding(.bottom, 4)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        .help(tr("移动鼠标至底部唤出播放控制栏", "Hover bottom edge to reveal player dock"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
                .contentShape(Rectangle())
                .onHover { hovering in
                    isBottomHUDHovered = hovering
                    if hovering {
                        wakeBottomHUD()
                    } else {
                        scheduleBottomHUDHide(delay: 0.75)
                    }
                }
            }
            .zIndex(10)

            if showCustomizer {
                customizerOverlay
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 84)
                    .padding(.trailing, 24)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .topTrailing)))
                    .zIndex(30)
            }

            if showTutorial {
                tutorialOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                    .zIndex(40)
            }
        }
        .onDisappear {
            if let monitor = mouseMonitor {
                NSEvent.removeMonitor(monitor)
                mouseMonitor = nil
            }
            topHideTask?.cancel()
            bottomHideTask?.cancel()
            controller.stop()
        }
        .onAppear {
            installMouseMonitor()
            volumeValue = Double(player.volume)
            if volumeValue > 0.01 { lastNonZeroVolume = volumeValue }
            // Keep sequential order predictable by default; user can explicitly toggle Shuffle in dock.
            isShuffle = false
            isRepeat = player.state.repeatMode != .off || online.repeatAll || apple.repeatAll
            controller.onTrackSwipe = { direction in
                step(direction)
            }
            wakeTopHUD()
            wakeBottomHUD()
            scheduleTopHUDHide(delay: 5.0)

            guard !hasLoaded else { return }
            hasLoaded = true
            LocalLibrary.provider = { tracks }
            if let raw = ProcessInfo.processInfo.environment["MELT_VINYL_LAYOUT"],
               let option = VinylLayout(rawValue: raw) {
                layout = option
            }
            let albums = VinylLibrary.makeAlbums()
            controller.load(albums, layout: layout)
            loadFrontCoverArtwork()
            online.warmUpPipeline()
            speculateFrontAlbum()
            if ProcessInfo.processInfo.environment["MELT_VINYL_STEP"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { controller.stepCarousel(1) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CLAibumVinylStyleDidChange"))) { _ in
            controller.refreshVinylStyle()
        }
        .onChange(of: player.volume) { _, newVol in
            let v = Double(newVol)
            if abs(v - volumeValue) > 0.005 {
                volumeValue = v
                if v > 0.01 { lastNonZeroVolume = v }
            }
        }
        .onChange(of: controller.selected?.id) { _, newID in
            loadSelectedCoverArtwork()
            refreshLyricsForCurrentTrack()
            if let newID, let selected, let track = currentTrack,
               lastAutoStartedAlbumID != newID {
                // Start loading & playing IMMEDIATELY when clicking an album so audio
                // buffers in parallel with the 3D vinyl extraction animation (saves ~2.8s!).
                lastAutoStartedAlbumID = newID
                if !isPlaying && !isLoadingCurrentTrack {
                    play(track, in: selected)
                }
            } else if newID == nil {
                lastAutoStartedAlbumID = nil
            }
        }
        .onChange(of: controller.phase) { _, newPhase in
            if newPhase == .vinylExtracted, let selected, let track = currentTrack {
                // Ensure playback state mirrors the active engine once extraction lands
                if isPlaying {
                    controller.setPlaying(true)
                } else if lastAutoStartedAlbumID != selected.id && !isLoadingCurrentTrack {
                    lastAutoStartedAlbumID = selected.id
                    play(track, in: selected)
                }
                wakeBottomHUD()
                scheduleBottomHUDHide(delay: 2.0)
            } else if newPhase == .discovering {
                lastAutoStartedAlbumID = nil
                wakeTopHUD()
                wakeBottomHUD()
                scheduleTopHUDHide(delay: 3.0)
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing && !isBottomHUDHovered {
                scheduleBottomHUDHide(delay: 1.6)
            }
        }
        .onChange(of: controller.trackIndex) { _, _ in
            loadSelectedCoverArtwork()
            refreshLyricsForCurrentTrack()
        }
        .onChange(of: controller.albums.first?.id) { _, _ in
            loadFrontCoverArtwork()
            speculateFrontAlbum()
        }
        .onReceive(accounts.$accounts.map { $0.map(\.updated) }.removeDuplicates().dropFirst()
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)) { _ in
            guard controller.phase == .discovering else { return }
            let albums = VinylLibrary.makeAlbums()
            controller.load(albums, layout: layout)
            loadFrontCoverArtwork()
            if ProcessInfo.processInfo.environment["MELT_VINYL_STEP"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { controller.stepCarousel(1) }
            }
        }
        .modifier(PlaybackSyncModifier(
            applePlaying: apple.playing,
            appleSongID: apple.currentSong?.id,
            onlinePlaying: online.playing,
            onlineAccountID: online.currentAccountID,
            onlineSongID: online.current?.id,
            onlineArtworkCount: online.artwork.count,
            localPlaying: player.playing,
            localSongID: player.current?.id,
            onApplePlaying: { playing in
                if selected?.providerID == "apple" {
                    controller.setPlaying(playing && apple.currentSong?.id == currentTrack?.id)
                }
            },
            onAppleSong: { id in syncToPlayingTrack(id: id, providerID: "apple") },
            onOnlinePlaying: { playing in
                if let selected, selected.providerID != "local", selected.providerID != "apple" {
                    controller.setPlaying(playing && online.current?.id == currentTrack?.id)
                }
            },
            onLocalPlaying: { playing in
                if selected?.providerID == "local" {
                    controller.setPlaying(playing && player.current?.id == currentTrack?.id)
                }
            },
            onOnlineAccount: {
                if online.active { syncToPlayingTrack(id: online.current?.id, providerID: "online") }
            },
            onOnlineSong: { id in syncToPlayingTrack(id: id, providerID: "online") },
            onLocalSong: { id in syncToPlayingTrack(id: id, providerID: "local") },
            onOnlineArtworkCount: {
                if coverArtwork == nil, controller.selected != nil {
                    loadSelectedCoverArtwork()
                }
                if frontCoverArtwork == nil, controller.albums.first != nil {
                    loadFrontCoverArtwork()
                }
            }
        ))
    }

    private struct PlaybackSyncModifier: ViewModifier {
        let applePlaying: Bool
        let appleSongID: String?
        let onlinePlaying: Bool
        let onlineAccountID: UUID?
        let onlineSongID: String?
        let onlineArtworkCount: Int
        let localPlaying: Bool
        let localSongID: String?
        let onApplePlaying: (Bool) -> Void
        let onAppleSong: (String?) -> Void
        let onOnlinePlaying: (Bool) -> Void
        let onLocalPlaying: (Bool) -> Void
        let onOnlineAccount: () -> Void
        let onOnlineSong: (String?) -> Void
        let onLocalSong: (String?) -> Void
        let onOnlineArtworkCount: () -> Void

        func body(content: Content) -> some View {
            content
                .onChange(of: applePlaying) { _, v in onApplePlaying(v) }
                .onChange(of: appleSongID) { _, v in onAppleSong(v) }
                .onChange(of: onlinePlaying) { _, v in onOnlinePlaying(v) }
                .onChange(of: localPlaying) { _, v in onLocalPlaying(v) }
                .onChange(of: onlineAccountID) { _, _ in onOnlineAccount() }
                .onChange(of: onlineSongID) { _, v in onOnlineSong(v) }
                .onChange(of: localSongID) { _, v in onLocalSong(v) }
                .onChange(of: onlineArtworkCount) { _, _ in onOnlineArtworkCount() }
        }
    }

    // MARK: HUD Auto-Hide Timers & Bulletproof AppKit Mouse Monitor

    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .mouseExited]) { event in
            if event.type == .mouseExited {
                Task { @MainActor in
                    if isTopHUDHovered {
                        isTopHUDHovered = false
                        scheduleTopHUDHide(delay: 0.9)
                    }
                    if isBottomHUDHovered || (bottomHUDVisible && bottomHideTask == nil && controller.phase.isPlaybackStage) {
                        isBottomHUDHovered = false
                        scheduleBottomHUDHide(delay: 0.75)
                    }
                }
                return event
            }
            if let win = event.window, let contentView = win.contentView {
                let pt = contentView.convert(event.locationInWindow, from: nil)
                let bounds = contentView.bounds
                let h = bounds.height
                let inWindow = bounds.contains(pt)
                let inTopZone = inWindow && h > 0 && pt.y >= (h - 135)
                let inBottomZone = inWindow && h > 0 && pt.y <= 135
                Task { @MainActor in
                    if inTopZone {
                        isTopHUDHovered = true
                        wakeTopHUD()
                    } else if isTopHUDHovered {
                        isTopHUDHovered = false
                        scheduleTopHUDHide(delay: 1.6)
                    }
                    if inBottomZone {
                        isBottomHUDHovered = true
                        wakeBottomHUD()
                    } else if isBottomHUDHovered || (bottomHUDVisible && bottomHideTask == nil && controller.phase.isPlaybackStage) {
                        isBottomHUDHovered = false
                        scheduleBottomHUDHide(delay: 0.75)
                    }
                }
            }
            return event
        }
    }

    private func wakeTopHUD() {
        topHideTask?.cancel()
        topHideTask = nil
        if !topHUDVisible { topHUDVisible = true }
    }

    private func scheduleTopHUDHide(delay: TimeInterval = 2.0) {
        topHideTask?.cancel()
        guard vinyl3DAutoHideHUD else { topHUDVisible = true; return }
        topHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            if !isTopHUDHovered && !showCustomizer && !showTutorial && !isSlidingSpace {
                topHUDVisible = false
            }
        }
    }

    private func wakeBottomHUD() {
        bottomHideTask?.cancel()
        bottomHideTask = nil
        if !bottomHUDVisible { bottomHUDVisible = true }
    }

    private func scheduleBottomHUDHide(delay: TimeInterval = 0.85) {
        bottomHideTask?.cancel()
        guard vinyl3DAutoHideHUD else { bottomHUDVisible = true; return }
        bottomHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            if !isBottomHUDHovered && draggingSeekFraction == nil && !isDraggingVolume && !showCustomizer && !showTutorial && controller.phase.isPlaybackStage {
                bottomHUDVisible = false
            }
        }
    }

    // MARK: Top Bar (Home / Settings Liquid Glass Style — Top-Right Auto-Hide)

    @ViewBuilder private var toolbarSubtitle: some View {
        if controller.phase.isPlaybackStage, let selected {
            Text("\(selected.artist) · \(selected.sourceName)")
        } else {
            let count = controller.albumCount
            let albums = tr("\(count) 张专辑", count == 1 ? "1 album" : "\(count) albums")
            ViewThatFits(in: .horizontal) {
                if layout == .carousel {
                    Text(tr("\(albums) · 移至右上角切换空间 · 点击专辑播放",
                            "\(albums) · Hover at the top right to switch spaces · Click an album to play"))
                } else {
                    Text(tr("\(albums) · 拖动环绕 · 捏合缩放 · 点击专辑播放",
                            "\(albums) · Drag to orbit · Pinch to zoom · Click an album to play"))
                }
                Text(tr("\(albums) · 点击专辑播放", "\(albums) · Click an album to play"))
                Text(albums)
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "opticaldisc")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(tr("黑胶空间", "Vinyl Room"))
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                toolbarSubtitle
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: 110, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(0)

            HStack(spacing: 8) {
                shuffleButton
                spaceSwitcher
                particleFormButton
                customizeButton
                tutorialButton
                exitButton
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .padding(.leading, 82)
        .padding(.trailing, 24)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width < (MeltLocale.isEnglish ? 1090 : 1000)
        } action: { compactToolbar = $0 }
    }

    private var particleFormButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8)) {
                formBounceCount += 1
                vinyl3DParticleForm = activeParticleForm.next().rawValue
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: activeParticleForm.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(Double(formBounceCount) * 360))
                Text(activeParticleForm.shortTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(0.94))
            .padding(.horizontal, 13)
            .frame(height: 38)
            .vinylToolbarGlass()
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(MeltBouncyButtonStyle())
        .help(tr("切换 4 万级 GPU 粒子形态（专辑星尘 / 星系旋臂 / 流光星瀑 / 深空星穹）",
                 "Switch 40K GPU particle form (Album Stardust / Spiral Galaxy / Starlight Flow / Deep Cosmos)"))
        .accessibilityLabel(tr("切换粒子形态", "Switch particle form"))
    }

    private var customizeButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8)) {
                showTutorial = false
                showCustomizer.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(tr("自定义", "Studio"))
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize()
            }
            .foregroundStyle(showCustomizer ? Color(red: 0.80, green: 0.70, blue: 1.0) : .white.opacity(0.94))
            .padding(.horizontal, 13)
            .frame(height: 38)
            .vinylToolbarGlass()
        }
        .buttonStyle(MeltBouncyButtonStyle())
        .help(tr("自定义黑胶主题、粒子形态、动态歌词与自动隐藏", "Customize vinyl theme, particle forms, lyrics & auto-hide"))
    }

    private var tutorialButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8)) {
                showCustomizer = false
                showTutorial.toggle()
            }
        } label: {
            Image(systemName: "questionmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(showTutorial ? Color(red: 0.66, green: 0.84, blue: 1.0) : .white.opacity(0.90))
                .frame(width: 38, height: 38)
                .vinylToolbarGlass()
        }
        .buttonStyle(MeltBouncyButtonStyle())
        .help(tr("使用教程", "Guide & Controls"))
        .accessibilityLabel(tr("使用教程", "Guide"))
    }

    private var exitButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 38, height: 38)
                .vinylToolbarGlass()
        }
        .buttonStyle(MeltBouncyButtonStyle())
        .help(tr("退出黑胶空间", "Exit Vinyl Room"))
        .accessibilityLabel(tr("退出黑胶空间", "Exit Vinyl Room"))
    }

    // MARK: Shuffle

    private var shuffleButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                shuffleSpinCount += 1
            }
            if controller.phase.isPlaybackStage {
                playRandomTrackInAlbum()
            } else {
                controller.shuffleRandomBatch(direction: 1)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(Double(shuffleSpinCount) * 180))
                Text(controller.phase.isPlaybackStage
                     ? tr("随机切歌", "Random")
                     : (layout == .carousel ? tr("随机切换", "Shuffle") : tr("随机换一批", "Shuffle")))
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 13)
            .frame(height: 38)
            .vinylToolbarGlass()
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(MeltBouncyButtonStyle())
        .help(controller.phase.isPlaybackStage
              ? tr("随机播放另一首歌曲", "Play a random track")
              : tr("从资料库随机切换新专辑（也支持双指左右滑动）", "Shuffle random albums (or two-finger swipe)"))
        .accessibilityLabel(tr("随机切换", "Shuffle"))
    }

    // MARK: Space switcher

    private var displayedLayout: VinylLayout {
        dragPointerX.flatMap(layoutAtRailX) ?? layout
    }

    private var activeThumbGeometry: (x: CGFloat, width: CGFloat)? {
        guard let current = spaceFrames[displayedLayout] else { return nil }
        let ordered = VinylLayout.allCases.compactMap { spaceFrames[$0] }
        guard let first = ordered.first, let last = ordered.last else {
            return (current.minX, current.width)
        }
        if isSlidingSpace, let px = dragPointerX {
            let minX = first.minX
            let maxX = max(minX, last.maxX - current.width)
            let x = min(maxX, max(minX, px - current.width * 0.5))
            return (x, current.width)
        }
        return (current.minX, current.width)
    }

    private var spaceSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(VinylLayout.allCases) { option in
                spaceSegment(option)
            }
        }
        .padding(4)
        .frame(height: 38)
        // Frames include the track inset. Position the lens in the same
        // coordinate space so the first and last tabs have equal margins.
        .background(alignment: .leading) {
            if let thumb = activeThumbGeometry {
                VinylLiquidLensThumb(inMotion: isSlidingSpace || isTravellingSpace)
                    .frame(width: thumb.width, height: 30)
                    .offset(x: thumb.x)
                    .animation(reduceMotion ? nil : (isSlidingSpace
                        ? .interactiveSpring(response: 0.12, dampingFraction: 0.86)
                        : .spring(response: 0.30, dampingFraction: 0.8)), value: thumb.x)
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84), value: thumb.width)
                    .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: "vinylSpaceRail")
        .onPreferenceChange(VinylSpaceFramePreferenceKey.self) { frames in
            spaceFrames = frames
        }
        .vinylToolbarGlass(interactive: false)
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("vinylSpaceRail"))
                .updating($dragPointerX) { value, x, _ in x = value.location.x }
                .onEnded { value in
                    guard let target = layoutAtRailX(value.location.x) else { return }
                    commitLayout(target, pulseTravel: false)
                }
        )
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("空间切换", "Space switcher"))
    }

    private func layoutAtRailX(_ x: CGFloat) -> VinylLayout? {
        let ordered = VinylLayout.allCases.compactMap { opt -> (VinylLayout, CGRect)? in
            guard let frame = spaceFrames[opt] else { return nil }
            return (opt, frame)
        }
        guard !ordered.isEmpty else { return nil }
        if let direct = ordered.first(where: { x >= $0.1.minX && x <= $0.1.maxX }) {
            return direct.0
        }
        return ordered.min(by: { abs($0.1.midX - x) < abs($1.1.midX - x) })?.0
    }

    private func commitLayout(_ option: VinylLayout, pulseTravel: Bool) {
        if layout == option && controller.phase == .discovering { return }
        if pulseTravel && !reduceMotion {
            isTravellingSpace = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                isTravellingSpace = false
            }
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78)) {
            layout = option
        }
        controller.setLayout(option)
    }

    private func spaceSegment(_ option: VinylLayout) -> some View {
        let isActive = option == displayedLayout
        let isHovered = hoveredSpace == option
        return Button {
            commitLayout(option, pulseTravel: true)
        } label: {
            HStack(spacing: 5) {
                if !compactToolbar {
                    Image(systemName: option.symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                Text(option.shortTitle)
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(isActive || isHovered ? 1 : 0.77))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(.white.opacity(isHovered && !isActive && !isSlidingSpace ? 0.10 : 0), in: Capsule())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: VinylSpaceFramePreferenceKey.self,
                        value: [option: geo.frame(in: .named("vinylSpaceRail"))]
                    )
                }
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredSpace = hovering ? option : (hoveredSpace == option ? nil : hoveredSpace)
        }
        .help(option.title)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    // MARK: Bottom Dock (1:1 Home Liquid Glass Player Bar)

    @ViewBuilder private var bottomPanel: some View {
        switch controller.phase {
        case .discovering:
            VStack(spacing: 6) {
                if controller.albumCount == 0 {
                    Text(tr("没有可用专辑", "No Albums Available"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(tr("请先在音乐服务里连接账号，或导入本地音乐", "Connect a music service or import local music first"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.52))
                } else {
                    Label(tr("点击专辑播放", "Click an album to play"), systemImage: "opticaldisc")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(layout == .carousel
                         ? tr("双指轻扫换碟  ·  拖动旋转  ·  捏合缩放", "Swipe to switch  ·  Drag to rotate  ·  Pinch to zoom")
                         : tr("双指轻扫换一批  ·  拖动环绕  ·  捏合缩放", "Swipe to browse  ·  Drag to orbit  ·  Pinch to zoom"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .vinylToolbarGlass(radius: 30, interactive: false)
        case .albumSelected, .transitioning, .sleeveFocused, .vinylExtracting:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).tint(.white)
                Text(controller.phase == .vinylExtracting ? tr("正在展开黑胶声场…", "Unfolding vinyl stage…") : tr("正在聚焦这张专辑…", "Bringing the sleeve into focus…"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
            }
            .padding(.horizontal, 22).padding(.vertical, 13)
            .vinylToolbarGlass(radius: 22, interactive: false)
        case .vinylExtracted, .playing, .paused:
            VStack(spacing: 10) {
                if let selected, selected.providerID != "local", selected.providerID != "apple",
                   online.active, let statusMsg = online.message, !statusMsg.isEmpty {
                    HStack(spacing: 10) {
                        if isLoadingCurrentTrack {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color(red: 1.0, green: 0.78, blue: 0.42))
                        }
                        Text(statusMsg)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.90))
                            .lineLimit(1)
                        Button {
                            online.retryCurrent(local: player)
                        } label: {
                            Text(tr("重试", "Retry"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.94))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.16)))
                        }
                        .buttonStyle(LiquidPressButtonStyle())
                        Button {
                            online.showSource = true
                        } label: {
                            Text(tr("展开播放页", "Open Player"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule(style: .continuous).fill(Color(red: 0.52, green: 0.34, blue: 0.98).opacity(0.85)))
                        }
                        .buttonStyle(LiquidPressButtonStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .vinylToolbarGlass(radius: 22, interactive: false)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                playbackBar
            }
        case .returning:
            Text(tr("正在回到专辑收藏…", "Returning to the collection…"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
                .padding(.horizontal, 22).padding(.vertical, 13)
                .vinylToolbarGlass(radius: 22, interactive: false)
        }
    }

    // MARK: Playback controls
    private var playbackBar: some View {
        // Match the width of the volume and action group on both sides.
        // At the 960 pt window minimum the seek track can still span 260 pt.
        let sideWidth: CGFloat = 286
        return HStack(spacing: 22) {
            // Left: 44x44 rounded-square cover + title + artist · clock
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.14, green: 0.11, blue: 0.24).opacity(0.78))
                    if let img = coverArtwork {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.24), lineWidth: 0.8)
                }
                .liquidJellySwell(scaleX: 1.07, scaleY: 1.09, lift: -1.5)

                VStack(alignment: .leading, spacing: 3) {
                    let title = currentTrack?.title ?? selected?.title ?? ""
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .help(title)
                    HStack(spacing: 5) {
                        if let artist = selected?.artist, !artist.isEmpty {
                            Text(artist).lineLimit(1).help(artist)
                            Text("·")
                        }
                        Text("\(clock(displayedProgress)) / \(clock(duration))")
                            .monospacedDigit().fixedSize()
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                }
            }
            .frame(minWidth: sideWidth, maxWidth: .infinity, alignment: .leading)

            // Keep the controls centered and let the timeline shrink before the side groups clip.
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    dockIconButton(
                        systemName: "shuffle",
                        size: 13,
                        active: isShuffle,
                        helpText: tr("随机播放", "Shuffle")
                    ) {
                        isShuffle.toggle()
                        player.shuffle = isShuffle
                        online.shuffle = isShuffle
                        apple.shuffle = isShuffle
                    }
                    dockIconButton(
                        systemName: "backward.end.fill",
                        size: 13.5,
                        disabled: controller.library.count <= 1 && (selected?.tracks.count ?? 1) <= 1,
                        helpText: tr("上一首", "Previous")
                    ) {
                        step(-1)
                    }

                    Button(action: togglePlayback) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(colors: [
                                    Color(red: 0.62, green: 0.41, blue: 1),
                                    Color(red: 0.42, green: 0.23, blue: 0.94)
                                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(Circle().strokeBorder(.white.opacity(0.26), lineWidth: 0.65))
                                .shadow(color: .purple.opacity(0.24), radius: 5, y: 1)
                            if isLoadingCurrentTrack {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                            } else {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .offset(x: isPlaying ? 0 : 1)
                                    .contentTransition(.symbolEffect(.replace))
                            }
                        }
                        .frame(width: 34, height: 34)
                    }
                    .buttonStyle(LiquidPressButtonStyle(isCircular: true, prominent: true))
                    .accessibilityLabel(isPlaying ? tr("暂停", "Pause") : tr("播放", "Play"))
                    .help(isPlaying ? tr("暂停", "Pause") : tr("播放", "Play"))

                    dockIconButton(
                        systemName: "forward.end.fill",
                        size: 13.5,
                        disabled: controller.library.count <= 1 && (selected?.tracks.count ?? 1) <= 1,
                        helpText: tr("下一首", "Next")
                    ) {
                        step(1)
                    }
                    dockIconButton(
                        systemName: "repeat",
                        size: 13,
                        active: isRepeat,
                        helpText: tr("列表循环", "Repeat All")
                    ) {
                        isRepeat.toggle()
                        player.state.repeatMode = isRepeat ? .all : .off
                        online.repeatAll = isRepeat
                        apple.repeatAll = isRepeat
                    }
                }
                .padding(.horizontal, 7)
                .frame(height: 42)
                .vinylControlGroup(radius: 21)

                LiquidGlassSlider(
                    value: progressFraction,
                    gradient: LinearGradient(
                        colors: [
                            Color(red: 0.56, green: 0.36, blue: 0.98),
                            Color(red: 0.66, green: 0.34, blue: 0.98),
                            Color(red: 0.24, green: 0.78, blue: 0.98)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    onChanged: { frac in
                        draggingSeekFraction = frac
                        wakeBottomHUD()
                    },
                    onEnded: { frac in
                        draggingSeekFraction = nil
                        seek(toFraction: frac)
                        if !isBottomHUDHovered { scheduleBottomHUDHide(delay: 0.85) }
                    }
                )
                .frame(height: 20)
                .accessibilityLabel(tr("播放进度", "Playback position"))
                .accessibilityValue(clock(displayedProgress))
            }
            .frame(minWidth: 204, idealWidth: 420, maxWidth: 420)
            .layoutPriority(1)

            // Right: Mute/Volume droplet slider + 4-button Home-style Liquid Glass action pill
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Button {
                        if volumeValue > 0.005 {
                            lastNonZeroVolume = volumeValue
                            volumeValue = 0
                        } else {
                            volumeValue = lastNonZeroVolume
                        }
                        CrystalDesktopCenter.shared.setVolume(volumeValue)
                    } label: {
                        Image(systemName: volumeIconName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(volumeValue <= 0.005 ? 0.38 : 0.78))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(LiquidPressButtonStyle(isCircular: true))
                    .accessibilityLabel(volumeValue <= 0.005 ? tr("恢复音量", "Unmute") : tr("静音", "Mute"))
                    .help(volumeValue <= 0.005 ? tr("恢复音量", "Unmute") : tr("静音", "Mute"))

                    LiquidGlassSlider(
                        value: volumeValue,
                        gradient: LinearGradient(
                            colors: [
                                Color(red: 0.58, green: 0.34, blue: 0.98),
                                Color(red: 0.72, green: 0.42, blue: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        onChanged: { v in
                            volumeValue = v
                            if v > 0.01 { lastNonZeroVolume = v }
                            CrystalDesktopCenter.shared.setVolume(v)
                        },
                        onEnded: { v in
                            volumeValue = v
                            if v > 0.01 { lastNonZeroVolume = v }
                            CrystalDesktopCenter.shared.setVolume(v)
                        },
                        onDragStateChanged: { dragging in
                            isDraggingVolume = dragging
                            if dragging {
                                wakeBottomHUD()
                            } else if !isBottomHUDHovered {
                                scheduleBottomHUDHide(delay: 0.85)
                            }
                        }
                    )
                    .frame(width: 96, height: 20)
                    .accessibilityLabel(tr("音量", "Volume"))
                }

                HStack(spacing: 2) {
                    dockIconButton(
                        systemName: "text.bubble.fill",
                        size: 12.5,
                        active: vinyl3DParticleLyrics,
                        helpText: tr("开关粒子动态歌词", "Toggle Particle Lyrics")
                    ) {
                        vinyl3DParticleLyrics.toggle()
                    }
                    dockIconButton(
                        systemName: "arrow.triangle.2.circlepath",
                        size: 13,
                        helpText: tr("重播黑胶提取动画", "Replay Extraction")
                    ) {
                        replay()
                    }
                    dockIconButton(
                        systemName: "square.stack.3d.up",
                        size: 13,
                        helpText: tr("返回 3D 专辑空间", "Back to Albums")
                    ) {
                        returnToCollection()
                    }
                    dockIconButton(
                        systemName: "xmark",
                        size: 12.5,
                        helpText: tr("退出黑胶空间", "Exit Vinyl Room")
                    ) {
                        close()
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 38)
                .vinylControlGroup(radius: 19)
            }
            .frame(minWidth: sideWidth, maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 1080)
        .background {
            // Put the lens behind the controls so the buttons and slider
            // thumbs stay crisp and remain independent hit targets.
            Color.clear
                .vinylToolbarGlass(radius: 30, interactive: false)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
    }

    private var volumeIconName: String {
        if volumeValue <= 0.005 { return "speaker.slash.fill" }
        if volumeValue < 0.35 { return "speaker.wave.1.fill" }
        if volumeValue < 0.70 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func dockIconButton(
        systemName: String,
        size: CGFloat,
        active: Bool = false,
        prominent: Bool = false,
        disabled: Bool = false,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: prominent ? .bold : .semibold))
                .foregroundStyle(
                    active
                    ? Color(red: 0.80, green: 0.69, blue: 1.0)
                    : .white.opacity(disabled ? 0.28 : (prominent ? 0.98 : 0.86))
                )
                .frame(width: prominent ? 36 : 32, height: 32)
                .background(.white.opacity(active ? 0.10 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(LiquidPressButtonStyle(isCircular: true))
        .disabled(disabled)
        .accessibilityLabel(helpText)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(helpText)
    }

    // MARK: Artwork & Lyrics

    private func loadSelectedCoverArtwork() {
        guard let selected else {
            coverArtwork = nil
            coverArtworkAlbumID = nil
            return
        }
        let targetID = selected.id
        if coverArtworkAlbumID != targetID {
            coverArtwork = nil
            coverArtworkAlbumID = nil
        }
        if let data = selected.artworkData, let img = NSImage(data: data) {
            coverArtwork = img
            coverArtworkAlbumID = targetID
            return
        }
        let resolvedURL = (currentTrack.flatMap { OnlinePlayback.shared.artworkURL(for: $0.id) })
            ?? selected.artworkURL
            ?? (selected.primaryTrack.flatMap { OnlinePlayback.shared.artworkURL(for: $0.id) })
        guard let url = resolvedURL else {
            coverArtwork = nil
            coverArtworkAlbumID = targetID
            return
        }
        Task { @MainActor in
            let img = await Self.fetchArtworkImage(from: url)
            guard self.controller.selected?.id == targetID else { return }
            self.coverArtwork = img
            self.coverArtworkAlbumID = targetID
        }
    }

    private func speculateFrontAlbum() {
        guard controller.phase == .discovering,
              let front = controller.albums.first,
              (front.providerID == "qq" || front.providerID == "netease"),
              let song = front.primaryTrack?.accountSong,
              let accID = front.accountID,
              let account = accounts.accounts.first(where: { $0.id == accID }) else { return }
        online.speculate(song, account: account, queue: account.importedSongs)
    }

    private func loadFrontCoverArtwork() {
        guard let front = controller.albums.first else {
            frontCoverArtwork = nil
            frontCoverArtworkAlbumID = nil
            return
        }
        let targetID = front.id
        if frontCoverArtworkAlbumID != targetID {
            frontCoverArtwork = nil
            frontCoverArtworkAlbumID = nil
        }
        if let data = front.artworkData, let img = NSImage(data: data) {
            frontCoverArtwork = img
            frontCoverArtworkAlbumID = targetID
            return
        }
        let resolvedURL = front.artworkURL
            ?? (front.primaryTrack.flatMap { OnlinePlayback.shared.artworkURL(for: $0.id) })
        guard let url = resolvedURL else {
            frontCoverArtwork = nil
            frontCoverArtworkAlbumID = targetID
            return
        }
        Task { @MainActor in
            let img = await Self.fetchArtworkImage(from: url)
            guard self.controller.albums.first?.id == targetID else { return }
            self.frontCoverArtwork = img
            self.frontCoverArtworkAlbumID = targetID
        }
    }

    private static func fetchArtworkImage(from url: URL) async -> NSImage? {
        var candidates: [URL] = [url]
        if url.absoluteString.contains("T002R500x500M000"),
           let fallback = URL(string: url.absoluteString.replacingOccurrences(of: "T002R500x500M000", with: "T002R300x300M000")) {
            candidates.append(fallback)
        }
        for candidate in candidates {
            var req = URLRequest(url: candidate, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
            if let host = candidate.host?.lowercased() {
                if host.contains("qq.com") {
                    req.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
                } else if host.contains("126.net") || host.contains("163.com") {
                    req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
                }
            }
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            if let (data, response) = try? await URLSession.shared.data(for: req),
               ((response as? HTTPURLResponse)?.statusCode ?? 200) < 300,
               let img = NSImage(data: data) {
                return img
            }
        }
        return nil
    }

    private func refreshLyricsForCurrentTrack() {
        guard let selected, let track = currentTrack else { return }
        lyricsStore.load(
            songID: track.id,
            title: track.title,
            artist: selected.artist,
            album: selected.title,
            localPath: track.localPath,
            duration: max(1, duration)
        )
    }

    private func seek(toFraction fraction: Double) {
        guard let selected, duration > 0 else { return }
        let seconds = min(duration, max(0, fraction * duration))
        if selected.providerID == "local" {
            player.seek(seconds)
        } else if selected.providerID == "apple" {
            apple.seek(seconds)
        } else {
            online.seek(seconds)
        }
    }

    private func playRandomTrackInAlbum() {
        guard let selected, !selected.tracks.isEmpty else { return }
        if selected.tracks.count > 1 {
            var candidates = Array(selected.tracks.indices)
            candidates.removeAll { $0 == controller.trackIndex }
            if let pick = candidates.randomElement() {
                controller.setTrackIndex(pick)
                play(selected.tracks[pick], in: selected)
                return
            }
        }
        let pool = controller.library.isEmpty ? controller.albums : controller.library
        let otherAlbums = pool.filter { $0.id != selected.id && !$0.tracks.isEmpty && $0.accountID == selected.accountID && $0.providerID == selected.providerID }
        if let nextAlbum = otherAlbums.randomElement() {
            lastAutoStartedAlbumID = nextAlbum.id
            controller.switchPlaybackAlbum(nextAlbum, trackIndex: 0, direction: 1)
            play(nextAlbum.tracks[0], in: nextAlbum)
            return
        }
        seek(toFraction: 0)
        if !isPlaying { play(selected.tracks[0], in: selected) }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let value = Int(seconds.rounded())
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    // MARK: Lockstep Audio Playback & Queue Management

    private func togglePlayback() {
        guard let selected, let currentTrack else { return }
        if isPlaying {
            if selected.providerID == "local" { player.pause() }
            else if selected.providerID == "apple" { apple.pause() }
            else { online.pause() }
            controller.setPlaying(false)
            return
        }
        if selected.providerID == "local", player.current?.id == currentTrack.id {
            player.resume()
            controller.setPlaying(true)
            return
        }
        if selected.providerID == "apple", apple.active, apple.currentSong?.id == currentTrack.id {
            apple.toggle()
            controller.setPlaying(true)
            return
        }
        if selected.providerID != "local", selected.providerID != "apple",
           online.active, online.current?.id == currentTrack.id {
            if online.loading {
                if online.loadElapsedSeconds > 2.5 {
                    online.retryCurrent(local: player)
                }
                return
            }
            if online.duration > 0 || online.progress > 0 {
                online.toggle()
                controller.setPlaying(true)
                return
            }
        }
        play(currentTrack, in: selected)
    }

    /// Strict deterministic ±1 track stepping across the full library (only shuffles when user explicitly enabled Shuffle).
    private func step(_ delta: Int) {
        guard let selected, !selected.tracks.isEmpty else { return }
        if online.active {
            online.skip(delta, local: player)
            return
        }
        if apple.active {
            apple.skip(delta, localPlayer: player)
            return
        }
        if selected.providerID == "local", player.current != nil {
            if delta > 0 { player.next() } else { player.previous() }
            return
        }
        if isShuffle { playRandomTrackInAlbum(); return }
        let target = controller.trackIndex + delta
        if selected.tracks.indices.contains(target) {
            controller.setTrackIndex(target)
            play(selected.tracks[target], in: selected)
            return
        }
        if isRepeat {
            let wrapped = (target + selected.tracks.count) % selected.tracks.count
            controller.setTrackIndex(wrapped)
            play(selected.tracks[wrapped], in: selected)
        }
    }

    /// Always keeps the 3D album sleeve, magic circle, Metal particle backdrop,
    /// and bottom dock in 100% lockstep with whichever track is playing across the full library.
    private func syncToPlayingTrack(id: String?, providerID: String) {
        guard let id, controller.phase.isPlaybackStage else { return }
        let accountID = providerID == "online" ? online.currentAccountID : nil
        if let selected, selected.accountID == accountID || selected.providerID == providerID,
           let index = selected.tracks.firstIndex(where: { $0.id == id }) {
            if controller.trackIndex != index {
                controller.setTrackIndex(index)
            }
            return
        }
        guard let match = controller.findAlbum(containingTrackID: id, providerID: providerID, accountID: accountID) else { return }
        let currentIdx = selected.flatMap { sel in controller.library.firstIndex(where: { $0.id == sel.id }) } ?? 0
        let direction = match.albumIndex >= currentIdx ? 1 : -1
        lastAutoStartedAlbumID = match.album.id
        controller.switchPlaybackAlbum(match.album, trackIndex: match.trackIndex, direction: direction)
        let isNowPlaying = (providerID == "local" && player.playing)
            || (providerID == "apple" && apple.playing)
            || (providerID == "online" && online.playing)
        controller.setPlaying(isNowPlaying)
    }

    private func play(_ track: VinylTrack, in album: VinylAlbum) {
        if album.providerID == "local" {
            guard let path = track.localPath,
                  let localTrack = tracks.first(where: { $0.path == path }) else { return }
            online.stopForLocal()
            apple.stopPlayback()
            player.play(localTrack, in: tracks)
            controller.setPlaying(true)
            return
        }
        guard let song = track.accountSong,
              let account = accounts.accounts.first(where: { $0.id == album.accountID }) else { return }
        let queue = account.importedSongs
        if album.providerID == "apple" {
            apple.play(song, queue: queue.isEmpty ? [song] : queue, localPlayer: player)
            controller.setPlaying(true)
            return
        }
        apple.stopPlayback()
        online.play(song, account: account, local: player, queue: queue.isEmpty ? [song] : queue)
    }

    private func replay() {
        if isPlaying { online.pause(); apple.pause(); player.pause() }
        lastAutoStartedAlbumID = nil
        controller.replayExtraction()
    }

    private func returnToCollection() {
        if isPlaying { online.pause(); apple.pause(); player.pause() }
        lastAutoStartedAlbumID = nil
        controller.returnToCollection()
    }

    // MARK: Customizer Overlay (All controls live-wired & immediate)

    private func vinylStyleChip(_ style: Vinyl3DStyle) -> some View {
        let active = vinyl3DStyle == style.rawValue
        let swatch = Color(nsColor: style.palette.primary)
        let bgFill: Color = active ? swatch.opacity(0.24) : Color.white.opacity(0.06)
        let borderColor: Color = active ? swatch.opacity(0.75) : Color.white.opacity(0.10)
        return Button {
            vinyl3DStyle = style.rawValue
            controller.refreshVinylStyle()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(swatch)
                    .frame(width: 8, height: 8)
                Text(style.title)
                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.white.opacity(active ? 1.0 : 0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(bgFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
        }
        .buttonStyle(LiquidPressButtonStyle())
    }

    private func particleFormChip(_ form: VinylParticleForm) -> some View {
        let active = activeParticleForm == form
        let tintColor = Color(red: 0.56, green: 0.78, blue: 1.0)
        return Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.54)) {
                vinyl3DParticleForm = form.rawValue
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: form.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? tintColor : .white.opacity(0.72))
                Text(form.shortTitle)
                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(Color.white.opacity(active ? 1.0 : 0.76))
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(active ? tintColor.opacity(0.24) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(active ? tintColor.opacity(0.75) : Color.white.opacity(0.12), lineWidth: 1)
            )
        }
        .buttonStyle(LiquidPressButtonStyle())
    }

    private func hexString(from color: Color) -> String {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        let r = Int(round(min(1, max(0, ns.redComponent)) * 255))
        let g = Int(round(min(1, max(0, ns.greenComponent)) * 255))
        let b = Int(round(min(1, max(0, ns.blueComponent)) * 255))
        return String(format: "#%02x%02x%02x", r, g, b)
    }

    private func colorBinding(for hexStorage: Binding<String>, fallback: NSColor) -> Binding<Color> {
        Binding<Color>(
            get: { Color(nsColor: Vinyl3DStyle.color(fromHex: hexStorage.wrappedValue, fallback: fallback)) },
            set: { newColor in
                hexStorage.wrappedValue = hexString(from: newColor)
                controller.refreshVinylStyle()
            }
        )
    }

    private func vinylFormChip(_ form: Vinyl3DForm) -> some View {
        let active = vinyl3DForm == form.rawValue
        let tintColor = Color(red: 0.78, green: 0.56, blue: 1.0)
        return Button {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.65)) {
                vinyl3DForm = form.rawValue
            }
            controller.refreshVinylStyle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: form.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? tintColor : .white.opacity(0.72))
                Text(form.title)
                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.white.opacity(active ? 1.0 : 0.78))
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? tintColor.opacity(0.24) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(active ? tintColor.opacity(0.78) : Color.white.opacity(0.11), lineWidth: 1)
            )
        }
        .buttonStyle(LiquidPressButtonStyle())
    }

    private func spectrumChip(_ spec: Vinyl3DSpectrumStyle) -> some View {
        let active = vinyl3DSpectrumStyle == spec.rawValue
        let tintColor = Color(red: 0.36, green: 0.86, blue: 1.0)
        return Button {
            vinyl3DSpectrumStyle = spec.rawValue
            controller.refreshVinylStyle()
        } label: {
            Text(spec.title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .foregroundStyle(Color.white.opacity(active ? 1.0 : 0.74))
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(active ? tintColor.opacity(0.24) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(active ? tintColor.opacity(0.76) : Color.white.opacity(0.11), lineWidth: 1)
                )
        }
        .buttonStyle(LiquidPressButtonStyle())
    }

    private func randomizeCustomStudio() {
        let palettes: [(String, String, String)] = [
            ("#38bdf8", "#818cf8", "#f472b6"),
            ("#34d399", "#06b6d4", "#fde047"),
            ("#fb7185", "#c084fc", "#60a5fa"),
            ("#f59e0b", "#ef4444", "#fef08a"),
            ("#a78bfa", "#2dd4bf", "#f9a8d4"),
            ("#60a5fa", "#3b82f6", "#e879f9"),
        ]
        let pick = palettes.randomElement() ?? ("#60a5fa", "#a855f7", "#f472b6")
        vinyl3DStyle = Vinyl3DStyle.custom.rawValue
        vinyl3DCustomPrimary = pick.0
        vinyl3DCustomSecondary = pick.1
        vinyl3DCustomAccent = pick.2
        if let f = Vinyl3DForm.allCases.randomElement() {
            vinyl3DForm = f.rawValue
        }
        if let pf = VinylParticleForm.allCases.randomElement() {
            vinyl3DParticleForm = pf.rawValue
        }
        controller.refreshVinylStyle()
    }

    private var customizerOverlay: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.72, green: 0.56, blue: 1.0))
                    Text(tr("3D 黑胶空间工坊", "3D Vinyl Studio"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button {
                    randomizeCustomStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "dice.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(tr("随机灵感", "Inspire"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 9)
                    .frame(height: 25)
                    .softLiquidGlass(shape: Capsule(), interactive: true)
                }
                .buttonStyle(LiquidPressButtonStyle())
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) { showCustomizer = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 26, height: 26)
                        .softLiquidGlass(shape: Circle(), interactive: true)
                }
                .buttonStyle(LiquidPressButtonStyle(isCircular: true))
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 13) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("3D 唱片形态（6 种立体几何）", "3D Resonator Form"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.66))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(Vinyl3DForm.allCases) { form in
                                vinylFormChip(form)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("4 万级 GPU 粒子形态（7 种）", "40K GPU Particle Form"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.64))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(VinylParticleForm.allCases) { form in
                                particleFormChip(form)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("主题配色与自定义", "Theme & Custom Palette"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.64))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(Vinyl3DStyle.allCases) { style in
                                vinylStyleChip(style)
                            }
                        }

                        if vinyl3DStyle == Vinyl3DStyle.custom.rawValue {
                            VStack(spacing: 8) {
                                ColorPicker(
                                    tr("主光色", "Primary Glow"),
                                    selection: colorBinding(for: $vinyl3DCustomPrimary, fallback: .systemCyan),
                                    supportsOpacity: false
                                )
                                ColorPicker(
                                    tr("副光色", "Secondary Glow"),
                                    selection: colorBinding(for: $vinyl3DCustomSecondary, fallback: .systemPurple),
                                    supportsOpacity: false
                                )
                                ColorPicker(
                                    tr("星光点缀", "Accent Spark"),
                                    selection: colorBinding(for: $vinyl3DCustomAccent, fallback: .systemPink),
                                    supportsOpacity: false
                                )
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                                    )
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("声波频谱形态", "Spectrum Style"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.64))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(Vinyl3DSpectrumStyle.allCases) { spec in
                                spectrumChip(spec)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(tr("唱片缩放", "Scale"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Text(String(format: "%.0f%%", spaceVinylScale * 100))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Slider(value: $spaceVinylScale, in: 0.85...1.25)
                            .tint(Color(red: 0.64, green: 0.44, blue: 1.0))
                            .onChange(of: spaceVinylScale) { _, _ in controller.refreshVinylStyle() }

                        HStack {
                            Text(tr("旋转速率", "Spin Speed"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Text(String(format: "%.1f×", vinyl3DSpinSpeed))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Slider(value: $vinyl3DSpinSpeed, in: 0.4...2.2)
                            .tint(Color(red: 0.28, green: 0.82, blue: 1.0))

                        HStack {
                            Text(tr("粒子与流光亮度", "Particle & Glow Intensity"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Text(String(format: "%.0f%%", vinyl3DGlow * 100))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Slider(value: $vinyl3DGlow, in: 0.4...1.5)
                            .tint(Color(red: 0.96, green: 0.48, blue: 0.86))
                            .onChange(of: vinyl3DGlow) { _, _ in controller.refreshVinylStyle() }

                        HStack {
                            Text(tr("立体轨道星环层数", "Orbital Halo Rings"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Text("\(vinyl3DRingCount) " + tr("层", "rings"))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Slider(
                            value: Binding(
                                get: { Double(vinyl3DRingCount) },
                                set: { vinyl3DRingCount = Int($0.rounded()) }
                            ),
                            in: 0...4,
                            step: 1
                        )
                        .tint(Color(red: 0.42, green: 0.82, blue: 1.0))
                        .onChange(of: vinyl3DRingCount) { _, _ in controller.refreshVinylStyle() }

                        HStack {
                            Text(tr("3D 悬浮晶屑数量", "3D Crystal Shards"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Text("\(vinyl3DShardCount)")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Slider(
                            value: Binding(
                                get: { Double(vinyl3DShardCount) },
                                set: { vinyl3DShardCount = Int($0.rounded()) }
                            ),
                            in: 0...24,
                            step: 2
                        )
                        .tint(Color(red: 0.82, green: 0.56, blue: 1.0))
                        .onChange(of: vinyl3DShardCount) { _, _ in controller.refreshVinylStyle() }
                    }

                    VStack(spacing: 8) {
                        Toggle(tr("粒子动态歌词（组成发光文字）", "Particle-Formed Lyrics"), isOn: $vinyl3DParticleLyrics)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))

                        Toggle(tr("鼠标移开自动隐藏控制栏", "Auto-Hide Controls on Leave"), isOn: $vinyl3DAutoHideHUD)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.90))
                            .onChange(of: vinyl3DAutoHideHUD) { _, enabled in
                                if !enabled {
                                    wakeTopHUD()
                                    wakeBottomHUD()
                                } else {
                                    scheduleTopHUDHide(delay: 1.8)
                                    scheduleBottomHUDHide(delay: 2.2)
                                }
                            }

                        Toggle(tr("3D 悬浮晶屑粒子", "3D Mana Crystal Shards"), isOn: $vinyl3DParticles)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                            .onChange(of: vinyl3DParticles) { _, _ in controller.refreshVinylStyle() }

                        Toggle(tr("立体轨道星环光晕", "3D Orbital Halos"), isOn: $vinyl3DShowRings)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                            .onChange(of: vinyl3DShowRings) { _, _ in controller.refreshVinylStyle() }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 540)
        }
        .padding(16)
        .frame(width: 332)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.06, green: 0.07, blue: 0.13).opacity(0.88))
        }
        .softLiquidGlass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false)
    }

    // MARK: Bilingual Liquid Glass Tutorial Overlay

    private var tutorialOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) { showTutorial = false }
                }

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 0.64, green: 0.80, blue: 1.0))
                        Text(tr("黑胶空间使用指南", "Vinyl Room Guide"))
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) { showTutorial = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.84))
                            .frame(width: 28, height: 28)
                            .softLiquidGlass(shape: Circle(), interactive: true)
                    }
                    .buttonStyle(LiquidPressButtonStyle(isCircular: true))
                }

                VStack(alignment: .leading, spacing: 11) {
                    tutorialRow(
                        icon: "hand.tap.fill",
                        tint: Color(red: 0.62, green: 0.44, blue: 1.0),
                        title: tr("点击专辑直接播放", "Click Any Album to Play"),
                        detail: tr("在任意 3D 空间点击封面即可抽出黑胶并自动播放，切歌时封面、唱片与粒子背景会同步切换。",
                                  "Click any sleeve to extract the vinyl and start playing automatically. Covers, disc & particles stay in lockstep.")
                    )
                    tutorialRow(
                        icon: "cursorarrow.motionlines",
                        tint: Color(red: 0.34, green: 0.84, blue: 1.0),
                        title: tr("右上角液态玻璃控制栏（自动隐藏）", "Auto-Hiding Top-Right Glass Bar"),
                        detail: tr("鼠标移到右上角即可唤出空间切换、4 万级粒子形态切换、自定义面板与退出按钮；移开鼠标后自动隐藏，沉浸欣赏粒子与歌词。",
                                  "Hover the top-right corner to reveal Space Switcher, 40K GPU Particle Forms, Studio & Exit. Move away to auto-hide.")
                    )
                    tutorialRow(
                        icon: "sparkles",
                        tint: Color(red: 1.0, green: 0.56, blue: 0.78),
                        title: tr("4 种纯星尘粒子形态 + 粒子歌词", "4 Pure Stardust Forms + Particle Lyrics"),
                        detail: tr("支持「专辑星尘 / 星系旋臂 / 流光星瀑 / 深空星穹」4 种 4 万级金属 GPU 粒子形态，播放时歌词会由 1 万颗发光星尘实时聚合成字。",
                                  "Switch smoothly between Album Stardust, Spiral Galaxy, Starlight Flow & Deep Cosmos, with 10K glowing particle lyrics.")
                    )
                    tutorialRow(
                        icon: "play.circle.fill",
                        tint: Color(red: 0.52, green: 0.92, blue: 0.76),
                        title: tr("3D 手势与底部播放栏", "3D Gestures & Home Player Dock"),
                        detail: tr("按住拖动旋转视角、捏合缩放距离、双指横滑切换专辑或歌曲；底部播放栏支持顺序/随机切歌、进度拖动、音量调节与粒子歌词开关。",
                                  "Drag to orbit, pinch to zoom, two-finger swipe to switch. Bottom dock mirrors the Home player with seek, volume & lyrics toggle.")
                    )
                }

                HStack {
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.66)) { showTutorial = false }
                    } label: {
                        Text(tr("知道了，开始体验", "Got It"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(height: 36)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(red: 0.56, green: 0.34, blue: 0.99), Color(red: 0.34, green: 0.62, blue: 1.0)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                            )
                            .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.45), lineWidth: 0.8))
                    }
                    .buttonStyle(LiquidPressButtonStyle())
                }
            }
            .padding(22)
            .frame(width: 470)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0.055, green: 0.065, blue: 0.125).opacity(0.88))
            }
            .softLiquidGlass(shape: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
        }
    }

    private func tutorialRow(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(0.16)))
                .overlay(Circle().strokeBorder(tint.opacity(0.36), lineWidth: 0.8))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                Text(detail)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.white.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func close() {
        onExit()
    }
}

private struct VinylSpaceFramePreferenceKey: PreferenceKey {
    static let defaultValue: [VinylLayout: CGRect] = [:]
    static func reduce(value: inout [VinylLayout: CGRect], nextValue: () -> [VinylLayout: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Plump, crystalline Liquid Glass surface matching the Home & Settings WebUI 3 aesthetic.
private struct SoftLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        let simplified = LegacyMacPerf.isSimplifiedActive
        let glassBody = content
            .background {
                ZStack {
                    if #available(macOS 26.0, *), !simplified {
                        shape.fill(Color.white.opacity(0.08))
                    } else {
                        shape
                            .fill(.ultraThinMaterial)
                            .environment(\.colorScheme, .dark)
                    }
                    shape.fill(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.24), location: 0.0),
                                .init(color: .white.opacity(0.07), location: 0.28),
                                .init(color: .black.opacity(0.10), location: 0.72),
                                .init(color: Color(red: 0.68, green: 0.78, blue: 1.0).opacity(0.12), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    if !simplified {
                        shape
                            .inset(by: 2.4)
                            .strokeBorder(.black.opacity(0.30), lineWidth: 2.8)
                            .blur(radius: 2.4)
                        shape
                            .inset(by: 0.6)
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.62), location: 0.0),
                                        .init(color: Color(red: 0.56, green: 0.88, blue: 1.0).opacity(0.22), location: 0.26),
                                        .init(color: .white.opacity(0.04), location: 0.54),
                                        .init(color: Color(red: 0.76, green: 0.58, blue: 1.0).opacity(0.26), location: 0.84),
                                        .init(color: .white.opacity(0.42), location: 1.0)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.4
                            )
                            .blur(radius: 1.0)
                    }
                }
                .clipShape(shape)
            }
            .overlay {
                shape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.48), location: 0.0),
                                .init(color: .white.opacity(0.14), location: 0.38),
                                .init(color: Color(red: 0.72, green: 0.82, blue: 1.0).opacity(0.12), location: 0.70),
                                .init(color: .white.opacity(0.32), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
                    .allowsHitTesting(false)
            }

        if #available(macOS 26.0, *), !simplified {
            glassBody
                .glassEffect(interactive ? .clear.interactive() : .clear, in: shape)
                .shadow(color: .black.opacity(0.36), radius: 16, y: 8)
                .shadow(color: Color(red: 0.52, green: 0.70, blue: 1.0).opacity(interactive ? 0.12 : 0.05), radius: 8, y: 2)
        } else {
            glassBody
                .shadow(color: .black.opacity(0.36), radius: 14, y: 7)
        }
    }
}

private extension View {
    func softLiquidGlass<S: InsettableShape>(shape: S, interactive: Bool) -> some View {
        modifier(SoftLiquidGlassModifier(shape: shape, interactive: interactive))
    }
}

// Use the shared system material for the entire toolbar. One dark underlay
// keeps white labels readable as bright particles pass behind the controls.
private extension View {
    func vinylToolbarGlass(radius: CGFloat = 19, interactive: Bool = true) -> some View {
        modifier(VinylToolbarGlass(radius: radius, interactive: interactive))
    }

    func vinylControlGroup(radius: CGFloat) -> some View {
        self.background {
            Color.clear
                .vinylToolbarGlass(radius: radius, interactive: false)
                .background(.white.opacity(0.16), in: Capsule())
                .allowsHitTesting(false)
        }
        .liquidJellySwell(scaleX: 1.018, scaleY: 1.035, lift: -0.5)
    }
}

private struct VinylToolbarGlass: ViewModifier {
    let radius: CGFloat
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if reduceTransparency || LegacyMacPerf.isSimplifiedActive {
                content
                    .background(Color(white: 0.11), in: shape)
                    .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.6).allowsHitTesting(false))
            } else {
                content
                    .background(.black.opacity(contrast == .increased ? 0.58 : 0.24), in: shape)
                    .background {
                        shape.fill(LinearGradient(stops: [
                            .init(color: .white.opacity(0.14), location: 0),
                            .init(color: .clear, location: 0.30),
                            .init(color: .clear, location: 0.82),
                            .init(color: .white.opacity(0.06), location: 1)
                        ], startPoint: .top, endPoint: .bottom))
                    }
                    .meltGlass(.subtle, radius: radius, shadow: false, interactive: interactive)
            }
        }
        .environment(\.colorScheme, .dark)
        .contentShape(shape)
    }
}

// A single highlight travels inside the glass track. Avoid glass-on-glass
// compositing, which used to put a second bright rim around the selection.
private struct VinylLiquidLensThumb: View {
    let inMotion: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = inMotion && !reduceMotion
        Capsule(style: .continuous)
            .fill(LinearGradient(colors: [.white.opacity(moving ? 0.38 : 0.28),
                                          .white.opacity(moving ? 0.24 : 0.17)],
                                 startPoint: .top, endPoint: .bottom))
            .scaleEffect(x: moving ? 1.04 : 1, y: moving ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.8), value: moving)
    }
}

/// Out-of-phase X/Y spring swell matching Home WebUI's liquid-glass physics.ts (HOVER_X vs HOVER_Y):
/// width and height animate with different speeds & low damping so the glass wobbles like a drop of liquid.
private struct LiquidJellySwellModifier: ViewModifier {
    let scaleX: CGFloat
    let scaleY: CGFloat
    let lift: CGFloat
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: hovering && !reduceMotion ? scaleX : 1.0, y: 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.42), value: hovering)
            .scaleEffect(x: 1.0, y: hovering && !reduceMotion ? scaleY : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.34), value: hovering)
            .offset(y: hovering && !reduceMotion ? lift : 0)
            .brightness(hovering ? 0.03 : 0)
            .onHover { hovering = $0 }
    }
}

private extension View {
    func liquidJellySwell(scaleX: CGFloat = 1.04, scaleY: CGFloat = 1.06, lift: CGFloat = -1.0) -> some View {
        modifier(LiquidJellySwellModifier(scaleX: scaleX, scaleY: scaleY, lift: lift))
    }
}

/// QQ-bouncy jelly squash-and-stretch Liquid Glass button style matching Home WebUI physics.
private struct LiquidPressButtonStyle: ButtonStyle {
    var isCircular: Bool = false
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidPressBody(configuration: configuration, isCircular: isCircular, prominent: prominent)
    }

    private struct LiquidPressBody: View {
        let configuration: ButtonStyleConfiguration
        let isCircular: Bool
        let prominent: Bool
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            let sx: CGFloat = pressed ? (prominent ? 1.15 : (isCircular ? 1.13 : 1.09)) : (hovering ? (prominent ? 1.12 : 1.08) : 1.0)
            let sy: CGFloat = pressed ? (prominent ? 0.84 : (isCircular ? 0.85 : 0.86)) : (hovering ? (prominent ? 1.10 : 1.06) : 1.0)
            configuration.label
                .background {
                    if isCircular && !prominent {
                        Circle()
                            .fill(.white.opacity(pressed ? 0.22 : (hovering ? 0.13 : 0.0)))
                            .overlay {
                                Circle()
                                    .strokeBorder(.white.opacity(hovering || pressed ? 0.24 : 0.0), lineWidth: 0.6)
                            }
                            .animation(.easeOut(duration: 0.16), value: hovering)
                            .animation(.easeOut(duration: 0.10), value: pressed)
                    }
                }
                .scaleEffect(x: reduceMotion ? 1.0 : sx, y: 1.0)
                .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.38), value: pressed)
                .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.42), value: hovering)
                .scaleEffect(x: 1.0, y: reduceMotion ? 1.0 : sy)
                .animation(reduceMotion ? nil : .spring(response: 0.40, dampingFraction: 0.32), value: pressed)
                .animation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.34), value: hovering)
                .offset(y: reduceMotion ? 0 : (pressed ? 1.4 : (hovering ? -1.2 : 0)))
                .brightness(pressed ? 0.08 : (hovering ? 0.05 : 0))
                .onHover { hovering = $0 }
        }
    }
}

// The thumb becomes a native, transparent lens while tracking.
private struct LiquidGlassSlider: View {
    let value: Double
    let gradient: LinearGradient
    let onChanged: (Double) -> Void
    let onEnded: (Double) -> Void
    var onDragStateChanged: ((Bool) -> Void)? = nil

    @State private var isDragging = false
    @State private var isHovering = false
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragX: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder private var thumb: some View {
        let shape = Capsule(style: .continuous)
        if #available(macOS 26, *), isDragging, !reduceTransparency, !LegacyMacPerf.isSimplifiedActive {
            shape.fill(.white.opacity(0.18))
                .glassEffect(.clear.interactive(), in: shape)
        } else {
            shape.fill(.white.opacity(reduceTransparency ? 1 : 0.93))
        }
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let thumbW: CGFloat = isDragging ? 34 : (isHovering ? 25 : 22)
            let thumbH: CGFloat = isDragging ? 19 : (isHovering ? 13.5 : 12)
            let clamped = min(1, max(0, value))
            let fillWidth = width * clamped
            let thumbX = min(width - thumbW, max(0, width * clamped - thumbW * 0.5))
            let stretchX: CGFloat = reduceMotion ? 1.0 : (1.0 + abs(dragStretch))
            let stretchY: CGFloat = reduceMotion ? 1.0 : (1.0 - abs(dragStretch) * 0.45)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(.white.opacity(isHovering || isDragging ? 0.19 : 0.14))
                    .frame(height: isDragging ? 6.5 : 5)
                    .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.78), value: isDragging)

                Capsule(style: .continuous)
                    .fill(gradient)
                    .frame(width: fillWidth, height: isDragging ? 6.5 : 5)
                    .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.78), value: isDragging)

                thumb
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 1)
                    .frame(width: thumbW, height: thumbH)
                    .scaleEffect(x: stretchX, y: stretchY)
                    .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.42), value: isDragging)
                    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.46), value: isHovering)
                    .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.7), value: dragStretch)
                    .offset(x: thumbX)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityValue(Text(clamped, format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onEnded(min(1, clamped + 0.05))
                case .decrement: onEnded(max(0, clamped - 0.05))
                @unknown default: break
                }
            }
            .onHover { isHovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onDragStateChanged?(true)
                        }
                        if let prevX = lastDragX {
                            let delta = drag.location.x - prevX
                            dragStretch = max(-0.14, min(0.14, delta * 0.012))
                        }
                        lastDragX = drag.location.x
                        let frac = min(1, max(0, Double(drag.location.x / width)))
                        onChanged(frac)
                    }
                    .onEnded { drag in
                        isDragging = false
                        lastDragX = nil
                        dragStretch = 0
                        onDragStateChanged?(false)
                        let frac = min(1, max(0, Double(drag.location.x / width)))
                        onEnded(frac)
                    }
            )
        }
    }
}
