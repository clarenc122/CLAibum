import Foundation

/// Reads the playlists that the official QQ Music desktop app already keeps on
/// this Mac. The database is opened read-only; nothing is written back.
@MainActor
enum QQMusicLocal {
    struct Folder { let seq: Int; let name: String; let id: Int; let folderType: Int }

    static var databaseURL: URL? {
        let path = NSHomeDirectory() + "/Library/Containers/com.tencent.QQMusicMac/Data/Library/Application Support/QQMusicMac/qqmusic.sqlite"
        return FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
    }

    /// Async non-blocking import into the QQ Music account.
    @discardableResult
    static func importIntoAsync(accountID: UUID) async -> Bool {
        guard let target = MusicAccounts.shared.accounts.first(where: { $0.id == accountID && $0.providerID == "qq" && $0.profileURL == nil }),
              let db = databaseURL else { return false }
        let data = await Task.detached(priority: .userInitiated) {
            query(db)
        }.value
        guard let data else { return false }
        return MusicAccounts.shared.matches(target) && parseAndApply(data: data, accountID: accountID)
    }

    /// Synchronous compatibility wrapper (for legacy SwiftUI Services view).
    @discardableResult
    static func importInto(accountID: UUID) -> Bool {
        guard let target = MusicAccounts.shared.accounts.first(where: { $0.id == accountID && $0.providerID == "qq" && $0.profileURL == nil }),
              let db = databaseURL, let data = query(db) else { return false }
        return MusicAccounts.shared.matches(target) && parseAndApply(data: data, accountID: accountID)
    }

    private static func parseAndApply(data: Data, accountID: UUID) -> Bool {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !rows.isEmpty else { return false }

        var folders: [Int: Folder] = [:]
        var songs: [Int: [AccountSong]] = [:]
        var order: [Int] = []
        var artBatch: [String: URL] = [:]

        for row in rows {
            guard let seq = row["folderSeq"] as? Int,
                  let name = row["folderName"] as? String,
                  let folderID = row["folderId"] as? Int,
                  let folderType = row["folderType"] as? Int,
                  let title = row["title"] as? String,
                  let songMid = row["songMid"] as? String, !songMid.isEmpty else { continue }

            // Cap non-personal auto folders (e.g. 最近播放) at 300 entries to keep persistence snappy
            if folderType == 0, (songs[seq]?.count ?? 0) >= 300 {
                continue
            }

            if folders[seq] == nil {
                folders[seq] = Folder(seq: seq, name: name, id: folderID, folderType: folderType)
                order.append(seq)
            }
            let artist = (row["artist"] as? String ?? "")
                .replacingOccurrences(of: "\n", with: " / ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let album = row["album"] as? String ?? ""
            let url = "https://y.qq.com/n/ryqq/songDetail/\(songMid)"
            let song = AccountSong(title: title, url: url, artist: artist, album: album)
            if let albumMid = row["albumMid"] as? String, !albumMid.isEmpty,
               let art = URL(string: "https://y.qq.com/music/photo_new/T002R500x500M000\(albumMid).jpg") {
                artBatch[url] = art
            }
            songs[seq, default: []].append(song)
        }

        if !artBatch.isEmpty {
            OnlinePlayback.shared.cacheArtworkBatch(artBatch)
        }

        let playlists = order.compactMap { seq -> AccountPlaylist? in
            guard let folder = folders[seq], !(songs[seq]?.isEmpty ?? true) else { return nil }
            return AccountPlaylist(title: folder.name, url: "melt://qq/folder/\(folder.seq)")
        }
        guard !playlists.isEmpty else { return false }

        var keyed: [String: [AccountSong]] = [:]
        for seq in order {
            guard let folder = folders[seq], let listSongs = songs[seq], !listSongs.isEmpty else { continue }
            keyed["melt://qq/folder/\(folder.seq)"] = listSongs
        }
        var seen = Set<String>()
        var all: [AccountSong] = []
        for seq in order where (folders[seq]?.folderType ?? 0) == 1 {
            for song in songs[seq] ?? [] where seen.insert(song.id).inserted {
                all.append(song)
            }
        }
        if all.isEmpty {
            for seq in order {
                for song in songs[seq] ?? [] where seen.insert(song.id).inserted {
                    all.append(song)
                }
            }
        }

        return MusicAccounts.shared.applyLocalQQ(accountID: accountID, playlists: playlists, songsByPlaylist: keyed, allSongs: all)
    }

    nonisolated private static func query(_ db: URL) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [
            "-readonly", "-json", db.path,
            """
            select n.seq as folderSeq, n.folderName as folderName, n.folderid as folderId,
                   n.foldertype as folderType,
                   s.name as title, s.singer as artist, s.album as album,
                   s.K_SONG_RESERVE1 as songMid, s.K_SONG_RESERVE9 as albumMid
            from NEWFOLDERS n
            join NEWFOLDERSONGS f on f.seq = n.seq
            join SONGS s on s.id = f.id
            where n.foldertype = 1 or (n.foldertype = 0 and n.folderName = '最近播放')
            order by n.foldertype desc, n.seq, f.addtime desc
            """
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return data
    }
}
