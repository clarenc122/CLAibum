import SwiftUI

struct AccountPlaylist: Codable, Identifiable, Equatable {
    var id: String { url }
    let title: String
    let url: String

    /// True when this playlist represents the user's primary Favorites / Liked collection.
    var isFavoriteCollection: Bool {
        let lower = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        let markers = [
            "我喜欢", "喜欢的音乐", "我最喜欢", "我的收藏", "收藏歌曲",
            "喜爱歌曲", "最爱", "红心",
            "favorite songs", "favourite songs", "liked songs", "loved songs",
            "my favorites", "my favourites", "my likes",
        ]
        return markers.contains { lower.contains($0) }
    }
}
struct AccountSong: Codable, Identifiable, Equatable {
    var id: String { url }
    let title: String
    let url: String
    let artist: String
    let album: String
}
struct MusicAccount: Codable, Identifiable {
    var id: UUID
    let providerID: String
    var label: String
    var nickname: String?
    var profileURL: String?
    var avatarURL: String?
    var playlists: [AccountPlaylist] = []
    var songs: [AccountSong] = []
    /// Songs imported from each personal playlist, keyed by playlist URL.
    var playlistSongs: [String: [AccountSong]]? = [:]
    var counts: [String: String] = [:]
    var updated: Date?
    var status = tr("等待登录并读取资料")
}

@MainActor final class MusicAccounts: ObservableObject {
    static let shared = MusicAccounts()
    @Published private(set) var accounts: [MusicAccount] = []
    @Published var active: [String: UUID] = [:]
    @Published var error: String?
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: "musicAccounts.v1") {
            do { accounts = try JSONDecoder().decode([MusicAccount].self, from: data) }
            catch { self.error = tr("账号资料读取失败，原记录已保留。"); return }
        }
        if let data = defaults.data(forKey: "musicAccounts.active") { active = (try? JSONDecoder().decode([String: UUID].self, from: data)) ?? [:] }
        for provider in MusicProvider.all where provider.id != "local" {
            if !accounts.contains(where: { $0.providerID == provider.id }) {
                let legacyID = defaults.string(forKey: "webSession.\(provider.id)").flatMap(UUID.init(uuidString:)) ?? UUID()
                accounts.append(MusicAccount(id: legacyID, providerID: provider.id, label: tr("账号 1")))
            }
            if !accounts.contains(where: { $0.id == active[provider.id] && $0.providerID == provider.id }) { active[provider.id] = accounts.first(where: { $0.providerID == provider.id })?.id }
        }
        save()
    }
    func current(_ provider: String) -> MusicAccount? { accounts.first { $0.providerID == provider && $0.id == active[provider] } }
    func select(_ id: UUID, provider: String) {
        guard accounts.contains(where: { $0.id == id && $0.providerID == provider }) else { return }
        active[provider] = id; save()
    }
    func add(_ provider: String) -> MusicAccount {
        let value = MusicAccount(id: UUID(), providerID: provider, label: tr("账号 \(accounts.filter { $0.providerID == provider }.count + 1)", "Account \(accounts.filter { $0.providerID == provider }.count + 1)"))
        accounts.append(value); active[provider] = value.id; save(); return value
    }
    func rename(_ id: UUID, label: String) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        let clean = String(label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !clean.isEmpty else { return }; accounts[index].label = clean; save()
    }

    private func normalizedIdentityURL(_ raw: String?) -> String {
        guard let raw else { return "" }
        return raw
            .replacingOccurrences(of: "/#/", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            .lowercased()
    }

    func update(_ id: UUID, nickname: String, profileURL: String, avatar: String?, playlists: [AccountPlaylist], songs: [AccountSong], counts: [String: String]) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        var account = accounts[index]
        let previous = normalizedIdentityURL(account.profileURL)
        let next = normalizedIdentityURL(profileURL)
        let changed = account.providerID == "netease" && !previous.isEmpty && !next.isEmpty
            ? previous != next
            : account.nickname != nil && account.nickname != nickname
        if changed {
            account = MusicAccount(id: id, providerID: account.providerID, label: account.label)
        }
        account.nickname = String(nickname.prefix(100))
        account.profileURL = profileURL
        if let avatar { account.avatarURL = avatar }
        let favoriteIncoming = playlists.filter(\.isFavoriteCollection)
        let incoming = favoriteIncoming.isEmpty ? Array(playlists.prefix(1)) : favoriteIncoming
        if !incoming.isEmpty {
            // Keep existing local favorite folders (e.g. melt://qq/folder/*) + incoming favorite web playlists; drop random recommended playlists
            let localFavs = account.playlists.filter { !$0.url.hasPrefix("http") && $0.isFavoriteCollection }
            var listIDs = Set(localFavs.map(\.id))
            let dedupWeb = incoming.filter { listIDs.insert($0.id).inserted }
            account.playlists = localFavs + dedupWeb
            let validIDs = Set(account.playlists.map(\.id))
            if let existingMap = account.playlistSongs {
                account.playlistSongs = existingMap.filter { validIDs.contains($0.key) }
            }
        }
        if !songs.isEmpty {
            var songIDs = Set<String>()
            account.songs = songs.filter { songIDs.insert($0.id).inserted }
        }
        account.counts.merge(counts) { _, new in new }
        account.updated = Date()
        account.status = tr("已读取收藏歌单 · 网页会话")
        accounts[index] = account
        save()
    }
    func matches(_ snapshot: MusicAccount) -> Bool {
        accounts.contains { $0.id == snapshot.id && $0.providerID == snapshot.providerID &&
            $0.profileURL == snapshot.profileURL && $0.nickname == snapshot.nickname }
    }
    func clear(_ id: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[index].nickname = nil; accounts[index].profileURL = nil; accounts[index].avatarURL = nil
        accounts[index].playlists = []; accounts[index].songs = []; accounts[index].counts = [:]; accounts[index].playlistSongs = [:]; accounts[index].updated = nil; accounts[index].status = tr("已清除登录与账号资料"); save()
    }
    func addPlaylist(_ playlist: AccountPlaylist, accountID: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        if !accounts[index].playlists.contains(where: { $0.id == playlist.id }) { accounts[index].playlists.append(playlist) }
        save()
    }
    @discardableResult
    func storePlaylistSongs(_ songs: [AccountSong], playlist: AccountPlaylist, expected: MusicAccount) -> Bool {
        guard !songs.isEmpty, matches(expected),
              let index = accounts.firstIndex(where: { $0.id == expected.id }),
              accounts[index].playlists.contains(where: { $0.id == playlist.id }) else { return false }
        var account = accounts[index]
        if account.playlistSongs?[playlist.id] == songs { return true }
        if account.playlistSongs == nil { account.playlistSongs = [:] }
        account.playlistSongs?[playlist.id] = songs
        account.updated = Date()
        accounts[index] = account
        save()
        return true
    }
    @discardableResult
    func applyLocalQQ(accountID: UUID, playlists: [AccountPlaylist], songsByPlaylist: [String: [AccountSong]], allSongs: [AccountSong]) -> Bool {
        guard let index = accounts.firstIndex(where: { $0.id == accountID && $0.providerID == "qq" }) else { return false }
        var account = accounts[index]
        let favoriteLocal = playlists.filter(\.isFavoriteCollection)
        let effectiveLocal = favoriteLocal.isEmpty ? playlists : favoriteLocal

        // Keep only the user's Favorites collection — purge 最近播放 and random scraped web playlists.
        // If local "我喜欢" is present, avoid duplicating a truncated web "我喜欢" entry in the list.
        let hasLocalFav = !effectiveLocal.isEmpty
        let existingWebFavs = hasLocalFav
            ? []
            : account.playlists.filter { $0.url.hasPrefix("http") && $0.isFavoriteCollection }
        account.playlists = effectiveLocal + existingWebFavs

        var mergedPlaylistSongs: [String: [AccountSong]] = [:]
        for pl in existingWebFavs {
            if let cached = account.playlistSongs?[pl.id] {
                mergedPlaylistSongs[pl.id] = cached
            }
        }
        for pl in effectiveLocal {
            if let localSongs = songsByPlaylist[pl.id] {
                mergedPlaylistSongs[pl.id] = localSongs
            }
        }
        account.playlistSongs = mergedPlaylistSongs
        account.songs = allSongs
        if account.nickname == nil || account.nickname?.isEmpty == true {
            account.nickname = tr("QQ 音乐 · 本机")
        }
        let totalCount = account.importedSongs.count
        account.counts["歌曲"] = String(totalCount)
        account.counts["歌单"] = String(account.playlists.count)
        account.updated = Date()
        account.status = tr("已同步「我喜欢」收藏 · \(totalCount) 首歌",
                            "Synced Favorites · \(totalCount) songs")
        accounts[index] = account
        save()
        return true
    }

    /// Merges live QQ Music web Favorites ("我喜欢") on top of local qqmusic.sqlite songs
    /// so newly liked songs from phone/web appear immediately without losing existing covers or local tracks.
    @discardableResult
    func mergeWebQQFavorites(accountID: UUID, nickname: String?, avatar: String?, webSongs: [AccountSong]) -> Bool {
        guard !webSongs.isEmpty,
              let index = accounts.firstIndex(where: { $0.id == accountID && $0.providerID == "qq" }) else { return false }
        var account = accounts[index]
        if let nickname, !nickname.isEmpty {
            account.nickname = String(nickname.prefix(100))
        }
        if let avatar, !avatar.isEmpty {
            account.avatarURL = avatar
        }
        account.profileURL = "https://y.qq.com/n/ryqq_v2/profile"

        func canonicalID(_ song: AccountSong) -> String {
            OnlinePlayback.canonicalArtworkKey(for: song.id) ?? song.id
        }

        var seen = Set<String>()
        var merged: [AccountSong] = []
        // Put live web Favorites first so newly liked songs appear at the very front
        for song in webSongs {
            if seen.insert(canonicalID(song)).inserted {
                merged.append(song)
            }
        }
        for existing in account.importedSongs {
            if seen.insert(canonicalID(existing)).inserted {
                merged.append(existing)
            }
        }

        let favPlaylist = account.playlists.first(where: \.isFavoriteCollection)
            ?? AccountPlaylist(title: "我喜欢", url: "https://y.qq.com/n/ryqq_v2/profile/like/song")
        account.playlists = [favPlaylist]
        account.playlistSongs = [favPlaylist.id: merged]
        account.songs = merged
        account.counts["歌曲"] = String(merged.count)
        account.counts["歌单"] = "1"
        account.updated = Date()
        account.status = tr("已同步「我喜欢」收藏 · \(merged.count) 首歌",
                            "Synced Favorites · \(merged.count) songs")
        accounts[index] = account
        save()
        return true
    }
    func applyAppleMusic(nickname: String, playlists: [AccountPlaylist], songsByPlaylist: [String: [AccountSong]], allSongs: [AccountSong], status: String) {
        let index: Int
        if let existing = accounts.firstIndex(where: { $0.providerID == "apple" }) {
            index = existing
        } else {
            let created = add("apple")
            guard let createdIdx = accounts.firstIndex(where: { $0.id == created.id }) else { return }
            index = createdIdx
        }
        accounts[index].nickname = nickname
        accounts[index].playlists = playlists
        accounts[index].playlistSongs = songsByPlaylist
        accounts[index].songs = allSongs
        accounts[index].counts["歌曲"] = String(allSongs.count)
        accounts[index].counts["歌单"] = String(playlists.count)
        accounts[index].updated = Date()
        accounts[index].status = status
        active["apple"] = accounts[index].id
        save()
    }
    func note(_ text: String, accountID: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        guard accounts[index].status != text else { return }
        accounts[index].status = text
        if !text.hasSuffix("…") { save() }
    }
    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(accounts), forKey: "musicAccounts.v1")
            defaults.set(try JSONEncoder().encode(active), forKey: "musicAccounts.active")
        } catch { self.error = tr("账号资料保存失败：\(error.localizedDescription)", "Couldn't save account data: \(error.localizedDescription)") }
    }
}

extension MusicAccount {
    var importedSongs: [AccountSong] {
        var seen = Set<String>(); var result: [AccountSong] = []
        for song in songs where seen.insert(song.id).inserted { result.append(song) }
        let map = playlistSongs ?? [:]
        for pl in playlists {
            for song in (map[pl.id] ?? []) where seen.insert(song.id).inserted {
                result.append(song)
            }
        }
        return result
    }
    func importedCount(for playlist: AccountPlaylist) -> Int { (playlistSongs?[playlist.id] ?? []).count }
    var statsLine: String {
        let imported = importedSongs.count
        let declared = Int(counts["歌曲"] ?? "") ?? 0
        let total = imported > 0 ? imported : declared
        return tr("\(playlists.count) 个歌单 · \(total) 首歌",
                  "\(playlists.count) playlist\(playlists.count == 1 ? "" : "s") · \(total) song\(total == 1 ? "" : "s")")
    }
}

struct MusicAccountCard: View {
    let provider: MusicProvider
    let open: (MusicAccount, URL?) -> Void
    var bindCookie: ((MusicAccount) -> Void)? = nil
    @ObservedObject private var store = MusicAccounts.shared
    @Environment(\.colorScheme) private var scheme
    @State private var confirmClear = false
    @State private var pendingClear: MusicAccount?

    private var colors: MeltColors { meltColors(scheme) }
    private var accounts: [MusicAccount] { store.accounts.filter { $0.providerID == provider.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: MeltSpace.s) {
            if let account = store.current(provider.id) {
                identity(account)

                HStack(spacing: MeltSpace.xs) {
                    Button {
                        open(account, nil)
                    } label: {
                        Label(account.nickname == nil ? tr("登录并读取账号", "Sign in and read") : tr("打开账号 / 刷新资料", "Open account / Refresh"),
                              systemImage: account.nickname == nil ? "person.badge.key" : "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(ServicePillStyle())

                    Spacer(minLength: MeltSpace.xs)

                    Menu {
                        ForEach(accounts) { value in
                            Button {
                                store.select(value.id, provider: provider.id)
                            } label: {
                                if value.id == account.id { Label(value.nickname ?? tr(value.label), systemImage: "checkmark") }
                                else { Text(value.nickname ?? tr(value.label)) }
                            }
                        }
                        Divider()
                        Button(tr("添加账号", "Add account")) { open(store.add(provider.id), nil) }
                        if account.nickname != nil {
                            Button(tr("清除登录与资料…", "Clear sign-in and data…"), role: .destructive) {
                                pendingClear = account
                                confirmClear = true
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(colors.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(colors.hover))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(tr("切换或管理账号", "Switch or manage accounts"))
                }

                if let bindCookie {
                    HStack(spacing: MeltSpace.xs) {
                        Button(tr("扫码登录", "QR sign-in")) { open(account, MusicProviderRegistry.shared.loginURL(for: provider.id)) }
                            .buttonStyle(ServiceQuietStyle())
                        Text("·").foregroundStyle(colors.textTertiary)
                        Button(tr("粘贴 Cookie", "Paste cookie")) { bindCookie(account) }
                            .buttonStyle(ServiceQuietStyle())
                        Spacer(minLength: 0)
                    }
                }
            } else {
                Button(tr("连接账号", "Connect account")) { open(store.add(provider.id), nil) }
                    .buttonStyle(ServicePillStyle())
            }
            if let error = store.error {
                Text(error)
                    .font(MeltFont.caption).foregroundStyle(colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MeltSpace.m)
        .meltGlass(.solid, radius: MeltRadius.cardLarge)
        .confirmationDialog(tr("清除这个账号在 MELT 内的登录与缓存资料？", "Clear this account's sign-in and cached data in MELT?"),
                            isPresented: $confirmClear, titleVisibility: .visible) {
            Button(tr("清除", "Clear"), role: .destructive) {
                if let pendingClear { store.clear(pendingClear.id) }
                pendingClear = nil
            }
            Button(tr("取消", "Cancel"), role: .cancel) { pendingClear = nil }
        } message: {
            Text(tr("只在 MELT 内生效，不会注销平台账号。", "MELT only; your platform account stays signed in."))
        }
    }

    private func identity(_ account: MusicAccount) -> some View {
        HStack(alignment: .center, spacing: MeltSpace.s) {
            RemoteArtwork(url: account.avatarURL.flatMap(URL.init(string:)), maxPixel: 160) {
                Image(systemName: "person.fill").font(.system(size: 19)).foregroundStyle(colors.textTertiary)
            }
            .scaledToFill()
            .frame(width: 56, height: 56)
            .background(colors.surfaceSunken, in: Circle())
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(colors.separator, lineWidth: 0.8))

            VStack(alignment: .leading, spacing: 4) {
                Text(account.nickname ?? tr(account.label))
                    .font(MeltFont.cardTitle)
                    .foregroundStyle(colors.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle()
                        .fill(account.nickname == nil ? colors.textTertiary : colors.success)
                        .frame(width: 5, height: 5)
                    Text(account.nickname == nil ? tr("未登录", "Not signed in") : tr("已连接", "Connected"))
                        .font(MeltFont.caption)
                        .foregroundStyle(colors.textSecondary)
                    if account.nickname != nil {
                        Text("·").foregroundStyle(colors.textTertiary)
                        Text(account.statsLine)
                            .font(MeltFont.caption)
                            .foregroundStyle(colors.textSecondary)
                    }
                }
                if let updated = account.updated {
                    Text(updated.timeIntervalSinceNow > -60 ? tr("刚刚同步", "Updated just now") : tr("最近同步 ", "Updated ") + relativeUpdate(updated))
                        .font(MeltFont.micro)
                        .foregroundStyle(colors.textTertiary)
                }
                if !account.status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && account.status != "未登录" {
                    Text(account.status)
                        .font(MeltFont.micro)
                        .foregroundStyle(colors.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func relativeUpdate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: MeltLocale.isEnglish ? "en" : "zh-Hans")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
