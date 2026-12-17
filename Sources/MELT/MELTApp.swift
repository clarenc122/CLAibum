import SwiftUI
import AppKit
#if !MELT_PORTABLE
import SwiftData
#endif

final class MELTSingleInstanceDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "CLAibum", withExtension: "icns")
            ?? Bundle.main.url(forResource: "BrandIcon", withExtension: "png"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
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
    static let minimumContentSize = NSSize(width: 960, height: 640)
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
    @StateObject private var sweep = SweepController()
    @AppStorage("spectraEnabled") private var spectraEnabled = true
    @AppStorage("customAccentEnabled") private var customAccentEnabled = false
    @AppStorage("customAccentR") private var customAccentR = 0.36
    @AppStorage("customAccentG") private var customAccentG = 0.68
    @AppStorage("customAccentB") private var customAccentB = 0.98
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appearance") private var appearance = "system"
    @ObservedObject private var online = OnlinePlayback.shared
    @ObservedObject private var aura = MeltAuraCoordinator.shared
    @ObservedObject private var ignition = MeltIgnitionRunner.shared
    @State private var voice = VoiceInput()
    @AppStorage("hiddenProviders") private var hiddenProviders = ""
    @Environment(\.openSettings) private var openSettings
    var available: [Track] { tracks.filter { !hiddenProviders.split(separator: ",").contains(Substring($0.source)) } }
    func loadDemo() {
        do {
            try DemoLibrary.install(context: context)
            #if MELT_PORTABLE
            tracks = context.tracks
            #endif
        } catch { player.error = error.localizedDescription }
    }
    private var activeAmbientColors: AlbumAmbientColors { aura.displayed }

    private func syncAura() {
        if online.active, let song = online.current {
            aura.update(forRemoteURL: online.artworkURL(for: song.id), key: song.id)
        } else {
            aura.update(forLocal: player.current)
        }
    }

    init(player: Player) {
        self.player = player
        MeltOpticalDefaults.migrate()
    }

    private var preferredStageScheme: ColorScheme? {
        appearance == "system" ? nil : colorScheme
    }

    var body: some View {
        CrystalWebHostRoot(
            player: player,
            online: online,
            accounts: MusicAccounts.shared,
            voice: voice,
            tracks: available,
            onImportMusic: { player.importFiles(context: context) },
            onRescanLocal: {
                let added = await player.rescanLocalFolders(context: context)
                #if MELT_PORTABLE
                tracks = context.tracks
                #endif
                return added
            },
            onLoadDemo: { loadDemo() },
            onSetAppearance: { dark in
                UserDefaults.standard.set(dark ? "dark" : "light", forKey: "appearance")
            }
        )
        .environment(\.colorScheme, colorScheme)
        .preferredColorScheme(preferredStageScheme)
        .modifier(GlassSweep(controller: sweep))
        .frame(minWidth: WindowSizePolicy.minimumContentSize.width,
               minHeight: WindowSizePolicy.minimumContentSize.height)
        .background(MainWindowSizeProbe())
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
        if ProcessInfo.processInfo.environment["MELT_PLAY_FIRST"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                #if MELT_PORTABLE
                if let first = tracks.first { player.play(first, in: tracks) }
                #endif
            }
        }
        player.saveLibrary = { try context.save() }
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

func time(_ seconds: Double) -> String { let s = seconds.isFinite ? Int(max(0, min(seconds, 359999))) : 0; return String(format: "%d:%02d", s / 60, s % 60) }

extension Notification.Name {
    static let meltOpenQuickSwitch = Notification.Name("melt.quickSwitch.open")
    static let meltLoadDemo = Notification.Name("melt.library.loadDemo")
    static let meltImportMusic = Notification.Name("melt.library.importMusic")
    static let meltServiceLoggedIn = Notification.Name("melt.service.loggedIn")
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
