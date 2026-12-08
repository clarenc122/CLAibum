import Foundation
@main struct AccountVerify {
    @MainActor static func main() {
        let suite = "MELT.AccountTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = UUID()
        defaults.set(legacy.uuidString, forKey: "webSession.qq")
        let store = MusicAccounts(defaults: defaults)
        precondition(store.current("qq")?.id == legacy, "Existing QQ session must migrate unchanged")
        let second = store.add("qq")
        precondition(second.id != legacy, "Accounts must have independent session identifiers")
        store.update(legacy, nickname: "First", profileURL: "https://y.qq.com/n/ryqq_v2/profile", avatar: nil, playlists: [.init(title: "First list", url: "https://y.qq.com/list/1")], songs: [], counts: ["歌曲":"239"])
        precondition(store.current("qq")?.nickname == nil, "Inactive account updates must not alter active account")
        store.update(second.id, nickname: "Second", profileURL: "https://y.qq.com/n/ryqq_v2/profile", avatar: nil, playlists: [], songs: [.init(title: "Second song", url: "https://y.qq.com/song/2", artist: "Artist", album: "Album")], counts: [:])
        precondition(store.current("qq")?.playlists.isEmpty == true, "Playlists must remain separate")
        let restored = MusicAccounts(defaults: defaults)
        precondition(restored.current("qq")?.id == second.id && restored.current("qq")?.songs.count == 1, "Selection and content must persist")
        restored.select(legacy, provider: "qq")
        precondition(restored.current("qq")?.counts["歌曲"] == "239", "Switch must restore selected account data")
        restored.clear(second.id)
        precondition(restored.current("qq")?.nickname == "First", "Clearing one account must preserve others")
        restored.update(legacy, nickname: "Different login", profileURL: "https://y.qq.com/n/ryqq_v2/profile", avatar: nil, playlists: [], songs: [], counts: [:])
        precondition(restored.current("qq")?.playlists.isEmpty == true && restored.current("qq")?.counts.isEmpty == true, "Changed identity must clear old data")
        print("PASS: 8 account migration, isolation, persistence and identity checks")
    }
}
