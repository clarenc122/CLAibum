import SwiftUI
import MusicKit
import iTunesLibrary
import AVFoundation

private struct ITLibrarySnapshot: Sendable {
    struct TrackDTO: Sendable {
        let id: String
        let title: String
        let artist: String
        let album: String
        let location: URL?
        let artworkData: Data?
    }
    struct PlaylistDTO: Sendable {
        let title: String
        let url: String
        let tracks: [TrackDTO]
    }
    let playlists: [PlaylistDTO]
    let allTracks: [TrackDTO]
}

@MainActor final class AppleMusicSyncManager: ObservableObject {
    static let shared = AppleMusicSyncManager()

    @Published var songs: [MusicKit.Song] = []
    @Published var playlists: [MusicKit.Playlist] = []
    @Published var status = tr("尚未同步")
    @Published var busy = false
    @Published var error: String?
    @Published var hasMore = false

    @Published var active = false
    @Published var playing = false
    @Published var currentSong: AccountSong?
    @Published var queue: [AccountSong] = []
    @Published var progress: Double = 0
    @Published var duration: Double = 0
    @Published var volume: Double = 0.8
    var shuffle = false
    var repeatAll = false
    @Published var revision: Int = 0

    private var mkSongs: [String: MusicKit.Song] = [:]
    private var itLocalURLs: [String: URL] = [:]
    private var localArtworkData: [String: Data] = [:]
    private var avPlayer: AVPlayer?
    private var avEndObserver: NSObjectProtocol?
    private weak var boundLocalPlayer: Player?
    private var selection = UUID()
    private var queuePosition = 0
    private var musicTask: Task<Void, Never>?
    private var musicKitPositions: [String: Int] = [:]
    private let musicCommands = DispatchQueue(label: "CLAibum.MusicCommands", qos: .userInitiated)
    private let musicScript: @Sendable (String) -> Data?
    private var commandRevision = 0
    private var musicAppWasPlaying = false
    private var pausedByUser = false
    private var pollTask: Task<Void, Never>?
    private var seekLockUntil: Date = .distantPast
    private var seekTarget: Double = 0

    init(localURLs: [String: URL] = [:], musicScript: @escaping @Sendable (String) -> Data? = AppleMusicSyncManager.runScript) {
        itLocalURLs = localURLs
        self.musicScript = musicScript
    }

    var index: Int {
        guard let currentSong else { return 0 }
        if queue.indices.contains(queuePosition), queue[queuePosition].id == currentSong.id { return queuePosition }
        return queue.firstIndex(where: { $0.id == currentSong.id }) ?? 0
    }

    func artworkData(for id: String) -> Data? {
        localArtworkData[id]
    }

    func connect(more: Bool = false) async {
        await syncAll(more: more, allowMusicAppPrompt: true)
    }

    func syncAll(more: Bool = false, allowMusicAppPrompt: Bool = true) async {
        guard !busy else { return }
        busy = true
        error = nil
        status = tr("正在同步 Apple Music 资料库…", "Syncing Apple Music library…")
        defer {
            busy = false
            revision += 1
        }

        var mergedPlaylists: [AccountPlaylist] = []
        var mergedSongsByPlaylist: [String: [AccountSong]] = [:]
        var mergedAllSongs: [AccountSong] = []
        var seenSongIDs = Set<String>()
        var artBatch: [String: URL] = [:]
        var nickname = "Apple Music"

        // Tier 1: MusicKit system authorization
        let authorization = await MusicAuthorization.request()
        if authorization == .authorized {
            status = tr("已获系统授权，正在读取 MusicKit…")
            do {
                var fetchedSongs: [MusicKit.Song] = more ? songs : []
                var offset = more ? songs.count : 0
                var batchCount = 0
                repeat {
                    var request = MusicLibraryRequest<MusicKit.Song>()
                    request.limit = 100
                    request.offset = offset
                    let response = try await request.response()
                    batchCount = response.items.count
                    fetchedSongs.append(contentsOf: response.items)
                    offset += batchCount
                } while batchCount == 100 && fetchedSongs.count < 1000
                songs = fetchedSongs
                hasMore = batchCount == 100

                if !more {
                    var listRequest = MusicLibraryRequest<MusicKit.Playlist>()
                    listRequest.limit = 100
                    playlists = Array(try await listRequest.response().items)
                }

                for pl in playlists where AccountPlaylist(title: pl.name, url: "melt://apple/mkplaylist/\(pl.id.rawValue)").isFavoriteCollection {
                    let plURL = "melt://apple/mkplaylist/\(pl.id.rawValue)"
                    let accountPL = AccountPlaylist(title: pl.name, url: plURL)
                    mergedPlaylists.append(accountPL)
                    var plSongs: [AccountSong] = []
                    if let detailed = try? await pl.with([.tracks]),
                       let tracks = detailed.tracks {
                        for track in tracks {
                            if case let .song(song) = track {
                                let songURL = "melt://apple/mk/\(song.id.rawValue)"
                                mkSongs[songURL] = song
                                let item = AccountSong(
                                    title: song.title,
                                    url: songURL,
                                    artist: song.artistName,
                                    album: song.albumTitle ?? ""
                                )
                                plSongs.append(item)
                                if seenSongIDs.insert(item.id).inserted {
                                    mergedAllSongs.append(item)
                                }
                                if let artURL = song.artwork?.url(width: 500, height: 500) {
                                    artBatch[songURL] = artURL
                                }
                            }
                        }
                    }
                    if !plSongs.isEmpty {
                        mergedSongsByPlaylist[plURL] = plSongs
                    }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }

        // Tier 2: iTunesLibrary framework — ONLY sync the user's Loved / Favorite Songs collection
        let itSnap = await Task.detached(priority: .userInitiated) { () -> ITLibrarySnapshot? in
            guard let lib = try? ITLibrary(apiVersion: "1.1") else { return nil }
            var pls: [ITLibrarySnapshot.PlaylistDTO] = []
            var all: [ITLibrarySnapshot.TrackDTO] = []
            var seenIT = Set<String>()

            for pl in lib.allPlaylists {
                guard !pl.isMaster else { continue }
                let lower = pl.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let isFav = pl.distinguishedKind == .kindLovedSongs ||
                    lower.contains("喜爱") || lower.contains("我喜欢") ||
                    lower.contains("favorite") || lower.contains("favourite") ||
                    lower.contains("loved") || lower.contains("liked")
                guard isFav else { continue }
                let songItems = pl.items.filter { $0.mediaKind == .kindSong }
                guard !songItems.isEmpty else { continue }
                let dtos: [ITLibrarySnapshot.TrackDTO] = songItems.map { item in
                    let id = "melt://apple/it/\(item.persistentID.stringValue)"
                    let dto = ITLibrarySnapshot.TrackDTO(
                        id: id,
                        title: item.title,
                        artist: item.artist?.name ?? "",
                        album: item.album.title ?? "",
                        location: item.location,
                        artworkData: item.artwork?.imageData
                    )
                    if seenIT.insert(id).inserted {
                        all.append(dto)
                    }
                    return dto
                }
                pls.append(ITLibrarySnapshot.PlaylistDTO(
                    title: pl.name,
                    url: "melt://apple/itpl/\(pl.persistentID.stringValue)",
                    tracks: dtos
                ))
            }

            // Also include individually starred/rated favorite songs in library if no loved playlist existed
            if all.isEmpty {
                for item in lib.allMediaItems where item.mediaKind == .kindSong && item.rating >= 80 {
                    let id = "melt://apple/it/\(item.persistentID.stringValue)"
                    if seenIT.insert(id).inserted {
                        all.append(ITLibrarySnapshot.TrackDTO(
                            id: id,
                            title: item.title,
                            artist: item.artist?.name ?? "",
                            album: item.album.title ?? "",
                            location: item.location,
                            artworkData: item.artwork?.imageData
                        ))
                    }
                }
            }
            return ITLibrarySnapshot(playlists: pls, allTracks: all)
        }.value

        if let itSnap {
            for dto in itSnap.allTracks {
                if let loc = dto.location { itLocalURLs[dto.id] = loc }
                if let art = dto.artworkData { localArtworkData[dto.id] = art }
                let item = AccountSong(title: dto.title, url: dto.id, artist: dto.artist, album: dto.album)
                if seenSongIDs.insert(item.id).inserted {
                    mergedAllSongs.append(item)
                }
            }
            for pl in itSnap.playlists {
                let items = pl.tracks.map { dto -> AccountSong in
                    if let loc = dto.location { itLocalURLs[dto.id] = loc }
                    if let art = dto.artworkData { localArtworkData[dto.id] = art }
                    return AccountSong(title: dto.title, url: dto.id, artist: dto.artist, album: dto.album)
                }
                guard !items.isEmpty else { continue }
                if !mergedPlaylists.contains(where: { $0.title == pl.title }) {
                    let apl = AccountPlaylist(title: pl.title, url: pl.url)
                    mergedPlaylists.append(apl)
                    mergedSongsByPlaylist[pl.url] = items
                }
            }
        }

        // Tier 3: Music.app JXA bridge — ONLY sync Favorite Songs / 喜爱歌曲 / favorited tracks
        if authorization != .authorized && allowMusicAppPrompt {
            status = tr("正在从「音乐」App 同步喜爱收藏…", "Syncing Favorite Songs from Music.app…")
            let jxaResult = await Task.detached(priority: .userInitiated) { () -> (playlists: [(title: String, id: String, songs: [AccountSong])], librarySongs: [AccountSong])? in
                let script = #"""
                const m = Application("Music");
                const out = [];
                const favSongs = [];
                const isFavName = (s) => /喜爱|我喜欢|favorite|favourite|loved|liked/i.test(String(s || ''));
                const pls = m.userPlaylists();
                for (let i = 0; i < pls.length; i++) {
                  const pl = pls[i];
                  let name = '';
                  try { name = pl.name(); } catch (_) { continue; }
                  let isLovedKind = false;
                  try { isLovedKind = /loved|favorite/i.test(String(pl.specialKind() || '')); } catch (_) {}
                  if (!isLovedKind && !isFavName(name)) continue;
                  let pid = '';
                  try { pid = String(pl.id()); } catch (_) { pid = String(i); }
                  let tracks = [];
                  try { tracks = pl.tracks(); } catch (_) { tracks = []; }
                  const rows = [];
                  for (let j = 0; j < tracks.length; j++) {
                    const t = tracks[j];
                    try {
                      const title = t.name() || '';
                      if (!title) continue;
                      const dbid = t.databaseID();
                      rows.push({
                        title: String(title),
                        url: 'melt://apple/musicapp/' + dbid,
                        artist: String(t.artist() || ''),
                        album: String(t.album() || '')
                      });
                    } catch (_) {}
                  }
                  if (rows.length > 0) {
                    out.push({ title: String(name), id: pid, songs: rows });
                  }
                }
                if (out.length === 0) {
                  try {
                    const libPls = m.libraryPlaylists();
                    if (libPls && libPls.length > 0) {
                      const libTracks = libPls[0].tracks();
                      for (let j = libTracks.length - 1; j >= 0; j--) {
                        const t = libTracks[j];
                        try {
                          let starred = false;
                          try { if (t.favorited && t.favorited()) starred = true; } catch (_) {}
                          try { if (!starred && t.loved && t.loved()) starred = true; } catch (_) {}
                          if (!starred) continue;
                          const title = t.name() || '';
                          if (!title) continue;
                          const dbid = t.databaseID();
                          favSongs.push({
                            title: String(title),
                            url: 'melt://apple/musicapp/' + dbid,
                            artist: String(t.artist() || ''),
                            album: String(t.album() || '')
                          });
                        } catch (_) {}
                      }
                    }
                  } catch (_) {}
                }
                JSON.stringify({ playlists: out, librarySongs: favSongs });
                """#
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-l", "JavaScript", "-e", script]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe()
                do { try process.run() } catch { return nil }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0,
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return nil
                }
                let arr = (root["playlists"] as? [[String: Any]]) ?? []
                let parsedPlaylists: [(title: String, id: String, songs: [AccountSong])] = arr.compactMap { item in
                    guard let title = item["title"] as? String,
                          let pid = item["id"] as? String,
                          let rawSongs = item["songs"] as? [[String: String]] else { return nil }
                    let parsed = rawSongs.compactMap { r -> AccountSong? in
                        guard let t = r["title"], let u = r["url"], !t.isEmpty else { return nil }
                        return AccountSong(title: t, url: u, artist: r["artist"] ?? "", album: r["album"] ?? "")
                    }
                    return parsed.isEmpty ? nil : (title, pid, parsed)
                }
                let rawLib = (root["librarySongs"] as? [[String: String]]) ?? []
                let parsedLib = rawLib.compactMap { r -> AccountSong? in
                    guard let t = r["title"], let u = r["url"], !t.isEmpty else { return nil }
                    return AccountSong(title: t, url: u, artist: r["artist"] ?? "", album: r["album"] ?? "")
                }
                return (parsedPlaylists, parsedLib)
            }.value

            if let jxaResult, (!jxaResult.playlists.isEmpty || !jxaResult.librarySongs.isEmpty) {
                nickname = "Apple Music · 本机"
                var seenKeys = Set(mergedAllSongs.map { "\($0.title.lowercased())|\($0.artist.lowercased())" })
                for pl in jxaResult.playlists {
                    let plURL = "melt://apple/apppl/\(pl.id)"
                    if !mergedPlaylists.contains(where: { $0.title == pl.title }) {
                        mergedPlaylists.append(AccountPlaylist(title: pl.title, url: plURL))
                        mergedSongsByPlaylist[plURL] = pl.songs
                    } else if let existingPL = mergedPlaylists.first(where: { $0.title == pl.title }),
                              (mergedSongsByPlaylist[existingPL.url]?.count ?? 0) < pl.songs.count {
                        mergedSongsByPlaylist[existingPL.url] = pl.songs
                    }
                    for s in pl.songs {
                        let key = "\(s.title.lowercased())|\(s.artist.lowercased())"
                        if seenSongIDs.insert(s.id).inserted && seenKeys.insert(key).inserted {
                            mergedAllSongs.append(s)
                        }
                    }
                }
                for s in jxaResult.librarySongs {
                    let key = "\(s.title.lowercased())|\(s.artist.lowercased())"
                    if seenSongIDs.insert(s.id).inserted && seenKeys.insert(key).inserted {
                        mergedAllSongs.insert(s, at: 0)
                    }
                }
            }
        }

        if !artBatch.isEmpty {
            OnlinePlayback.shared.cacheArtworkBatch(artBatch)
        }

        if !mergedAllSongs.isEmpty || !mergedPlaylists.isEmpty {
            let msg = tr("已同步「喜爱收藏」· \(mergedAllSongs.count) 首歌",
                         "Synced Favorites · \(mergedAllSongs.count) songs")
            status = msg
            MusicAccounts.shared.applyAppleMusic(
                nickname: nickname,
                playlists: mergedPlaylists,
                songsByPlaylist: mergedSongsByPlaylist,
                allSongs: mergedAllSongs,
                status: msg
            )
        } else if authorization != .authorized {
            status = tr("未获 MusicKit 授权且本机「音乐」喜爱收藏为空；请允许访问「音乐」或在「音乐」App 收藏歌曲。",
                        "Not authorized or no favorite songs found in Music.app.")
        } else {
            status = tr("已扫描完成，Apple Music 暂无喜爱收藏曲目。",
                        "Scan complete — no favorite tracks found in Apple Music.")
        }
    }

    // MARK: - Playback Control

    func play(_ song: AccountSong, queue requested: [AccountSong], localPlayer: Player, position: Int? = nil) {
        localPlayer.stepUnified = nil
        musicTask?.cancel()
        musicTask = nil
        let generation = UUID()
        selection = generation
        if active, let prior = currentSong, mkSongs[prior.id] != nil, mkSongs[song.id] == nil {
            ApplicationMusicPlayer.shared.pause()
        }
        if active, currentSong?.id.hasPrefix("melt://apple/musicapp/") == true,
           !song.id.hasPrefix("melt://apple/musicapp/") {
            sendMusicCommand("m.pause();")
        }
        musicAppWasPlaying = false
        musicKitPositions.removeAll(keepingCapacity: true)
        localPlayer.pause()
        OnlinePlayback.shared.stopForLocal()
        pollTask?.cancel()
        avPlayer?.pause()
        if let obs = avEndObserver {
            NotificationCenter.default.removeObserver(obs)
            avEndObserver = nil
        }

        boundLocalPlayer = localPlayer
        pausedByUser = false
        active = true
        currentSong = song
        queue = requested.isEmpty ? [song] : requested
        if let position, queue.indices.contains(position), queue[position].id == song.id {
            queuePosition = position
        } else if let first = queue.firstIndex(where: { $0.id == song.id }) {
            queuePosition = first
        } else {
            queue = [song]
            queuePosition = 0
        }
        seekLockUntil = .distantPast
        seekTarget = 0
        error = nil
        duration = 0
        progress = 0
        playing = false

        if let localURL = itLocalURLs[song.id] {
            let item = AVPlayerItem(url: localURL)
            let fx = SoundLabEngine.shared.fxConfig
            item.audioTimePitchAlgorithm = fx.preservePitch ? .timeDomain : .varispeed
            SoundLabDSP.shared.attach(to: item)
            if avPlayer == nil { avPlayer = AVPlayer() }
            avPlayer?.volume = Float(volume)
            avPlayer?.replaceCurrentItem(with: item)
            avEndObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] note in
                guard let finished = note.object as? AVPlayerItem else { return }
                MainActor.assumeIsolated {
                    guard let self, self.active, self.selection == generation, !self.pausedByUser,
                          finished === self.avPlayer?.currentItem else { return }
                    let end = finished.duration.seconds
                    if end.isFinite {
                        guard finished.currentTime().seconds >= end - 0.1 else { return }
                        self.duration = end
                    }
                    self.advanceAfterEnd()
                }
            }
            avPlayer?.automaticallyWaitsToMinimizeStalling = false
            avPlayer?.playImmediately(atRate: Float(fx.playbackRate))
            playing = true
            startPoller(mode: .avPlayer)
            return
        }

        if mkSongs[song.id] != nil {
            // Use entry identifiers to distinguish two occurrences of the same song.
            var entries: [MusicKit.MusicPlayer.Queue.Entry] = []
            var start: MusicKit.MusicPlayer.Queue.Entry?
            for (offset, track) in queue.enumerated() {
                guard let item = mkSongs[track.id] else { continue }
                let entry = MusicKit.MusicPlayer.Queue.Entry(item)
                musicKitPositions[entry.id] = offset
                if offset == queuePosition { start = entry }
                entries.append(entry)
            }
            musicTask = Task {
                guard !Task.isCancelled, self.selection == generation else { return }
                defer { if self.selection == generation && !Task.isCancelled { self.musicTask = nil } }
                do {
                    ApplicationMusicPlayer.shared.queue = .init(entries, startingAt: start)
                    try await ApplicationMusicPlayer.shared.play()
                    guard !Task.isCancelled, self.selection == generation, self.active, !self.pausedByUser else { return }
                    self.playing = true
                } catch {
                    guard !Task.isCancelled, self.selection == generation else { return }
                    self.error = error.localizedDescription
                }
            }
            startPoller(mode: .musicKit)
            return
        }

        if song.id.hasPrefix("melt://apple/musicapp/"),
           let dbID = Int(song.id.replacingOccurrences(of: "melt://apple/musicapp/", with: "")) {
            playing = true
            // Let Music stop at the real end. Its own library order may differ from this playlist.
            sendMusicCommand("const ts = m.tracks.whose({databaseID: \(dbID)})(); if (ts.length) m.play(ts[0], {once: true});")
            startPoller(mode: .musicApp)
            return
        }

        error = tr("未找到此 Apple Music 曲目资源，请先点击同步资料库。")
    }

    private func sendMusicCommand(_ command: String) {
        // Do not let a slow earlier play/seek command overtake pause or skip.
        commandRevision &+= 1
        musicCommands.async { [musicScript] in
            _ = musicScript("const m = Application('Music'); " + command)
        }
    }

    private nonisolated static func runScript(_ script: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    private func musicAppSnapshot() async -> (time: Double, duration: Double, state: String, id: Int?)? {
        let script = """
        const m = Application('Music');
        const st = String(m.playerState());
        let pos = 0, dur = 0, id = null;
        try { pos = Number(m.playerPosition() || 0); } catch (_) {}
        try {
          const track = m.currentTrack();
          id = track.databaseID();
          dur = Number(track.duration() || 0);
        } catch (_) {}
        JSON.stringify({ pos, dur, st, id });
        """
        let data: Data? = await withCheckedContinuation { continuation in
            musicCommands.async { [musicScript] in
                continuation.resume(returning: musicScript(script))
            }
        }
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let state = obj["st"] as? String else { return nil }
        return (obj["pos"] as? Double ?? 0, obj["dur"] as? Double ?? 0, state, obj["id"] as? Int)
    }

    private func advanceAfterEnd() {
        guard let local = boundLocalPlayer else { return }
        let next = index + 1
        let stop = local.shouldStopOnAutomaticTrackEnd?() == true
        if !stop, local.stepUnified?(1) == true { return }
        if !stop, local.stepUnified == nil, queue.indices.contains(next) || repeatAll, !queue.isEmpty {
            let position = queue.indices.contains(next) ? next : 0
            play(queue[position], queue: queue, localPlayer: local, position: position)
        } else {
            playing = false
            progress = duration
        }
    }

    func play(_ song: MusicKit.Song) async {
        let songURL = "melt://apple/mk/\(song.id.rawValue)"
        mkSongs[songURL] = song
        let item = AccountSong(title: song.title, url: songURL, artist: song.artistName, album: song.albumTitle ?? "")
        let items = songs.map { s -> AccountSong in
            let u = "melt://apple/mk/\(s.id.rawValue)"
            mkSongs[u] = s
            return AccountSong(title: s.title, url: u, artist: s.artistName, album: s.albumTitle ?? "")
        }
        active = true
        currentSong = item
        queue = items.isEmpty ? [item] : items
        do {
            ApplicationMusicPlayer.shared.queue = .init(for: songs, startingAt: song)
            try await ApplicationMusicPlayer.shared.play()
            playing = true
            startPoller(mode: .musicKit)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func play(_ playlist: MusicKit.Playlist) async {
        do {
            ApplicationMusicPlayer.shared.queue = .init(for: [playlist])
            try await ApplicationMusicPlayer.shared.play()
            active = true
            playing = true
            startPoller(mode: .musicKit)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func toggle() {
        if playing || musicTask != nil { pause() } else { resume() }
    }

    func resume() {
        guard active, !playing, musicTask == nil else { return }
        if let song = currentSong, itLocalURLs[song.id] != nil, let avPlayer {
            pausedByUser = false
            if duration > 0, progress >= duration { seek(0) }
            avPlayer.play()
            playing = true
            return
        }
        if let song = currentSong, song.id.hasPrefix("melt://apple/musicapp/") {
            if progress >= duration, duration > 0, let local = boundLocalPlayer {
                play(song, queue: queue, localPlayer: local, position: index)
            } else {
                pausedByUser = false
                playing = true
                sendMusicCommand("m.play();")
            }
            return
        }
        pausedByUser = false
        let generation = selection
        musicTask = Task {
            guard !Task.isCancelled, self.selection == generation else { return }
            defer { if self.selection == generation && !Task.isCancelled { self.musicTask = nil } }
            do {
                try await ApplicationMusicPlayer.shared.play()
                guard !Task.isCancelled, self.selection == generation, self.active, !self.pausedByUser else { return }
                self.playing = true
            } catch {
                guard !Task.isCancelled, self.selection == generation else { return }
                self.error = error.localizedDescription
            }
        }
    }

    func pause() {
        musicTask?.cancel()
        musicTask = nil
        pausedByUser = true
        avPlayer?.pause()
        if currentSong.map({ itLocalURLs[$0.id] == nil && !$0.id.hasPrefix("melt://apple/musicapp/") }) ?? true {
            ApplicationMusicPlayer.shared.pause()
        }
        if let song = currentSong, song.id.hasPrefix("melt://apple/musicapp/") {
            musicAppWasPlaying = false
            sendMusicCommand("m.pause();")
        }
        playing = false
    }

    func stopPlayback() {
        guard active else { return }
        selection = UUID()
        if let avEndObserver { NotificationCenter.default.removeObserver(avEndObserver) }
        avEndObserver = nil
        pollTask?.cancel()
        pollTask = nil
        pause()
        active = false
    }

    func skip(_ delta: Int, localPlayer: Player) {
        if localPlayer.stepUnified?(delta) == true { return }
        guard !queue.isEmpty else { return }
        let next: Int
        if shuffle && delta > 0 && queue.count > 1 {
            var randomIdx = Int.random(in: 0..<queue.count)
            if randomIdx == index {
                randomIdx = (index + 1) % queue.count
            }
            next = randomIdx
        } else {
            let candidate = index + delta
            if queue.indices.contains(candidate) {
                next = candidate
            } else if repeatAll {
                next = ((candidate % queue.count) + queue.count) % queue.count
            } else {
                return
            }
        }
        let targetSong = queue[next]
        // When the whole queue already lives in ApplicationMusicPlayer, ask it
        // to move one entry instead of rebuilding the queue (which stopped the
        // deck and caused the multi-second blackout).
        let literalNext = delta == 1 && next == index + 1
        let usesSystemQueue = active && musicTask == nil && !shuffle && literalNext
            && mkSongs[targetSong.id] != nil
            && currentSong.map { mkSongs[$0.id] != nil } == true
            && ApplicationMusicPlayer.shared.queue.currentEntry != nil
        if usesSystemQueue {
            let generation = UUID()
            selection = generation
            queuePosition = next
            pausedByUser = false
            seekLockUntil = .distantPast
            currentSong = targetSong
            progress = 0
            duration = 0
            playing = true
            musicTask = Task {
                guard !Task.isCancelled, self.selection == generation else { return }
                defer { if self.selection == generation && !Task.isCancelled { self.musicTask = nil } }
                do {
                    let system = ApplicationMusicPlayer.shared
                    try await system.skipToNextEntry()
                    guard !Task.isCancelled, self.selection == generation, self.active, !self.pausedByUser else { return }
                    // A paused MusicKit queue can advance without starting the new entry.
                    if system.state.playbackStatus != .playing { try await system.play() }
                    guard !Task.isCancelled, self.selection == generation, self.active, !self.pausedByUser else { return }
                    self.playing = true
                } catch {
                    guard !Task.isCancelled, self.selection == generation, self.active, !self.pausedByUser else { return }
                    self.play(targetSong, queue: self.queue, localPlayer: localPlayer, position: next)
                }
            }
            startPoller(mode: .musicKit)
            return
        }
        play(targetSong, queue: queue, localPlayer: localPlayer, position: next)
    }

    func seek(_ value: Double) {
        guard value.isFinite else { return }
        let target = duration > 0 ? min(duration, max(0, value)) : max(0, value)
        seekTarget = target
        seekLockUntil = Date().addingTimeInterval(2.0)
        progress = target
        if let song = currentSong, itLocalURLs[song.id] != nil {
            avPlayer?.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            return
        }
        if let song = currentSong, song.id.hasPrefix("melt://apple/musicapp/") {
            musicAppWasPlaying = false
            sendMusicCommand("m.playerPosition = \(target);")
            return
        }
        ApplicationMusicPlayer.shared.playbackTime = target
    }

    func setVolume(_ value: Double) {
        volume = min(1, max(0, value))
        avPlayer?.volume = Float(volume)
    }

    func applyAudioFX(_ config: AudioFXConfig) {
        guard let av = avPlayer else { return }
        av.currentItem?.audioTimePitchAlgorithm = config.preservePitch ? .timeDomain : .varispeed
        if let item = av.currentItem, item.audioMix == nil {
            SoundLabDSP.shared.attach(to: item)
        }
        if active && playing && !pausedByUser {
            av.rate = Float(config.playbackRate)
        }
    }

    private enum PollMode { case avPlayer, musicKit, musicApp }

    private func startPoller(mode: PollMode) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, let self, self.active else { return }
                switch mode {
                case .avPlayer:
                    if let av = self.avPlayer {
                        let t = av.currentTime().seconds
                        if t.isFinite {
                            if Date() < self.seekLockUntil && abs(t - self.seekTarget) > 1.5 {
                                self.progress = self.seekTarget
                            } else {
                                self.progress = t
                            }
                        }
                        if let d = av.currentItem?.duration.seconds, d.isFinite { self.duration = d }
                        self.playing = av.timeControlStatus == .playing
                    }
                case .musicKit:
                    guard self.musicTask == nil, !self.pausedByUser else { continue }
                    if self.boundLocalPlayer?.stepUnified != nil, self.playing, !self.pausedByUser,
                       self.duration > 0, self.progress > 0, self.progress >= self.duration - 1.25,
                       ApplicationMusicPlayer.shared.state.playbackStatus == .stopped {
                        self.advanceAfterEnd()
                        return
                    }
                    if let entry = ApplicationMusicPlayer.shared.queue.currentEntry, case let .song(mkSong) = entry.item {
                        let liveID = "melt://apple/mk/\(mkSong.id.rawValue)"
                        let pos = self.musicKitPositions[entry.id] ?? self.queue.firstIndex(where: { $0.id == liveID })
                        if self.currentSong?.id != liveID || (pos != nil && pos != self.queuePosition) {
                            self.seekLockUntil = .distantPast
                            if let pos, self.queue.indices.contains(pos), self.queue[pos].id == liveID {
                                self.queuePosition = pos
                                self.currentSong = self.queue[pos]
                            } else {
                                self.currentSong = AccountSong(
                                    title: mkSong.title,
                                    url: liveID,
                                    artist: mkSong.artistName,
                                    album: mkSong.albumTitle ?? ""
                                )
                            }
                            self.progress = 0
                            self.duration = mkSong.duration ?? 0
                        } else if self.duration <= 0, let d = mkSong.duration, d > 0 {
                            self.duration = d
                        }
                    }
                    let t = ApplicationMusicPlayer.shared.playbackTime
                    if t.isFinite {
                        if Date() < self.seekLockUntil && abs(t - self.seekTarget) > 1.5 {
                            self.progress = self.seekTarget
                        } else {
                            self.progress = t
                        }
                    }
                    self.playing = ApplicationMusicPlayer.shared.state.playbackStatus == .playing
                case .musicApp:
                    let revision = self.commandRevision
                    guard !self.pausedByUser else { continue }
                    let res = await self.musicAppSnapshot()
                    guard !Task.isCancelled, self.active else { return }
                    guard let res, revision == self.commandRevision, !self.pausedByUser else { continue }
                    if res.state == "stopped" {
                        let ended = self.musicAppWasPlaying && self.duration > 0 &&
                            self.progress > 0 && self.progress >= self.duration - 1.5
                        self.musicAppWasPlaying = false
                        self.playing = false
                        if ended {
                            self.advanceAfterEnd()
                            return
                        }
                        continue
                    }
                    guard let id = res.id, self.currentSong?.id == "melt://apple/musicapp/\(id)" else {
                        self.musicAppWasPlaying = false
                        self.playing = false
                        continue
                    }
                    if Date() >= self.seekLockUntil || abs(res.time - self.seekTarget) <= 1.5 {
                        self.progress = res.time
                    }
                    if res.duration > 0 { self.duration = res.duration }
                    self.playing = res.state == "playing"
                    self.musicAppWasPlaying = self.playing
                }
            }
        }
    }
}

/// Legacy compatibility alias
typealias AppleMusicService = AppleMusicSyncManager

struct AppleMusicLibraryView: View {
    let localPlayer: Player
    @ObservedObject private var service = AppleMusicSyncManager.shared
    @ObservedObject private var accounts = MusicAccounts.shared
    @Environment(\.dismiss) private var dismiss

    private var appleAccount: MusicAccount? {
        accounts.accounts.first(where: { $0.providerID == "apple" })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Apple Music").font(.title.bold())
                Spacer()
                Button("暂停") { service.pause() }
                Button("完成") { dismiss() }
            }
            Text(service.status).foregroundStyle(.secondary)
            Text("自动尝试 MusicKit 系统授权、本地 Apple Music 资料库及「音乐」App 歌单同步。同步后的歌单会直接进入顶部音源下拉列表与资料库。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("授权并同步资料库") { Task { await service.syncAll() } }
                    .buttonStyle(ServicePillStyle())
                    .disabled(service.busy)
                if service.busy { ProgressView().controlSize(.small) }
            }
            if let error = service.error {
                Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            List {
                if let playlists = appleAccount?.playlists, !playlists.isEmpty {
                    Section("已同步歌单（\(playlists.count)）") {
                        ForEach(playlists) { pl in
                            let plSongs = appleAccount?.playlistSongs?[pl.id] ?? []
                            HStack {
                                Label(pl.title, systemImage: "music.note.list")
                                Spacer()
                                Text("\(plSongs.count) 首").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let songs = appleAccount?.importedSongs, !songs.isEmpty {
                    Section("歌曲（\(songs.count)）") {
                        ForEach(songs.prefix(120)) { song in
                            Button {
                                service.play(song, queue: songs, localPlayer: localPlayer)
                            } label: {
                                HStack {
                                    Image(systemName: "play.circle")
                                    Text(song.title)
                                    Spacer()
                                    Text(song.artist).foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(24)
        .frame(width: 780, height: 620)
        .task {
            if (appleAccount?.importedSongs.isEmpty ?? true) && !service.busy {
                await service.syncAll(allowMusicAppPrompt: true)
            }
        }
    }
}
