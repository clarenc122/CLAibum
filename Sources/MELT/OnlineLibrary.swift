import SwiftUI
import WebKit

/// Reads a personal playlist page inside the account's own persistent web session
/// and turns it into library songs. No cookies leave WebKit.
@MainActor final class PlaylistImportService {
    static let shared = PlaylistImportService()
    private var running: Set<UUID> = []
    private var attempted: Set<UUID> = []
    private var pendingRefresh: Set<UUID> = []

    static func playlistsToImport(for account: MusicAccount, force: Bool) -> [AccountPlaylist] {
        let httpPlaylists = account.playlists.filter { $0.url.hasPrefix("https://") }
        let favorites = httpPlaylists.filter(\.isFavoriteCollection)
        let scoped = favorites.isEmpty ? Array(httpPlaylists.prefix(1)) : favorites
        return scoped.filter { pl in
            let existing = account.importedCount(for: pl)
            return force ? true : (existing == 0)
        }
    }

    func importMissing(accountID: UUID, force: Bool = false) {
        Task {
            _ = await importMissingAsync(accountID: accountID, force: force)
        }
    }

    @discardableResult
    func importMissingAsync(accountID: UUID, force: Bool = false) async -> (done: Int, totalSongs: Int) {
        if force {
            attempted.remove(accountID)
        }
        guard force || !attempted.contains(accountID) else { return (0, 0) }
        if running.contains(accountID) {
            if force { pendingRefresh.insert(accountID) }
            return (0, 0)
        }
        guard let account = MusicAccounts.shared.accounts.first(where: { $0.id == accountID }),
              account.providerID == "qq" || account.providerID == "netease" else { return (0, 0) }
        let pending = Self.playlistsToImport(for: account, force: force)
        guard !pending.isEmpty else { return (0, 0) }
        running.insert(accountID)
        attempted.insert(accountID)
        defer {
            self.running.remove(accountID)
            if self.pendingRefresh.remove(accountID) != nil { self.importMissing(accountID: accountID, force: true) }
        }
        var done = 0
        var totalSongs = 0
        for playlist in pending {
            if Task.isCancelled { break }
            MusicAccounts.shared.note(tr("正在读取歌单 \(done + 1)/\(pending.count)…", "Reading playlist \(done + 1)/\(pending.count)…"), accountID: accountID)
            let songs = await self.fetch(playlist, account: account)
            guard MusicAccounts.shared.matches(account) else { return (done, totalSongs) }
            if MusicAccounts.shared.storePlaylistSongs(songs, playlist: playlist, expected: account) {
                totalSongs += songs.count
                done += 1
            }
        }
        if done > 0 {
            let totalImported = MusicAccounts.shared.accounts.first(where: { $0.id == accountID })?.importedSongs.count ?? totalSongs
            MusicAccounts.shared.note(tr("已同步 \(done) 个歌单 · 共 \(totalImported) 首歌", "Synced \(done) playlists · \(totalImported) songs"), accountID: accountID)
        } else {
            MusicAccounts.shared.note(tr("部分歌单未能读取，可打开账号页登录后重试"), accountID: accountID)
        }
        return (done, totalSongs)
    }

    /// Syncs account profile + latest favorite songs from the platform's persistent WebKit session.
    /// Returns false if the platform session is not signed in.
    func syncAccountFromWeb(accountID: UUID) async -> Bool {
        guard let account = MusicAccounts.shared.accounts.first(where: { $0.id == accountID }) else { return false }
        if account.providerID == "qq" {
            let localOK = await QQMusicLocal.importIntoAsync(accountID: accountID)
            let webFavOK = await syncQQFavoritesFromWeb(accountID: accountID)
            let webRes = await importMissingAsync(accountID: accountID, force: true)
            if localOK || webFavOK || webRes.done > 0 || account.nickname != nil {
                return localOK || webFavOK || webRes.done > 0
            }
            return false
        }
        guard account.providerID == "netease" else { return false }

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        await PlatformSessionKeeper.shared.restore(into: configuration.websiteDataStore, accountID: account.id)
        let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 1000, height: 760), configuration: configuration)
        browser.load(URLRequest(url: URL(string: "https://music.163.com/")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))

        var synced = false
        for tick in 0..<22 {
            try? await Task.sleep(for: .milliseconds(420))
            if Task.isCancelled { break }
            if tick < 2 { continue }
            guard let res = try? await browser.callAsyncJavaScript(
                Self.neteaseAccountPlaylistsScript,
                arguments: [:],
                in: nil,
                contentWorld: .page
            ) as? [String: Any] else { continue }
            if (res["loggedIn"] as? Bool) == false {
                if tick > 10 { break }
                continue
            }
            guard let nickname = res["nickname"] as? String, !nickname.isEmpty,
                  let _ = res["profile"] as? String else { continue }
            guard MusicAccounts.shared.matches(account) else { break }
            ServiceBrowserModel.apply(res, to: account)
            synced = true
            break
        }
        browser.stopLoading()
        if synced {
            await PlatformSessionKeeper.shared.capture(from: configuration.websiteDataStore, accountID: account.id)
            _ = await importMissingAsync(accountID: account.id, force: true)
        }
        return synced
    }

    /// Pulls the user's live QQ Music "我喜欢" (Favorites) directly from their authenticated
    /// y.qq.com WebKit session, so songs liked on phone/web appear even if qqmusic.sqlite is stale.
    func syncQQFavoritesFromWeb(accountID: UUID) async -> Bool {
        guard let account = MusicAccounts.shared.accounts.first(where: { $0.id == accountID && $0.providerID == "qq" }) else { return false }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        await PlatformSessionKeeper.shared.restore(into: configuration.websiteDataStore, accountID: account.id)

        let cookies = await configuration.websiteDataStore.httpCookieStore.allCookies()
        let authNames: Set<String> = ["qqmusic_key", "qm_keyst", "wxrefresh_token", "p_skey"]
        let hasAuth = cookies.contains { c in
            let v = c.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return c.domain.contains("qq.com") && authNames.contains(c.name) && !v.isEmpty && v != "0"
        }
        guard hasAuth else { return false }

        let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 1040, height: 780), configuration: configuration)
        let profileURL = URL(string: "https://y.qq.com/n/ryqq_v2/profile/like/song")!
        browser.load(URLRequest(url: profileURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))

        var fetchedSongs: [AccountSong] = []
        var fetchedNickname: String?
        var fetchedAvatar: String?

        for tick in 0..<22 {
            try? await Task.sleep(for: .milliseconds(450))
            if Task.isCancelled { break }
            if tick < 2 { continue }
            if tick == 8 || tick == 14 {
                _ = try? await browser.evaluateJavaScript(Self.scrollScript)
            }
            guard let res = try? await browser.callAsyncJavaScript(
                Self.qqWebFavoritesScript,
                arguments: [:],
                in: nil,
                contentWorld: .page
            ) as? [String: Any] else { continue }
            if let nick = res["nickname"] as? String, !nick.isEmpty { fetchedNickname = nick }
            if let av = res["avatar"] as? String, !av.isEmpty { fetchedAvatar = av }
            if let rows = res["songs"] as? [[String: String]], !rows.isEmpty {
                let parsed = Self.parseExtractedRows(rows)
                if parsed.count > fetchedSongs.count {
                    fetchedSongs = parsed
                }
                if (res["source"] as? String) == "api" || parsed.count >= 25 {
                    break
                }
            }
        }
        browser.stopLoading()
        await PlatformSessionKeeper.shared.capture(from: configuration.websiteDataStore, accountID: account.id)

        guard !fetchedSongs.isEmpty else { return false }
        return MusicAccounts.shared.mergeWebQQFavorites(
            accountID: account.id,
            nickname: fetchedNickname,
            avatar: fetchedAvatar,
            webSongs: fetchedSongs
        )
    }

    func fetch(_ playlist: AccountPlaylist, account: MusicAccount) async -> [AccountSong] {
        guard let url = URL(string: playlist.url) else { return [] }
        return await fetchPage(url, account: account).songs
    }

    /// Works for QQ Music, NetEase, Kugou and Soda share/playlist pages; the page
    /// is loaded inside the account's own web session so a login still applies.
    func fetchPage(_ url: URL, account: MusicAccount) async -> (title: String, songs: [AccountSong]) {
        guard url.scheme == "https" else { return ("", []) }
        let host = (url.host ?? "").lowercased()

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        await PlatformSessionKeeper.shared.restore(into: configuration.websiteDataStore, accountID: account.id)
        let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 1000, height: 760), configuration: configuration)

        if host.contains("music.163.com"), let plID = Self.extractNeteasePlaylistID(url) {
            let entryURL = URL(string: "https://music.163.com/playlist?id=\(plID)") ?? url
            browser.load(URLRequest(url: entryURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
            // First try same-origin NetEase JSON API inside the authenticated WebKit origin
            for tick in 0..<12 {
                try? await Task.sleep(for: .milliseconds(420))
                if Task.isCancelled { browser.stopLoading(); return ("", []) }
                if tick < 2 { continue }
                if let apiRes = try? await browser.callAsyncJavaScript(
                    Self.neteasePlaylistAPIScript,
                    arguments: ["playlistId": plID],
                    in: nil,
                    contentWorld: .page
                ) as? [String: Any],
                   let rows = apiRes["songs"] as? [[String: String]],
                   !rows.isEmpty {
                    let parsed = Self.parseExtractedRows(rows)
                    let plTitle = (apiRes["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    browser.stopLoading()
                    return (plTitle, parsed)
                }
            }
        } else if host.contains("qq.com"), let disstid = Self.extractQQPlaylistID(url) {
            browser.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
            for tick in 0..<14 {
                try? await Task.sleep(for: .milliseconds(420))
                if Task.isCancelled { browser.stopLoading(); return ("", []) }
                if tick < 2 { continue }
                if let apiRes = try? await browser.callAsyncJavaScript(
                    Self.qqPlaylistAPIScript,
                    arguments: ["disstid": disstid],
                    in: nil,
                    contentWorld: .page
                ) as? [String: Any],
                   let rows = apiRes["songs"] as? [[String: String]],
                   !rows.isEmpty {
                    let parsed = Self.parseExtractedRows(rows)
                    let plTitle = (apiRes["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    browser.stopLoading()
                    return (plTitle, parsed)
                }
            }
        } else {
            browser.load(URLRequest(url: url))
        }

        // DOM + scroll fallback (works for Kugou, Soda, and any page whose API wasn't accessible)
        var collected: [String: AccountSong] = [:]
        var ordered: [AccountSong] = []
        var artBatch: [String: URL] = [:]
        var title = ""
        for tick in 0..<24 {
            do { try await Task.sleep(for: .milliseconds(450)) } catch { break }
            if tick > 2 { _ = try? await browser.evaluateJavaScript(Self.scrollScript) }
            if title.isEmpty, let raw = try? await browser.evaluateJavaScript(Self.titleScript) as? String {
                title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard let landed = browser.url else { continue }
            if host == "y.qq.com", let id = Self.extractQQPlaylistID(url),
               landed.host != host || Self.extractQQPlaylistID(landed) != id { break }
            if host == "music.163.com", let id = Self.extractNeteasePlaylistID(url),
               landed.host != host || Self.extractNeteasePlaylistID(landed) != id { break }
            guard let rows = try? await browser.evaluateJavaScript(Self.extractScript) as? [[String: String]] else { continue }
            for row in rows {
                guard let name = row["title"], !name.isEmpty, let link = row["url"], URL(string: link) != nil else { continue }
                if collected[link] == nil {
                    let song = AccountSong(title: name, url: link,
                                           artist: row["artist"] ?? "",
                                           album: row["album"] ?? "")
                    collected[link] = song
                    ordered.append(song)
                }
                if let art = row["artwork"], let image = URL(string: art), image.scheme == "https" {
                    artBatch[link] = image
                }
            }
            if ordered.count >= 500 { break }
        }
        browser.stopLoading()
        if !artBatch.isEmpty {
            OnlinePlayback.shared.cacheArtworkBatch(artBatch)
        }
        if account.providerID == "kugou", let cut = title.firstIndex(of: "_") { title = String(title[..<cut]) }
        return (title, ordered)
    }

    private static func parseExtractedRows(_ rows: [[String: String]]) -> [AccountSong] {
        var seen = Set<String>()
        var result: [AccountSong] = []
        var artBatch: [String: URL] = [:]
        for row in rows {
            guard let name = row["title"], !name.isEmpty,
                  let link = row["url"], URL(string: link) != nil,
                  seen.insert(link).inserted else { continue }
            result.append(AccountSong(
                title: name,
                url: link,
                artist: row["artist"] ?? "",
                album: row["album"] ?? ""
            ))
            if let art = row["artwork"],
               let image = URL(string: art.replacingOccurrences(of: "http://", with: "https://")),
               image.scheme == "https" {
                artBatch[link] = image
            }
        }
        if !artBatch.isEmpty {
            OnlinePlayback.shared.cacheArtworkBatch(artBatch)
        }
        return result
    }

    private static func extractNeteasePlaylistID(_ url: URL) -> String? {
        let str = url.absoluteString
        guard let range = str.range(of: #"id=(\d+)"#, options: .regularExpression) else { return nil }
        let matched = String(str[range])
        return matched.replacingOccurrences(of: "id=", with: "")
    }

    private static func extractQQPlaylistID(_ url: URL) -> String? {
        let str = url.absoluteString
        if let range = str.range(of: #"/playlist/(\d+)"#, options: .regularExpression) {
            return String(str[range]).replacingOccurrences(of: "/playlist/", with: "")
        }
        if let range = str.range(of: #"id=(\d+)"#, options: .regularExpression) {
            return String(str[range]).replacingOccurrences(of: "id=", with: "")
        }
        return nil
    }

    static let neteaseAccountPlaylistsScript = #"""
    return (async () => {
      try {
        let uid = (window.GUser && Number(window.GUser.userId)) || 0;
        let nick = (window.GUser && window.GUser.nickname) || '';
        let avatar = (window.GUser && window.GUser.avatarUrl) || '';
        if (location.hostname !== 'music.163.com' || !Number.isSafeInteger(uid) || uid <= 0) return { loggedIn: false };
        const resp = await fetch('/api/user/playlist?uid=' + uid + '&limit=100&offset=0&_t=' + Date.now(), { credentials: 'include', cache: 'no-store' });
        const json = await resp.json();
        if (Number(json.code) !== 200 || !Array.isArray(json.playlist) || Number(window.GUser?.userId) !== uid) return { loggedIn: false };
        const rawLists = json.playlist.filter(p => Number(p.id) > 0);
        // Only sync the user's own "喜欢的音乐" (specialType === 5) favorite collection
        const favLists = rawLists.filter(p =>
          Number(p.specialType) === 5 ||
          (Number(p.creator?.userId) === uid && /喜欢的音乐|我喜欢/.test(String(p.name || '')))
        );
        const picked = favLists.length > 0 ? favLists : rawLists.slice(0, 1);
        const playlists = picked.map(p => ({
          title: String(p.name || '我喜欢的音乐'),
          url: 'https://music.163.com/#/playlist?id=' + p.id
        }));
        if (!nick) nick = '网易云用户 ' + uid;
        return {
          loggedIn: true,
          nickname: String(nick),
          profile: 'https://music.163.com/#/user/home?id=' + uid,
          avatar: avatar ? String(avatar).replace(/^http:\/\//, 'https://') : null,
          counts: { '歌单': String(playlists.length) },
          playlists,
          songs: []
        };
      } catch (e) {
        return { loggedIn: false, error: String(e) };
      }
    })();
    """#

    static let neteasePlaylistAPIScript = #"""
    return (async () => {
      try {
        const id = playlistId;
        let data = null;
        for (const endpoint of [
          '/api/v6/playlist/detail?id=' + id + '&n=1000&_t=' + Date.now(),
          '/api/playlist/detail?id=' + id + '&_t=' + Date.now()
        ]) {
          try {
            const r = await fetch(endpoint, { credentials: 'include', cache: 'no-store' });
            const j = await r.json();
            if (j && j.playlist && Array.isArray(j.playlist.tracks) && j.playlist.tracks.length > 0) {
              data = j.playlist;
              break;
            }
            if (j && j.result && Array.isArray(j.result.tracks) && j.result.tracks.length > 0) {
              data = j.result;
              break;
            }
          } catch (_) {}
        }
        if (!data || String(data.id) !== String(id)) return { songs: [] };
        let tracks = Array.isArray(data.tracks) ? [...data.tracks] : [];
        const trackIds = Array.isArray(data.trackIds) ? data.trackIds.map(x => Number(x.id)).filter(Boolean) : [];
        const haveIds = new Set(tracks.map(t => Number(t.id)));
        const missing = trackIds.slice(0, 500).filter(tid => !haveIds.has(tid));
        for (let i = 0; i < missing.length; i += 100) {
          const chunk = missing.slice(i, i + 100);
          try {
            const r2 = await fetch('/api/song/detail?ids=' + encodeURIComponent(JSON.stringify(chunk)), { credentials: 'include', cache: 'no-store' });
            const j2 = await r2.json();
            if (Array.isArray(j2.songs)) tracks = tracks.concat(j2.songs);
          } catch (_) {}
        }
        if (trackIds.length) {
          const byID = new Map(tracks.map(t => [Number(t.id), t]));
          tracks = trackIds.slice(0, 500).map(id => byID.get(id)).filter(Boolean);
        }
        const songs = tracks.slice(0, 500).map(t => {
          const artists = Array.isArray(t.ar) ? t.ar : (Array.isArray(t.artists) ? t.artists : []);
          const album = t.al || t.album || {};
          const pic = (album.picUrl || '').replace(/^http:\/\//, 'https://');
          return {
            title: String(t.name || ''),
            url: 'https://music.163.com/#/song?id=' + t.id,
            artist: artists.map(a => a.name).filter(Boolean).join(' / '),
            album: String(album.name || ''),
            artwork: pic
          };
        }).filter(s => s.title.length > 0);
        return { title: String(data.name || ''), songs };
      } catch (e) {
        return { songs: [], error: String(e) };
      }
    })();
    """#

    private static let qqPlaylistAPIScript = #"""
    return (async () => {
      try {
        // Query live QQ Music API first so newly added songs beyond the initial 30 SSR items are always synced
        const payload = {
          req_0: {
            module: 'music.srfDissInfo.aiDissInfo',
            method: 'uniform_get_Dissinfo',
            param: { disstid: Number(disstid), enc_host_uin: '', tag: 1, userinfo: 1, song_begin: 0, song_num: 500 }
          }
        };
        try {
          const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg?_t=' + Date.now(), {
            method: 'POST',
            credentials: 'include',
            cache: 'no-store',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload)
          });
          const json = await resp.json();
          const data = json && json.req_0 && json.req_0.data;
          const list = (data && Array.isArray(data.songlist)) ? data.songlist : [];
          const dir = (data && data.dirinfo) || {};
          if (list.length > 0 && (dir.disstid == null || String(dir.disstid) === String(disstid))) {
            const songs = list.slice(0, 500).map(s => {
              const mid = s.mid || s.songmid || '';
              const albMid = (s.album && s.album.mid) || s.albummid || '';
              return {
                title: String(s.name || s.title || s.songname || ''),
                url: mid ? ('https://y.qq.com/n/ryqq/songDetail/' + mid) : '',
                artist: Array.isArray(s.singer) ? s.singer.map(a => a.name).filter(Boolean).join(' / ') : '',
                album: String((s.album && s.album.name) || s.albumname || ''),
                artwork: albMid ? ('https://y.qq.com/music/photo_new/T002R500x500M000' + albMid + '.jpg') : ''
              };
            }).filter(x => x.title && x.url);
            if (songs.length > 0) {
              return { title: String(dir.title || ''), songs };
            }
          }
        } catch (_) {}

        // Fallback to SSR __INITIAL_DATA__ if live API is unavailable
        const init = window.__INITIAL_DATA__;
        const initList = init && init.detail && Array.isArray(init.songlist) ? init.songlist : null;
        const detailID = init?.detail?.disstid ?? init?.detail?.id ?? init?.detail?.dirid;
        if (initList && initList.length > 0 && String(detailID) === String(disstid)) {
          return {
            title: String((init.detail && (init.detail.title || init.detail.dissname)) || ''),
            songs: initList.slice(0, 500).map(s => ({
              title: String(s.name || s.title || ''),
              url: 'https://y.qq.com/n/ryqq/songDetail/' + (s.mid || s.songmid),
              artist: (s.singer || []).map(a => a.name).filter(Boolean).join(' / '),
              album: String((s.album && s.album.name) || s.albumname || ''),
              artwork: (s.album && s.album.mid) ? ('https://y.qq.com/music/photo_new/T002R500x500M000' + s.album.mid + '.jpg') : ''
            })).filter(x => x.title && !x.url.endsWith('undefined'))
          };
        }
        return { songs: [] };
      } catch (e) {
        return { songs: [], error: String(e) };
      }
    })();
    """#

    /// Extracts the user's live QQ Music "我喜欢" songs via SSR __INITIAL_DATA__, live musicu.fcg API, or DOM.
    private static let qqWebFavoritesScript = #"""
    return (async () => {
      try {
        const heading = document.querySelector('.mod_profile h1,.profile__tit,.profile__name,h1.name__tit');
        let nickname = '';
        if (heading) {
          const clone = heading.cloneNode(true);
          clone.querySelectorAll('img,svg,button').forEach(el => el.remove());
          const txt = (clone.textContent || '').trim();
          if (txt && !/登录|扫码/.test(txt)) nickname = txt;
        }
        const avatarImg = [...document.querySelectorAll('img')].find(img => /profile.*(cover|avatar|pic)|avatar|head.*pic/i.test(img.className || ''));
        const avatar = avatarImg ? (avatarImg.currentSrc || avatarImg.src || '') : '';

        const mapSong = (s) => {
          const mid = s.mid || s.songmid || '';
          const albMid = (s.album && s.album.mid) || s.albummid || '';
          const singers = Array.isArray(s.singer) ? s.singer.map(a => a.name).filter(Boolean).join(' / ') : '';
          return {
            title: String(s.name || s.title || s.songname || ''),
            url: mid ? ('https://y.qq.com/n/ryqq/songDetail/' + mid) : '',
            artist: singers,
            album: String((s.album && s.album.name) || s.albumname || ''),
            artwork: albMid ? ('https://y.qq.com/music/photo_new/T002R500x500M000' + albMid + '.jpg') : ''
          };
        };

        // 1. Try finding the user's favorite disstid from __INITIAL_DATA__ and querying live musicu.fcg (up to 500 tracks)
        const init = window.__INITIAL_DATA__;
        let favDisstid = init?.mymusic?.[0]?.id || init?.likeSong?.disstid || init?.detail?.disstid || init?.dissid || null;
        if (!favDisstid && Array.isArray(init?.playlist)) {
          const favPl = init.playlist.find(p => /我喜欢|喜欢/.test(String(p.title || p.dissname || '')));
          if (favPl) favDisstid = favPl.disstid || favPl.id;
        }
        if (favDisstid && Number(favDisstid) > 0) {
          try {
            const payload = {
              req_0: {
                module: 'music.srfDissInfo.aiDissInfo',
                method: 'uniform_get_Dissinfo',
                param: { disstid: Number(favDisstid), enc_host_uin: '', tag: 1, userinfo: 1, song_begin: 0, song_num: 500 }
              }
            };
            const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg?_t=' + Date.now(), {
              method: 'POST',
              credentials: 'include',
              cache: 'no-store',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(payload)
            });
            const json = await resp.json();
            const list = json?.req_0?.data?.songlist;
            if (Array.isArray(list) && list.length > 0) {
              const songs = list.slice(0, 500).map(mapSong).filter(x => x.title && x.url);
              if (songs.length > 0) return { source: 'api', nickname, avatar, songs };
            }
          } catch (_) {}
        }

        // 2. Fallback to SSR __INITIAL_DATA__ songlist
        const initSongs = init?.songlist || init?.likeSong?.songlist || init?.detail?.songlist || [];
        if (Array.isArray(initSongs) && initSongs.length > 0) {
          const songs = initSongs.slice(0, 500).map(mapSong).filter(x => x.title && x.url);
          if (songs.length > 0) return { source: 'ssr', nickname, avatar, songs };
        }

        // 3. Fallback to live DOM rows on /profile/like/song
        const rows = [];
        const seen = new Set();
        for (const a of document.querySelectorAll('.mod_songlist .songlist__item a[href*="/songDetail/"], .songlist__list a[href*="/songDetail/"]')) {
          if (a.closest('aside,.mod_other,[class*="recommend"]')) continue;
          const m = a.pathname.match(/\/songDetail\/([^/?#]+)/);
          if (!m) continue;
          const url = 'https://y.qq.com/n/ryqq/songDetail/' + m[1];
          const title = (a.textContent || '').trim();
          if (!title || seen.has(url)) continue;
          seen.add(url);
          const row = a.closest('.songlist__item') || a.parentElement?.parentElement;
          const artist = row ? [...row.querySelectorAll('a[href*="/singer/"]')].map(el => (el.textContent || '').trim()).filter(Boolean).join(' / ') : '';
          const albumEl = row ? row.querySelector('a[href*="/albumDetail/"]') : null;
          const album = albumEl ? (albumEl.textContent || '').trim() : '';
          const albMatch = albumEl?.pathname?.match(/\/albumDetail\/([^/?#]+)/);
          const artwork = albMatch ? ('https://y.qq.com/music/photo_new/T002R500x500M000' + albMatch[1] + '.jpg') : '';
          rows.push({ title, url, artist, album, artwork });
        }
        return { source: 'dom', nickname, avatar, songs: rows };
      } catch (e) {
        return { source: 'err', songs: [], error: String(e) };
      }
    })();
    """#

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
      const selector = host === 'y.qq.com' ? '.mod_songlist .songlist__item a[href],.songlist__list .songlist__item a[href]'
        : host === 'music.163.com' ? '#song-list-pre-cache .m-table tbody tr a[href],.m-table tbody tr[id] a[href]' : 'a[href]';
      for (const a of doc.querySelectorAll(selector)) {
        if (a.closest('aside,.mod_other,[class*="recommend"]')) continue;
        if (selector !== 'a[href]' && a.hostname !== host) continue;
        if (!matches(a.href, songPatterns)) continue;
        let title = a.textContent.trim().replace(/\s+/g, ' ').replace(/^\d+\s+/, '');
        let artist = '';
        if (host.includes('kugou.com')) {
          const attr = (a.getAttribute('title') || '').trim();
          const dash = attr.indexOf(' - ');
          if (dash > 0) { artist = attr.slice(0, dash).trim(); title = attr.slice(dash + 3).trim(); }
        }
        if (!title || title.length < 1) continue;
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

    @State private var previewAccount: MusicAccount?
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
            previewAccount = account
        }
    }

    private func commit() {
        guard let id = providerID, let url = parsedURL else { return }
        let store = MusicAccounts.shared
        guard let account = previewAccount, account.providerID == id, store.current(id)?.id == account.id,
              store.matches(account) else {
            note = tr("账号已切换，请重新读取歌单。", "Account changed. Read the playlist again.")
            return
        }
        let list = AccountPlaylist(title: previewTitle, url: url.absoluteString)
        store.addPlaylist(list, accountID: account.id)
        store.storePlaylistSongs(previewSongs, playlist: list, expected: account)
        store.select(account.id, provider: id)
        store.note(tr("已导入 \(previewSongs.count) 首歌 · 仅可浏览", "Imported \(previewSongs.count) songs · read-only"), accountID: account.id)
        onImported(account.id)
        dismiss()
    }
}
