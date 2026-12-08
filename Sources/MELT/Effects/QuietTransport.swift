import SwiftUI
import AppKit

// MARK: - MELT CORE DOCK (Chapter 11 Asymmetric Balanced 3-Segment Optical Dock)

struct PanoramicDock: View {
    @Bindable var player: Player
    var onImmersive: () -> Void
    var onLyrics: () -> Void
    var previewState: MeltCoreState? = nil

    @ObservedObject private var online = OnlinePlayback.shared
    @ObservedObject private var spectra = MeltSpectraAnalyzer.shared
    @ObservedObject private var sleepTimer = MeltSleepTimer.shared
    @ObservedObject private var miniPlayer = MeltMiniPlayerController.shared
    @StateObject private var core = MeltCoreController()

    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Namespace private var coreMorph

    @State private var pointerX: Double? = nil
    @State private var bottomEdgeHover = false
    @State private var scrubbing = false
    @State private var scrubValue = 0.0
    @State private var showTechPopover = false
    @State private var showQueuePopover = false
    @State private var showVolumePopover = false
    @State private var onlineShuffle = false
    @State private var onlineRepeatOne = false
    @FocusState private var timelineFocused: Bool

    private var isOnline: Bool { online.active && online.current != nil }
    private var hasTrack: Bool { isOnline || player.current != nil }
    private var isPlaying: Bool { isOnline ? online.playing : player.playing }
    private var isLoading: Bool { isOnline ? online.loading : player.importing }
    private var activeID: String {
        if isOnline, let s = online.current { return "online-\(s.id)" }
        if let t = player.current { return "local-\(t.id)" }
        return "idle"
    }
    private var trackTitle: String {
        if isOnline { return online.current?.title ?? tr("QQ 音乐", "QQ Music") }
        return player.current?.title ?? localized("尚未播放", locale: locale)
    }
    private var trackArtist: String {
        if isOnline { return online.current?.artist ?? "" }
        return player.current?.artist ?? "CRYSTAL"
    }
    private var duration: Double {
        max(1, isOnline ? ceil(online.duration) : player.duration)
    }
    private var progress: Double {
        scrubbing ? scrubValue : min(isOnline ? online.progress : player.progress, duration)
    }
    private var progressFraction: Double {
        guard hasTrack, duration > 0 else { return 0 }
        return max(0, min(1, progress / duration))
    }

    private var adaptiveTint: Color {
        if isOnline, let song = online.current, let url = online.artwork[song.id],
           let img = ArtworkStore.shared.cached(url) {
            return AlbumAmbientStore.shared.colors(for: img, key: song.id).primary
        }
        if let track = player.current {
            return AlbumAmbientStore.shared.colors(for: track).primary
        }
        return meltColors(scheme).accent
    }

    private var inkPrimary: Color {
        scheme == .dark ? .white.opacity(0.92) : .black.opacity(0.84)
    }
    private var inkSecondary: Color {
        scheme == .dark ? .white.opacity(0.62) : .black.opacity(0.56)
    }
    private var inkTertiary: Color {
        scheme == .dark ? .white.opacity(0.38) : .black.opacity(0.36)
    }

    var body: some View {
        GeometryReader { geo in
            let dockWidth = geo.size.width
            let maxCoreWidth = max(210, dockWidth - 490)

            ZStack {
                HStack(spacing: 0) {
                    leftTrackIdentityCluster
                        .frame(maxWidth: max(140, min(230, (dockWidth - 320) * 0.45)), alignment: .leading)
                    Spacer(minLength: 0)
                    rightUtilityCluster
                }
                .padding(.horizontal, 16)

                // Exact geometric center: MELT CORE Dynamic Functional Capsule
                centerControlCluster(maxWidth: maxCoreWidth)
                    .frame(maxWidth: maxCoreWidth)

                // Integrated Bottom Precision Optical Hairline Scrubber (TSA-163)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomPrecisionTimeline(dockWidth: dockWidth)
                }
            }
            .frame(width: dockWidth, height: 60)
            .crystalDock(tint: adaptiveTint)
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let pt):
                    pointerX = max(0, min(1, Double(pt.x / max(1, dockWidth))))
                case .ended:
                    pointerX = nil
                }
            }
        }
        .frame(height: 60)
        .focusable()
        .focused($timelineFocused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) {
            guard core.resolved == .seeking || core.resolved == .nowPlaying else { return .ignored }
            commitSeek(max(0, progress - 5))
            core.enterSeeking(autoCollapseAfter: 2.6)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard core.resolved == .seeking || core.resolved == .nowPlaying else { return .ignored }
            commitSeek(min(duration, progress + 5))
            core.enterSeeking(autoCollapseAfter: 2.6)
            return .handled
        }
        .onChange(of: activeID) { _, newID in
            core.reportTrack(id: newID, hasRealTrack: hasTrack)
        }
        .onChange(of: isLoading) { _, _ in syncExternalState() }
        .onChange(of: online.message) { _, _ in syncExternalState() }
        .onAppear {
            core.reportTrack(id: activeID, hasRealTrack: false)
            syncExternalState()
            if ProcessInfo.processInfo.environment["MELT_QUEUE_OPEN"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showQueuePopover = true }
            }
        }
    }

    // MARK: - LEFT: Current Track Identity & Real Local Spectra

    private var leftTrackIdentityCluster: some View {
        HStack(spacing: 10) {
            Button {
                showTechPopover.toggle()
            } label: {
                coreMiniArtwork
                    .frame(width: 38, height: 38)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.white.opacity(scheme == .dark ? 0.22 : 0.48), lineWidth: 0.6)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
            }
            .buttonStyle(MeltBouncyButtonStyle())
            .help(tr("查看音频格式与输出设备信息", "Inspect audio format & output device"))
            .popover(isPresented: $showTechPopover, arrowEdge: .top) {
                NowPlayingTechPopover(player: player)
                    .presentationBackground(.clear)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(trackTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(inkPrimary)
                        .lineLimit(1)
                    if spectra.isAvailable && isPlaying {
                        MeltSpectraBarsView(tint: adaptiveTint, barWidth: 2, maxHeight: 11)
                    }
                }
                Text(hasTrack ? "\(trackArtist) · \(time(progress)) / \(time(duration))" : trackArtist)
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(inkSecondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - CENTER: Symmetrical Transport + MELT CORE Dynamic Capsule (TSA-161)

    private func centerControlCluster(maxWidth: CGFloat) -> some View {
        let shuffleOn = isOnline ? onlineShuffle : player.shuffle
        let repeatMode: RepeatMode = isOnline ? (onlineRepeatOne ? .one : .off) : player.state.repeatMode
        let prevDisabled = isOnline ? (online.index == 0) : (!hasTrack && player.queue.isEmpty)
        let nextDisabled = isOnline ? (online.index >= max(0, online.queue.count - 1)) : (!hasTrack && player.queue.isEmpty)
        let state = previewState ?? core.resolved

        return HStack(spacing: 4) {
            if state != .seeking {
                DockIconButton(
                    symbol: "shuffle",
                    size: 13,
                    weight: .semibold,
                    active: shuffleOn,
                    accent: adaptiveTint,
                    label: tr("随机播放", "Shuffle")
                ) {
                    if isOnline {
                        onlineShuffle.toggle()
                        if onlineShuffle, online.queue.count > 1 {
                            online.select(Int.random(in: 0..<online.queue.count), local: player)
                        }
                    } else {
                        player.shuffle.toggle()
                    }
                }

                DockIconButton(
                    symbol: "backward.fill",
                    size: 15.5,
                    weight: .semibold,
                    disabled: prevDisabled,
                    accent: adaptiveTint,
                    label: tr("上一首", "Previous")
                ) {
                    if isOnline { online.skip(-1, local: player) }
                    else { player.previous() }
                }
            }

            meltCoreCapsule(state: state, maxWidth: maxWidth)

            if state != .seeking {
                DockIconButton(
                    symbol: "forward.fill",
                    size: 15.5,
                    weight: .semibold,
                    disabled: nextDisabled,
                    accent: adaptiveTint,
                    label: tr("下一首", "Next")
                ) {
                    if isOnline { online.skip(1, local: player) }
                    else { player.next() }
                }

                DockIconButton(
                    symbol: repeatMode == .one ? "repeat.1" : "repeat",
                    size: 13,
                    weight: .semibold,
                    active: repeatMode != .off,
                    accent: adaptiveTint,
                    label: tr("循环模式", "Repeat")
                ) {
                    if isOnline {
                        onlineRepeatOne.toggle()
                    } else {
                        switch player.state.repeatMode {
                        case .off: player.state.repeatMode = .all
                        case .all: player.state.repeatMode = .one
                        case .one: player.state.repeatMode = .off
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func meltCoreCapsule(state: MeltCoreState, maxWidth: CGFloat) -> some View {
        HStack(spacing: 8) {
            switch state {
            case .idle:
                idleOrPlayCapsule

            case .immersiveTransition:
                MeltCoreEmblem(size: 25, activeGlow: 0.9)
                    .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                    .scaleEffect(1.10)

            case .hovered:
                HStack(spacing: 8) {
                    Button {
                        if isOnline { online.toggle() } else { player.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            MeltCoreEmblem(size: 19, activeGlow: 0.45)
                                .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(inkPrimary)
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasTrack && player.queue.isEmpty)

                    if hasTrack {
                        Button {
                            timelineFocused = true
                            withAnimation(MeltMotion.soft(reduceMotion)) {
                                core.enterSeeking(autoCollapseAfter: 4.5)
                            }
                        } label: {
                            Text(time(progress))
                                .font(MeltFont.number(11))
                                .foregroundStyle(inkSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(inkPrimary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .help(tr("拖动播放进度", "Scrub timeline"))
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(Capsule().fill(inkPrimary.opacity(0.06)))

            case .nowPlaying, .trackChanged:
                HStack(spacing: 8) {
                    Button {
                        if isOnline { online.toggle() } else { player.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            MeltCoreEmblem(size: 18, activeGlow: 0.4)
                                .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(inkPrimary)
                        }
                    }
                    .buttonStyle(.plain)

                    if hasTrack {
                        Button {
                            timelineFocused = true
                            withAnimation(MeltMotion.soft(reduceMotion)) {
                                core.enterSeeking(autoCollapseAfter: 4.5)
                            }
                        } label: {
                            Text("\(time(progress)) / \(time(duration))")
                                .font(MeltFont.number(10.5))
                                .foregroundStyle(inkSecondary)
                                .contentTransition(.numericText())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(inkPrimary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(Capsule().fill(inkPrimary.opacity(0.07)))

            case .seeking:
                HStack(spacing: 8) {
                    Button {
                        withAnimation(MeltMotion.soft(reduceMotion)) {
                            core.isSeeking = false
                        }
                    } label: {
                        MeltCoreEmblem(size: 17, activeGlow: 0.3)
                            .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                    }
                    .buttonStyle(.plain)
                    .help(tr("返回品牌核心", "Back to MELT Core"))

                    Text(time(progress))
                        .font(MeltFont.number(11))
                        .foregroundStyle(inkSecondary)
                        .frame(width: 36, alignment: .trailing)

                    corePrecisionScrubber
                        .frame(width: min(200, max(96, maxWidth - 140)))

                    Text("-\(time(max(0, duration - progress)))")
                        .font(MeltFont.number(11))
                        .foregroundStyle(inkTertiary)
                        .frame(width: 42, alignment: .leading)
                }
                .padding(.horizontal, 8)

            case .volumeChanging(let pct):
                HStack(spacing: 8) {
                    MeltCoreEmblem(size: 17, activeGlow: 0.25)
                        .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                    Image(systemName: volumeSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(inkPrimary)
                    Text("\(pct)%")
                        .font(MeltFont.number(11.5))
                        .foregroundStyle(inkPrimary)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 10)

            case .loading(let text):
                HStack(spacing: 7) {
                    MeltCoreEmblem(size: 18, activeGlow: 0.65)
                        .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                    Text(text)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)

            case .statusMessage(let msg):
                HStack(spacing: 7) {
                    MeltCoreEmblem(size: 18, activeGlow: 0.2)
                        .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                    Text(msg)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .onTapGesture {
                    withAnimation(MeltMotion.soft(reduceMotion)) { core.toggleNowPlaying() }
                }
            }
        }
        .frame(height: 40)
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(MeltMotion.soft(reduceMotion)) {
                core.isHovered = inside
            }
        }
        .animation(MeltMotion.soft(reduceMotion), value: state)
    }

    private var idleOrPlayCapsule: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying || reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let wave = (isPlaying && !reduceMotion) ? (0.5 + 0.5 * sin(t * (2 * .pi / 4.2))) : 0.0
            let scale = (isPlaying && !reduceMotion) ? (0.985 + 0.035 * wave) : 1.0
            Button {
                if hasTrack || !player.queue.isEmpty {
                    if isOnline { online.toggle() } else { player.toggle() }
                } else {
                    withAnimation(MeltMotion.soft(reduceMotion)) { core.toggleNowPlaying() }
                }
            } label: {
                HStack(spacing: 7) {
                    MeltCoreEmblem(size: 20, activeGlow: wave * 0.5)
                        .matchedGeometryEffect(id: "coreEmblem", in: coreMorph)
                        .scaleEffect(scale)
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(inkPrimary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule().fill(inkPrimary.opacity(isPlaying ? 0.08 : 0.04)))
                .contentShape(Capsule())
            }
            .buttonStyle(QuietPressStyle())
            .help(hasTrack ? tr("播放 / 暂停（悬停展开进度）", "Play / Pause (hover for timeline)") : "MELT CORE")
            .accessibilityLabel(isPlaying ? tr("暂停", "Pause") : tr("播放", "Play"))
        }
    }

    @ViewBuilder
    private var coreMiniArtwork: some View {
        if isOnline, let song = online.current {
            OnlineArtwork(song: song)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else if let track = player.current {
            Artwork(track: track)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            IdleMark()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var corePrecisionScrubber: some View {
        GeometryReader { bar in
            let w = max(1, bar.size.width)
            let fillW = w * progressFraction
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(inkPrimary.opacity(0.15))
                    .frame(height: scrubbing ? 5.5 : 4)
                Capsule()
                    .fill(inkPrimary.opacity(0.86))
                    .frame(width: max(4, fillW), height: scrubbing ? 5.5 : 4)
                Circle()
                    .fill(Color.white)
                    .frame(width: scrubbing ? 12 : 9, height: scrubbing ? 12 : 9)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .offset(x: max(0, min(w - (scrubbing ? 12 : 9), fillW - (scrubbing ? 6 : 4.5))))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if !scrubbing {
                            scrubbing = true
                            core.isActivelyDraggingSeek = true
                        }
                        let f = max(0, min(1, Double(g.location.x / w)))
                        scrubValue = f * duration
                    }
                    .onEnded { _ in
                        let target = scrubValue
                        scrubbing = false
                        commitSeek(target)
                        core.finishSeekingDrag()
                    }
            )
        }
        .frame(height: 20)
    }

    // MARK: - Integrated Bottom Precision Optical Hairline Timeline (TSA-163)

    private func bottomPrecisionTimeline(dockWidth: CGFloat) -> some View {
        let inset: CGFloat = 28
        let span = max(40, dockWidth - inset * 2)
        let active = bottomEdgeHover || scrubbing || core.resolved == .seeking
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(inkPrimary.opacity(active ? 0.14 : (hasTrack ? 0.06 : 0)))
                .frame(width: span, height: active ? 3.5 : 1.5)
            if hasTrack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [adaptiveTint.opacity(active ? 0.85 : 0.45), inkPrimary.opacity(active ? 0.90 : 0.55)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(2, span * progressFraction), height: active ? 3.5 : 1.5)
            }
        }
        .frame(width: span, height: 10, alignment: .bottom)
        .padding(.bottom, 2.5)
        .contentShape(Rectangle())
        .onHover { inside in
            bottomEdgeHover = inside
            if inside && hasTrack {
                withAnimation(MeltMotion.soft(reduceMotion)) {
                    core.enterSeeking(autoCollapseAfter: 3.2)
                }
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard hasTrack else { return }
                    if !scrubbing {
                        scrubbing = true
                        core.isActivelyDraggingSeek = true
                        core.enterSeeking()
                    }
                    let f = max(0, min(1, Double(g.location.x / span)))
                    scrubValue = f * duration
                }
                .onEnded { _ in
                    guard scrubbing else { return }
                    let target = scrubValue
                    scrubbing = false
                    commitSeek(target)
                    core.finishSeekingDrag()
                }
        )
        .animation(.easeOut(duration: 0.18), value: active)
    }

    // MARK: - RIGHT: Utility Cluster (Lyrics · Queue Studio · Sleep/Mini · Volume · Immersive)

    private var rightUtilityCluster: some View {
        HStack(spacing: 4) {
            DockIconButton(
                symbol: "quote.bubble",
                size: 14.5,
                weight: .medium,
                accent: adaptiveTint,
                label: tr("歌词专注", "Lyrics Focus")
            ) {
                core.reportImmersiveTransition()
                onLyrics()
            }

            DockIconButton(
                symbol: "list.bullet",
                size: 14.5,
                weight: .semibold,
                active: showQueuePopover,
                accent: adaptiveTint,
                label: tr("队列工作室", "Queue Studio")
            ) {
                showQueuePopover.toggle()
            }
            .popover(isPresented: $showQueuePopover, arrowEdge: .top) {
                queueStudioPopover
                    .presentationBackground(.clear)
            }

            Menu {
                Section(tr("定时停止播放", "Sleep Timer")) {
                    Button(tr("15 分钟", "15 minutes")) { sleepTimer.start(minutes: 15, player: player) }
                    Button(tr("30 分钟", "30 minutes")) { sleepTimer.start(minutes: 30, player: player) }
                    Button(tr("60 分钟", "60 minutes")) { sleepTimer.start(minutes: 60, player: player) }
                    Button(tr("播完当前歌曲后停止", "After current track")) { sleepTimer.startEndOfTrack() }
                    if sleepTimer.isActive {
                        Button(tr("取消定时（剩余 \(sleepTimer.label)）", "Cancel Timer (\(sleepTimer.label))")) {
                            sleepTimer.cancel()
                        }
                    }
                }
                Divider()
                Button(miniPlayer.isOpen ? tr("关闭迷你播放器 (⌘⇧M)", "Close Mini Player (⌘⇧M)") : tr("打开迷你播放器 (⌘⇧M)", "Open Mini Player (⌘⇧M)")) {
                    miniPlayer.toggle(player: player)
                }
                if online.active {
                    Button(online.showSource ? tr("收起平台播放页", "Hide platform player") : tr("展开平台播放页", "Show platform player")) {
                        online.showSource.toggle()
                    }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: sleepTimer.isActive ? "moon.zzz.fill" : "pip")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(sleepTimer.isActive || miniPlayer.isOpen ? adaptiveTint : inkSecondary)
                        .frame(width: 32, height: 38)
                    if sleepTimer.isActive {
                        Circle().fill(adaptiveTint).frame(width: 5, height: 5).offset(x: -5, y: 8)
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(tr("睡眠定时与迷你播放器", "Sleep Timer & Mini Player"))

            DockIconButton(
                symbol: volumeSymbol,
                size: 15,
                weight: .semibold,
                active: showVolumePopover,
                accent: adaptiveTint,
                label: tr("音量与输出设备", "Volume & Output")
            ) {
                showVolumePopover.toggle()
            }
            .background(
                VolumeWheelSensor { delta in
                    let current = isOnline ? online.volume : player.volume
                    setVolume(max(0, min(1, current + delta * 0.006)))
                }
            )
            .popover(isPresented: $showVolumePopover, arrowEdge: .top) {
                volumePopover
                    .presentationBackground(.clear)
            }

            DockIconButton(
                symbol: "arrow.up.left.and.arrow.down.right",
                size: 13.5,
                weight: .semibold,
                accent: adaptiveTint,
                label: tr("沉浸展厅（⌘⇧F）", "Immersive Stage (⌘⇧F)")
            ) {
                core.reportImmersiveTransition()
                onImmersive()
            }
        }
    }

    // MARK: - Popovers (Volume + Output Device, Queue Studio)

    private var volumePopover: some View {
        let vol = isOnline ? online.volume : player.volume
        let deviceName = MeltAudioDeviceReader.defaultOutputDeviceName()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hifispeaker.fill").font(.system(size: 10.5)).foregroundStyle(inkSecondary)
                Text(deviceName).font(MeltFont.micro).foregroundStyle(inkSecondary).lineLimit(1)
            }
            HStack(spacing: 10) {
                Button {
                    setVolume(vol > 0.01 ? 0 : 0.75)
                } label: {
                    Image(systemName: volumeSymbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(inkPrimary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                QuietSlider(
                    value: Binding(get: { vol }, set: { setVolume($0) }),
                    range: 0...1,
                    accent: adaptiveTint
                )
                .frame(width: 140)

                Text("\(Int((vol * 100).rounded()))%")
                    .font(MeltFont.number(11.5))
                    .foregroundStyle(inkSecondary)
                    .frame(width: 36, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .meltGlass(.floating, radius: MeltRadius.cardLarge)
    }

    private var queueStudioPopover: some View {
        let colors = meltColors(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("队列工作室", "Queue Studio"))
                    .font(MeltFont.cardTitle)
                    .foregroundStyle(colors.textPrimary)
                Spacer()
                Text(isOnline ? "\(online.queue.count)" : "\(player.queue.count)")
                    .font(MeltFont.number(11))
                    .foregroundStyle(colors.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            // Drag verb: clearing the queue is deliberate, a stray click must
            // not trigger it. Slide the glass thumb to the end to confirm.
            if !isOnline && player.queue.count > 1 {
                MeltGlassSlideToConfirm(title: tr("滑动清空非播放项", "Slide to clear"),
                                        doneTitle: tr("已清空", "Cleared"),
                                        width: 190, height: 28,
                                        tint: colors.accent) {
                    // Safe clear keeping currently playing index intact
                    for i in stride(from: player.queue.count - 1, through: 0, by: -1) where i != player.state.index || player.current == nil {
                        player.remove(at: i)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 2)
            }

            if isOnline {
                if online.queue.isEmpty {
                    Text(tr("队列为空", "Queue is empty"))
                        .font(MeltFont.caption)
                        .foregroundStyle(colors.textTertiary)
                        .padding(16)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(online.queue.enumerated()), id: \.offset) { idx, item in
                                let active = idx == online.index
                                Button {
                                    online.select(idx, local: player)
                                } label: {
                                    HStack(spacing: 10) {
                                        OnlineArtwork(song: item).frame(width: 32, height: 32)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(MeltFont.control)
                                                .foregroundStyle(active ? adaptiveTint : colors.textPrimary)
                                                .lineLimit(1)
                                            Text(item.artist)
                                                .font(MeltFont.micro)
                                                .foregroundStyle(colors.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 4)
                                        if active {
                                            Image(systemName: "waveform")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundStyle(adaptiveTint)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous).fill(active ? colors.selected : .clear))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 8)
                    }
                    .frame(maxHeight: 280)
                }
            } else {
                if player.queue.isEmpty {
                    Text(tr("尚未加入歌曲", "Nothing in Up Next"))
                        .font(MeltFont.caption)
                        .foregroundStyle(colors.textTertiary)
                        .padding(16)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(player.queue.enumerated()), id: \.offset) { idx, item in
                                let active = idx == player.state.index && player.current != nil
                                HStack(spacing: 8) {
                                    Button {
                                        player.play(at: idx)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Artwork(track: item).frame(width: 32, height: 32)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(item.title)
                                                    .font(MeltFont.control)
                                                    .foregroundStyle(active ? adaptiveTint : colors.textPrimary)
                                                    .lineLimit(1)
                                                Text(item.artist)
                                                    .font(MeltFont.micro)
                                                    .foregroundStyle(colors.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 4)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if !active {
                                        Button {
                                            moveLocalQueueItem(from: idx, delta: -1)
                                        } label: {
                                            Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold)).foregroundStyle(colors.textTertiary)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(idx == 0)

                                        Button {
                                            moveLocalQueueItem(from: idx, delta: 1)
                                        } label: {
                                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(colors.textTertiary)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(idx >= player.queue.count - 1)

                                        Button {
                                            player.remove(at: idx)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(colors.textTertiary)
                                                .frame(width: 18, height: 18)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous).fill(active ? colors.selected : .clear))
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 8)
                    }
                    .frame(maxHeight: 280)
                }
            }
        }
        .frame(width: 312)
        .meltGlass(.floating, radius: MeltRadius.menu)
    }

    private func moveLocalQueueItem(from idx: Int, delta: Int) {
        let dest = idx + delta
        guard player.queue.indices.contains(idx), player.queue.indices.contains(dest) else { return }
        if player.current != nil && (idx == player.state.index || dest == player.state.index) { return }
        let moved = player.queue.remove(at: idx)
        player.queue.insert(moved, at: dest)
        player.state.ids = player.queue.map(\.id)
    }

    // MARK: - Helpers

    private var volumeSymbol: String {
        let v = isOnline ? online.volume : player.volume
        switch v {
        case ..<0.01: return "speaker.slash.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default:      return "speaker.wave.3.fill"
        }
    }

    private func setVolume(_ newValue: Double) {
        let clamped = max(0, min(1, newValue))
        if isOnline { online.setVolume(clamped) }
        else { player.volume = clamped }
        core.reportVolume(clamped)
    }

    private func commitSeek(_ target: Double) {
        if isOnline { online.seek(target) }
        else { player.seek(target) }
    }

    private func syncExternalState() {
        let loadStr: String?
        if player.importing {
            loadStr = tr("正在导入音乐…", "Importing music…")
        } else if isOnline && online.loading {
            loadStr = online.message ?? tr("正在连接…", "Connecting…")
        } else {
            loadStr = nil
        }
        let statusStr: String? = (!isLoading && isOnline) ? online.message : nil
        core.syncExternal(loading: loadStr, status: statusStr)
    }
}

// MARK: - Direct-on-Glass Optical Dock Controls

private struct DockIconButton: View {
    let symbol: String
    var size: CGFloat = 15
    var weight: Font.Weight = .semibold
    var active: Bool = false
    var disabled: Bool = false
    var accent: Color
    let label: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false

    var body: some View {
        let dark = scheme == .dark
        let restInk = dark ? Color.white.opacity(0.76) : Color.black.opacity(0.68)
        let hoverInk = dark ? Color.white : Color.black.opacity(0.92)
        Button(action: action) {
            ZStack(alignment: .bottom) {
                Image(systemName: symbol)
                    .font(.system(size: size, weight: weight))
                    .foregroundStyle(active ? accent : (hovering ? hoverInk : restInk))
                    .scaleEffect(!reduce && hovering ? 1.07 : 1.0)
                    .shadow(color: .white.opacity(dark && hovering ? 0.28 : 0), radius: 5)
                    .frame(width: 32, height: 38)

                if active {
                    Circle()
                        .fill(accent)
                        .frame(width: 3.5, height: 3.5)
                        .offset(y: -4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.30 : 1.0)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct VolumeWheelSensor: NSViewRepresentable {
    var onScroll: (Double) -> Void

    func makeNSView(context: Context) -> WheelView {
        let v = WheelView()
        v.onScroll = onScroll
        return v
    }

    func updateNSView(_ nsView: WheelView, context: Context) {
        nsView.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: WheelView, coordinator: ()) {
        nsView.stop()
    }

    final class WheelView: NSView {
        var onScroll: ((Double) -> Void)?
        private var monitor: Any?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let w = self.window, event.window === w,
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else {
                    return event
                }
                let dy = Double(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 0.35 : 3.0)
                if abs(dy) > 0.01 {
                    self.onScroll?(dy)
                }
                return nil
            }
        }

        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}

// MARK: - Legacy Compatibility Wrapper

struct QuietTransport<ArtworkContent: View, TrailingAccessory: View>: View {
    let title: String
    let subtitle: String
    let swapID: String
    let accent: Color
    let isPlaying: Bool
    var isLoading: Bool = false
    var isIdle: Bool = false
    var previousDisabled: Bool = false
    var nextDisabled: Bool = false
    var showImportingOrb: Bool = false
    var statusMessage: String? = nil

    @Binding var position: Double
    let duration: Double
    @Binding var volume: Double

    let onPrevious: () -> Void
    let onToggle: () -> Void
    let onNext: () -> Void
    var onSeekEditing: (Bool) -> Void = { _ in }

    @ViewBuilder let artwork: () -> ArtworkContent
    @ViewBuilder let trailingAccessory: () -> TrailingAccessory

    init(
        title: String,
        subtitle: String,
        swapID: String,
        accent: Color,
        isPlaying: Bool,
        isLoading: Bool = false,
        isIdle: Bool = false,
        previousDisabled: Bool = false,
        nextDisabled: Bool = false,
        showImportingOrb: Bool = false,
        statusMessage: String? = nil,
        position: Binding<Double>,
        duration: Double,
        volume: Binding<Double>,
        onPrevious: @escaping () -> Void,
        onToggle: @escaping () -> Void,
        onNext: @escaping () -> Void,
        onSeekEditing: @escaping (Bool) -> Void = { _ in },
        @ViewBuilder artwork: @escaping () -> ArtworkContent,
        @ViewBuilder trailingAccessory: @escaping () -> TrailingAccessory = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.swapID = swapID
        self.accent = accent
        self.isPlaying = isPlaying
        self.isLoading = isLoading
        self.isIdle = isIdle
        self.previousDisabled = previousDisabled
        self.nextDisabled = nextDisabled
        self.showImportingOrb = showImportingOrb
        self.statusMessage = statusMessage
        self._position = position
        self.duration = duration
        self._volume = volume
        self.onPrevious = onPrevious
        self.onToggle = onToggle
        self.onNext = onNext
        self.onSeekEditing = onSeekEditing
        self.artwork = artwork
        self.trailingAccessory = trailingAccessory
    }

    var body: some View {
        HStack(spacing: QSpace.m) {
            artwork().frame(width: 40, height: 40)
            Text(title).font(QFont.bodyMedium).lineLimit(1)
            Spacer()
            trailingAccessory()
        }
    }
}
