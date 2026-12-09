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
    @StateObject private var controller = VinylSceneController()
    @State private var layout: VinylLayout = .carousel
    @State private var hasLoaded = false
    @Environment(\.colorScheme) private var scheme
    @State private var hoveredSpace: VinylLayout?
    @Namespace private var spaceHighlight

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
        guard duration > 0 else { return 0 }
        return min(1, max(0, progress / duration))
    }

    var body: some View {
        ZStack {
            VinylSceneView(controller: controller)
                .ignoresSafeArea()

            // No page-local veils: a gradient confined to the content column
            // ends at the sidebar edge and that end was the visible seam.
            // Vertical shaping now lives in the full-window optical canvas.

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                bottomPanel
                    .padding(.horizontal, 26)
                    .padding(.bottom, 26)
            }
        }
        .onDisappear { controller.stop() }
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            LocalLibrary.provider = { tracks }
            if let raw = ProcessInfo.processInfo.environment["MELT_VINYL_LAYOUT"],
               let option = VinylLayout(rawValue: raw) {
                layout = option
            }
            let albums = VinylLibrary.makeAlbums()
            controller.load(albums, layout: layout)
            if ProcessInfo.processInfo.environment["MELT_VINYL_STEP"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { controller.stepCarousel(1) }
            }
        }
        .onChange(of: accounts.accounts.reduce(0) { $0 + $1.importedSongs.count }) { _, _ in
            guard controller.phase == .discovering else { return }
            let albums = VinylLibrary.makeAlbums()
            controller.load(albums, layout: layout)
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
            guard let selected, selected.providerID == "apple",
                  let id, let index = selected.tracks.firstIndex(where: { $0.id == id }) else { return }
            controller.setTrackIndex(index)
        }
        .onChange(of: online.playing) { _, playing in
            controller.setPlaying(playing && online.current?.id == currentTrack?.id)
        }
        .onChange(of: player.playing) { _, playing in
            if selected?.providerID == "local" {
                controller.setPlaying(playing && player.current?.id == currentTrack?.id)
            }
        }
        .onChange(of: online.current?.id) { _, id in
            guard let selected, let id, let index = selected.tracks.firstIndex(where: { $0.id == id }) else { return }
            controller.setTrackIndex(index)
        }
        .onChange(of: player.current?.id) { _, id in
            guard let selected, selected.providerID == "local",
                  let id, let index = selected.tracks.firstIndex(where: { $0.id == id }) else { return }
            controller.setTrackIndex(index)
        }
    }

    // MARK: Top bar

    private var subtitle: String {
        if controller.phase.isPlaybackStage, let selected {
            return "\(selected.artist) · \(selected.sourceName)"
        }
        if layout == .carousel {
            return tr("共 \(controller.albumCount) 张专辑 · 按住拖动旋转 · 双指横扫换面 · 捏合缩放", "\(controller.albumCount) albums · press and drag, swipe or pinch")
        }
        return tr("从资料库随机取出 \(controller.albumCount) 张专辑 · 按住拖动环绕 · 捏合缩放", "\(controller.albumCount) albums · press and drag to orbit, pinch to zoom")
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 9) {
                    Image(systemName: "opticaldisc")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("黑胶空间")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
            }

            Spacer()

            if controller.phase == .discovering {
                spaceSwitcher
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("退出黑胶空间", "Exit Vinyl Room"))
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 18)
    }

    // MARK: Space switcher

    /// A glass rail with five depth-coded segments; the selected one grows into
    /// a labelled pill that slides between positions instead of popping.
    private var spaceSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(VinylLayout.allCases) { option in
                spaceSegment(option)
            }
        }
        .padding(4)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .overlay {
                    Capsule().fill(
                        LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.045)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                }
                .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.9))
                .shadow(color: .black.opacity(0.38), radius: 16, y: 7)
        }
        .fixedSize()
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: layout)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("空间切换", "Space switcher"))
    }

    private func spaceSegment(_ option: VinylLayout) -> some View {
        let isActive = option == layout
        let isHovered = hoveredSpace == option
        return Button {
            guard layout != option else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                layout = option
            }
            controller.setLayout(option)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 15)
                if isActive {
                    Text(option.shortTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .fixedSize()
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                }
            }
            .foregroundStyle(.white.opacity(isActive ? 1.0 : (isHovered ? 0.86 : 0.62)))
            .padding(.horizontal, isActive ? 12 : 8.5)
            .padding(.vertical, 8)
            .background {
                if isActive {
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.15)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay {
                            Capsule().strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.12)],
                                               startPoint: .top, endPoint: .bottom),
                                lineWidth: 0.9
                            )
                        }
                        .shadow(color: .black.opacity(0.34), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "spacePill", in: spaceHighlight)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(SpaceSegmentButtonStyle())
        .onHover { hovering in
            hoveredSpace = hovering ? option : (hoveredSpace == option ? nil : hoveredSpace)
        }
        .help(option.title)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    // MARK: Bottom

    @ViewBuilder private var bottomPanel: some View {
        switch controller.phase {
        case .discovering:
            VStack(spacing: 10) {
                if controller.albumCount == 0 {
                    Text("没有可用专辑")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("请先在音乐服务里连接账号，或导入本地音乐")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.48))
                } else {
                Text("点击一张专辑开始")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Text(layout == .carousel
                     ? tr("按住触控板拖动旋转 · 双指横扫换专辑 · 捏合缩放有边界", "Press and drag to turn · two-finger swipe to change album · pinch to zoom")
                     : tr("按住拖动环绕 · 双指捏合缩放 · 点击封面进入", "Press and drag to orbit · pinch to zoom · click a sleeve to enter"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.48))
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 16)
            .background(Capsule().fill(.black.opacity(0.24)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.8))
        case .albumSelected, .transitioning, .sleeveFocused, .vinylExtracting:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).tint(.white)
                Text(controller.phase == .vinylExtracting ? tr("正在抽出黑胶…", "Extracting the vinyl…") : tr("正在聚焦这张专辑…", "Bringing the sleeve into focus…"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.74))
            }
            .padding(.horizontal, 22).padding(.vertical, 13)
            .background(Capsule().fill(.black.opacity(0.26)))
        case .vinylExtracted, .playing, .paused:
            playbackBar
        case .returning:
            Text(tr("正在回到专辑收藏…", "Returning to the collection…"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 22).padding(.vertical, 13)
                .background(Capsule().fill(.black.opacity(0.26)))
        }
    }

    private var playbackBar: some View {
        VStack(spacing: 12) {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(selected?.title ?? "")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(currentTrack?.title ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
            .frame(minWidth: 160, maxWidth: 280, alignment: .leading)

            Spacer(minLength: 4)

            HStack(spacing: 10) {
                Button { step(-1) } label: {
                    Image(systemName: "backward.fill").font(.system(size: 12))
                }
                .buttonStyle(OrbButtonStyle(diameter: 34))
                .disabled(controller.trackIndex <= 0)

                Button { togglePlayback() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .semibold))
                }
                .buttonStyle(OrbButtonStyle(diameter: 46, prominent: true))

                Button { step(1) } label: {
                    Image(systemName: "forward.fill").font(.system(size: 12))
                }
                .buttonStyle(OrbButtonStyle(diameter: 34))
                .disabled(controller.trackIndex >= (selected?.tracks.count ?? 1) - 1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Button { replay() } label: {
                    Label("重播提取", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(VinylPillButtonStyle())
                Button { returnToCollection() } label: {
                    Label("返回专辑", systemImage: "square.stack.3d.up")
                }
                .buttonStyle(VinylPillButtonStyle())
            }
            .labelStyle(.titleAndIcon)
            .font(.system(size: 11, weight: .semibold))
        }
        HStack(spacing: 9) {
            Text(clock(progress))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.40))
                .frame(width: 38, alignment: .leading)
            ProgressView(value: progressFraction)
                .progressViewStyle(.linear)
                .tint(.white.opacity(0.58))
                .scaleEffect(x: 1, y: 0.55, anchor: .center)
            Text(clock(duration))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.40))
                .frame(width: 38, alignment: .trailing)
        }
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.13), lineWidth: 0.8))
        }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let value = Int(seconds.rounded())
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    // MARK: Audio

    private func togglePlayback() {
        guard let selected, let currentTrack else { return }
        if isPlaying {
            if selected.providerID == "local" { player.toggle() }
            else if selected.providerID == "apple" { apple.toggle() }
            else { online.pause() }
            controller.setPlaying(false)
            return
        }
        play(currentTrack, in: selected)
    }

    private func step(_ delta: Int) {
        guard let selected else { return }
        let target = controller.trackIndex + delta
        guard selected.tracks.indices.contains(target) else { return }
        controller.setTrackIndex(target)
        play(selected.tracks[target], in: selected)
    }

    private func play(_ track: VinylTrack, in album: VinylAlbum) {
        if album.providerID == "local" {
            guard let path = track.localPath,
                  let localTrack = tracks.first(where: { $0.path == path }) else { return }
            let queue = album.tracks.compactMap { item in tracks.first(where: { $0.path == item.localPath }) }
            player.play(localTrack, in: queue)
            controller.setPlaying(true)
            return
        }
        guard let song = track.accountSong else { return }
        let queue = album.tracks.compactMap(\.accountSong)
        if album.providerID == "apple" {
            apple.play(song, queue: queue, localPlayer: player)
            controller.setPlaying(true)
            return
        }
        guard let account = accounts.accounts.first(where: { $0.id == album.accountID }) else { return }
        online.play(song, account: account, local: player, queue: queue)
    }

    private func replay() {
        if isPlaying { online.pause(); apple.pause(); player.pause() }
        controller.replayExtraction()
    }

    private func returnToCollection() {
        if isPlaying { online.pause(); apple.pause(); player.pause() }
        controller.returnToCollection()
    }

    private func close() {
        onExit()
    }
}

private struct OrbButtonStyle: ButtonStyle {
    let diameter: CGFloat
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(prominent ? .white : .white.opacity(0.70))
            .frame(width: diameter, height: diameter)
            .background {
                Circle()
                    .fill(prominent ? AnyShapeStyle(.white.opacity(0.17)) : AnyShapeStyle(.white.opacity(0.06)))
                    .overlay(Circle().strokeBorder(.white.opacity(prominent ? 0.26 : 0.10), lineWidth: 0.7))
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private struct SpaceSegmentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.955 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.70), value: configuration.isPressed)
    }
}

private struct VinylPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(0.68))
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Capsule().fill(.white.opacity(configuration.isPressed ? 0.13 : 0.055)))
    }
}
