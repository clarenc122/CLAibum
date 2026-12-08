import SwiftUI
import MusicKit

@MainActor final class AppleMusicService: ObservableObject {
    @Published var songs: [Song] = []
    @Published var playlists: [Playlist] = []
    @Published var status = tr("尚未授权")
    @Published var busy = false
    @Published var error: String?
    @Published var hasMore = false
    func connect(more: Bool = false) async {
        guard !busy else { return }
        busy = true; error = nil; status = tr("等待系统音乐授权，请完成系统提示")
        defer { busy = false }
        let authorization = await MusicAuthorization.request()
        guard authorization == .authorized else {
            status = tr("未获得音乐资料库授权")
            songs = []; playlists = []; hasMore = false
            return
        }
        status = tr("已获系统授权，正在读取")
        do {
            var request = MusicLibraryRequest<Song>()
            request.limit = 100; request.offset = more ? songs.count : 0
            let response = try await request.response()
            if more { songs.append(contentsOf: response.items) } else { songs = Array(response.items) }
            hasMore = response.items.count == 100
            if !more {
                var listRequest = MusicLibraryRequest<Playlist>(); listRequest.limit = 100
                playlists = Array(try await listRequest.response().items)
            }
            status = tr("已读取 \(songs.count) 首歌曲 · \(playlists.count) 个歌单",
                          "Read \(songs.count) songs · \(playlists.count) playlists")
        } catch {
            status = tr("系统已授权，资料库读取失败")
            self.error = error.localizedDescription
        }
    }
    func play(_ song: Song) async {
        do {
            ApplicationMusicPlayer.shared.queue = .init(for: songs, startingAt: song)
            try await ApplicationMusicPlayer.shared.play()
        } catch { self.error = error.localizedDescription }
    }
    func play(_ playlist: Playlist) async {
        do {
            ApplicationMusicPlayer.shared.queue = .init(for: [playlist])
            try await ApplicationMusicPlayer.shared.play()
        } catch { self.error = error.localizedDescription }
    }
}

struct AppleMusicLibraryView: View {
    let localPlayer: Player
    @StateObject private var service = AppleMusicService()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Apple Music").font(.title.bold())
                Spacer()
                Button("暂停") { ApplicationMusicPlayer.shared.pause() }
                Button("完成") { ApplicationMusicPlayer.shared.pause(); dismiss() }
            }
            Text(service.status).foregroundStyle(.secondary)
            Text("使用系统音乐授权读取资料库。在线内容取决于账号权益；当前开发构建可能需要配置 MusicKit App ID 与签名。播放控制在此窗口内。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("授权并刷新资料库") { Task { await service.connect() } }.disabled(service.busy)
                if service.busy { ProgressView().controlSize(.small) }
            }
            if let error = service.error { Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            List {
                Section("歌单（最多显示 100 个）") {
                    ForEach(service.playlists) { playlist in
                        Button { localPlayer.pause(); Task { await service.play(playlist) } } label: {
                            Label(playlist.name, systemImage: "music.note.list")
                        }.buttonStyle(.plain)
                    }
                }
                Section("歌曲") {
                    ForEach(service.songs) { song in
                        Button { localPlayer.pause(); Task { await service.play(song) } } label: {
                            HStack { Image(systemName: "play.circle"); Text(song.title); Spacer(); Text(song.artistName).foregroundStyle(.secondary) }
                        }.buttonStyle(.plain)
                    }
                }
                if service.hasMore { Button("加载更多歌曲") { Task { await service.connect(more: true) } }.disabled(service.busy) }
            }
        }.padding(24).frame(width: 780, height: 620)
            .onDisappear { ApplicationMusicPlayer.shared.pause() }
    }
}
