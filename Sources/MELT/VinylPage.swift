import AppKit
import SwiftUI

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
    @State private var hoveredSpace: VinylLayout?
    @State private var previewLayout: VinylLayout?
    @State private var isSlidingSpace = false
    @State private var isTravellingSpace = false
    @State private var dragPointerX: CGFloat?
    @State private var spaceFrames: [VinylLayout: CGRect] = [:]
    @State private var shuffleSpinCount = 0
    @State private var formBounceCount = 0
    @State private var isShuffle = false
    @State private var isRepeat = false
    @State private var volumeValue: Double = 0.74
    @State private var lastNonZeroVolume: Double = 0.74
    @State private var draggingSeekFraction: Double?
    @State private var coverArtwork: NSImage?
    @State private var frontCoverArtwork: NSImage?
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
        controller.selected != nil ? coverArtwork : frontCoverArtwork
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
        !vinyl3DAutoHideHUD || !controller.phase.isPlaybackStage || !isPlaying || bottomHUDVisible || isBottomHUDHovered || draggingSeekFraction != nil || showCustomizer || showTutorial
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
                            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)
                        }
                        .buttonStyle(LiquidPressButtonStyle())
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

                // Bottom Home-style Liquid Glass player dock with gentle idle dim during active playback
                bottomPanel
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
                    .opacity(effectiveBottomHUDVisible ? 1.0 : 0.16)
                    .offset(y: effectiveBottomHUDVisible ? 0 : 8)
                    .animation(.spring(response: 0.34, dampingFraction: 0.76), value: effectiveBottomHUDVisible)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        isBottomHUDHovered = hovering
                        if hovering {
                            wakeBottomHUD()
                        } else {
                            scheduleBottomHUDHide()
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
            if let primaryOnline = accounts.accounts.first(where: { ($0.providerID == "qq" || $0.providerID == "netease") && !$0.importedSongs.isEmpty }) {
                online.warmUpIfNeeded(for: primaryOnline)
            }
            if ProcessInfo.processInfo.environment["MELT_VINYL_STEP"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { controller.stepCarousel(1) }
            }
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
            } else if newPhase == .discovering {
                lastAutoStartedAlbumID = nil
                wakeTopHUD()
                scheduleTopHUDHide(delay: 3.0)
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                scheduleBottomHUDHide(delay: 3.2)
            } else {
                wakeBottomHUD()
            }
        }
        .onChange(of: controller.trackIndex) { _, _ in
            refreshLyricsForCurrentTrack()
        }
        .onChange(of: controller.albums.first?.id) { _, _ in
            loadFrontCoverArtwork()
        }
        .onChange(of: accounts.accounts.reduce(0) { $0 + $1.importedSongs.count }) { _, _ in
            guard controller.phase == .discovering else { return }
            let albums = VinylLibrary.makeAlbums()
            controller.load(albums, layout: layout)
            loadFrontCoverArtwork()
            if ProcessInfo.processInfo.environment["MELT_VINYL_STEP"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { controller.stepCarousel(1) }
            }
        }
        .onChange(of: apple.playing) { _, playing in
            if selected?.providerID == "apple" {
                controller.setPlaying(playing && apple.currentSong?.id == currentTrack?.id)
            }
        }
        .onChange(of: apple.currentSong?.id) { _, id in
            syncToPlayingTrack(id: id, providerID: "apple")
        }
        .onChange(of: online.playing) { _, playing in
            if let selected, selected.providerID != "local", selected.providerID != "apple" {
                controller.setPlaying(playing && online.current?.id == currentTrack?.id)
            }
        }
        .onChange(of: player.playing) { _, playing in
            if selected?.providerID == "local" {
                controller.setPlaying(playing && player.current?.id == currentTrack?.id)
            }
        }
        .onChange(of: online.current?.id) { _, id in
            syncToPlayingTrack(id: id, providerID: "online")
        }
        .onChange(of: player.current?.id) { _, id in
            syncToPlayingTrack(id: id, providerID: "local")
        }
    }

    // MARK: HUD Auto-Hide Timers & Bulletproof AppKit Mouse Monitor

    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { event in
            if let win = event.window, let contentView = win.contentView {
                let pt = contentView.convert(event.locationInWindow, from: nil)
                let h = contentView.bounds.height
                let inTopZone = h > 0 && pt.y >= (h - 135)
                let inBottomZone = h > 0 && pt.y <= 155
                Task { @MainActor in
                    if inTopZone {
                        isTopHUDHovered = true
                        wakeTopHUD()
                    } else if isTopHUDHovered {
                        isTopHUDHovered = false
                        scheduleTopHUDHide(delay: 2.2)
                    }
                    if inBottomZone {
                        isBottomHUDHovered = true
                        wakeBottomHUD()
                    } else if isBottomHUDHovered {
                        isBottomHUDHovered = false
                        scheduleBottomHUDHide(delay: 2.8)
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

    private func scheduleTopHUDHide(delay: TimeInterval = 2.4) {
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

    private func scheduleBottomHUDHide(delay: TimeInterval = 3.2) {
        bottomHideTask?.cancel()
        guard vinyl3DAutoHideHUD else { bottomHUDVisible = true; return }
        bottomHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            if !isBottomHUDHovered && draggingSeekFraction == nil && !showCustomizer && !showTutorial && isPlaying && controller.phase.isPlaybackStage {
                bottomHUDVisible = false
            }
        }
    }

    // MARK: Top Bar (Home / Settings Liquid Glass Style — Top-Right Auto-Hide)

    private var subtitle: String {
        if controller.phase.isPlaybackStage, let selected {
            return "\(selected.artist) · \(selected.sourceName)"
        }
        if layout == .carousel {
            return tr("共 \(controller.albumCount) 张专辑 · 鼠标移至右上角切换空间与形态 · 点击专辑播放",
                      "\(controller.albumCount) albums · hover top-right for spaces & particle forms · click to play")
        }
        return tr("共 \(controller.albumCount) 张专辑 · 拖动环绕 · 捏合缩放 · 点击专辑播放",
                  "\(controller.albumCount) albums · drag to orbit · pinch to zoom · click to play")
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
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: 110, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(0)

            // Top-Right Home/Settings-style Liquid Glass Control Bar (always visible & never clipped)
            HStack(spacing: 7) {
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
    }

    private var particleFormButton: some View {
        Button {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.48)) {
                formBounceCount += 1
                vinyl3DParticleForm = activeParticleForm.next().rawValue
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: activeParticleForm.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.78, green: 0.86, blue: 1.0))
                    .rotationEffect(.degrees(Double(formBounceCount) * 360))
                Text(activeParticleForm.shortTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(0.94))
            .padding(.horizontal, 13)
            .frame(height: 38)
            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(LiquidPressButtonStyle())
        .help(tr("切换 4 万级 GPU 粒子形态（专辑星尘 / 星系旋臂 / 流光星瀑 / 深空星穹）",
                 "Switch 40K GPU particle form (Album Stardust / Spiral Galaxy / Starlight Flow / Deep Cosmos)"))
        .accessibilityLabel(tr("切换粒子形态", "Switch particle form"))
    }

    private var customizeButton: some View {
        Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.56)) {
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
            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)
        }
        .buttonStyle(LiquidPressButtonStyle())
        .help(tr("自定义黑胶主题、粒子形态、动态歌词与自动隐藏", "Customize vinyl theme, particle forms, lyrics & auto-hide"))
    }

    private var tutorialButton: some View {
        Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.56)) {
                showCustomizer = false
                showTutorial.toggle()
            }
        } label: {
            Image(systemName: "questionmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(showTutorial ? Color(red: 0.66, green: 0.84, blue: 1.0) : .white.opacity(0.90))
                .frame(width: 38, height: 38)
                .softLiquidGlass(shape: Circle(), interactive: true)
        }
        .buttonStyle(LiquidPressButtonStyle(isCircular: true))
        .help(tr("使用教程", "Guide & Controls"))
        .accessibilityLabel(tr("使用教程", "Guide"))
    }

    private var exitButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 38, height: 38)
                .softLiquidGlass(shape: Circle(), interactive: true)
        }
        .buttonStyle(LiquidPressButtonStyle(isCircular: true))
        .help(tr("退出黑胶空间", "Exit Vinyl Room"))
        .accessibilityLabel(tr("退出黑胶空间", "Exit Vinyl Room"))
    }

    // MARK: Shuffle button (GPU Liquid Glass pill)

    private var shuffleButton: some View {
        Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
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
            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(LiquidPressButtonStyle())
        .help(controller.phase.isPlaybackStage
              ? tr("随机播放另一首歌曲", "Play a random track")
              : tr("从资料库随机切换新专辑（也支持双指左右滑动）", "Shuffle random albums (or two-finger swipe)"))
        .accessibilityLabel(tr("随机切换", "Shuffle"))
    }

    // MARK: Space switcher (120fps GPU Liquid Glass sliding rail)

    private var displayedLayout: VinylLayout { previewLayout ?? layout }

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
        ZStack(alignment: .leading) {
            if let thumb = activeThumbGeometry {
                VinylLiquidLensThumb(inMotion: isSlidingSpace || isTravellingSpace)
                    .frame(width: thumb.width, height: 30)
                    .offset(x: thumb.x)
                    .animation(
                        isSlidingSpace
                        ? .interactiveSpring(response: 0.14, dampingFraction: 0.78)
                        : .spring(response: 0.36, dampingFraction: 0.56, blendDuration: 0.05),
                        value: thumb.x
                    )
                    .animation(.spring(response: 0.34, dampingFraction: 0.58), value: thumb.width)
                    .allowsHitTesting(false)
            }

            HStack(spacing: 2) {
                ForEach(VinylLayout.allCases) { option in
                    spaceSegment(option)
                }
            }
        }
        .padding(4)
        .frame(height: 38)
        .coordinateSpace(name: "vinylSpaceRail")
        .onPreferenceChange(VinylSpaceFramePreferenceKey.self) { frames in
            spaceFrames = frames
        }
        .softLiquidGlass(shape: Capsule(style: .continuous), interactive: false)
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("vinylSpaceRail"))
                .onChanged { value in
                    if !isSlidingSpace { isSlidingSpace = true }
                    dragPointerX = value.location.x
                    if let target = layoutAtRailX(value.location.x) {
                        previewLayout = target
                    }
                }
                .onEnded { value in
                    let target = layoutAtRailX(value.location.x) ?? previewLayout ?? layout
                    isSlidingSpace = false
                    dragPointerX = nil
                    previewLayout = nil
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
        if pulseTravel {
            isTravellingSpace = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                isTravellingSpace = false
            }
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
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
                Image(systemName: option.symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(option.shortTitle)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(isActive ? 0.96 : (isHovered ? 0.82 : 0.56)))
            .padding(.horizontal, 10)
            .frame(height: 30)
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
        .buttonStyle(SpaceSegmentButtonStyle())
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
                    Text(tr("点击一张专辑开始播放", "Click an Album to Play"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(layout == .carousel
                         ? tr("双指横滑换碟 · 按住拖动旋转 · 捏合缩放 · 右上角可切换形态与空间", "Two-finger swipe · Drag to turn · Pinch to zoom · Hover top-right for forms & spaces")
                         : tr("双指横滑换一批 · 按住拖动环绕 · 捏合缩放 · 点击封面直接播放", "Two-finger swipe · Drag to orbit · Pinch to zoom · Click sleeve to play"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 14)
            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: false)
        case .albumSelected, .transitioning, .sleeveFocused, .vinylExtracting:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).tint(.white)
                Text(controller.phase == .vinylExtracting ? tr("正在展开黑胶声场…", "Unfolding vinyl stage…") : tr("正在聚焦这张专辑…", "Bringing the sleeve into focus…"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
            }
            .padding(.horizontal, 22).padding(.vertical, 13)
            .softLiquidGlass(shape: Capsule(style: .continuous), interactive: false)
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
                    .softLiquidGlass(shape: Capsule(style: .continuous), interactive: false)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                playbackBar
            }
        case .returning:
            Text(tr("正在回到专辑收藏…", "Returning to the collection…"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
                .padding(.horizontal, 22).padding(.vertical, 13)
                .softLiquidGlass(shape: Capsule(style: .continuous), interactive: false)
        }
    }

    /// 1:1 Home-Style Dark Liquid Glass Player Dock
    private var playbackBar: some View {
        HStack(spacing: 22) {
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

                VStack(alignment: .leading, spacing: 3) {
                    Text(currentTrack?.title ?? selected?.title ?? "")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                    Text("\(selected?.artist ?? "") · \(clock(displayedProgress)) / \(clock(duration))")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.60))
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 185, maxWidth: .infinity, alignment: .leading)

            // Center: Home-style 5-button Liquid Glass transport pill (with glowing QQ-bouncy Play orb) + gradient seek bar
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

                    // Signature Home QQ-bouncy glowing violet-indigo Play/Pause orb
                    Button(action: togglePlayback) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.56, green: 0.34, blue: 0.99),
                                            Color(red: 0.42, green: 0.24, blue: 0.94)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay {
                                    Circle()
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [.white.opacity(0.68), .white.opacity(0.14)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 0.9
                                        )
                                }
                                .shadow(color: Color(red: 0.52, green: 0.32, blue: 1.0).opacity(0.55), radius: 10, y: 3)

                            if isLoadingCurrentTrack {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                            } else {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .offset(x: isPlaying ? 0 : 1)
                            }
                        }
                        .frame(width: 34, height: 34)
                    }
                    .buttonStyle(LiquidPressButtonStyle(isCircular: true))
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
                .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)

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
                    },
                    onEnded: { frac in
                        draggingSeekFraction = nil
                        seek(toFraction: frac)
                    }
                )
                .frame(height: 16)
            }
            .frame(width: 420)

            // Right: Mute/Volume slider + 4-button Home-style Liquid Glass action pill
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Button {
                        if volumeValue > 0.005 {
                            lastNonZeroVolume = volumeValue
                            volumeValue = 0
                        } else {
                            volumeValue = max(0.25, lastNonZeroVolume)
                        }
                        CrystalDesktopCenter.shared.setVolume(volumeValue)
                    } label: {
                        Image(systemName: volumeIconName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(volumeValue <= 0.005 ? 0.38 : 0.78))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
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
                        }
                    )
                    .frame(width: 96, height: 16)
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
                .softLiquidGlass(shape: Capsule(style: .continuous), interactive: true)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 1080)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color(red: 0.055, green: 0.063, blue: 0.11).opacity(0.66))
        }
        .softLiquidGlass(shape: RoundedRectangle(cornerRadius: 30, style: .continuous), interactive: false)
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
                    ? Color(red: 0.68, green: 0.54, blue: 1.0)
                    : .white.opacity(disabled ? 0.28 : (prominent ? 0.98 : 0.86))
                )
                .frame(width: prominent ? 36 : 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(LiquidPressButtonStyle(isCircular: true))
        .disabled(disabled)
        .help(helpText)
    }

    // MARK: Artwork & Lyrics

    private func loadSelectedCoverArtwork() {
        guard let selected else { coverArtwork = nil; return }
        if let data = selected.artworkData, let img = NSImage(data: data) {
            coverArtwork = img
            return
        }
        guard let url = selected.artworkURL else { coverArtwork = nil; return }
        let targetID = selected.id
        Task { @MainActor in
            guard let data = try? await URLSession.shared.data(from: url).0,
                  let img = NSImage(data: data),
                  self.controller.selected?.id == targetID else { return }
            self.coverArtwork = img
        }
    }

    private func loadFrontCoverArtwork() {
        guard let front = controller.albums.first else { frontCoverArtwork = nil; return }
        if let data = front.artworkData, let img = NSImage(data: data) {
            frontCoverArtwork = img
            return
        }
        guard let url = front.artworkURL else { frontCoverArtwork = nil; return }
        let targetID = front.id
        Task { @MainActor in
            guard let data = try? await URLSession.shared.data(from: url).0,
                  let img = NSImage(data: data),
                  self.controller.albums.first?.id == targetID else { return }
            self.frontCoverArtwork = img
        }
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
        let otherAlbums = pool.filter { $0.id != selected.id && !$0.tracks.isEmpty }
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
        if isShuffle {
            playRandomTrackInAlbum()
            return
        }
        let target = controller.trackIndex + delta
        if selected.tracks.indices.contains(target) {
            controller.setTrackIndex(target)
            play(selected.tracks[target], in: selected)
            return
        }
        let sourcePool = controller.library.isEmpty ? controller.albums : controller.library
        let playableAlbums = sourcePool.filter {
            !$0.tracks.isEmpty && $0.providerID == selected.providerID && $0.accountID == selected.accountID
        }
        let fallbackPool = playableAlbums.count > 1 ? playableAlbums : sourcePool.filter { !$0.tracks.isEmpty }
        if fallbackPool.count > 1,
           let idx = fallbackPool.firstIndex(where: { $0.id == selected.id }) {
            let nextIdx = (idx + delta + fallbackPool.count) % fallbackPool.count
            let nextAlbum = fallbackPool[nextIdx]
            let nextTrackIdx = delta >= 0 ? 0 : max(0, nextAlbum.tracks.count - 1)
            lastAutoStartedAlbumID = nextAlbum.id
            controller.switchPlaybackAlbum(nextAlbum, trackIndex: nextTrackIdx, direction: delta)
            play(nextAlbum.tracks[nextTrackIdx], in: nextAlbum)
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
        if let selected, let index = selected.tracks.firstIndex(where: { $0.id == id }) {
            if controller.trackIndex != index {
                controller.setTrackIndex(index)
            }
            return
        }
        guard let match = controller.findAlbum(containingTrackID: id, providerID: providerID) else { return }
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
        let sourcePool = controller.library.isEmpty ? controller.albums : controller.library
        if album.providerID == "local" {
            guard let path = track.localPath,
                  let localTrack = tracks.first(where: { $0.path == path }) else { return }
            var seen = Set<String>()
            let queue = sourcePool
                .filter { $0.providerID == "local" }
                .flatMap(\.tracks)
                .compactMap { item in tracks.first(where: { $0.path == item.localPath }) }
                .filter { seen.insert($0.id).inserted }
            player.play(localTrack, in: queue.isEmpty ? [localTrack] : queue)
            controller.setPlaying(true)
            return
        }
        guard let song = track.accountSong else { return }
        var seen = Set<String>()
        if album.providerID == "apple" {
            let queue = sourcePool
                .filter { $0.providerID == "apple" }
                .flatMap(\.tracks)
                .compactMap(\.accountSong)
                .filter { seen.insert($0.id).inserted }
            apple.play(song, queue: queue.isEmpty ? [song] : queue, localPlayer: player)
            controller.setPlaying(true)
            return
        }
        guard let account = accounts.accounts.first(where: { $0.id == album.accountID }) else { return }
        let queue = sourcePool
            .filter { $0.accountID == album.accountID }
            .flatMap(\.tracks)
            .compactMap(\.accountSong)
            .filter { seen.insert($0.id).inserted }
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

    private var customizerOverlay: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.72, green: 0.56, blue: 1.0))
                    Text(tr("3D 黑胶空间定制", "3D Vinyl Studio"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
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

            VStack(alignment: .leading, spacing: 7) {
                Text(tr("4 万级 GPU 粒子形态", "40K GPU Particle Form"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.64))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(VinylParticleForm.allCases) { form in
                        particleFormChip(form)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                Text(tr("黑胶主题样式", "Vinyl Theme"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                    ForEach(Vinyl3DStyle.allCases) { style in
                        vinylStyleChip(style)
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

                Toggle(tr("双轨星环光晕", "Twin Orbital Halos"), isOn: $vinyl3DShowRings)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .onChange(of: vinyl3DShowRings) { _, _ in controller.refreshVinylStyle() }
            }
        }
        .padding(16)
        .frame(width: 300)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.06, green: 0.07, blue: 0.13).opacity(0.86))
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

/// QQ-bouncy sliding Liquid Glass droplet lens.
private struct VinylLiquidLensThumb: View {
    let inMotion: Bool

    var body: some View {
        let capsule = Capsule(style: .continuous)
        ZStack {
            capsule
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(inMotion ? 0.42 : 0.32), location: 0.0),
                            .init(color: Color(red: 0.76, green: 0.86, blue: 1.0).opacity(inMotion ? 0.22 : 0.16), location: 0.48),
                            .init(color: Color(red: 0.68, green: 0.60, blue: 1.0).opacity(inMotion ? 0.26 : 0.18), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            capsule
                .inset(by: 2.0)
                .strokeBorder(.black.opacity(0.20), lineWidth: 2.2)
                .blur(radius: 1.8)
            capsule
                .inset(by: 0.5)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(inMotion ? 0.82 : 0.68), location: 0.0),
                            .init(color: Color(red: 0.58, green: 0.90, blue: 1.0).opacity(0.24), location: 0.36),
                            .init(color: Color(red: 0.80, green: 0.64, blue: 1.0).opacity(inMotion ? 0.52 : 0.38), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2.1
                )
                .blur(radius: 0.9)
        }
        .clipShape(capsule)
        .overlay {
            capsule.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(inMotion ? 0.66 : 0.50), .white.opacity(0.14), .white.opacity(0.36)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.85
            )
        }
        .scaleEffect(x: inMotion ? 1.12 : 1.0, y: inMotion ? 0.90 : 1.0)
        .shadow(color: .black.opacity(inMotion ? 0.32 : 0.24), radius: inMotion ? 12 : 7, y: 3)
        .shadow(color: Color(red: 0.56, green: 0.78, blue: 1.0).opacity(inMotion ? 0.28 : 0.14), radius: 8, y: 0)
        .animation(.spring(response: 0.32, dampingFraction: 0.48), value: inMotion)
    }
}

/// QQ-bouncy jelly squash-and-stretch Liquid Glass button style.
private struct LiquidPressButtonStyle: ButtonStyle {
    var isCircular: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidPressBody(configuration: configuration, isCircular: isCircular)
    }

    private struct LiquidPressBody: View {
        let configuration: ButtonStyleConfiguration
        let isCircular: Bool
        @State private var hovering = false

        var body: some View {
            let scaleX: CGFloat = configuration.isPressed ? (isCircular ? 0.90 : 1.045) : (hovering ? 1.055 : 1.0)
            let scaleY: CGFloat = configuration.isPressed ? (isCircular ? 0.90 : 0.885) : (hovering ? 1.045 : 1.0)
            configuration.label
                .scaleEffect(x: scaleX, y: scaleY)
                .offset(y: configuration.isPressed ? 1.2 : (hovering ? -1.0 : 0))
                .brightness(configuration.isPressed ? 0.06 : (hovering ? 0.04 : 0))
                .onHover { hovering = $0 }
                .animation(.spring(response: 0.32, dampingFraction: 0.44, blendDuration: 0.05), value: configuration.isPressed)
                .animation(.spring(response: 0.28, dampingFraction: 0.56), value: hovering)
        }
    }
}

private struct SpaceSegmentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed ? 1.04 : 1.0, y: configuration.isPressed ? 0.90 : 1.0)
            .animation(.spring(response: 0.30, dampingFraction: 0.46), value: configuration.isPressed)
    }
}

/// Pure-GPU Liquid Glass interactive slider matching Home's droplet-thumb RangeSlider.
private struct LiquidGlassSlider: View {
    let value: Double
    let gradient: LinearGradient
    let onChanged: (Double) -> Void
    let onEnded: (Double) -> Void

    @State private var isDragging = false

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let thumbW: CGFloat = isDragging ? 26 : 22
            let thumbH: CGFloat = isDragging ? 14 : 12
            let clamped = min(1, max(0, value))
            let fillWidth = max(thumbW * 0.5, width * clamped)
            let thumbX = min(width - thumbW, max(0, width * clamped - thumbW * 0.5))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(.white.opacity(0.14))
                    .frame(height: 5)

                Capsule(style: .continuous)
                    .fill(gradient)
                    .frame(width: fillWidth, height: 5)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.92), .white.opacity(0.72)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(.white.opacity(0.75), lineWidth: 0.7)
                    }
                    .shadow(color: .black.opacity(0.32), radius: 5, y: 2)
                    .frame(width: thumbW, height: thumbH)
                    .offset(x: thumbX)
                    .animation(.interactiveSpring(response: 0.16, dampingFraction: 0.82), value: isDragging)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        let frac = min(1, max(0, Double(drag.location.x / width)))
                        onChanged(frac)
                    }
                    .onEnded { drag in
                        isDragging = false
                        let frac = min(1, max(0, Double(drag.location.x / width)))
                        onEnded(frac)
                    }
            )
        }
    }
}
