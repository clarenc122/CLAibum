import AppKit

/// One playable track inside a vinyl sleeve.
struct VinylTrack: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let urlString: String?
    let localPath: String?
    let providerID: String
    let accountID: UUID?

    var accountSong: AccountSong? {
        guard let urlString else { return nil }
        return AccountSong(title: title, url: urlString, artist: artist, album: album)
    }
}

/// A physical-style album in the vinyl room. Artwork is either a remote URL
/// (authorised provider artwork) or embedded local artwork.
struct VinylAlbum: Identifiable {
    let id: String
    let title: String
    var artist: String
    let providerID: String
    let accountID: UUID?
    let tracks: [VinylTrack]
    let artworkURL: URL?
    let artworkData: Data?
    let dominantColor: NSColor

    var primaryTrack: VinylTrack? { tracks.first }
    var sourceName: String {
        switch providerID {
        case "qq": return "QQ Music"
        case "netease": return "NetEase Cloud Music"
        case "kugou": return "Kugou Music"
        case "soda": return "Soda Music"
        case "apple": return "Apple Music"
        default: return "Local Music"
        }
    }
}

@MainActor
enum VinylLibrary {
    static func makeAlbums() -> [VinylAlbum] {
        var result: [VinylAlbum] = []
        for account in MusicAccounts.shared.accounts {
            guard account.providerID != "local" else { continue }
            let sourceSongs = account.importedSongs
            guard !sourceSongs.isEmpty else { continue }
            var order: [String] = []
            var groups: [String: [AccountSong]] = [:]
            for song in sourceSongs {
                let rawAlbum = song.album.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = (!rawAlbum.isEmpty && !rawAlbum.hasPrefix("未知")) ? rawAlbum : song.title
                guard !title.isEmpty else { continue }
                let key = "\(title)\u{0}\(song.artist)"
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(song)
            }
            for key in order {
                guard let songs = groups[key] else { continue }
                guard let first = songs.first else { continue }
                let rawAlbum = first.album.trimmingCharacters(in: .whitespacesAndNewlines)
                let albumTitle = (!rawAlbum.isEmpty && !rawAlbum.hasPrefix("未知")) ? rawAlbum : first.title
                result.append(VinylAlbum(
                    id: "\(account.id.uuidString)|\(albumTitle)|\(first.artist)",
                    title: albumTitle,
                    artist: first.artist.isEmpty ? albumTitle : first.artist,
                    providerID: account.providerID,
                    accountID: account.id,
                    tracks: songs.map {
                        VinylTrack(id: $0.id, title: $0.title, artist: $0.artist, album: albumTitle,
                                   urlString: $0.url, localPath: nil,
                                   providerID: account.providerID, accountID: account.id)
                    },
                    artworkURL: OnlinePlayback.shared.artworkURL(for: first.id),
                    artworkData: AppleMusicSyncManager.shared.artworkData(for: first.id),
                    dominantColor: .white
                ))
            }
        }

        var localOrder: [String] = []
        var localGroups: [String: [Track]] = [:]
        for track in LocalLibrary.tracks {
            let rawAlbum = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
            let album = (!rawAlbum.isEmpty && rawAlbum != "未命名专辑") ? rawAlbum : track.title
            guard !album.isEmpty else { continue }
            let key = "\(album)\u{0}\(track.artist)"
            if localGroups[key] == nil { localOrder.append(key) }
            localGroups[key, default: []].append(track)
        }
        for key in localOrder {
            guard let tracks = localGroups[key] else { continue }
            guard let first = tracks.first else { continue }
            let rawAlbum = first.album.trimmingCharacters(in: .whitespacesAndNewlines)
            let albumTitle = (!rawAlbum.isEmpty && rawAlbum != "未命名专辑") ? rawAlbum : first.title
            result.append(VinylAlbum(
                id: "local|\(albumTitle)|\(first.artist)",
                title: albumTitle,
                artist: first.artist,
                providerID: "local",
                accountID: nil,
                tracks: tracks.map {
                    VinylTrack(id: $0.id, title: $0.title, artist: $0.artist, album: albumTitle,
                               urlString: nil, localPath: $0.path,
                               providerID: "local", accountID: nil)
                },
                artworkURL: nil,
                artworkData: first.artwork,
                dominantColor: .white
            ))
        }
        return result
    }
}

/// Local library bridge: keeps the vinyl room independent from SwiftData
/// plumbing while still reading the user's real local tracks.
@MainActor
enum LocalLibrary {
    static var provider: (() -> [Track])?

    static var tracks: [Track] { provider?() ?? [] }
}
