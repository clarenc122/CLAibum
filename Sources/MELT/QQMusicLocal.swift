import Foundation

/// Reads the playlists that the official QQ Music desktop app already keeps on
/// this Mac. The database is opened read-only; nothing is written back.
@MainActor
enum QQMusicLocal {
    struct Folder { let seq: Int; let name: String; let id: Int }
    struct Row {
        let folderSeq: Int
        let title: String
        let artist: String
        let album: String
        let songMid: String
        let albumMid: String
    }

    static var databaseURL: URL? {
        let path = NSHomeDirectory() + "/Library/Containers/com.tencent.QQMusicMac/Data/Library/Application Support/QQMusicMac/qqmusic.sqlite"
        return FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
    }

    /// Imports into the account only when the official app has personal folders.
    @discardableResult
    static func importInto(accountID: UUID) -> Bool {
        guard let db = databaseURL, let data = query(db),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !rows.isEmpty else { return false }

        var folders: [Int: Folder] = [:]
        var songs: [Int: [AccountSong]] = [:]
        var order: [Int] = []
        for row in rows {
            guard let seq = row["folderSeq"] as? Int,
                  let name = row["folderName"] as? String,
                  let folderID = row["folderId"] as? Int,
                  let title = row["title"] as? String,
                  let songMid = row["songMid"] as? String, !songMid.isEmpty else { continue }
            if folders[seq] == nil {
                folders[seq] = Folder(seq: seq, name: name, id: folderID)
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
                OnlinePlayback.shared.cacheArtwork(art, for: url)
            }
            songs[seq, default: []].append(song)
        }

        let playlists = order.compactMap { seq -> AccountPlaylist? in
            guard let folder = folders[seq] else { return nil }
            return AccountPlaylist(title: folder.name, url: "melt://qq/folder/\(folder.seq)")
        }
        let keyed = Dictionary(uniqueKeysWithValues: playlists.enumerated().compactMap { index, list -> (String, [AccountSong])? in
            guard index < order.count else { return nil }
            return (list.id, songs[order[index]] ?? [])
        })
        var seen = Set<String>()
        let all = keyed.values.flatMap { $0 }.filter { seen.insert($0.id).inserted }

        MusicAccounts.shared.applyLocalQQ(playlists: playlists, songsByPlaylist: keyed, allSongs: all)
        return true
    }

    private static func query(_ db: URL) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [
            "-readonly", "-json", db.path,
            """
            select n.seq as folderSeq, n.folderName as folderName, n.folderid as folderId,
                   s.name as title, s.singer as artist, s.album as album,
                   s.K_SONG_RESERVE1 as songMid, s.K_SONG_RESERVE9 as albumMid
            from NEWFOLDERS n
            join NEWFOLDERSONGS f on f.seq = n.seq
            join SONGS s on s.id = f.id
            where n.foldertype = 1
            order by n.seq, f.addtime desc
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
