import Foundation
import Observation
#if !MELT_PORTABLE
import SwiftData
#endif

#if MELT_PORTABLE
@Observable
#else
@Model
#endif
final class Track: Identifiable {
    #if !MELT_PORTABLE
    @Attribute(.unique)
    #endif
    var id: String
    var title: String
    var artist: String
    var album: String
    var path: String
    var duration: Double
    #if !MELT_PORTABLE
    @Attribute(.externalStorage)
    #endif
    var artwork: Data?
    var favorite = false
    var added = Date()
    var lastPlayed: Date?
    var source = "local"
    init(path: String, title: String, artist: String, album: String, duration: Double, artwork: Data?) {
        self.id = URL(fileURLWithPath: path).standardizedFileURL.path
        self.path = path; self.title = title; self.artist = artist; self.album = album
        self.duration = duration; self.artwork = artwork
    }
}

enum RepeatMode: String, CaseIterable { case off, all, one }
struct QueueState {
    var ids: [String] = []
    var index = 0
    var repeatMode: RepeatMode = .off
    mutating func advance(automatic: Bool = true) -> String? {
        guard !ids.isEmpty else { return nil }
        index = max(0, min(index, ids.count - 1))
        if automatic && repeatMode == .one { return ids[index] }
        if index + 1 < ids.count { index += 1; return ids[index] }
        if repeatMode == .all { index = 0; return ids[0] }
        return nil
    }
}

enum AuthenticationState: String, CaseIterable {
    case notConnected, initializing, qrGenerating, waitingForScan, scanned, authenticating, cookieValidating, connected, syncing, sessionExpired, authorizationFailed, networkError, disconnected
}
struct ProviderCapabilities: Sendable {
    var qr = false
    var cookie = false
    var library = false
    var playback = false
}
protocol MusicProviderProtocol: Identifiable {
    var id: String { get }
    var name: String { get }
    var website: URL { get }
    var capabilities: ProviderCapabilities { get }
}
struct MusicProvider: MusicProviderProtocol {
    let id: String
    let name: String
    let website: URL
    let capabilities: ProviderCapabilities
    static let all: [MusicProvider] = [
        .init(id: "qq", name: "QQ 音乐", website: URL(string: "https://y.qq.com")!, capabilities: .init()),
        .init(id: "netease", name: "网易云音乐", website: URL(string: "https://music.163.com")!, capabilities: .init()),
        .init(id: "kugou", name: "酷狗音乐", website: URL(string: "https://www.kugou.com")!, capabilities: .init()),
        .init(id: "soda", name: "汽水音乐", website: URL(string: "https://music.douyin.com")!, capabilities: .init()),
        .init(id: "apple", name: "Apple Music", website: URL(string: "https://music.apple.com")!, capabilities: .init()),
        .init(id: "local", name: "本地音乐", website: URL(fileURLWithPath: "/"), capabilities: .init(library: true, playback: true))
    ]
}
