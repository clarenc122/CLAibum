import SwiftUI
import WebKit

/// Each provider owns an isolated, persistent WebKit session. No cookies are extracted.
@MainActor final class ServiceBrowserModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    let home: URL
    let account: MusicAccount
    let provider: MusicProvider
    @Published var loading = false
    @Published var syncing = false
    @Published var message: String?
    @Published var address = ""
    private var didAutoSyncNetease = false
    /// One-shot automatic binding after the platform's own sign-in completes.
    /// The user scans the QR once; MELT notices the session and finishes the
    /// profile/playlist import without asking for a second click.
    private var autoBindTask: Task<Void, Never>?
    private var autoBindDone = false
    private var autoGuidanceAt = Date.distantPast
    private var lastAutoZoomWidth: CGFloat = 0

    init(provider: MusicProvider, account: MusicAccount, startURL: URL? = nil) {
        self.provider = provider; self.account = account
        switch provider.id {
        case "qq":
            home = URL(string: "https://y.qq.com/n/ryqq_v2/profile")!
        case "netease":
            home = URL(string: "https://music.163.com/#/my/")!
        default:
            home = provider.website
        }
        let identifier = account.id
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: identifier)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        let initialURL = startURL ?? home
        Task { @MainActor [weak self] in
            guard let self else { return }
            await PlatformSessionKeeper.shared.restore(into: self.webView.configuration.websiteDataStore, accountID: identifier)
            self.webView.load(URLRequest(url: initialURL))
        }
    }

    func updateAutoZoom(for width: CGFloat) {
        guard width > 100, abs(width - lastAutoZoomWidth) > 2 else { return }
        lastAutoZoomWidth = width
        let targetWidth: CGFloat
        switch provider.id {
        case "netease": targetWidth = 1140
        case "qq": targetWidth = 1220
        default: targetWidth = 0
        }
        guard targetWidth > 0 else { return }
        let zoom = min(1.0, max(0.72, width / targetWidth))
        if abs(webView.pageZoom - zoom) > 0.01 {
            webView.pageZoom = zoom
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { loading = true; message = nil }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
        address = webView.url?.host ?? ""
        let store = webView.configuration.websiteDataStore
        let accID = account.id
        Task { @MainActor in
            await PlatformSessionKeeper.shared.capture(from: store, accountID: accID)
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    private func failed(_ error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        loading = false; message = error.localizedDescription
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loading = false; message = tr("页面进程已停止，请重新加载。") }
    private var popupWindow: NSWindow?

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        guard ["https", "http", "about", "blob"].contains(url.scheme?.lowercased() ?? "") else {
            message = tr("此链接需要外部应用。请使用‘浏览器打开’继续。"); decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard navigationAction.targetFrame == nil,
              let url = navigationAction.request.url,
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return nil }
        let host = url.host?.lowercased() ?? ""
        let isOAuthPopup = host.contains("weixin.qq.com")
            || host.contains("ptlogin2.qq.com")
            || host.contains("graph.qq.com")
            || host.contains("open.weixin")
        if isOAuthPopup {
            // Preserve window.opener so WeChat / QQ OAuth QR scan callbacks
            // complete cleanly instead of breaking in single-tab reload.
            let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 640), configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = tr("微信 / 平台扫码登录", "Platform Sign-In")
            win.isReleasedWhenClosed = false
            win.contentView = popup
            win.center()
            win.makeKeyAndOrderFront(nil)
            popupWindow?.close()
            popupWindow = win
            return popup
        }
        webView.load(navigationAction.request)
        return nil
    }
    func webViewDidClose(_ webView: WKWebView) {
        if webView !== self.webView {
            popupWindow?.close()
            popupWindow = nil
        }
    }

    private var boundNickname: String? {
        MusicAccounts.shared.accounts.first(where: { $0.id == account.id })?.nickname
    }

    /// Starts a lightweight watcher for the sheet's lifetime. It never invents
    /// a login: it waits for the real platform session cookie, then reads the
    /// profile that is already behind that session.
    func startAutoBindIfNeeded() {
        guard provider.id == "qq" || provider.id == "netease",
              autoBindTask == nil, !autoBindDone else { return }
        autoBindTask = Task { [weak self] in
            for _ in 0..<90 {
                try? await Task.sleep(for: .milliseconds(1000))
                guard !Task.isCancelled, let self else { return }
                if self.autoBindDone || self.boundNickname != nil {
                    self.autoBindDone = true
                    return
                }
                // Never interrupt an active WeChat / QQ OAuth login page or popup.
                let currentHost = self.webView.url?.host?.lowercased() ?? ""
                if self.popupWindow?.isVisible == true
                    || currentHost.contains("weixin.qq.com")
                    || currentHost.contains("ptlogin2.qq.com")
                    || currentHost.contains("graph.qq.com") {
                    continue
                }
                guard await self.hasProviderSessionCookie() else { continue }

                if self.provider.id == "qq" {
                    let profile = URL(string: "https://y.qq.com/n/ryqq_v2/profile")!
                    let onProfile = (self.webView.url?.path ?? "").contains("/n/ryqq_v2/profile")
                    if !onProfile {
                        if Date().timeIntervalSince(self.autoGuidanceAt) > 2.5 {
                            self.autoGuidanceAt = Date()
                            self.webView.load(URLRequest(url: profile))
                        }
                        continue
                    }
                    await self.readProfile(silent: true)
                    if self.boundNickname != nil {
                        self.autoBindDone = true
                        await PlatformSessionKeeper.shared.capture(from: self.webView.configuration.websiteDataStore, accountID: self.account.id)
                        NotificationCenter.default.post(
                            name: .meltServiceLoggedIn,
                            object: nil,
                            userInfo: ["providerID": "qq", "accountID": self.account.id]
                        )
                        self.message = tr("已自动绑定 \(self.boundNickname ?? "")，正在后台扫描最新收藏专辑…",
                                          "Bound \(self.boundNickname ?? "") — scanning latest favorite albums…")
                        return
                    }
                } else {
                    await self.refreshNetease(silent: true)
                    if self.boundNickname != nil {
                        self.autoBindDone = true
                        await PlatformSessionKeeper.shared.capture(from: self.webView.configuration.websiteDataStore, accountID: self.account.id)
                        NotificationCenter.default.post(
                            name: .meltServiceLoggedIn,
                            object: nil,
                            userInfo: ["providerID": "netease", "accountID": self.account.id]
                        )
                        self.message = tr("已自动绑定 \(self.boundNickname ?? "")，正在后台扫描最新收藏专辑…",
                                          "Bound \(self.boundNickname ?? "") — scanning latest favorite albums…")
                        return
                    }
                }
            }
        }
    }

    private func hasProviderSessionCookie() async -> Bool {
        let store = webView.configuration.websiteDataStore.httpCookieStore
        let host = provider.id == "qq" ? "qq.com" : "163.com"
        return await withCheckedContinuation { continuation in
            store.getAllCookies { cookies in
                let found: Bool
                if self.provider.id == "qq" {
                    // Require a real non-empty QQ or WeChat auth token (never bare guest uin=0).
                    let authNames: Set<String> = ["qqmusic_key", "qm_keyst", "wxrefresh_token", "p_skey"]
                    found = cookies.contains { cookie in
                        let val = cookie.value.trimmingCharacters(in: .whitespacesAndNewlines)
                        return cookie.domain.contains(host)
                            && authNames.contains(cookie.name)
                            && !val.isEmpty && val != "0"
                    }
                } else {
                    let names: Set<String> = ["MUSIC_U", "__csrf"]
                    found = cookies.contains { cookie in
                        let val = cookie.value.trimmingCharacters(in: .whitespacesAndNewlines)
                        return cookie.domain.contains(host)
                            && names.contains(cookie.name)
                            && !val.isEmpty
                    }
                }
                continuation.resume(returning: found)
            }
        }
    }

    func readProfile(silent: Bool = false) async {
        guard !loading else { return }
        guard MusicProviderRegistry.shared.canReadProfile(provider.id) else {
            if !silent {
                message = MusicProviderRegistry.shared.profile(provider.id)?.integration == .sessionOnly
                    ? tr("该平台没有公开的资料读取通道：MELT 只会保留这里的独立登录会话，曲目与歌单仍留在平台内。", "This service exposes no metadata channel: MELT keeps the isolated sign-in session here; tracks and playlists stay in the service.")
                    : tr("这个平台使用系统授权读取，不经过网页资料解析。请回到音乐服务页使用对应入口。", "This service reads through system authorisation, not a web page scrape. Use its entry on the Music Services page.")
            }
            return
        }
        do {
            guard let snapshot = MusicAccounts.shared.accounts.first(where: { $0.id == account.id }) else { return }
            let page = webView.url
            guard let payload = try await webView.evaluateJavaScript(Self.profileScript) as? [String: Any],
                  let nickname = payload["nickname"] as? String, !nickname.isEmpty,
                  let _ = payload["profile"] as? String else {
                if !silent { message = tr("未读到个人资料。请先登录并打开自己的个人主页，等待页面加载后重试。") }
                return
            }
            guard MusicAccounts.shared.matches(snapshot), webView.url == page else { return }
            Self.apply(payload, to: account)
            if provider.id == "netease" && !didAutoSyncNetease {
                didAutoSyncNetease = true
                await refreshNetease(silent: silent)
                return
            }
            PlaylistImportService.shared.importMissing(accountID: account.id)
            if !silent { message = tr("已更新 \(nickname) 的资料；可切换歌单标签或翻页继续读取。", "Updated \(nickname). Switch playlist tabs or pages to keep reading.") }
        } catch {
            if !silent { message = tr("读取失败，请刷新页面后重试。") }
        }
    }

    static let profileScript = #"""
    (() => {
      let doc = document, url = new URL(location.href), qq = url.hostname === 'y.qq.com';
      if (!qq && url.hostname === 'music.163.com') {
        const gu = window.GUser;
        if (gu && Number(gu.userId) > 0 && gu.nickname) {
          const base = {
            loggedIn: true,
            uid: String(gu.userId),
            nickname: String(gu.nickname),
            profile: 'https://music.163.com/#/user/home?id=' + gu.userId,
            avatar: gu.avatarUrl ? String(gu.avatarUrl).replace(/^http:\/\//, 'https://') : null,
            counts: {},
            playlists: [],
            songs: []
          };
          return base;
        }
        return null;
      }
      if (!qq || !/^\/n\/ryqq(?:_v2)?\/profile(?:\/(?:like\/(?:song|playlist)|create))?\/?$/.test(url.pathname)) return null;
      const visible = el => el && el.getClientRects().length > 0;
      const heading = [...doc.querySelectorAll('.mod_profile h1,.profile__tit,.profile__name,h1.name__tit')].find(visible);
      if (!heading) return null;
      const clone = heading.cloneNode(true); clone.querySelectorAll('img,svg,button').forEach(el => el.remove());
      const nickname = clone.textContent.trim(); if (!nickname || /登录|扫码/.test(nickname)) return null;
      const links = [...doc.querySelectorAll('a[href]')];
      const safeURL = raw => { try { const u = new URL(raw, url); return u.protocol === 'https:' ? u.href : null; } catch (_) { return null; } };
      const counts = {};
      for (const a of links) {
        const text = a.textContent.trim().replace(/\s+/g, ' ');
        let match = text.match(/^(歌曲|歌单|专辑|视频)\s+(\d+)$/);
        if (match) counts[match[1]] = match[2];
        match = text.match(/^(\d+)\s*(关注|粉丝)$/); if (match) counts[match[2]] = match[1];
        if (qq && /\/profile\/focus\/singer$/.test(a.pathname) && /\d/.test(text)) counts['关注'] = text.match(/\d+/)[0];
        if (qq && /\/profile\/fans$/.test(a.pathname) && /\d/.test(text)) counts['粉丝'] = text.match(/\d+/)[0];
      }
      const playlists = [], songs = [], seen = new Set();
      for (const a of links) {
        if (a.hostname !== 'y.qq.com' || !a.closest('.mod_playlist,.mod_songlist,.playlist__item,.songlist__item') || a.closest('aside,[class*="recommend"],.mod_other')) continue;
        const href = safeURL(a.origin + a.pathname), title = a.textContent.trim(); if (!href || !title || seen.has(href)) continue;
        if ((qq && /\/playlist\//.test(href)) || (!qq && /\/playlist\?id=/.test(href))) { seen.add(href); playlists.push({title, url:href}); }
        if ((qq && /\/songDetail\//.test(href)) || (!qq && /\/song\?id=/.test(href))) {
          let row = a.parentElement;
          for (let i=0; i<5 && row && !row.querySelector('a[href*="/singer/"],a[href*="/artist?"]'); i++) row = row.parentElement;
          const artist = row ? [...row.querySelectorAll('a[href*="/singer/"],a[href*="/artist?"]')].map(el=>el.textContent.trim()).join(' / ') : '';
          const album = row?.querySelector('a[href*="/albumDetail/"],a[href*="/album?"]')?.textContent.trim() || '';
          seen.add(href); songs.push({title, url:href, artist, album});
        }
      }
      const badge = heading.querySelector('img[alt]')?.alt; if (badge) counts['会员'] = badge;
      const avatar = [...doc.querySelectorAll('img')].find(img => visible(img) && /profile.*(cover|avatar|pic)|avatar|head.*pic/.test(img.className));
      return {nickname, profile:qq ? 'https://y.qq.com/n/ryqq_v2/profile' : url.href, avatar:avatar ? safeURL(avatar.currentSrc || avatar.src) : null, counts, playlists, songs};
    })()
    """#

    /// Shared writer so profile reading and cookie binding produce identical records.
    static func apply(_ payload: [String: Any], to account: MusicAccount) {
        guard let nickname = payload["nickname"] as? String, !nickname.isEmpty,
              let profile = payload["profile"] as? String else { return }
        let playlists = (payload["playlists"] as? [[String: String]] ?? []).compactMap { item -> AccountPlaylist? in
            guard let title = item["title"], let url = item["url"] else { return nil }
            return AccountPlaylist(title: title, url: url)
        }
        let songs = (payload["songs"] as? [[String: String]] ?? []).compactMap { item -> AccountSong? in
            guard let title = item["title"], let rawURL = item["url"] else { return nil }
            let canonicalURL = rawURL.replacingOccurrences(of: "/n/ryqq_v2/songDetail/", with: "/n/ryqq/songDetail/")
            return AccountSong(title: title, url: canonicalURL, artist: item["artist"] ?? "", album: item["album"] ?? "")
        }
        MusicAccounts.shared.update(account.id, nickname: nickname, profileURL: profile,
                                    avatar: payload["avatar"] as? String, playlists: playlists, songs: songs,
                                    counts: payload["counts"] as? [String: String] ?? [:])
    }

    func refreshQQ() async {
        guard !syncing else { return }; syncing = true
        defer { syncing = false }
        for path in ["like/song", "like/playlist", "create"] {
            if Task.isCancelled { return }
            let url = URL(string: "https://y.qq.com/n/ryqq_v2/profile/" + path)!
            webView.load(URLRequest(url: url))
            var loaded = false
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
                guard !loading, webView.url?.path == url.path else { continue }
                let ready = (try? await webView.evaluateJavaScript("document.querySelectorAll('h1').length > 1 && !document.body.innerText.includes('加载中')")) as? Bool ?? false
                if ready { loaded = true; break }
            }
            guard loaded else {
                message = tr("资料刷新未完成，请确认已登录并稍后重试；之前读取的资料已保留。")
                return
            }
            await readProfile(silent: true)
        }
        PlaylistImportService.shared.importMissing(accountID: account.id, force: true)
        await PlatformSessionKeeper.shared.capture(from: webView.configuration.websiteDataStore, accountID: account.id)
        NotificationCenter.default.post(
            name: .meltServiceLoggedIn,
            object: nil,
            userInfo: ["providerID": "qq", "accountID": account.id]
        )
        message = tr("已读取个人资料，正在把最新收藏全部导入资料库。", "Profile refreshed — syncing latest favorite songs.")
    }

    func refreshNetease(silent: Bool = false) async {
        guard !syncing else { return }; syncing = true
        defer { syncing = false }
        didAutoSyncNetease = true

        guard let snapshot = MusicAccounts.shared.accounts.first(where: { $0.id == account.id }) else { return }
        guard let res = try? await webView.callAsyncJavaScript(
            PlaylistImportService.neteaseAccountPlaylistsScript,
            arguments: [:],
            in: nil,
            contentWorld: .page
        ) as? [String: Any] else {
            if !silent { message = tr("未能读取网易云资料，请确认页面已加载并重试。") }
            return
        }

        guard MusicAccounts.shared.matches(snapshot) else { return }
        if (res["loggedIn"] as? Bool) == true {
            Self.apply(res, to: account)
            let count = (res["playlists"] as? [[String: String]])?.count ?? 0
            PlaylistImportService.shared.importMissing(accountID: account.id, force: true)
            if !silent {
                message = tr("已读取 \(count) 个网易云歌单，正在后台导入全部曲目。", "Read \(count) NetEase playlists; importing tracks in background.")
            }
            return
        }

        if !silent {
            message = tr("请先在下方登录网易云音乐账号，登录完成后点击「同步网易云歌单」。", "Sign in to NetEase Cloud Music below, then click Sync NetEase Playlists.")
        }
    }

    func clearSession() async {
        PlatformSessionKeeper.shared.clear(accountID: account.id)
        MusicAccounts.shared.clear(account.id)
        webView.stopLoading()
        await webView.setAllMediaPlaybackSuspended(true)
        await webView.configuration.websiteDataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        webView.load(URLRequest(url: home))
        await webView.setAllMediaPlaybackSuspended(false)
    }
}

struct ServiceWebSurface: NSViewRepresentable {
    let model: ServiceBrowserModel
    let availableWidth: CGFloat
    func makeNSView(context: Context) -> WKWebView {
        model.updateAutoZoom(for: availableWidth)
        return model.webView
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        model.updateAutoZoom(for: availableWidth)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: ()) { view.stopLoading(); view.pauseAllMediaPlayback(completionHandler: nil) }
}

struct ServiceBrowser: View {
    let provider: MusicProvider
    @StateObject private var model: ServiceBrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    @State private var showPlaylistSheet = false
    @State private var showCookieSheet = false

    init(provider: MusicProvider, account: MusicAccount, startURL: URL? = nil) {
        self.provider = provider
        _model = StateObject(wrappedValue: ServiceBrowserModel(provider: provider, account: account, startURL: startURL))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(LocalizedStringKey(provider.name)).font(.headline).lineLimit(1)
                Text(model.address).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if model.loading { ProgressView().controlSize(.small) }
                Button { model.webView.goBack() } label: { Image(systemName: "chevron.left") }.help("返回")
                Button { model.webView.reload() } label: { Image(systemName: "arrow.clockwise") }.help("重新加载")
                Link("浏览器打开", destination: model.webView.url ?? provider.website)
                if provider.id == "qq" {
                    MeltGlassMergeButton(title: tr("刷新账号资料", "Refresh profile"),
                                         busyTitle: tr("正在刷新…", "Refreshing…"),
                                         doneTitle: tr("已刷新", "Refreshed"),
                                         busy: model.syncing) {
                        Task { await model.refreshQQ() }
                    }
                } else if provider.id == "netease" {
                    MeltGlassMergeButton(title: tr("同步网易云歌单", "Sync NetEase Playlists"),
                                         busyTitle: tr("正在同步…", "Syncing…"),
                                         doneTitle: tr("已同步", "Synced"),
                                         busy: model.syncing) {
                        Task { await model.refreshNetease() }
                    }
                }
                if provider.id == "qq" || provider.id == "netease" || provider.id == "kugou" || provider.id == "soda" {
                    Button("导入歌单链接") { showPlaylistSheet = true }
                    Button("粘贴 Cookie") { showCookieSheet = true }
                }
                Button("读取当前主页") { Task { await model.readProfile() } }
                    .disabled(!MusicProviderRegistry.shared.canReadProfile(provider.id))
                    .help(MusicProviderRegistry.shared.canReadProfile(provider.id) ? "" : tr("该平台未开放资料读取", "No metadata channel for this service"))
                Button("清除网页登录") { confirmClear = true }
                Button("完成") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(14)
            Text("在平台官方页面登录。进入自己的个人主页或我的音乐后会自动读取昵称与全部歌单；也可直接点击上方同步或导入歌单链接。")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal).padding(.bottom, 10)
            if let message = model.message { Text(message).font(.callout).foregroundStyle(.orange).padding(10) }
            Divider()
            GeometryReader { proxy in
                ServiceWebSurface(model: model, availableWidth: proxy.size.width)
            }
        }.frame(minWidth: 1140, idealWidth: 1200, minHeight: 720, idealHeight: 760)
            .task {
                if ProcessInfo.processInfo.environment["MELT_SERVICE_REFRESH"] == "1", provider.id == "qq" {
                    try? await Task.sleep(for: .seconds(1.5))
                    FileHandle.standardError.write("GLASSVERBS refresh start\n".data(using: .utf8)!)
                    await model.refreshQQ()
                    FileHandle.standardError.write("GLASSVERBS refresh end\n".data(using: .utf8)!)
                }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { break }
                    if !model.syncing { await model.readProfile(silent: true) }
                }
            }
            .sheet(isPresented: $showPlaylistSheet) {
                PlaylistLinkSheet(player: Player(), suggestedProvider: provider.id) { _ in }
            }
            .sheet(isPresented: $showCookieSheet) {
                CookieBindSheet(provider: provider, account: model.account)
            }
            .alert("清除这个平台的网页登录？", isPresented: $confirmClear) {
                Button("取消", role: .cancel) {}
                Button("清除", role: .destructive) { Task { await model.clearSession() } }
            } message: { Text("仅清除 MELT 内此平台的网页缓存和登录信息，不会注销平台账号。") }
            .onAppear { model.startAutoBindIfNeeded() }
    }
}
