import AppKit
import SwiftUI
import AVFoundation
import WebKit
import os

// All samples are silence. Use an isolated command-line app identity, temporary files and
// HTML strings in WebKit. No platform account, remote audio or MusicKit entitlement needed.
@MainActor @main struct PlaybackVerify {
    struct Failure: Error { let reason: String }

    static func expect(_ pass: Bool, _ name: String) throws {
        guard pass else { throw Failure(reason: name) }
        print("PASS: \(name)")
    }

    static func wait(_ name: String, seconds: Double = 6, until: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while !until() {
            guard ContinuousClock.now < deadline else { throw Failure(reason: "Timed out: " + name) }
            try await Task.sleep(for: .milliseconds(15))
        }
    }

    static func silence(_ url: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1)!
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        buffer.floatChannelData![0].initialize(repeating: 0, count: Int(frames))
        var output = format.settings
        output[AVLinearPCMIsNonInterleaved] = false
        try AVAudioFile(forWriting: url, settings: output).write(from: buffer)
    }

    static func main() async {
        _ = NSApplication.shared
        do {
            let cues = LyricsEngine.parseLRC("[offset:100]\n[00:01.00][00:05.00]<00:01.00>一<00:01.60>起<00:02.00>\n[00:08.5]One more line")
            try expect(cues.count == 3 && cues[0].text == "一起" && abs(cues[0].words[1].time - 1.5) < 0.001, "enhanced LRC word timing and offset")
            try expect(abs(cues[1].words[1].time - 5.5) < 0.001 && cues[2].words.isEmpty, "repeated verse timestamps and ordinary LRC")
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let a = root.appendingPathComponent("A.wav")
            let b = root.appendingPathComponent("B.wav")
            try silence(a, seconds: 0.85)
            try silence(b, seconds: 1.25)
            let player = Player()
            player.volume = 0
            player.crossfadeSeconds = 0
            let tracks = [a,b].map { Track(path: $0.path, title: $0.lastPathComponent,
                artist: "Test", album: "Test", duration: $0 == a ? 0.85 : 1.25, artwork: nil) }
            let keys = CrystalDesktopCenter(player: player)
            player.play(tracks[0], in: tracks)
            keys.pause()
            keys.next()
            keys.play()
            keys.play()
            try await wait("local media next") { player.state.index == 1 && player.playing && player.progress > 0.1 }
            keys.previous()
            try await wait("local media previous") { player.state.index == 0 && player.playing && player.progress > 0.1 }
            keys.playPause()
            try expect(!player.playing, "local media keys advance, play and pause")
            let start = ContinuousClock.now
            player.play(tracks[0], in: [tracks[0], tracks[0], tracks[1]])
            try await wait("local second A") { player.state.index == 1 }
            try expect(start.duration(to: .now) >= .milliseconds(810), "local A reaches the end before duplicate A")
            try await wait("local B") { player.state.index == 2 && player.playing }
            try expect(player.current === tracks[1] && player.progress < 0.5, "duplicate A advances exactly once to B")
            player.seek(1.05)
            player.pause()
            try await Task.sleep(for: .milliseconds(450))
            try expect(!player.playing && player.state.index == 2, "paused at tail")
            player.resume()
            try await wait("local queue end") { !player.playing && player.progress >= 1.24 }
            try expect(player.current === tracks[1], "last local track stops without wrapping")
            player.play(tracks[0], in: tracks)
            player.shouldStopOnAutomaticTrackEnd = { true }
            try await wait("sleep") { !player.playing && player.progress > 0.8 }
            try await Task.sleep(for: .milliseconds(250))
            try expect(player.state.index == 0 && !player.playing, "local sleep timer prevents preloaded playback")
            player.shouldStopOnAutomaticTrackEnd = nil

            player.play(tracks[0], in: [tracks[0], tracks[0], tracks[1]], position: 1)
            try expect(player.state.index == 1, "direct selection keeps the second occurrence")
            player.seek(0.7)
            player.seek(0.05)
            try await Task.sleep(for: .milliseconds(360))
            try expect(player.state.index == 1 && player.progress < 0.65, "seeking back cancels a pending tail")
            player.pause()

            let items = tracks.map { AccountSong(title: $0.title, url: $0.path, artist: "Test", album: "Test") }
            let apple = AppleMusicSyncManager(localURLs: [a.path: a, b.path: b])
            apple.setVolume(0)
            apple.play(items[0], queue: [items[0],items[0],items[1]], localPlayer: player)
            try await wait("Apple local second A") { apple.index == 1 }
            try await wait("Apple local B") { apple.index == 2 }
            try expect(apple.currentSong == items[1], "Apple local files advance through consecutive short tracks")
            try await wait("Apple local end") { !apple.playing && apple.progress >= 1.24 }
            let appleKeys = CrystalDesktopCenter(player: player, apple: apple)
            appleKeys.previous()
            try await wait("Apple previous after stop") { apple.index == 1 && apple.playing && apple.progress > 0.1 }
            appleKeys.pause()
            appleKeys.next()
            appleKeys.play()
            try await wait("Apple next after pause") { apple.index == 2 && apple.playing && apple.progress > 0.1 }
            appleKeys.playPause()
            try expect(!apple.playing, "Apple local media keys start the selected neighbour and respect Pause")
            apple.stopPlayback()

            try await exerciseUnified(player, apple, tracks, try Data(contentsOf: b).base64EncodedString())
            try await exerciseIsland()
            try await exerciseMusicCommands(player)

            let data = try Data(contentsOf: b).base64EncodedString()
            for provider in ["qq", "netease"] {
                try await exercise(provider, player, data)
            }
            let long = root.appendingPathComponent("recovery.wav")
            try silence(long, seconds: 5)
            try await exerciseImportIsolation()
            try await exerciseSlowHandoff(player, try Data(contentsOf: long).base64EncodedString())
            let sustained = root.appendingPathComponent("handoff.wav")
            try silence(sustained, seconds: 16)
            try await exerciseCompetingAudio(player, try Data(contentsOf: sustained).base64EncodedString())
            for provider in ["qq", "netease"] {
                try await exercisePreload(provider, player, try Data(contentsOf: long).base64EncodedString())
            }
            try await exerciseRecovery(player, try Data(contentsOf: long).base64EncodedString())
            print("Playback integration tests passed")
        } catch {
            print("FAILED: \(error)")
            exit(1)
        }
    }

    static func exerciseUnified(_ player: Player, _ apple: AppleMusicSyncManager, _ tracks: [Track], _ wav: String) async throws {
        let suite = UUID().uuidString
        let storage = UserDefaults(suiteName: suite)!
        defer { storage.removePersistentDomain(forName: suite) }
        let accounts = MusicAccounts.shared
        var requests: [String] = []
        let online = OnlinePlayback { view, req in
            requests.append(req.url?.host ?? "")
            return view.loadHTMLString("""
            <audio id="a" muted></audio><script>
            const e = document.getElementById('a'); e.src='data:audio/wav;base64,\(wav)'; e.muted=true; e.play();
            </script>
            """, baseURL: URL(string:"https://fixture.invalid/player"))
        }
        online.setVolume(0)
        let mix = UnifiedPlaylist(player: player, online: online, apple: apple, accounts: accounts, storage: storage)
        mix.lookupLocal = { id in tracks.first { $0.id == id } }
        let remote = AccountSong(title: "Second", url: tracks[1].path, artist: "", album: "")
        mix.toggle(mix.entry(for: tracks[0]))
        mix.toggle(.init(song: remote, provider: "apple", accountID: accounts.current("apple")!.id))
        mix.move(remote.id, by: -1)
        let saved = UnifiedPlaylist(player: player, online: online, apple: apple, accounts: accounts, storage: storage)
        try expect(saved.entries.map(\.id) == [remote.id, tracks[0].id], "unified playlist persists source and order")
        mix.move(remote.id, by: 1)
        mix.play(tracks[0].id)
        try await wait("local into Apple") { apple.active && apple.playing }
        try expect(mix.position == 1, "cross-source advance reaches the next song")
        apple.skip(-1, localPlayer: player)
        try await wait("Apple to local") { player.playing && !apple.active }
        try expect(mix.position == 0, "cross-source previous returns to local")
        player.pause()
        player.stepUnified = nil
        for (service, url) in [("qq", "https://y.qq.com/n/ryqq_v2/songDetail/4"), ("netease", "https://music.163.com/song?id=5")] {
            let track = AccountSong(title: "T", url: url, artist: "", album: "")
            mix.toggle(.init(song: track, provider: service, accountID: accounts.current(service)!.id))
        }
        mix.move(remote.id, by: 1)
        mix.move(remote.id, by: 1)
        mix.play(tracks[0].id)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        defer { win.close(); online.stopForLocal(); apple.stopPlayback(); player.stepUnified = nil }
        try await wait("local → QQ → NetEase → Apple", seconds: 10) {
            if let view = online.webView, win.contentView !== view { win.contentView = view }
            return apple.active && apple.playing
        }
        try expect(requests == ["y.qq.com", "music.163.com"] && mix.position == 3,
                   "one queue crosses both web providers and the local and Apple engines in order")
    }

    static func exerciseIsland() async throws {
        let laptop = IslandDisplay(key: "built-in", name: "Retina", builtIn: true, systemIsland: false,
            frame: NSRect(x: 0, y: 0, width: 1470, height: 956), visible: NSRect(x: 0, y: 51, width: 1470, height: 872),
            cameraWidth: 179, cameraHeight: 32)
        let external = IslandDisplay(key: "display-A", name: "Studio", builtIn: false, systemIsland: false,
            frame: NSRect(x: -1920, y: 230, width: 1920, height: 1080), visible: NSRect(x: -1920, y: 230, width: 1920, height: 1050),
            cameraWidth: 0, cameraHeight: 0)
        let native = IslandDisplay(key: "native", name: "PROLED", builtIn: true, systemIsland: true,
            frame: laptop.frame, visible: laptop.visible, cameraWidth: 0, cameraHeight: 0)
        let screens = [external, laptop]
        var pref = IslandPreferences()
        try expect(pref.targets(screens) == [laptop], "auto placement uses built-in notch")
        pref.choose(.primary, displays: screens)
        try expect(pref.targets(screens) == [external] && pref.targets([laptop, external]) == [laptop], "main follows primary display order")
        pref.choose(.all, displays: screens)
        try expect(pref.targets(screens) == screens, "multiple screens allowed")
        try expect(pref.targets([native, external]) == [external] &&
                   IslandDisplay.hasSystemIsland(builtIn: true, model: "Mac17,13", name: "") &&
                   !IslandDisplay.hasSystemIsland(builtIn: true, model: "Mac17,3", name: "") &&
                   !IslandDisplay.hasSystemIsland(builtIn: false, model: "Mac17,13", name: ""),
                   "system island is never covered, external monitor remains available")
        pref.toggle(laptop.key, visible: false, displays: screens)
        pref.styles[external.key] = .pill
        let restored = try JSONDecoder().decode(IslandPreferences.self, from: JSONEncoder().encode(pref))
        try expect(restored.mode == .custom && restored.targets([laptop]).isEmpty &&
                   restored.targets([laptop, external]) == [external] && restored.styles[external.key] == .pill,
                   "unplug, restore and reconnect retain manual selection and individual style")
        let oldLayout = Data(#"{"mode":"custom","styles":{"display-A":"pill"},"custom":["display-A"]}"#.utf8)
        let migrated = try JSONDecoder().decode(IslandPreferences.self, from: oldLayout)
        try expect(migrated.targets(screens) == [external] && migrated.styles[external.key] == .pill &&
                   migrated.glass.enabled && migrated.glass.height == 30, "existing display preferences adopt a 30% glass edge")
        let camera = IslandGeometry(screen: laptop, style: .notch)
        let virtual = IslandGeometry(screen: external, style: .notch)
        let floating = IslandGeometry(screen: external, style: .pill)
        try expect(camera.compact.maxY == laptop.frame.maxY && camera.compact.width >= 179 + 84 &&
                   camera.cameraInset == 32 && camera.expanded.height >= camera.cameraInset + 149,
                   "real camera stays between artwork and transport")
        try expect(virtual.compact.maxY == external.frame.maxY && virtual.compact.midX == external.frame.midX &&
                   virtual.expanded.maxY == external.frame.maxY && floating.expanded.maxY < external.visible.maxY,
                   "external notch uses screen coordinates, pill clears menu bar")
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let manager = PlaybackIsland(defaults: store)
        manager.configure(["glassHeight": -30])
        try expect(manager.settings["glassHeight"] as? Int == 15, "clamp shallow glass height")
        manager.configure(["glassHeight": 99])
        try expect(manager.preferences.glass.height == 45, "even the tallest glass keeps most of the player black")
        manager.configure(["glassHeight": 25])
        manager.configure(["glassEnabled": false])
        let savedGlass = PlaybackIsland(defaults: store)
        try expect(!savedGlass.preferences.glass.enabled && savedGlass.preferences.glass.height == 25,
                   "glass height retained when switched off and reopened")
        manager.configure(["glassEnabled": true])
        try expect(manager.preferences.glass.enabled && manager.preferences.glass.height == 25, "toggle restores glass height")
        if let display = manager.displays.first(where: { !$0.systemIsland }) {
            manager.configure(["display": display.key, "style": "pill"])
            manager.configure(["display": display.key, "visible": true])
            let reload = PlaybackIsland(defaults: store)
            try expect(reload.preferences.styles[display.key] == .pill && reload.preferences.mode == .custom &&
                       reload.preferences.targets(reload.displays) == [display], "display preferences survive relaunch")
            manager.reset()
            try expect(manager.preferences == IslandPreferences(), "display reset clears custom choices")
        }
        let state = MenuBarPlayerState()
        state.title = "夜航"
        state.artist = "Aurora"
        state.playing = true
        state.progress = 72
        state.duration = 201
        state.artwork = NSImage(contentsOfFile: "AppIcon.png")
        try await exerciseMiniPlayer(state)
        try await exerciseGlass(camera)
        for (style, layout) in [("camera",camera), ("external",virtual), ("pill",floating)] {
            let island = IslandSurface(geometry: layout)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: layout.expanded.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let host = NSHostingView(rootView: IslandTransport(island: island, state: state, lyrics: LyricsEngine.shared))
            host.sizingOptions = []
            window.contentView = host
            for mode in ["compact", "expanded"] {
                state.progress += 1
                if mode == "expanded" { island.expand() }
                try await Task.sleep(for: .milliseconds(420))
                host.layoutSubtreeIfNeeded()
                guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw Failure(reason: "island bitmap") }
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = bitmap.representation(using: .png, properties: [:])!
                try png.write(to: URL(fileURLWithPath: ".build/playback-check/island-" + style + "-" + mode + ".png"))
                try expect(png.count > 1000 && island.expanded == (mode == "expanded"), "native " + style + " " + mode)
            }
        }
    }

    static func exerciseMiniPlayer(_ state: MenuBarPlayerState) async throws {
        let icon = CrystalDesktopCenter.statusIcon()
        guard let data = icon.tiffRepresentation, let glyph = NSBitmapImageRep(data: data) else {
            throw Failure(reason: "menu bar icon not renderable")
        }
        var pixels = 0
        for y in 0..<glyph.pixelsHigh {
            for x in 0..<glyph.pixelsWide {
                guard let color = glyph.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.5 else { continue }
                guard min(color.redComponent, color.greenComponent, color.blueComponent) > 0.97 else {
                    throw Failure(reason: "menu bar icon should be white")
                }
                pixels += 1
            }
        }
        try expect(pixels > 0 && icon.size.width == 16 && !icon.isTemplate, "small white menu bar glyph")

        let view = MenuBarMiniPlayerView(state: state, lyrics: .shared, soundLab: .shared, controller: .shared)
        let host = NSHostingView(rootView: view.preferredColorScheme(.dark))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(180))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw Failure(reason: "mini player bitmap") }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = bitmap.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: ".build/playback-check/menu-player.png"))
        try expect(png.count > 1000 && host.bounds.width == 318, "dark mini player with activity indicator")

        let activity = NSHostingView(rootView: PlaybackActivityBars(state: state))
        window.contentView = activity
        window.setContentSize(NSSize(width: 16, height: 16))
        func snapshot() async throws -> Data {
            try await Task.sleep(for: .milliseconds(160))
            activity.layoutSubtreeIfNeeded()
            guard let frame = activity.bitmapImageRepForCachingDisplay(in: activity.bounds) else { throw Failure(reason: "activity bitmap") }
            activity.cacheDisplay(in: activity.bounds, to: frame)
            return frame.representation(using: .png, properties: [:])!
        }
        let first = try await snapshot()
        state.progress += 0.23
        let second = try await snapshot()
        state.playing = false
        let paused = try await snapshot()
        state.progress += 0.5
        let stillPaused = try await snapshot()
        state.playing = true
        state.volume = 0
        let muted = try await snapshot()
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        try expect((reduced || first != second) && paused == stillPaused && muted == paused,
                   "activity bars move with playback and rest on pause or mute")
        state.volume = 0.74
    }

    static func exerciseGlass(_ layout: IslandGeometry) async throws {
        for (enabled, height, reduced) in [(true, 15, false), (true, 30, false), (true, 45, false),
                                           (false, 30, false), (true, 30, true)] {
            let glass = IslandGlass(enabled: enabled, height: height)
            let shape = IslandSilhouette(attached: true, open: true)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: layout.expanded.size),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let host = NSHostingView(rootView: NotchBackdrop(shape: shape, glass: glass,
                opaqueHeight: layout.compact.height, reduceTransparency: reduced).clipShape(shape))
            host.sizingOptions = []
            window.contentView = host
            try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw Failure(reason: "glass snapshot") }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            func sample(_ x: Double, _ y: Double) throws -> NSColor {
                guard let c = bitmap.colorAt(x: Int(x * Double(bitmap.pixelsWide)), y: Int(y * Double(bitmap.pixelsHigh)))?.usingColorSpace(.sRGB) else {
                    throw Failure(reason: "missing glass pixel")
                }
                return c
            }
            let camera = try sample(0.5, 0.06)
            let upper = try sample(0.24, 1 - glass.fraction - 0.025)
            let lower = try sample(0.24, 0.96)
            let black = [camera, upper].allSatisfy { $0.alphaComponent > 0.99 && max($0.redComponent, $0.greenComponent, $0.blueComponent) < 0.01 }
            let edge = enabled && !reduced ? lower.alphaComponent < 0.86 : lower.alphaComponent > 0.99
            try expect(black && edge, "opaque camera, glass height \(height)%, enabled \(enabled), reduce transparency \(reduced)")
        }
    }

    static func exerciseMusicCommands(_ player: Player) async throws {
        let commands = OSAllocatedUnfairLock(initialState: [String]())
        let state = OSAllocatedUnfairLock(initialState: #"{"st":"playing","pos":9.7,"dur":10,"id":1}"#)
        let apple = AppleMusicSyncManager { script in
            if script.contains("playerState()") { return state.withLock { Data($0.utf8) } }
            commands.withLock { $0.append(script) }
            return nil
        }
        defer { apple.stopPlayback() }
        let queue = [1, 2, 3].map { AccountSong(title: "Track", url: "melt://apple/musicapp/\($0)", artist: "", album: "") }
        apple.play(queue[0], queue: queue, localPlayer: player)
        try await wait("Music.app playing") { apple.progress > 9 }
        try expect(apple.index == 0 && commands.withLock { $0.first?.contains("once: true") == true },
                   "Music.app plays only the requested song through its tail")
        state.withLock { $0 = #"{"st":"stopped"}"# }
        try await wait("Music.app next") { apple.index == 1 }
        state.withLock { $0 = #"{"st":"playing","pos":9.9,"dur":10,"id":2}"# }
        try await wait("Music.app second tail") { apple.progress > 9 }
        apple.pause()
        state.withLock { $0 = #"{"st":"stopped"}"# }
        try await Task.sleep(for: .milliseconds(520))
        try expect(apple.index == 1 && !apple.playing && commands.withLock { $0.count == 3 && $0.last?.contains("m.pause()") == true },
                   "Music.app pause at the tail prevents an extra skip")
    }

    static func exerciseImportIsolation() async throws {
        let name = "test.library.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = MusicAccounts(defaults: defaults)
        let first = store.current("qq")!
        let second = store.add("qq")
        let song = AccountSong(title: "A", url: "https://y.qq.com/n/ryqq/songDetail/1", artist: "", album: "")
        let list = AccountPlaylist(title: "Test", url: "melt://qq/folder/1")
        store.select(first.id, provider: "qq")
        let ok = store.applyLocalQQ(accountID: second.id, playlists: [list], songsByPlaylist: [list.id: [song]], allSongs: [song])
        try expect(ok && store.current("qq")?.id == first.id && store.current("qq")?.importedSongs.isEmpty == true &&
                   store.accounts.first(where: { $0.id == second.id })?.importedSongs == [song], "QQ import preserves destination and active account")
        let old = store.accounts.first(where: { $0.id == second.id })!
        store.update(second.id, nickname: "Cloud", profileURL: "https://y.qq.com/n/ryqq_v2/profile", avatar: nil, playlists: [], songs: [], counts: [:])
        try expect(!store.applyLocalQQ(accountID: second.id, playlists: [list], songsByPlaylist: [:], allSongs: [song]) &&
                   !store.storePlaylistSongs([song], playlist: list, expected: old), "web identity rejects local and stale imports")
        let id = store.current("netease")!.id
        for uid in [1,2] {
            store.update(id, nickname: "Same name", profileURL: "https://music.163.com/#/user/home?id=\(uid)", avatar: nil, playlists: [list], songs: [], counts: [:])
            if uid == 1 { store.storePlaylistSongs([song], playlist: list, expected: store.current("netease")!) }
        }
        try expect(store.current("netease")!.importedSongs.isEmpty, "same nickname with another UID does not merge")
        var account = store.current("netease")!
        account.playlistSongs = ["obsolete": [song]]
        try expect(account.importedSongs.isEmpty, "orphan playlist cache is excluded")
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.loadHTMLString("""
            <a href="/user/home?id=8">Other</a><a href="/playlist?id=8">Recommendation</a><a href="/song?id=2">Song</a>
            <script>window.fetch = async () => ({json: async () => ({code:200,playlist:[]})});</script>
            """, baseURL: URL(string:"https://music.163.com/"))
        try await wait("profile fixture") { !view.isLoading && view.url != nil }
        let guest = try await view.callAsyncJavaScript(PlaylistImportService.neteaseAccountPlaylistsScript, arguments: [:], in: nil, contentWorld: .page) as? [String: Any]
        try expect(guest?["loggedIn"] as? Bool == false, "a linked user is not the signed-in account")
        _ = try await view.evaluateJavaScript("window.GUser={userId:1,nickname:'Test'};true")
        let profile = try await view.evaluateJavaScript(ServiceBrowserModel.profileScript) as? [String: Any]
        try expect(profile?["uid"] as? String == "1" && (profile?["songs"] as? [Any])?.isEmpty == true &&
                   (profile?["playlists"] as? [Any])?.isEmpty == true, "sign-in ignores unrelated page songs and playlists")
        _ = try await view.evaluateJavaScript("""
            window.fetch = async (url) => ({json: async () => url.includes('song/detail')
              ? {songs:[{id:3,name:'C'},{id:2,name:'B'}]}
              : {playlist:{id:7,tracks:[{id:1,name:'A'}],trackIds:[{id:3},{id:1},{id:2}]}}});true;
            """)
        let page = try await view.callAsyncJavaScript(PlaylistImportService.neteasePlaylistAPIScript, arguments: ["playlistId":"7"], in: nil, contentWorld: .page) as? [String:Any]
        let rows = page?["songs"] as? [[String:String]]
        try expect(rows?.compactMap { $0["title"] } == ["C","A","B"], "partial API results follow original playlist order")
    }

    static func exercisePreload(_ provider: String, _ player: Player, _ wav: String) async throws {
        let account = MusicAccounts.shared.current(provider)!
        let queue = [17,18].map { i in
            AccountSong(title: "Track", url: provider == "qq" ? "https://y.qq.com/n/ryqq/songDetail/\(i)" :
                        "https://music.163.com/song?id=\(i)", artist: "", album: "")
        }
        var loads = 0
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let online = OnlinePlayback { view, request in
            loads += 1
            window.contentView?.addSubview(view)
            return view.loadHTMLString("""
                <audio id="a" muted></audio>
                <button class="mod_btn_green" id="play" onclick="document.querySelector('audio').play()">Play</button>
                <script>
                localStorage.setItem('test-queue','\(loads)');
                setTimeout(() => {
                  const audio = document.querySelector('audio');
                  audio.src='data:audio/wav;base64,\(wav)'; audio.muted=true; audio.play();
                },400);
                </script>
                """, baseURL: request.url)
        }
        defer { online.stopForLocal(); window.close() }
        online.setVolume(0)
        let start = ContinuousClock.now
        online.play(queue[0], account: account, local: player, queue: queue)
        let active = online.webView!
        func waitForAudio(_ view: WKWebView) async throws {
            let limit = ContinuousClock.now + .seconds(5)
            while ContinuousClock.now < limit {
                if (try? await view.evaluateJavaScript("!!document.querySelector('audio') && !a.paused && a.currentTime > 0") as? Bool) == true { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            throw Failure(reason: "\(provider) audio clock did not move")
        }
        try await waitForAudio(active)
        let cold = start.duration(to: .now)
        try await wait("preload \(provider)") { loads == 2 && online.preloadWebView?.isLoading == false }
        try await Task.sleep(for: .milliseconds(650))
        guard let prepared = online.preloadWebView else { throw Failure(reason: "Missing preloaded view") }
        let silent = try await prepared.evaluateJavaScript("a.paused && a.currentTime === 0 && !!a.src") as? Bool
        let value = try await active.evaluateJavaScript("localStorage.getItem('test-queue')") as? String
        try expect(value == "1" && silent == true && online.index == 0, provider + " preload stays silent and leaves current queue untouched")
        let keys = CrystalDesktopCenter(player: player, online: online)
        keys.pause()
        let next = ContinuousClock.now
        keys.next()
        keys.play()
        try expect(online.loading && online.index == 1, provider + " repeated Play during Next does not cancel loading")
        try await waitForAudio(prepared)
        let warm = next.duration(to: .now)
        try await wait("warm \(provider)") { online.index == 1 && online.playing && online.progress > 0 }
        print("TIMING \(provider) simulated 400ms page delay, cold \(cold), warmed \(warm)")
        try expect(online.webView === prepared && loads == 2 && online.current == queue[1], provider + " skip uses the staged view without reloading")
        keys.pause()
        try await Task.sleep(for: .milliseconds(300))
        try expect(!online.playing && online.index == 1, provider + " warmed deck respects pause")
        keys.play()
        keys.play()
        // A seek in the same event-loop turn used to cancel WebKit resume.
        online.seek(4.4)
        try await wait("warmed end \(provider)") { !online.playing && online.progress >= 4.95 }
        try expect(online.index == 1 && loads == 2, provider + " warm final track reaches end once and stops")
        keys.previous()
        keys.play()
        try await wait("previous media key " + provider) { online.index == 0 && online.playing && online.progress > 0 }
        try expect(online.current == queue[0], provider + " Previous after end starts the selected song")
        try await wait("second preload \(provider)") { loads == 4 && online.preloadWebView?.isLoading == false }
        try await Task.sleep(for: .milliseconds(650))
        let staged = online.preloadWebView
        online.seek(4.2)
        online.pause()
        try await Task.sleep(for: .milliseconds(900))
        try expect(online.index == 0 && !online.playing, provider + " pause blocks promotion of prepared song")
        let resume = ContinuousClock.now
        online.toggle()
        try await wait("automatic promotion \(provider)") { online.index == 1 && online.playing }
        try expect(online.webView === staged && loads == 4 && resume.duration(to: .now) >= .milliseconds(680),
                   provider + " natural end promotes the correct neighbour after playing the tail")
    }

    // Each click enqueues a delayed platform action. A second click restarts the song.
    static func exerciseSlowHandoff(_ player: Player, _ wav: String) async throws {
        for mode in ["qq-detail", "qq-player", "netease"] {
            let provider = mode == "netease" ? "netease" : "qq"
            let account = MusicAccounts.shared.current(provider)!
            let tracks = [31,32].map { n in
                AccountSong(title: "Chosen", url: provider == "qq" ? "https://y.qq.com/n/ryqq/songDetail/\(n)" :
                    "https://music.163.com/song?id=\(n)", artist: "", album: "")
            }
            let window = NSWindow(contentRect: NSRect(x:0,y:0,width:960,height:600), styleMask:.borderless, backing:.buffered, defer:false)
            window.isReleasedWhenClosed = false
            var loads = 0
            let online = OnlinePlayback { view, request in
                loads += 1
                if view.superview == nil { window.contentView?.addSubview(view) }
                let base = mode == "qq-player" ? URL(string:"https://y.qq.com/n/ryqq/player") : request.url
                let stale = mode == "qq-player" && loads > 1
                let start = loads == 1 ? "start()" : (stale ? "start(); setTimeout(()=>label.textContent='Chosen',1800)" : "")
                return view.loadHTMLString("""
                  <audio id="song" muted></audio>
                  <a class="player_song__name" id="label" href="/n/ryqq/songDetail/\(loads == 1 ? 31 : 32)">\(stale ? "Previous" : "Chosen")</a>
                  <button id="play" class="mod_btn_green" onclick="enqueue()">播放</button>
                  <div class="songlist__item">Chosen Remix
                    <button title="播放" onclick="enqueue()">播放</button>
                  </div>
                  <script>
                  window.calls=0; window.starts=0;
                  function start(){window.starts++;song.src='data:audio/wav;base64,\(wav)';song.muted=true;song.play()}
                  function enqueue(){window.calls++;setTimeout(start,2700)}
                  \(start)
                  </script>
                  """, baseURL: base)
            }
            defer { online.stopForLocal(); window.close() }
            online.setVolume(0)
            online.play(tracks[0], account: account, local: player, queue: tracks)
            try await wait("handoff first") { online.playing && online.progress > 0 }
            online.skip(1, local: player)
            try await Task.sleep(for: .milliseconds(3700))
            guard let view = online.webView else { throw Failure(reason: "handoff view missing") }
            let counters = try await view.evaluateJavaScript("[window.calls, window.starts]") as? [Int]
            print("HANDOFF \(mode) loads=\(loads) clicks,starts=\(counters ?? [])")
            try expect(counters == [mode == "qq-player" ? 0 : 1, 1] && loads == 2 &&
                       online.index == 1 && online.playing && online.progress > 0,
                       mode + " slow startup and stale title do not reselect or restart")
        }
    }

    static func exerciseCompetingAudio(_ player: Player, _ wav: String) async throws {
        let queue = [81,82].map { n in
            AccountSong(title:"Song \(n)",url:"https://y.qq.com/n/ryqq/songDetail/\(n)",artist:"",album:"")
        }
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:960,height:600),styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        var loads = 0
        let online = OnlinePlayback { view, request in
            loads += 1
            window.contentView?.addSubview(view)
            return view.loadHTMLString("""
                <audio id="mainSong" muted></audio>
                <button class="mod_btn_green" onclick="mainSong.play()">播放</button>
                <script>
                mainSong.src = 'data:audio/wav;base64,\(wav)';
                mainSong.muted = true;
                mainSong.play();
                window.intrusions = 0;
                window.interruptions = 0;
                window.attempts = 0;
                mainSong.addEventListener('pause',()=>window.interruptions++);
                window.compete = () => {
                  const oldSong = new Audio(mainSong.src);
                  oldSong.muted = true;
                  oldSong.onplaying = () => window.intrusions++;
                  oldSong.play().catch(()=>{});
                  window.attempts++;
                };
                </script>
                """, baseURL: request.url)
        }
        defer { online.stopForLocal(); window.close() }
        online.setVolume(0)
        online.play(queue[0], account: MusicAccounts.shared.current("qq")!, local: player, queue: queue)
        try await wait("competing standby") { online.progress > 1.7 && online.preloadWebView?.isLoading == false }
        guard let first = online.webView, let second = online.preloadWebView else { throw Failure(reason: "missing decks") }
        online.skip(1, local: player)
        try await wait("competing audio start") { online.webView === second && online.playing && online.progress > 0 }
        var lastTime = 0.0
        for _ in 0..<10 {
            _ = try? await first.evaluateJavaScript("mainSong.play().catch(()=>{}); true")
            _ = try await second.evaluateJavaScript("window.compete(); true")
            try await Task.sleep(for: .milliseconds(1100))
            let time = try await second.evaluateJavaScript("mainSong.currentTime") as? Double ?? 0
            let retired = try await first.evaluateJavaScript("mainSong.paused") as? Bool
            guard time > lastTime, retired == true, online.index == 1, online.playing,
                  online.webView === second else { throw Failure(reason:"Audio reverted during handoff at \(time)") }
            lastTime = time
        }
        let counts = try await second.evaluateJavaScript("[window.attempts,window.intrusions,window.interruptions]") as? [Int]
        try expect(counts == [10,0,0] && loads == 2 && lastTime > 10,
                   "11s handoff rejects 10 competing sounds, no interruption or rewind")
    }

    static func exerciseRecovery(_ player: Player, _ wav: String) async throws {
        var loads = 0
        let online = OnlinePlayback { view, _ in
            loads += 1
            return view.loadHTMLString("""
            <audio id="a" muted></audio><script>
              const e = document.getElementById('a'); e.src='data:audio/wav;base64,\(wav)'; e.muted=true; e.play();
            </script>
            """, baseURL: URL(string:"https://fixture.invalid/player"))
        }
        let song = AccountSong(title:"Test", url:"https://y.qq.com/n/ryqq_v2/songDetail/4", artist:"Test", album:"")
        online.setVolume(0)
        online.play(song, account: MusicAccounts.shared.current("qq")!, local: player, queue: [song, song])
        defer { online.stopForLocal() }
        let view = online.webView!
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        try await wait("recovery fixture") { online.progress > 1.0 }
        let offset = online.progress
        online.webViewWebContentProcessDidTerminate(view)
        try await wait("resume after process failure") { loads == 2 && online.playing && online.progress > offset }
        let time = try await view.evaluateJavaScript("document.querySelector('audio').currentTime") as? Double ?? 0
        try expect(online.index == 0 && time >= offset, "recovery resumes the same audio at its previous position")
        online.webViewWebContentProcessDidTerminate(view)
        online.pause()
        try await Task.sleep(for: .milliseconds(2400))
        try expect(loads == 2 && !online.playing, "pause cancels reconnect")
    }

    static func exercise(_ provider: String, _ player: Player, _ wav: String) async throws {
        let account = MusicAccounts.shared.current(provider)!
        var loads = 0
        let window = NSWindow(contentRect: NSRect(x:0,y:0,width:960,height:600), styleMask:.borderless, backing:.buffered, defer:false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let online = OnlinePlayback { view, request in
            window.contentView = view
            loads += 1
            let page = """
            <!doctype html><title>Track</title><audio id="song" muted></audio>
            <script>
            const audio = document.getElementById('song');
            audio.src = 'data:audio/wav;base64,\(wav)';
            audio.muted = true;
            audio.play();
            </script>
            """
            let path = provider == "qq" ? "/player" : "/outchain/player"
            return view.loadHTMLString(page, baseURL: URL(string: "https://fixture.invalid" + path))
        }
        let queue = [1,2,3].map { id in
            AccountSong(title: "Track", url: provider == "qq"
                        ? "https://y.qq.com/n/ryqq_v2/songDetail/\(id)"
                        : "https://music.163.com/song?id=\(id)", artist: "Fixture", album: "Test")
        }
        online.setVolume(0)
        defer { online.stopForLocal() }
        online.play(queue[0], account: account, local: player, queue: queue)
        guard let view = online.webView else { throw Failure(reason: "Missing WebKit player") }
        try await wait(provider + " first start") { online.playing && online.duration > 1 }
        let oldToken = try await view.evaluateJavaScript("window.__meltToken") as? String ?? ""
        try expect(!oldToken.isEmpty, provider + " playback token set")
        online.seek(0.9)
        online.pause()
        try await Task.sleep(for: .milliseconds(520))
        try expect(online.index == 0 && !online.playing, provider + " paused near end does not skip")
        online.toggle()
        do {
            try await wait(provider + " second song") { online.index == 1 && online.playing }
        } catch {
            let status = try? await view.evaluateJavaScript("""
            (() => { const e = document.querySelector('audio');
            return [e?.currentTime, e?.duration, e?.paused, e?.ended, e?.readyState, e?.seeking,
                    window.__meltUserPaused, window.__meltAllowPlay, window.__meltPlayingAudio === e]; })()
            """)
            print("Resume diagnostics: index=\(online.index) loading=\(online.loading) progress=\(online.progress) media=\(String(describing: status))")
            throw error
        }
        let secondStart = ContinuousClock.now
        guard let second = online.webView else { throw Failure(reason: "Missing second WebKit player") }
        try expect(second !== view, provider + " cold switch retires the prior page")
        _ = try await second.evaluateJavaScript("""
          for (const token of ['', '\(oldToken)']) {
            window.webkit.messageHandlers.meltMediaEnded.postMessage({token, time:1.25, duration:1.25});
          }
          document.getElementById('song').dispatchEvent(new Event('ended'));
          """)
        try await Task.sleep(for: .milliseconds(370))
        try expect(online.index == 1 && loads == 2, provider + " ignores stale, empty and premature completion events")
        if provider == "qq" {
            _ = try await second.evaluateJavaScript("""
            const title = document.createElement('div'); title.className = 'player_song__name';
            title.textContent = 'Next title'; document.body.appendChild(title); true;
            """)
        }
        try await wait(provider + " third song") { online.index == 2 }
        try expect(secondStart.duration(to: .now) > .milliseconds(780), provider + " plays the tail")
        try await wait(provider + " queue end") { !online.playing && online.progress >= 1.2 }
        try await Task.sleep(for: .milliseconds(300))
        try expect(online.index == 2 && loads == 3, provider + " stops after exactly three loads")
    }
}
