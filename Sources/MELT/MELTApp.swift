import SwiftUI
import AppKit
#if !MELT_PORTABLE
import SwiftData
#endif

final class MELTSingleInstanceDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "com.melt.music"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }
        guard let existing = others.first else { return }
        existing.activate(options: [.activateAllWindows])
        NSApplication.shared.terminate(nil)
    }
}

/// A single source of truth for the macOS content-area geometry. The WebUI
/// receives this same content box through its viewport, so AppKit constraints
/// and the responsive layout engine can never disagree about the minimum.
enum WindowSizePolicy {
    static let minimumContentSize = NSSize(width: 960, height: 700)
    static let preferredContentSize = NSSize(width: 1440, height: 900)
}

/// SwiftUI does not expose the hosting NSWindow synchronously. Attaching this
/// zero-cost probe lets us set the real contentMinSize once the scene exists,
/// without replacing the system title bar, full-screen or tiling behaviour.
private struct MainWindowSizeProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { configure(nsView.window) }
    }

    private func configure(_ window: NSWindow?) {
        guard let window, window.styleMask.contains(.resizable) else { return }
        let minimum = WindowSizePolicy.minimumContentSize
        if window.contentMinSize != minimum {
            window.contentMinSize = minimum
        }
    }
}

#if !PLAYBACK_VERIFICATION
@main
#endif
struct MELTApp: App {
    @NSApplicationDelegateAdaptor(MELTSingleInstanceDelegate.self) private var singleInstance
    @State private var player = Player()
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("language") private var language = "zh-Hans"
    let container: ModelContainer
    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--effects-preview"), index + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[index + 1]
            let ok = MainActor.assumeIsolated { EffectsPreview.run(path: path) }
            exit(ok ? 0 : 1)
        }
        if UserDefaults.standard.string(forKey: "appearanceSystemMigratedV2") != "1" {
            UserDefaults.standard.set("system", forKey: "appearance")
            UserDefaults.standard.set("1", forKey: "appearanceSystemMigratedV2")
        }
        do { container = try ModelContainer(for: Track.self) }
        catch { fatalError(tr("MELT 无法打开资料库：\(error.localizedDescription)", "MELT couldn't open the library: \(error.localizedDescription)")) }
    }
    var body: some Scene {
        WindowGroup("CLAibum") { RootView(player: player).environment(\.locale, Locale(identifier: language)).preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil) }.modelContainer(container)
            .defaultSize(width: WindowSizePolicy.preferredContentSize.width,
                         height: WindowSizePolicy.preferredContentSize.height)
            .windowResizability(.contentMinSize)
            .windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(after: .newItem) { Button("导入音乐…") { player.importFiles(context: container.mainContext) }.keyboardShortcut("o") }
                CommandGroup(after: .sidebar) {
                    Button(tr("快速搜索", "Quick Switch")) { NotificationCenter.default.post(name: .meltOpenQuickSwitch, object: nil) }
                        .keyboardShortcut("k", modifiers: .command)
                    Button(tr("迷你播放器", "Mini Player")) { MeltMiniPlayerController.shared.toggle(player: player) }
                        .keyboardShortcut("m", modifiers: [.command, .shift])
                    Button(tr("沉浸模式", "Immersive mode")) { NotificationCenter.default.post(name: .meltToggleImmersive, object: nil) }
                        .keyboardShortcut("f", modifiers: [.command, .shift])
                }
                CommandMenu(tr("播放", "Playback")) {
                    Button(tr("播放 / 暂停", "Play / Pause")) { CrystalDesktopCenter.shared.playPause() }.keyboardShortcut(.space, modifiers: .command)
                    Button(tr("下一首", "Next Track")) { CrystalDesktopCenter.shared.next() }.keyboardShortcut(.rightArrow, modifiers: .command)
                    Button(tr("上一首", "Previous Track")) { CrystalDesktopCenter.shared.previous() }.keyboardShortcut(.leftArrow, modifiers: .command)
                    Divider()
                    Button(tr("调大音量", "Volume Up")) { CrystalDesktopCenter.shared.adjustVolume(delta: 0.08) }.keyboardShortcut(.upArrow, modifiers: .command)
                    Button(tr("调小音量", "Volume Down")) { CrystalDesktopCenter.shared.adjustVolume(delta: -0.08) }.keyboardShortcut(.downArrow, modifiers: .command)
                    Button(tr("静音 / 取消静音", "Mute / Unmute")) { CrystalDesktopCenter.shared.toggleMute() }.keyboardShortcut(.downArrow, modifiers: [.command, .option])
                }
            }
        Settings { SettingsView(player: player, importMusic: { player.importFiles(context: container.mainContext) }).environment(\.locale, Locale(identifier: language)).preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil).frame(width: 840, height: 640) }.modelContainer(container)
    }
}
struct RootView: View {
    @Bindable var player: Player
    @Environment(\.modelContext) private var context
    #if MELT_PORTABLE
    @State private var tracks: [Track] = []
    #else
    @Query(sort: \Track.added, order: .reverse) private var tracks: [Track]
    #endif
    @State private var section = ProcessInfo.processInfo.environment["MELT_SECTION"]
        ?? (UserDefaults.standard.bool(forKey: "restoreLastSection")
            ? (UserDefaults.standard.string(forKey: "lastSection") ?? "主页")
            : "主页")
    @StateObject private var sweep = SweepController()
    @AppStorage("sweepEnabled") private var sweepEnabled = true
    @AppStorage("spectraEnabled") private var spectraEnabled = true
    @AppStorage("customAccentEnabled") private var customAccentEnabled = false
    @AppStorage("customAccentR") private var customAccentR = 0.36
    @AppStorage("customAccentG") private var customAccentG = 0.68
    @AppStorage("customAccentB") private var customAccentB = 0.98
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appearance") private var appearance = "system"
    @ObservedObject private var online = OnlinePlayback.shared
    @ObservedObject private var aura = MeltAuraCoordinator.shared
    @State private var search = ""
    @State private var showQuickSwitch = false
    @State private var immersive = ProcessInfo.processInfo.environment["MELT_IMMERSIVE"] == "1" || ProcessInfo.processInfo.environment["MELT_IMMERSIVE_LAYOUT"] != nil
    @ObservedObject private var ignition = MeltIgnitionRunner.shared
    @State private var voice = VoiceInput()
    @AppStorage("hiddenProviders") private var hiddenProviders = ""
    @Environment(\.openSettings) private var openSettings
    var available: [Track] { tracks.filter { !hiddenProviders.split(separator: ",").contains(Substring($0.source)) } }
    var visible: [Track] { available.filter { search.isEmpty || "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(search) } }
    var albums: [Track] {
        var seen = Set<String>()
        return available.filter { seen.insert($0.album == "未命名专辑" ? $0.id : "\($0.artist)\u{0}\($0.album)").inserted }
    }
    func loadDemo() {
        do {
            try DemoLibrary.install(context: context)
            #if MELT_PORTABLE
            tracks = context.tracks
            #endif
            section = "主页"
        } catch { player.error = error.localizedDescription }
    }
    private func go(to value: String) {
        guard value != section else { return }
        // Direct route: building the next page while cross-fading a full-window
        // snapshot was the source of the four-button hitch.
        section = value
        UserDefaults.standard.set(value, forKey: "lastSection")
    }
    private var activeAmbientColors: AlbumAmbientColors { aura.displayed }

    private func syncAura() {
        if online.active, let song = online.current {
            aura.update(forRemoteURL: online.artwork[song.id], key: song.id)
        } else {
            aura.update(forLocal: player.current)
        }
    }
    /// The vinyl space is a black room in both themes, so the whole window —
    /// sidebar text included — renders dark there instead of light-on-black.
    init(player: Player) {
        self.player = player
        MeltOpticalDefaults.migrate()
    }

    private var stageScheme: ColorScheme { section == "黑胶" ? .dark : colorScheme }
    private var preferredStageScheme: ColorScheme? {
        if section == "黑胶" { return .dark }
        return appearance == "system" ? nil : colorScheme
    }

    var body: some View {
        CrystalWebHostRoot(
            player: player,
            online: online,
            accounts: MusicAccounts.shared,
            voice: voice,
            tracks: available,
            onImportMusic: { player.importFiles(context: context) },
            onLoadDemo: { loadDemo() },
            onSetAppearance: { dark in
                UserDefaults.standard.set(dark ? "dark" : "light", forKey: "appearance")
            }
        )
        .environment(\.colorScheme, stageScheme)
        .preferredColorScheme(preferredStageScheme)
        .modifier(GlassSweep(controller: sweep))
        .frame(minWidth: WindowSizePolicy.minimumContentSize.width,
               minHeight: WindowSizePolicy.minimumContentSize.height)
        .background(MainWindowSizeProbe())

            .onReceive(NotificationCenter.default.publisher(for: .meltToggleImmersive)) { _ in
                immersive.toggle()
            }
            .onReceive(NotificationCenter.default.publisher(for: .meltOpenQuickSwitch)) { _ in
                showQuickSwitch = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .meltLoadDemo)) { _ in
                loadDemo()
            }
            .onReceive(NotificationCenter.default.publisher(for: .meltImportMusic)) { _ in
                player.importFiles(context: context)
            }

            // MELT IGNITION sits on top of everything, including the immersive
            // stage: the library is already built and playing underneath, so the
            // film never gates startup and the handoff is a real dissolve, not a
            // page swap.
            .overlay {
                if let token = ignition.token {
                    IgnitionOverlay(token: token,
                                    timeline: ignition.timeline,
                                    accent: activeAmbientColors,
                                    onFinish: { ignition.finish(token) })
                        .transition(.opacity)
                        .zIndex(80)
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    MeltIgnitionRunner.shared.beginIfNeeded()
                }
            }
            .onChange(of: player.playing) { _, playing in if playing { online.stopForLocal() } }
            .modifier(RootPlaybackObservers(
                player: player,
                online: online,
                spectraEnabled: spectraEnabled,
                customAccentEnabled: customAccentEnabled,
                customAccentR: customAccentR,
                customAccentG: customAccentG,
                customAccentB: customAccentB,
                syncAura: syncAura
            ))
            .onAppear {
                CrystalDesktopCenter.shared.attach(player: player)
                handleLaunchHooks()
            }
            #if MELT_PORTABLE
            .onAppear { tracks = context.tracks; if let message = context.recoveryMessage { player.error = message; context.recoveryMessage = nil } }
            .onChange(of: player.importing) { _, _ in tracks = context.tracks }
            #endif
            .alert("CRYSTAL", isPresented: Binding(get: { player.error != nil }, set: { if !$0 { player.error = nil } })) { Button("好") { player.error = nil } } message: { Text(player.error ?? "") }
    }

    private func handleLaunchHooks() {
        syncAura()
        MeltSpectraAnalyzer.shared.prepare(localTrack: player.current, isOnline: online.active, enabled: spectraEnabled)
        player.canAdvanceDirectly = { MeltSleepTimer.shared.mode != .endOfTrack }
        MeltSleepTimer.shared.endPolicyChanged = { [weak player] in player?.updateEndPolicy() }
        player.shouldStopOnAutomaticTrackEnd = {
            let stop = (MeltSleepTimer.shared.mode == .endOfTrack)
            if stop { MeltSleepTimer.shared.notifyTrackEnded(player: player) }
            return stop
        }
        if ProcessInfo.processInfo.environment["MELT_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NSApp.activate(ignoringOtherApps: true)
                if ProcessInfo.processInfo.environment["MELT_SETTINGS_SIZE"] != nil {
                    MeltDebugSettingsWindow.show(player: player) { player.importFiles(context: context) }
                    return
                }
                openSettings()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    let existing = NSApp.windows.contains { $0.isVisible && $0.title != "CRYSTAL" }
                    if !existing {
                        MeltDebugSettingsWindow.show(player: player) { player.importFiles(context: context) }
                    }
                }
            }
        }
        if let layout = ProcessInfo.processInfo.environment["MELT_IMMERSIVE_LAYOUT"] {
            UserDefaults.standard.set(layout, forKey: "immersiveLayout")
        }
        if ProcessInfo.processInfo.environment["MELT_IMMERSIVE"] == "1" || ProcessInfo.processInfo.environment["MELT_IMMERSIVE_LAYOUT"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { immersive = true }
        }
        if ProcessInfo.processInfo.environment["MELT_PLAY_FIRST"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                #if MELT_PORTABLE
                if let first = tracks.first { player.play(first, in: tracks) }
                #endif
            }
        }
        player.saveLibrary = { try context.save() }
        // Refresh only an account the user has actually connected. An empty
        // placeholder must never make MELT read another app's database by
        // itself: the import starts from 音乐服务, not from the launch.
        if let account = MusicAccounts.shared.current("qq"),
           account.nickname != nil || !account.songs.isEmpty {
            QQMusicLocal.importInto(accountID: account.id)
        }
    }
}

private struct RootPlaybackObservers: ViewModifier {
    @Bindable var player: Player
    @ObservedObject var online: OnlinePlayback
    let spectraEnabled: Bool
    let customAccentEnabled: Bool
    let customAccentR: Double
    let customAccentG: Double
    let customAccentB: Double
    let syncAura: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: player.current?.id) { _, _ in
                syncAura()
                MeltSpectraAnalyzer.shared.prepare(localTrack: player.current, isOnline: online.active, enabled: spectraEnabled)
                if let t = player.current {
                    MeltHistoryStore.shared.record(trackID: t.id, title: t.title, artist: t.artist, album: t.album, source: t.source)
                }
            }
            .onChange(of: online.current?.id) { _, _ in
                syncAura()
                MeltSpectraAnalyzer.shared.prepare(localTrack: player.current, isOnline: online.active, enabled: spectraEnabled)
                if online.active, let s = online.current {
                    MeltHistoryStore.shared.record(trackID: s.id, title: s.title, artist: s.artist, album: s.album, source: "online")
                }
            }
            .onChange(of: online.active) { _, _ in
                syncAura()
                MeltSpectraAnalyzer.shared.prepare(localTrack: player.current, isOnline: online.active, enabled: spectraEnabled)
            }
            .onChange(of: customAccentEnabled) { _, _ in syncAura() }
            .onChange(of: customAccentR) { _, _ in syncAura() }
            .onChange(of: customAccentG) { _, _ in syncAura() }
            .onChange(of: customAccentB) { _, _ in syncAura() }
            .onChange(of: spectraEnabled) { _, enabled in
                MeltSpectraAnalyzer.shared.prepare(localTrack: player.current, isOnline: online.active, enabled: enabled)
            }
            .task(id: "\(player.playing)-\(online.active)-\(spectraEnabled)-\(player.current?.id ?? "")") {
                while !Task.isCancelled && player.playing && !online.active && spectraEnabled {
                    MeltSpectraAnalyzer.shared.sample(at: player.progress, playing: true, enabled: true)
                    try? await Task.sleep(for: .milliseconds(75))
                }
                MeltSpectraAnalyzer.shared.sample(at: player.progress, playing: false, enabled: spectraEnabled)
            }
    }
}
struct LibraryView: View {
    enum SmartCollection: String, CaseIterable, Identifiable {
        case all, albums, artists, recentAdded, recentPlayed, favorites
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return tr("全部", "All")
            case .albums: return tr("专辑", "Albums")
            case .artists: return tr("艺术家", "Artists")
            case .recentAdded: return tr("最近添加", "Recently Added")
            case .recentPlayed: return tr("最近播放", "Recently Played")
            case .favorites: return tr("收藏", "Favorites")
            }
        }
    }

    enum SortOrder: String, CaseIterable, Identifiable {
        case added, title, artist, duration
        var id: String { rawValue }
        var title: String {
            switch self {
            case .added: return tr("最近添加", "Date Added")
            case .title: return tr("标题", "Title")
            case .artist: return tr("艺术家", "Artist")
            case .duration: return tr("时长", "Duration")
            }
        }
    }

    enum ViewMode: String, CaseIterable, Identifiable {
        case list, grid, flow
        var id: String { rawValue }
        var title: String {
            switch self {
            case .list: return tr("列表", "List")
            case .grid: return tr("网格", "Grid")
            case .flow: return tr("Cover Flow", "Cover Flow")
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    let tracks: [Track]
    let player: Player
    @Binding var search: String
    let home: Bool

    @State private var collection: SmartCollection = .all
    @State private var sortOrder: SortOrder = .added
    @State private var viewMode: ViewMode = .list
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var albumDetail: Track?
    @ObservedObject private var history = MeltHistoryStore.shared

    private var filtered: [Track] {
        let searched = tracks.filter {
            search.isEmpty || "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(search)
        }
        switch collection {
        case .all, .albums, .artists:
            return searched
        case .recentAdded:
            return searched.sorted { $0.added > $1.added }
        case .recentPlayed:
            var rank: [String: Int] = [:]
            for (idx, entry) in history.entries.enumerated() where rank[entry.trackID] == nil {
                rank[entry.trackID] = idx
            }
            if rank.isEmpty {
                return searched.filter { $0.lastPlayed != nil }.sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
            }
            return searched.filter { rank[$0.id] != nil || $0.lastPlayed != nil }
                .sorted { (rank[$0.id] ?? Int.max) < (rank[$1.id] ?? Int.max) }
        case .favorites:
            return searched.filter(\.favorite)
        }
    }

    private var shown: [Track] {
        let base = filtered
        if collection == .recentPlayed || collection == .recentAdded { return base }
        switch sortOrder {
        case .added: return base.sorted { $0.added > $1.added }
        case .title: return base.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist: return base.sorted { $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending }
        case .duration: return base.sorted { $0.duration > $1.duration }
        }
    }

    private var albumGroups: [(key: String, lead: Track, tracks: [Track])] {
        var map: [String: [Track]] = [:]
        var keys: [String] = []
        for t in shown {
            let k = t.album == "未命名专辑" ? t.id : "\(t.artist)\u{0}\(t.album)"
            if map[k] == nil { keys.append(k) }
            map[k, default: []].append(t)
        }
        return keys.compactMap { k in
            guard let group = map[k], let lead = group.first else { return nil }
            return (k, lead, group)
        }
    }

    private var artistGroups: [(artist: String, tracks: [Track])] {
        var map: [String: [Track]] = [:]
        for t in shown {
            let a = t.artist.isEmpty ? tr("未知艺术家", "Unknown Artist") : t.artist
            map[a, default: []].append(t)
        }
        return map.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            toolbarRow
            collectionRow
            if selecting { batchRow }
            if home {
                Text("最近添加").font(.system(size: 30, weight: .bold)).tracking(-0.6).padding(.horizontal, 26)
            }
            contentArea
        }
        .padding(.top, 2)
        .overlay {
            if let lead = albumDetail {
                let targetTracks = tracks.filter { $0.artist == lead.artist && $0.album == lead.album }
                AlbumDetailOverlay(
                    target: .local(albumTrack: lead, tracks: targetTracks.isEmpty ? [lead] : targetTracks),
                    player: player,
                    onClose: { albumDetail = nil }
                )
            }
        }
    }

    private var toolbarRow: some View {
        let colors = meltColors(scheme)
        return HStack(spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                TextField("搜索歌曲、艺术家或专辑", text: $search).textFieldStyle(.plain).font(.system(size: 13))
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.tertiary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(.primary.opacity(0.06)))
            .overlay(Capsule().strokeBorder(.primary.opacity(0.06), lineWidth: 0.8))
            .frame(maxWidth: 280)

            Spacer(minLength: 8)

            Menu {
                ForEach(SortOrder.allCases) { s in
                    Button {
                        sortOrder = s
                    } label: {
                        if sortOrder == s { Label(s.title, systemImage: "checkmark") } else { Text(s.title) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 10, weight: .semibold))
                    Text(sortOrder.title).font(MeltFont.control)
                }
                .foregroundStyle(colors.textSecondary)
                .padding(.horizontal, 11).frame(height: 30)
                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
            }
            .menuStyle(.borderlessButton).fixedSize()

            Button {
                withAnimation(MeltMotion.bouncy) {
                    selecting.toggle()
                    if !selecting { selectedIDs.removeAll() }
                }
            } label: {
                Text(selecting ? tr("完成", "Done") : tr("选择", "Select"))
                    .font(MeltFont.control)
                    .foregroundStyle(selecting ? colors.accent : colors.textSecondary)
                    .padding(.horizontal, 11).frame(height: 30)
                    .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
            }
            .buttonStyle(MeltBouncyButtonStyle())

            MeltSegmented(options: ViewMode.allCases.map { ($0, $0.title) }, selection: $viewMode, compact: true)
        }
        .padding(.horizontal, 26)
    }

    private var collectionRow: some View {
        let colors = meltColors(scheme)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SmartCollection.allCases, id: \.rawValue) { item in
                    let active = collection == item
                    Button {
                        withAnimation(MeltMotion.bouncy) { collection = item }
                    } label: {
                        Text(item.title)
                            .font(MeltFont.control)
                            .foregroundStyle(active ? colors.textPrimary : colors.textSecondary)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(Capsule().fill(active ? colors.selected : colors.surfaceSunken))
                            .overlay(Capsule().strokeBorder(active ? colors.glassRimTop : colors.separator, lineWidth: 0.7))
                    }
                    .buttonStyle(MeltBouncyButtonStyle())
                }
            }
            .padding(.horizontal, 26)
        }
    }

    private var batchRow: some View {
        let colors = meltColors(scheme)
        return HStack(spacing: 10) {
            Text(tr("已选 \(selectedIDs.count) 首", "\(selectedIDs.count) selected"))
                .font(MeltFont.control)
                .foregroundStyle(colors.textSecondary)
            Spacer(minLength: 0)
            Button(tr("批量收藏", "Favorite")) {
                for t in tracks where selectedIDs.contains(t.id) { t.favorite = true }
                do { try context.save() } catch { player.error = error.localizedDescription }
            }
            .font(MeltFont.control)
            .padding(.horizontal, 11).frame(height: 28)
            .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
            .buttonStyle(MeltBouncyButtonStyle())
            .disabled(selectedIDs.isEmpty)

            Button(tr("批量加入队列", "Enqueue")) {
                for t in shown where selectedIDs.contains(t.id) { player.enqueue(t) }
                selectedIDs.removeAll()
                selecting = false
            }
            .font(MeltFont.control)
            .padding(.horizontal, 11).frame(height: 28)
            .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
            .buttonStyle(MeltBouncyButtonStyle())
            .disabled(selectedIDs.isEmpty)
        }
        .padding(.horizontal, 26)
    }

    @ViewBuilder
    private var contentArea: some View {
        let colors = meltColors(scheme)
        if shown.isEmpty {
            ContentUnavailableView(tr("没有匹配的曲目", "No Matching Tracks"), systemImage: "music.note", description: Text(tr("尝试切换筛选条件或搜索关键词。", "Try another filter or search query.")))
        } else if viewMode == .flow {
            CoverFlow(
                tracks: albumGroups.map(\.lead),
                player: player,
                libraryTracks: shown,
                onInspectAlbum: { albumDetail = $0 }
            )
        } else if viewMode == .grid {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 156, maximum: 196), spacing: 18)], spacing: 20) {
                    ForEach(albumGroups, id: \.key) { group in
                        Button {
                            player.play(group.lead, in: group.tracks)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Artwork(track: group.lead)
                                    .aspectRatio(1, contentMode: .fit)
                                Text(group.lead.album)
                                    .font(MeltFont.bodyMedium)
                                    .foregroundStyle(colors.textPrimary)
                                    .lineLimit(1)
                                Text("\(group.lead.artist) · \(group.tracks.count)")
                                    .font(MeltFont.caption)
                                    .foregroundStyle(colors.textTertiary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                        .contextMenu {
                            Button(tr("查看专辑详情", "Inspect Album")) { albumDetail = group.lead }
                            Button(tr("全部加入队列", "Enqueue Album")) {
                                for t in group.tracks { player.enqueue(t) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 26).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        } else if collection == .albums {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(albumGroups, id: \.key) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 12) {
                                Artwork(track: group.lead).frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.lead.album).font(MeltFont.cardTitle).foregroundStyle(colors.textPrimary)
                                    Text("\(group.lead.artist) · \(group.tracks.count) " + tr("首", "tracks")).font(MeltFont.caption).foregroundStyle(colors.textSecondary)
                                }
                                Spacer()
                                Button(tr("播放", "Play")) { player.play(group.lead, in: group.tracks) }
                                    .font(MeltFont.control)
                                    .padding(.horizontal, 12).frame(height: 28)
                                    .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                                    .buttonStyle(MeltBouncyButtonStyle())
                            }
                            .padding(.horizontal, 6)
                            ForEach(group.tracks) { track in
                                LibraryRow(track: track, tracks: group.tracks, player: player, selecting: selecting, selected: selectedIDs.contains(track.id)) {
                                    toggleSelection(track.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        } else if collection == .artists {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(artistGroups, id: \.artist) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(group.artist).font(MeltFont.sectionTitle).foregroundStyle(colors.textPrimary)
                                Spacer()
                                Text("\(group.tracks.count) " + tr("首", "tracks")).font(MeltFont.caption).foregroundStyle(colors.textTertiary)
                            }
                            .padding(.horizontal, 6)
                            ForEach(group.tracks) { track in
                                LibraryRow(track: track, tracks: group.tracks, player: player, selecting: selecting, selected: selectedIDs.contains(track.id)) {
                                    toggleSelection(track.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(shown) { track in
                        LibraryRow(track: track, tracks: shown, player: player, selecting: selecting, selected: selectedIDs.contains(track.id)) {
                            toggleSelection(track.id)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        }
    }

    private func toggleSelection(_ id: String) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) }
        else { selectedIDs.insert(id) }
    }
}

private struct LibraryRow: View {
    @Environment(\.modelContext) private var context
    let track: Track
    let tracks: [Track]
    let player: Player
    var selecting: Bool = false
    var selected: Bool = false
    var onToggleSelect: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            if selecting {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            }
            Artwork(track: track).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text("\(track.artist) · \(track.album)").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(time(track.duration)).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.secondary.opacity(0.8))
            Button {
                track.favorite.toggle()
                do { try context.save() } catch { player.error = error.localizedDescription }
            } label: {
                Image(systemName: track.favorite ? "heart.fill" : "heart").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.quietGhost(size: 30))
            .opacity(track.favorite || hovering ? 1 : 0.55)
            .accessibilityLabel("收藏")

            Button { player.play(track, in: tracks) } label: {
                Image(systemName: "play.fill").font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.quietGhost(size: 30))
            .opacity(hovering ? 1 : 0.7)
            .accessibilityLabel(tr("播放 \(track.title)", "Play \(track.title)"))
        }
        .padding(.horizontal, 12).frame(height: 62)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.primary.opacity(selected ? 0.10 : (hovering ? 0.05 : 0)))
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .onTapGesture(count: 2) {
            if selecting { onToggleSelect() } else { player.play(track, in: tracks) }
        }
        .onTapGesture {
            if selecting { onToggleSelect() }
        }
        .contextMenu {
            Button("加入队列") { player.enqueue(track) }
            Button("在 Finder 中显示") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: track.path)]) }
        }
    }
}
func time(_ seconds: Double) -> String { let s = seconds.isFinite ? Int(max(0, min(seconds, 359999))) : 0; return String(format: "%d:%02d", s / 60, s % 60) }
struct Transport: View {
    @Bindable var player: Player
    var onImmersive: () -> Void = {}
    var onLyrics: () -> Void = {}

    var body: some View {
        PanoramicDock(
            player: player,
            onImmersive: onImmersive,
            onLyrics: onLyrics
        )
    }
}

@MainActor
enum MeltDebugSettingsWindow {
    static var window: NSWindow?
    static func show(player: Player, importMusic: @escaping () -> Void) {
        if let w = window {
            w.makeKeyAndOrderFront(nil)
            return
        }
        let language = UserDefaults.standard.string(forKey: "language") ?? "zh-Hans"
        var size = NSSize(width: 840, height: 640)
        if let raw = ProcessInfo.processInfo.environment["MELT_SETTINGS_SIZE"] {
            let parts = raw.split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = NSSize(width: parts[0], height: parts[1]) }
        }
        let root = SettingsView(player: player, importMusic: importMusic)
            .environment(\.locale, Locale(identifier: language))
            .frame(width: size.width, height: size.height)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
                         styleMask: [.titled, .closable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "Settings"
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: root)
        w.center()
        window = w
        w.makeKeyAndOrderFront(nil)
    }
}
