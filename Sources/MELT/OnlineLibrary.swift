import SwiftUI
import WebKit

/// Reads a personal playlist page inside the account's own persistent web session
/// and turns it into library songs. No cookies leave WebKit.
@MainActor final class PlaylistImportService {
    static let shared = PlaylistImportService()
    private var running: Set<UUID> = []
    private var attempted: Set<UUID> = []

    func importMissing(accountID: UUID, force: Bool = false) {
        guard force || !attempted.contains(accountID) else { return }
        guard !running.contains(accountID),
              let account = MusicAccounts.shared.accounts.first(where: { $0.id == accountID }),
              account.providerID == "qq" || account.providerID == "netease" else { return }
        let pending = account.playlists.filter { account.importedCount(for: $0) == 0 && $0.url.hasPrefix("https://") }
        guard !pending.isEmpty else { return }
        running.insert(accountID)
        attempted.insert(accountID)
        Task {
            var done = 0
            for playlist in pending {
                if Task.isCancelled { break }
                MusicAccounts.shared.note(tr("正在读取歌单 \(done + 1)/\(pending.count)…", "Reading playlist \(done + 1)/\(pending.count)…"), accountID: accountID)
                let songs = await self.fetch(playlist, account: account)
                if !songs.isEmpty { MusicAccounts.shared.storePlaylistSongs(songs, playlist: playlist, accountID: accountID) }
                done += 1
            }
            MusicAccounts.shared.note(done == pending.count ? tr("已同步 \(done) 个歌单", "Synced \(done) playlists") : tr("部分歌单未能读取，可稍后重试"), accountID: accountID)
            self.running.remove(accountID)
        }
    }

    func fetch(_ playlist: AccountPlaylist, account: MusicAccount) async -> [AccountSong] {
        guard let url = URL(string: playlist.url) else { return [] }
        return await fetchPage(url, account: account).songs
    }

    /// Works for QQ Music, NetEase, Kugou and Soda share/playlist pages; the page
    /// is loaded inside the account's own web session so a login still applies.
    func fetchPage(_ url: URL, account: MusicAccount) async -> (title: String, songs: [AccountSong]) {
        guard url.scheme == "https" else { return ("", []) }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 1000, height: 760), configuration: configuration)
        browser.load(URLRequest(url: url))
        var collected: [String: AccountSong] = [:]
        var title = ""
        for tick in 0..<24 {
            do { try await Task.sleep(for: .milliseconds(450)) } catch { break }
            if tick > 2 { _ = try? await browser.evaluateJavaScript(Self.scrollScript) }
            if title.isEmpty, let raw = try? await browser.evaluateJavaScript(Self.titleScript) as? String {
                title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard let rows = try? await browser.evaluateJavaScript(Self.extractScript) as? [[String: String]] else { continue }
            for row in rows {
                guard let name = row["title"], !name.isEmpty, let link = row["url"], URL(string: link) != nil else { continue }
                if collected[link] == nil {
                    collected[link] = AccountSong(title: name, url: link,
                                                   artist: row["artist"] ?? "",
                                                   album: row["album"] ?? "")
                }
                if let art = row["artwork"], let image = URL(string: art), image.scheme == "https" {
                    OnlinePlayback.shared.cacheArtwork(image, for: link)
                }
            }
            if collected.count >= 500 { break }
        }
        browser.stopLoading()
        if account.providerID == "kugou", let cut = title.firstIndex(of: "_") { title = String(title[..<cut]) }
        return (title, Array(collected.values))
    }

    private static let scrollScript = #"""
    (() => {
      let doc = document;
      try { if (document.querySelector('iframe#g_iframe')?.contentDocument) doc = document.querySelector('iframe#g_iframe').contentDocument; } catch (_) {}
      window.scrollTo(0, document.body.scrollHeight);
      const inner = doc.scrollingElement || doc.documentElement;
      if (inner) inner.scrollTop = inner.scrollHeight;
    })()
    """#

    private static let titleScript = #"""
    (() => {
      let doc = document;
      try {
        const frame = document.querySelector('iframe#g_iframe');
        if (frame?.contentDocument) doc = frame.contentDocument;
      } catch (_) {}
      return (doc.title || '').trim().replace(/\s*[-_|]\s*(QQ音乐|网易云音乐|酷狗音乐|汽水音乐).*$/, '');
    })()
    """#

    private static let extractScript = #"""
    (() => {
      let doc = document;
      try {
        const frame = document.querySelector('iframe#g_iframe');
        if (frame?.contentDocument) doc = frame.contentDocument;
      } catch (_) {}
      const host = location.hostname;
      let songPatterns = ['/songDetail/'];
      let artistPatterns = ['/singer/'];
      let albumPatterns = ['/albumDetail/'];
      if (host.includes('music.163.com')) {
        songPatterns = ['/song?id=']; artistPatterns = ['/artist?id=']; albumPatterns = ['/album?id='];
      } else if (host.includes('kugou.com')) {
        songPatterns = ['/song/', '/mixsong/']; artistPatterns = ['/singer/', '/singerlist/']; albumPatterns = ['/album/', '/albums/'];
      } else if (host.includes('douyin.com')) {
        songPatterns = ['/track/', '/share/track', '/share/music']; artistPatterns = []; albumPatterns = [];
      } else if (!host.includes('qq.com')) {
        songPatterns = ['/song', '/track', '/musicDetail']; artistPatterns = []; albumPatterns = [];
      }
      const clean = img => {
        const src = img.currentSrc || img.src || '';
        return src.startsWith('http') && !/logo|favicon|icon|sprite|avatar|default|placeholder|loading|qrcode/i.test(src + ' ' + (img.className || ''));
      };
      const matches = (href, patterns) => patterns.some(p => href.includes(p));
      const rows = [];
      for (const a of [...doc.querySelectorAll('a[href]')]) {
        if (!matches(a.href, songPatterns)) continue;
        let title = a.textContent.trim().replace(/\s+/g, ' ').replace(/^\d+\s+/, '');
        let artist = '';
        if (host.includes('kugou.com')) {
          const attr = (a.getAttribute('title') || '').trim();
          const dash = attr.indexOf(' - ');
          if (dash > 0) { artist = attr.slice(0, dash).trim(); title = attr.slice(dash + 3).trim(); }
        }
        if (!title || title.length < 2) continue;
        let node = a.parentElement, depth = 0;
        while (node && depth < 6 && !artistPatterns.some(p => node.querySelector(`a[href*="${p}"]`))) { node = node.parentElement; depth++; }
        const row = node || a.parentElement;
        if (!artist && row && artistPatterns.length) { artist = [...row.querySelectorAll('a[href]')].filter(e => matches(e.href, artistPatterns)).map(e => e.textContent.trim()).join(' / '); }
        const album = row && albumPatterns.length ? row.querySelector('a[href*="' + albumPatterns[0] + '"]')?.textContent.trim() || '' : '';
        const artwork = row ? [...row.querySelectorAll('img')].find(clean)?.currentSrc || [...row.querySelectorAll('img')].find(clean)?.src || '' : '';
        rows.push({title, url: a.href, artist, album, artwork});
      }
      return rows;
    })()
    """#
}

/// Library surface for songs that live in the connected services.
struct OnlineLibraryView: View {
    let player: Player
    let search: String
    @ObservedObject private var store = MusicAccounts.shared
    @ObservedObject private var online = OnlinePlayback.shared
    @State private var accountID: UUID?
    @State private var playlistID: String?
    @State private var loading: Set<String> = []
    @State private var showLinkSheet = false

    private var accounts: [MusicAccount] {
        store.accounts.filter { $0.providerID != "local" && ($0.nickname != nil || !$0.playlists.isEmpty) }
    }
    private var account: MusicAccount? { accounts.first { $0.id == accountID } ?? accounts.first }
    private var playlist: AccountPlaylist? { account?.playlists.first { $0.id == playlistID } }
    private var songs: [AccountSong] {
        guard let account else { return [] }
        let base = playlist.map { account.playlistSongs?[$0.id] ?? [] } ?? account.importedSongs
        guard !search.isEmpty else { return base }
        return base.filter { "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if accounts.isEmpty {
                ContentUnavailableView {
                    Label("还没有在线音乐", systemImage: "music.note.list")
                } description: {
                    Text("在「音乐服务」里登录 QQ 音乐或网易云音乐，个人歌单会自动进入资料库。")
                } actions: {
                    Button("粘贴歌单链接") { showLinkSheet = true }.buttonStyle(ServicePillStyle())
                }
            } else {
                accountBar
                HStack(alignment: .top, spacing: 22) {
                    if let account, !account.playlists.isEmpty {
                        playlistColumn(account)
                            .frame(width: 286)
                    }
                    songColumn
                }
            }
        }
        .padding(.top, 2)
        .onAppear { if accountID == nil { accountID = account?.id } }
        .onChange(of: accountID) { _, _ in playlistID = nil }
        .sheet(isPresented: $showLinkSheet) {
            PlaylistLinkSheet(player: player) { id in
                accountID = id
                playlistID = nil
            }
        }
    }

    private var accountBar: some View {
        HStack(spacing: 8) {
            ForEach(accounts) { value in
                Button {
                    accountID = value.id
                    store.select(value.id, provider: value.providerID)
                } label: {
                    HStack(spacing: 8) {
                        ServiceIcon(providerID: value.providerID, size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(value.nickname ?? tr(value.label)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text(value.statsLine).font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .background(Capsule().fill(.primary.opacity(account?.id == value.id ? 0.09 : 0.035)))
                    .overlay(Capsule().strokeBorder(.primary.opacity(account?.id == value.id ? 0.12 : 0.05), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button("粘贴歌单链接") { showLinkSheet = true }.buttonStyle(ServiceQuietStyle())
        }
        .padding(.horizontal, 26)
    }

    private func playlistColumn(_ account: MusicAccount) -> some View {
        ScrollView {
            LazyVStack(spacing: 3) {
                ForEach(account.playlists) { list in
                    let count = account.importedCount(for: list)
                    Button {
                        playlistID = list.id
                        if count == 0 { load(list, account: account) }
                    } label: {
                        HStack(spacing: 11) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.27, blue: 0.40), Color(red: 0.16, green: 0.15, blue: 0.23)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 38, height: 38)
                                .overlay(Image(systemName: "music.note.list").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(libraryTitle(list.title)).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                Text(loading.contains(list.id) ? tr("正在读取…") : (count == 0 ? tr("等待读取") : songsLabel(count)))
                                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            if loading.contains(list.id) { ProgressView().controlSize(.small) }
                        }
                        .padding(.horizontal, 10).frame(height: 56)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.primary.opacity(playlistID == list.id ? 0.07 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 18)
        }
        .scrollIndicators(.never)
    }

    private var songColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(playlist.map { libraryTitle($0.title) } ?? tr("全部歌曲")).font(.system(size: 24, weight: .bold)).lineLimit(1)
                Text(songsLabel(songs.count)).font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let account, !songs.isEmpty {
                    if MusicProviderRegistry.shared.canPlay(account.providerID) {
                        Button("播放全部") { play(songs[0], in: songs, account: account) }.buttonStyle(ServicePillStyle())
                    } else {
                        Text(tr("主页播放功能尚未接入", "Homepage playback isn't wired up yet."))
                            .font(.system(size: 10.5)).foregroundStyle(.tertiary)
                    }
                }
            }
            if songs.isEmpty {
                Text(loading.isEmpty ? tr("选择一个歌单开始读取，或在音乐服务中刷新账号。") : tr("正在读取歌单…"))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(songs) { song in
                            OnlineSongRow(song: song, current: online.current?.id == song.id, playing: online.current?.id == song.id && online.playing) {
                                play(song, in: songs, account: account)
                            }
                        }
                    }
                    .padding(.bottom, 18)
                }
                .scrollIndicators(.never)
            }
        }
        .padding(.trailing, 20)
    }

    private func load(_ list: AccountPlaylist, account: MusicAccount) {
        guard !loading.contains(list.id) else { return }
        loading.insert(list.id)
        Task {
            let songs = await PlaylistImportService.shared.fetch(list, account: account)
            if !songs.isEmpty { store.storePlaylistSongs(songs, playlist: list, accountID: account.id) }
            loading.remove(list.id)
        }
    }

    private func play(_ song: AccountSong, in queue: [AccountSong], account: MusicAccount?) {
        guard let account else { return }
        online.play(song, account: account, local: player, queue: queue)
    }
}

private struct OnlineSongRow: View {
    let song: AccountSong
    let current: Bool
    let playing: Bool
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                OnlineArtwork(song: song).frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        .foregroundStyle(current ? Color.accentColor : Color.primary)
                    Text("\(song.artist)\(song.album.isEmpty ? "" : " · \(song.album)")")
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .opacity(hovering || current ? 1 : 0.45)
            }
            .padding(.horizontal, 10).frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.primary.opacity(hovering ? 0.05 : 0) ))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// 资料库 page: online services first, local files second.
struct LibraryPage: View {
    let player: Player
    let tracks: [Track]
    @Binding var search: String
    let importMusic: () -> Void
    let loadDemo: () -> Void
    @ObservedObject private var store = MusicAccounts.shared
    @State private var mode = "online"

    private var hasOnline: Bool {
        store.accounts.contains { $0.providerID != "local" && ($0.nickname != nil || !$0.playlists.isEmpty) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if hasOnline && !tracks.isEmpty {
                QuietSegmented(options: [("online", tr("在线音乐")), ("local", tr("本地音乐"))], selection: $mode)
                    .padding(.horizontal, 26).padding(.bottom, 12)
            }
            if hasOnline && (mode == "online" || tracks.isEmpty) {
                OnlineLibraryView(player: player, search: search)
            } else if tracks.isEmpty {
                ContentUnavailableView {
                    Label("让音乐进入 MELT", systemImage: "opticaldisc")
                } description: {
                    Text("导入本地音频，或在音乐服务里登录平台账号。")
                } actions: {
                    Button("选择音乐文件…", action: importMusic)
                    Button("体验演示专辑", action: loadDemo)
                }
            } else {
                LibraryView(tracks: tracks, player: player, search: $search, home: false)
            }
        }
        .onAppear { mode = tracks.isEmpty ? "online" : mode }
    }
}


struct PlaylistLinkSheet: View {
    let player: Player
    var suggestedProvider: String? = nil
    let onImported: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var busy = false
    @State private var note: String?
    @State private var previewTitle = ""
    @State private var previewSongs: [AccountSong] = []
    @State private var parsedURL: URL?

    private var normalized: String {
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("http://") { return "https://" + value.dropFirst("http://".count) }
        if value.hasPrefix("https://") { return value }
        return value.isEmpty ? "" : "https://" + value
    }

    private var host: String? { URL(string: normalized)?.host?.lowercased() }

    /// Host decides the provider. An unknown host is rejected instead of guessed.
    private var providerID: String? {
        guard let host else { return nil }
        let hosts: [(String, [String])] = [
            ("qq", ["y.qq.com", "qq.com"]),
            ("netease", ["music.163.com", "163.com"]),
            ("kugou", KugouProvider.acceptedHosts),
            ("soda", SodaProvider.acceptedHosts)
        ]
        return hosts.first { _, list in list.contains { host == $0 || host.hasSuffix("." + $0) } }?.0
    }

    private var providerName: String {
        MusicProviderRegistry.shared.adapter(providerID ?? "")?.displayName ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("粘贴歌单链接").font(.system(size: 19, weight: .semibold))
            Text("支持 QQ 音乐、网易云音乐、酷狗、汽水的公开或已登录歌单页。只解析页面里可公开访问的内容，不代表已绑定账号，也不会因此获得播放能力。")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if let id = providerID { ServiceIcon(providerID: id, size: 24) }
                TextField("https://…", text: $link)
                    .textFieldStyle(.plain).font(.system(size: 12.5, design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.8))
                    .onChange(of: link) { _, _ in previewSongs = []; previewTitle = ""; note = nil }
            }
            if let note { Text(note).font(.system(size: 11.5)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }

            if !previewSongs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(previewTitle) · \(previewSongs.count)").font(.system(size: 11, weight: .medium))
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(previewSongs.prefix(80)) { song in
                                HStack(spacing: 8) {
                                    Text(song.title).font(.system(size: 11)).lineLimit(1)
                                    Text(song.artist).font(.system(size: 9.5)).foregroundStyle(.tertiary).lineLimit(1)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 210)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("取消") { dismiss() }.buttonStyle(ServiceQuietStyle())
                if previewSongs.isEmpty {
                    Button(busy ? "正在读取…" : "读取链接") { read() }
                        .buttonStyle(ServicePillStyle())
                        .disabled(busy || normalized.isEmpty || providerID == nil)
                } else {
                    Button("加入资料库") { commit() }.buttonStyle(ServicePillStyle())
                }
            }
        }
        .padding(24)
        .frame(width: 500)
        .onAppear {
            if let suggestedProvider, providerID == nil, link.isEmpty,
               let adapter = MusicProviderRegistry.shared.adapter(suggestedProvider) {
                link = adapter.website.absoluteString
            }
        }
    }

    private func read() {
        guard let url = URL(string: normalized), let id = providerID else { return }
        let store = MusicAccounts.shared
        let account = store.current(id) ?? store.add(id)
        busy = true; note = nil; previewSongs = []; previewTitle = ""
        Task {
            let page = await PlaylistImportService.shared.fetchPage(url, account: account)
            busy = false
            guard !page.songs.isEmpty else {
                note = tr("没有读到歌曲：可能不是歌单页、需要先在「音乐服务」里登录该平台，或页面结构已变化。",
                          "No songs parsed: the link may not be a playlist page, the session may need a sign-in, or the page layout changed.")
                return
            }
            previewTitle = page.title.isEmpty ? tr("\(providerName) 歌单", "\(providerName) playlist") : page.title
            previewSongs = page.songs
            parsedURL = url
        }
    }

    private func commit() {
        guard let id = providerID, let url = parsedURL else { return }
        let store = MusicAccounts.shared
        let account = store.current(id) ?? store.add(id)
        let list = AccountPlaylist(title: previewTitle, url: url.absoluteString)
        store.addPlaylist(list, accountID: account.id)
        store.storePlaylistSongs(previewSongs, playlist: list, accountID: account.id)
        store.select(account.id, provider: id)
        store.note(tr("已导入 \(previewSongs.count) 首歌 · 仅可浏览", "Imported \(previewSongs.count) songs · read-only"), accountID: account.id)
        onImported(account.id)
        dismiss()
    }
}
