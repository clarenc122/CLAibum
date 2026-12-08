import SwiftUI

extension Notification.Name {
    static let meltDiscoverRandomAlbum = Notification.Name("melt.discover.randomAlbum")
    static let meltOpenQuickSwitch = Notification.Name("melt.quickswitch.open")
    static let meltLoadDemo = Notification.Name("melt.demo.load")
    static let meltImportMusic = Notification.Name("melt.music.import")
}

struct ListeningHome: View {
    let player: Player
    let albums: [Track]
    let tracks: [Track]
    @ObservedObject private var accounts = MusicAccounts.shared
    @ObservedObject private var online = OnlinePlayback.shared
    @AppStorage("homeMusicSource") private var source = ""
    @Environment(\.colorScheme) private var scheme
    @State private var albumDetail: AlbumFocusTarget? = nil

    var account: MusicAccount? { accounts.accounts.first { $0.id.uuidString == source } }
    private var colors: MeltColors { meltColors(scheme) }

    private var itemCount: Int {
        if let account {
            let list = online.active && !online.queue.isEmpty ? online.queue : account.songs
            return list.count
        }
        return albums.count
    }

    var body: some View {
        ZStack {
            VStack(spacing: 6) {
                homeToolbar
                Group {
                    if let account {
                        OnlineCoverFlow(
                            account: account,
                            local: player,
                            onInspectAlbum: { song in
                                albumDetail = .online(song: song, account: account)
                            }
                        )
                        .id(account.id)
                    } else if !albums.isEmpty {
                        CoverFlow(
                            tracks: albums,
                            player: player,
                            libraryTracks: tracks,
                            onInspectAlbum: { head in
                                let albumTracks = tracks.filter {
                                    $0.artist == head.artist && $0.album == head.album && (head.album != "未命名专辑" || $0.id == head.id)
                                }
                                albumDetail = .local(albumTrack: head, tracks: albumTracks.isEmpty ? [head] : albumTracks)
                            }
                        )
                    } else {
                        // First run, on a machine that has never seen this app:
                        // give a way in instead of a bare system placeholder.
                        emptyHome
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let detail = albumDetail {
                AlbumDetailOverlay(target: detail, player: player) {
                    albumDetail = nil
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(20)
            }
        }
        .animation(MeltMotion.morph, value: albumDetail?.id)
        .onAppear {
            if source.isEmpty {
                source = accounts.current("qq").flatMap { $0.songs.isEmpty ? nil : $0.id.uuidString } ?? "local"
            }
        }
    }

    /// Empty library, i.e. the first screen a new downloader sees.
    private var emptyHome: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(colors.accent.opacity(0.12))
                    .frame(width: 92, height: 92)
                    .blur(radius: 18)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 76, height: 76)
                    .overlay(Circle().strokeBorder(colors.separator.opacity(0.6), lineWidth: 0.8))
                Image(systemName: "music.note")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(colors.textSecondary)
            }

            VStack(spacing: 6) {
                Text(tr("把音乐带进 MELT", "Bring your music in"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(colors.textPrimary)
                Text(tr("先听四首合成演示，或在音乐服务里登录你自己的账号。",
                       "Try four synthesized demo tracks, or sign in to your own account under Music Services."))
                    .font(MeltFont.caption)
                    .foregroundStyle(colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button {
                    NotificationCenter.default.post(name: .meltLoadDemo, object: nil)
                } label: {
                    Text(tr("体验演示专辑", "Try the demo album"))
                        .font(MeltFont.control)
                        .foregroundStyle(colors.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                }
                .buttonStyle(MeltBouncyButtonStyle())

                Button {
                    NotificationCenter.default.post(name: .meltImportMusic, object: nil)
                } label: {
                    Text(tr("选择音乐文件…", "Choose files…"))
                        .font(MeltFont.control)
                        .foregroundStyle(colors.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var homeToolbar: some View {
        HStack(spacing: 10) {
            Menu {
                Button(tr("本地音乐", "Local music")) { source = "local" }
                ForEach(accounts.accounts.filter { $0.providerID == "qq" && !$0.songs.isEmpty }) { acc in
                    Button(tr("QQ 音乐", "QQ Music") + " · " + (acc.nickname ?? tr(acc.label))) {
                        source = acc.id.uuidString
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(account != nil ? colors.success : colors.accent)
                        .frame(width: 6, height: 6)
                    Text(account.map { tr("QQ 音乐", "QQ Music") + " · " + ($0.nickname ?? tr($0.label)) } ?? tr("本地音乐", "Local music"))
                        .font(MeltFont.control)
                        .foregroundStyle(colors.textPrimary)
                        .fixedSize()
                    if itemCount > 0 {
                        Text("\(itemCount)")
                            .font(MeltFont.number(10.5))
                            .foregroundStyle(colors.textTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(colors.surfaceSunken))
                    }
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(colors.textTertiary)
                }
                .padding(.horizontal, 14)
                .frame(height: 36)
                .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
            }
            .buttonStyle(MeltBouncyButtonStyle())
            .fixedSize()

            Spacer(minLength: 8)

            // Uniform 36pt Liquid Glass button group (layout.md: Icons for actions)
            MeltGlassButtonGroup(height: 36) {
                Button {
                    NotificationCenter.default.post(name: .meltDiscoverRandomAlbum, object: nil)
                } label: {
                    Image(systemName: "dice")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(colors.textPrimary)
                        .frame(width: 30, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MeltBouncyButtonStyle())
                .disabled(itemCount < 2)
                .help(tr("随机探索专辑（不打断当前播放）", "Discover random album (keeps current playback)"))
                .accessibilityLabel(tr("随机探索专辑", "Discover random album"))

                Divider().frame(height: 16).opacity(0.35)

                Button {
                    NotificationCenter.default.post(name: .meltOpenQuickSwitch, object: nil)
                } label: {
                    Image(systemName: "command")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(colors.textPrimary)
                        .frame(width: 30, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MeltBouncyButtonStyle())
                .help(tr("快速切换与搜索（⌘K）", "Quick Switch (⌘K)"))
                .accessibilityLabel(tr("快速切换", "Quick Switch"))
            }
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - MELT HOME: Online Cover Flow (TSA-150..155)

struct OnlineCoverFlow: View {
    @AppStorage("albumGlow") private var albumGlow = true
    @AppStorage("swipePlayback") private var swipePlayback = false
    @AppStorage("spaceCoverScale") private var spaceScale = 1.0
    @AppStorage("spaceCoverSpacing") private var spaceSpacing = 0.62
    @AppStorage("spaceCoverAngle") private var spaceAngle = 52.0
    @AppStorage("spaceReflection") private var spaceReflection = 0.18
    @AppStorage("spaceInertia") private var spaceInertia = 1.0

    let account: MusicAccount
    let local: Player
    var onInspectAlbum: (AccountSong) -> Void = { _ in }

    @ObservedObject private var online = OnlinePlayback.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var selection = 0
    @State private var drag = 0.0
    @State private var centerHover = false

    private var colors: MeltColors { meltColors(scheme) }
    var songs: [AccountSong] { online.active && !online.queue.isEmpty ? online.queue : account.songs }
    var playable: Bool { MusicProviderRegistry.shared.canPlay(account.providerID) }

    var body: some View {
        GeometryReader { geometry in
            let baseSide = min(335.0, min(geometry.size.width * 0.37, geometry.size.height * 0.56))
            let size = baseSide * min(1.25, max(0.80, spaceScale))
            let spacing = max(1, size * min(0.82, max(0.50, spaceSpacing)))
            let visibleRadius: Double = geometry.size.width < 920 ? 2.1 : 3.2

            VStack(spacing: 14) {
                Spacer(minLength: 0)

                ZStack {
                    ForEach(Array(songs.enumerated()).filter { abs(Double($0.offset - selection) + drag / spacing) <= visibleRadius }, id: \.element.id) { index, song in
                        let distance = Double(index - selection) + drag / spacing
                        let isCenter = index == selection && abs(drag) < 12
                        let isPlayingThis = online.active && online.current?.id == song.id && online.playing
                        OnlineCoverItem(
                            song: song,
                            size: size,
                            distance: distance,
                            spacing: spacing,
                            maxAngle: spaceAngle,
                            reflectionOpacity: spaceReflection,
                            reduce: reduce,
                            isCenter: isCenter,
                            isHovered: isCenter && centerHover,
                            isPlaying: isPlayingThis
                        )
                        .onHover { inside in
                            if index == selection { centerHover = inside }
                        }
                        .onTapGesture(count: 2) {
                            choose(index)
                            onInspectAlbum(song)
                        }
                        .onTapGesture(count: 1) {
                            if index == selection {
                                guard playable else {
                                    onInspectAlbum(song)
                                    return
                                }
                                if online.active && online.current?.id == song.id { online.toggle() }
                                else { online.play(song, account: account, local: local) }
                            } else {
                                choose(index)
                            }
                        }
                        .accessibilityLabel(tr("播放 \(song.title)", "Play \(song.title)"))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: size * 1.22)
                .contentShape(Rectangle())
                .background(CoverFlowScrollInput(changed: { drag = bounded(drag + $0, spacing) }, ended: { settle(drag, spacing) }))
                .gesture(
                    DragGesture()
                        .onChanged { drag = bounded($0.translation.width, spacing) }
                        .onEnded { value in
                            let projected = value.translation.width + (value.predictedEndTranslation.width - value.translation.width) * min(1.5, max(0.6, spaceInertia))
                            settle(projected, spacing)
                        }
                )

                if songs.indices.contains(selection) {
                    editorialPlaque(song: songs[selection])
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .clipped()
        }
        .onKeyPress(.leftArrow) { choose(selection - 1); return .handled }
        .onKeyPress(.rightArrow) { choose(selection + 1); return .handled }
        .onReceive(NotificationCenter.default.publisher(for: .meltDiscoverRandomAlbum)) { _ in
            guard songs.count > 1 else { return }
            let target = Int.random(in: 0..<songs.count)
            withAnimation(reduce ? nil : .spring(response: 0.68, dampingFraction: 0.80)) {
                selection = target
                drag = 0
            }
        }
        .onChange(of: online.current?.id) { _, id in
            if let index = songs.firstIndex(where: { $0.id == id }) {
                withAnimation(reduce ? nil : .spring(duration: 0.45)) { selection = index; drag = 0 }
            }
            warmAndProjectAura()
        }
        .onChange(of: selection) { _, _ in warmAndProjectAura() }
        .onAppear {
            ArtworkLoader.shared.preload(account)
            if let index = songs.firstIndex(where: { $0.id == online.current?.id }) { selection = index }
            warmAndProjectAura()
        }
    }

    private func editorialPlaque(song: AccountSong) -> some View {
        let isCurrent = online.active && online.current?.id == song.id
        return VStack(spacing: 10) {
            VStack(spacing: 3) {
                Text(song.title)
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.45)
                    .foregroundStyle(colors.textPrimary)
                    .lineLimit(1)
                Text([song.artist, song.album].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .font(MeltFont.body)
                    .foregroundStyle(colors.textSecondary)
                    .lineLimit(1)
            }

            HStack(spacing: 10) {
                Button {
                    if isCurrent { online.toggle() }
                    else { online.play(song, account: account, local: local) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: playable ? (isCurrent && online.playing ? "pause.fill" : "play.fill") : "speaker.slash")
                            .font(.system(size: 11, weight: .semibold))
                        Text(playable
                             ? (isCurrent && online.loading ? tr("连接中…", "Connecting…") : (isCurrent && online.playing ? tr("正在播放", "Playing") : tr("播放此曲", "Play Track")))
                             : tr("不可播放", "Unavailable"))
                            .font(MeltFont.control)
                            .fixedSize()
                    }
                    .foregroundStyle(colors.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(height: 32)
                    .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                }
                .buttonStyle(MeltBouncyButtonStyle())
                .disabled(!playable)

                Button {
                    onInspectAlbum(song)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11, weight: .medium))
                        Text(tr("详情", "Details"))
                            .font(MeltFont.caption)
                    }
                    .foregroundStyle(colors.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                }
                .buttonStyle(MeltBouncyButtonStyle())

                Text("\(selection + 1) / \(songs.count)")
                    .font(MeltFont.number(11))
                    .foregroundStyle(colors.textTertiary)
                    .padding(.leading, 4)
            }
        }
    }

    private func warmAndProjectAura() {
        let range = max(0, selection - 2)...min(songs.count - 1, selection + 2)
        guard range.lowerBound <= range.upperBound else { return }
        let urls = range.compactMap { online.artwork[songs[$0].id] }
        ArtworkStore.shared.prefetch(urls, maxPixel: 480)
        if albumGlow, songs.indices.contains(selection) {
            let active = songs[selection]
            MeltAuraCoordinator.shared.update(forRemoteURL: online.artwork[active.id], key: active.id)
        }
    }

    private func bounded(_ value: Double, _ spacing: Double) -> Double {
        min(Double(selection) * spacing, max(-Double(max(0, songs.count - 1 - selection)) * spacing, value))
    }

    private func settle(_ value: Double, _ spacing: Double) {
        choose(selection - Int((bounded(value, spacing) / spacing).rounded()))
    }

    private func choose(_ index: Int) {
        let target = min(max(0, index), max(0, songs.count - 1))
        withAnimation(reduce ? nil : .spring(duration: 0.44, bounce: 0.10)) { selection = target; drag = 0 }
        guard songs.indices.contains(target) else { return }
        if swipePlayback && playable && (online.current?.id != songs[target].id || !online.active) {
            online.play(songs[target], account: account, local: local)
        }
    }
}

// MARK: - Shared Online Artwork & Compatibility Wrapper

struct OnlineArtwork: View {
    let song: AccountSong
    @ObservedObject private var online = OnlinePlayback.shared

    private func radius(_ width: CGFloat) -> CGFloat { max(10, min(22, width * 0.065)) }

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: radius(geo.size.width), style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Color(red: 0.20, green: 0.19, blue: 0.24),
                                                   Color(red: 0.11, green: 0.10, blue: 0.14)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                RemoteArtwork(url: online.artwork[song.id], maxPixel: 560) {
                    VStack(spacing: 10) {
                        Image(systemName: "music.note").font(.system(size: geo.size.width * 0.18))
                        Text(song.album).font(.system(size: max(11, geo.size.width * 0.055), design: .serif))
                            .lineLimit(2).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.55)).padding(20)
                }
                .scaledToFill()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.7))
        }.aspectRatio(1, contentMode: .fit)
    }
}

struct OnlineTransport: View {
    let local: Player
    var onImmersive: () -> Void = {}

    var body: some View {
        PanoramicDock(player: local, onImmersive: onImmersive, onLyrics: onImmersive)
    }
}

struct OnlineCoverItem: View {
    let song: AccountSong
    let size: Double
    let distance: Double
    let spacing: Double
    var maxAngle: Double = 52.0
    var reflectionOpacity: Double = 0.18
    let reduce: Bool
    var isCenter: Bool = false
    var isHovered: Bool = false
    var isPlaying: Bool = false

    var body: some View {
        let absDist = abs(distance)
        let focus = max(0, 1 - absDist * 0.42)
        let hoverBoost = isHovered ? 1.022 : 1.0
        let scale = max(0.64, 1.0 - absDist * 0.16) * hoverBoost
        let angle = reduce ? 0.0 : max(-maxAngle, min(maxAngle, -distance * maxAngle))
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                OnlineArtwork(song: song)
                    .frame(width: size, height: size)
                    // TSA-084 — optical artwork edge: a hairline the artwork
                    // catches, not a glass frame. 0.6pt, weight only at the top.
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.16 + focus * 0.10),
                                                        .white.opacity(0.02),
                                                        .black.opacity(0.10)],
                                               startPoint: .top, endPoint: .bottom),
                                lineWidth: 0.6)
                            .allowsHitTesting(false)
                    )
                    // TSA-081/083 — the virtual ground plane. A tight ellipse
                    // that only exists while the cover has presence: it reads as
                    // contact, never as a black pool.
                    .background(alignment: .bottom) {
                        Ellipse()
                            .fill(Color.black.opacity(0.30 + 0.30 * focus))
                            .frame(width: size * (0.52 + 0.20 * focus), height: size * 0.055)
                            .blur(radius: 8 + 4 * (1 - focus))
                            .offset(y: size * 0.032)
                            .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(0.18 + focus * 0.18), radius: 14 + focus * 14, y: 10 + focus * 8)

                if isCenter && (isHovered || isPlaying) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(.black.opacity(0.55)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 0.8))
                        .padding(12)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            if reflectionOpacity > 0.01 {
                OnlineArtwork(song: song)
                    .frame(width: size, height: size)
                    .scaleEffect(y: -1)
                    .frame(height: size * 0.18, alignment: .top)
                    .clipped()
                    .blur(radius: 6 + absDist * 2.5)
                    .opacity(reflectionOpacity * focus + 0.02)
                    .mask(LinearGradient(stops: [
                        .init(color: .black.opacity(0.82), location: 0),
                        .init(color: .black.opacity(0.18), location: 0.52),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom))
            }
        }
        .saturation(0.78 + focus * 0.22)
        .scaleEffect(scale)
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.65)
        .offset(x: distance * spacing)
        .zIndex(10 - absDist)
        .opacity(absDist > 2.5 ? 0.28 : (0.72 + focus * 0.28))
        .animation(.easeOut(duration: 0.18), value: isHovered)
    }
}
