import Foundation

/// Only references to tracks already in the library. No downloads or changes
/// to the user's source playlists. Each remote reference retains its account.
@MainActor final class UnifiedPlaylist {
    struct Entry: Codable, Equatable {
        var song: AccountSong
        var provider: String
        var accountID: UUID?
        var id: String { song.id }
    }
    private let storage: UserDefaults
    private let key = "crystal.unifiedPlaylist.v1"
    private(set) var entries: [Entry]
    private var sequence: [Entry] = []
    private let player: Player
    private let online: OnlinePlayback
    private let apple: AppleMusicSyncManager
    private let accounts: MusicAccounts
    var lookupLocal: (String) -> Track? = { _ in nil }
    var notice: ((String) -> Void)?
    var changed: (() -> Void)?

    init(player: Player, online: OnlinePlayback, apple: AppleMusicSyncManager,
         accounts: MusicAccounts, storage: UserDefaults = .standard) {
        self.player = player
        self.online = online
        self.apple = apple
        self.accounts = accounts
        self.storage = storage
        entries = storage.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    var liveID: String? { apple.active ? apple.currentSong?.id : (online.active ? online.current?.id : player.current?.id) }
    var position: Int? {
        guard player.stepUnified != nil, let id = liveID else { return nil }
        return sequence.firstIndex { $0.id == id }
    }

    func entry(for track: Track) -> Entry {
        Entry(song: AccountSong(title: track.title, url: track.id, artist: track.artist, album: track.album),
              provider: "local", accountID: nil)
    }

    func nowPlayingEntry() -> Entry? {
        if apple.active, let song = apple.currentSong {
            let source = accounts.accounts.first { $0.providerID == "apple" && $0.importedSongs.contains(where: { $0.id == song.id }) }
            return Entry(song: song, provider: "apple", accountID: source?.id ?? accounts.current("apple")?.id)
        }
        if online.active, let song = online.current, let account = accounts.accounts.first(where: { $0.id == online.currentAccountID }) {
            return Entry(song: song, provider: account.providerID, accountID: account.id)
        }
        return player.current.map(entry(for:))
    }

    func toggle(_ entry: Entry) {
        guard ["local", "qq", "netease", "apple"].contains(entry.provider) else {
            notice?(tr("此音源暂不支持统一播放。", "This source is unavailable for unified playback."))
            return
        }
        if let i = entries.firstIndex(where: { $0.id == entry.id }) {
            entries.remove(at: i)
            notice?(tr("已从统一歌单移除", "Removed from Unified Playlist"))
        } else {
            entries.append(entry)
            notice?(tr("已加入统一歌单", "Added to Unified Playlist"))
        }
        persist()
    }

    func move(_ id: String, by delta: Int) {
        guard delta == 1 || delta == -1, let i = entries.firstIndex(where: { $0.id == id }),
              entries.indices.contains(i + delta) else { return }
        entries.swapAt(i, i + delta)
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { storage.set(data, forKey: key) }
        // Keep the playing occurrence alive until its own end, even if removed.
        if let i = position {
            let current = sequence[i]
            sequence = entries
            if !sequence.contains(where: { $0.id == current.id }) {
                sequence.insert(current, at: min(i, sequence.count))
            }
            if !apple.active, !online.active, let offset = position {
                player.replaceFollowing(with: localRun(after: offset))
            }
        }
        changed?()
    }

    private func localRun(after offset: Int) -> [Track] {
        var tail: [Track] = []
        for entry in sequence.dropFirst(offset + 1) {
            guard entry.provider == "local", let track = lookupLocal(entry.id),
                  FileManager.default.fileExists(atPath: track.path) else { break }
            tail.append(track)
        }
        return tail
    }

    func play(_ id: String) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        let previous = sequence
        sequence = entries
        if !start(i) { sequence = previous }
    }

    private func step(_ delta: Int) -> Bool {
        guard let pos = position, sequence.indices.contains(pos + delta) else { return false }
        return start(pos + delta)
    }

    private func start(_ i: Int) -> Bool {
        let item = sequence[i]
        if item.provider == "local" {
            guard let track = lookupLocal(item.id), FileManager.default.fileExists(atPath: track.path) else {
                notice?(tr("找不到这首本地歌曲，请重新导入。", "Local file missing. Import it again to play."))
                return false
            }
            apple.stopPlayback()
            online.stopForLocal()
            player.play(track, in: [track])
            player.replaceFollowing(with: localRun(after: i))
        } else {
            guard let account = accounts.accounts.first(where: { $0.id == item.accountID && $0.providerID == item.provider }) else {
                notice?(tr("原音源账号已断开，请重新连接。", "Reconnect the original music account."))
                return false
            }
            if item.provider == "apple" {
                if online !== OnlinePlayback.shared { online.stopForLocal() }
                apple.play(item.song, queue: [item.song], localPlayer: player)
            } else {
                guard online.canPlay(item.song, from: item.provider) else {
                    notice?(tr("歌曲链接已失效，请重新同步。", "Sync the source again to refresh this link."))
                    return false
                }
                apple.stopPlayback()
                online.play(item.song, account: account, local: player, queue: [item.song])
            }
        }
        player.stepUnified = { [weak self] delta in self?.step(delta) ?? false }
        return true
    }
}
