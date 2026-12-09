import SwiftUI

struct AccountPlaylist: Codable, Identifiable, Equatable {
    var id: String { url }
    let title: String
    let url: String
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
        // Only clear cached library if switching from an already-bound distinct identity.
        let prevNick = accounts[index].nickname
        let prevURL = normalizedIdentityURL(accounts[index].profileURL)
        let nextURL = normalizedIdentityURL(profileURL)
        let differentNick = prevNick != nil && prevNick != nickname
        let differentURL = !prevURL.isEmpty && !nextURL.isEmpty && prevURL != nextURL && differentNick
        if differentNick || differentURL {
            accounts[index].playlists = []
            accounts[index].songs = []
            accounts[index].counts = [:]
            accounts[index].playlistSongs = [:]
        }
        accounts[index].nickname = String(nickname.prefix(100))
        accounts[index].profileURL = profileURL
        if let avatar { accounts[index].avatarURL = avatar }
        for list in playlists where !accounts[index].playlists.contains(where: { $0.id == list.id }) { accounts[index].playlists.append(list) }
        for song in songs where !accounts[index].songs.contains(where: { $0.id == song.id }) { accounts[index].songs.append(song) }
        accounts[index].counts.merge(counts) { _, new in new }
        accounts[index].updated = Date(); accounts[index].status = tr("已读取个人主页 · 网页会话")
        save()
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
    func storePlaylistSongs(_ songs: [AccountSong], playlist: AccountPlaylist, accountID: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        accounts[index].playlistSongs = accounts[index].playlistSongs ?? [:]
        accounts[index].playlistSongs?[playlist.id] = songs
        if accounts[index].songs.isEmpty {
            accounts[index].songs = songs
        }
        if accounts[index].updated == nil { accounts[index].updated = Date() }
        save()
    }
    func applyLocalQQ(playlists: [AccountPlaylist], songsByPlaylist: [String: [AccountSong]], allSongs: [AccountSong]) {
        guard let index = accounts.firstIndex(where: { $0.providerID == "qq" }) else { return }
        let webPlaylists = accounts[index].playlists.filter { $0.url.hasPrefix("http") }
        var merged = playlists
        for list in webPlaylists where !merged.contains(where: { $0.title == list.title }) { merged.append(list) }
        accounts[index].playlists = merged
        accounts[index].playlistSongs = (accounts[index].playlistSongs ?? [:])
        for (key, songs) in songsByPlaylist { accounts[index].playlistSongs?[key] = songs }
        accounts[index].songs = allSongs
        if accounts[index].nickname == nil || accounts[index].nickname == "QQ 音乐 · 本机" || accounts[index].nickname == "QQ Music · Local" { accounts[index].nickname = tr("QQ 音乐 · 本机") }
        accounts[index].counts["歌曲"] = String(allSongs.count)
        accounts[index].counts["歌单"] = String(playlists.count)
        accounts[index].updated = Date()
        accounts[index].status = tr("已从 QQ 音乐读取 \(playlists.count) 个歌单 · \(allSongs.count) 首歌",
                                     "Read \(playlists.count) playlists · \(allSongs.count) songs from QQ Music")
        active["qq"] = accounts[index].id
        save()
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
        accounts[index].status = text; save()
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
        for key in map.keys.sorted() {
            for song in (map[key] ?? []) where seen.insert(song.id).inserted {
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
