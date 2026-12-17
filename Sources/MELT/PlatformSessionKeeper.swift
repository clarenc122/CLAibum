import Foundation
import WebKit

/// Keeps the user's own signed-in WebKit sessions (especially QQ Music & NetEase)
/// persistent across app restarts for months by:
/// 1. Promoting short-lived / session-only platform auth cookies inside the
///    account's own WKWebsiteDataStore to long-lived persistent cookies (180 days).
/// 2. Persisting a private on-disk snapshot (0600 permissions in Application Support)
///    and restoring it into WKWebsiteDataStore before first load after launch.
/// 3. Running a quiet background keep-alive visit to the platform's profile page
///    so the platform's own official scripts refresh rolling tokens automatically.
@MainActor final class PlatformSessionKeeper {
    static let shared = PlatformSessionKeeper()

    private static let cookieLifetimeSeconds: TimeInterval = 180 * 24 * 3600 // ~6 months
    private static let platformDomains = ["qq.com", "wx.qq.com", "weixin.qq.com", "163.com", "126.net", "kugou.com", "douyin.com"]
    private static let authCookieNames: Set<String> = [
        "qqmusic_key", "qm_keyst", "wxrefresh_token", "wxuin", "uin", "euin", "psrf_qqaccess_token",
        "MUSIC_U", "__csrf"
    ]

    private var restoredAccounts = Set<UUID>()
    private var keepAliveStarted = Set<UUID>()
    private var keepAliveTimer: Task<Void, Never>?
    private var activeKeepAliveViews: [UUID: WKWebView] = [:]

    private init() {}

    private static var sessionsDirectory: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport
            .appendingPathComponent("CLAibum", isDirectory: true)
            .appendingPathComponent("sessions", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        }
        return dir
    }

    private static func fileURL(for accountID: UUID) -> URL? {
        sessionsDirectory?.appendingPathComponent("\(accountID.uuidString).plist")
    }

    private static func isPlatformCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.lowercased()
        return platformDomains.contains { domain == $0 || domain.hasSuffix(".\($0)") }
    }

    /// Promotes session-only or short-TTL platform cookies to persistent 180-day cookies
    /// inside WebKit and writes a private backup snapshot to Application Support.
    func capture(from store: WKWebsiteDataStore, accountID: UUID) async {
        let allCookies = await store.httpCookieStore.allCookies()
        let now = Date()
        let targetExpiry = now.addingTimeInterval(Self.cookieLifetimeSeconds)

        var relevant: [[String: Any]] = []
        var toPromote: [HTTPCookie] = []

        for cookie in allCookies where Self.isPlatformCookie(cookie) {
            // Skip already-expired deletion cookies
            if let exp = cookie.expiresDate, exp <= now { continue }
            guard !cookie.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            var props = cookie.properties ?? [:]
            let needsExtend = cookie.expiresDate == nil || (cookie.expiresDate ?? .distantPast) < now.addingTimeInterval(30 * 24 * 3600)
            if needsExtend {
                props[.expires] = targetExpiry
                props.removeValue(forKey: .discard)
                if let promoted = HTTPCookie(properties: props) {
                    toPromote.append(promoted)
                }
            }
            if let serialized = Self.serialize(props: props) {
                relevant.append(serialized)
            }
        }

        for cookie in toPromote {
            await store.httpCookieStore.setCookie(cookie)
        }

        guard !relevant.isEmpty, let url = Self.fileURL(for: accountID) else { return }
        // Guard: never overwrite an existing backup that has auth cookies with an anonymous snapshot
        let incomingHasAuth = relevant.contains { dict in
            if let name = dict[HTTPCookiePropertyKey.name.rawValue] as? String {
                return Self.authCookieNames.contains(name)
            }
            return false
        }
        if !incomingHasAuth,
           let existingData = try? Data(contentsOf: url),
           let existingList = try? PropertyListSerialization.propertyList(from: existingData, options: [], format: nil) as? [[String: Any]],
           existingList.contains(where: {
               if let name = $0[HTTPCookiePropertyKey.name.rawValue] as? String {
                   return Self.authCookieNames.contains(name)
               }
               return false
           }) {
            return
        }
        if let data = try? PropertyListSerialization.data(fromPropertyList: relevant, format: .binary, options: 0) {
            try? data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }

    /// Fast synchronous check so OnlinePlayback's hot path can fire loadPage
    /// with 0 ms async hop when cookies were already restored at launch.
    func isRestored(accountID: UUID) -> Bool {
        restoredAccounts.contains(accountID)
    }

    /// Eagerly restores persistent cookies for all connected QQ/NetEase accounts at app launch.
    func prewarmRestoresForConnectedAccounts() async {
        let targets = MusicAccounts.shared.accounts.filter {
            $0.providerID == "qq" || $0.providerID == "netease"
        }
        for account in targets {
            let store = WKWebsiteDataStore(forIdentifier: account.id)
            await restore(into: store, accountID: account.id)
        }
    }

    /// Restores any backed-up persistent cookies into the account's WKWebsiteDataStore
    /// once per launch so quitting or updating the app never drops signed-in sessions.
    func restore(into store: WKWebsiteDataStore, accountID: UUID) async {
        guard !restoredAccounts.contains(accountID) else { return }
        restoredAccounts.insert(accountID)

        guard let url = Self.fileURL(for: accountID),
              let data = try? Data(contentsOf: url),
              let rawList = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [[String: Any]] else {
            return
        }

        let existing = await store.httpCookieStore.allCookies()
        var existingByKey: [String: HTTPCookie] = [:]
        for c in existing {
            existingByKey["\(c.domain.lowercased())|\(c.path)|\(c.name)"] = c
        }

        let now = Date()
        let extendedExpiry = now.addingTimeInterval(Self.cookieLifetimeSeconds)

        for raw in rawList {
            var props = Self.deserialize(raw)
            // Keep restored cookies alive across launches
            if let exp = props[.expires] as? Date, exp <= now {
                props[.expires] = extendedExpiry
            } else if props[.expires] == nil {
                props[.expires] = extendedExpiry
            }
            props.removeValue(forKey: .discard)
            guard let cookie = HTTPCookie(properties: props) else { continue }
            let key = "\(cookie.domain.lowercased())|\(cookie.path)|\(cookie.name)"
            // Never overwrite a fresher non-session cookie already present in WebKit
            if let live = existingByKey[key],
               let liveExp = live.expiresDate,
               liveExp > now.addingTimeInterval(7 * 24 * 3600),
               !live.value.isEmpty {
                continue
            }
            await store.httpCookieStore.setCookie(cookie)
        }
    }

    /// Removes backed-up session cookies ONLY when the user explicitly clears sign-in.
    func clear(accountID: UUID) {
        restoredAccounts.remove(accountID)
        keepAliveStarted.remove(accountID)
        if let url = Self.fileURL(for: accountID) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Starts quiet background session keep-alive for connected QQ / NetEase accounts
    /// so rolling auth tokens stay fresh for months without re-scanning QR codes.
    func startKeepAliveLoop() {
        guard keepAliveTimer == nil else { return }
        keepAliveTimer = Task { @MainActor [weak self] in
            // Wait until first-track playback and initial launch traffic are completely settled
            // before touching background profile pages for rolling token refresh.
            try? await Task.sleep(for: .seconds(25))
            while !Task.isCancelled {
                guard let self else { return }
                await self.refreshConnectedSessions()
                // Re-touch every 8 hours while the app remains running
                try? await Task.sleep(for: .seconds(8 * 3600))
            }
        }
    }

    func refreshConnectedSessions() async {
        let targets = MusicAccounts.shared.accounts.filter {
            ($0.providerID == "qq" || $0.providerID == "netease") &&
            ($0.nickname != nil || !$0.playlists.isEmpty || !$0.songs.isEmpty)
        }
        for account in targets {
            await refreshSingleSession(accountID: account.id, providerID: account.providerID)
        }
    }

    private func refreshSingleSession(accountID: UUID, providerID: String) async {
        let store = WKWebsiteDataStore(forIdentifier: accountID)
        await restore(into: store, accountID: accountID)

        // Check if we already have cookies in the store before spinning up a refresh page
        let cookies = await store.httpCookieStore.allCookies()
        let hasPlatformCookies = cookies.contains(where: Self.isPlatformCookie)
        guard hasPlatformCookies else { return }

        // Ensure current cookies are promoted & saved even before network touch
        await capture(from: store, accountID: accountID)

        let urlStr = providerID == "qq"
            ? "https://y.qq.com/n/ryqq_v2/profile"
            : "https://music.163.com/"
        guard let url = URL(string: urlStr) else { return }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        activeKeepAliveViews[accountID] = view
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))

        // Wait briefly for official platform JS to execute rolling token refresh
        try? await Task.sleep(for: .seconds(6))
        await capture(from: store, accountID: accountID)
        view.stopLoading()
        activeKeepAliveViews.removeValue(forKey: accountID)
    }

    private static func serialize(props: [HTTPCookiePropertyKey: Any]) -> [String: Any]? {
        var out: [String: Any] = [:]
        for (k, v) in props {
            switch v {
            case let s as String: out[k.rawValue] = s
            case let n as NSNumber: out[k.rawValue] = n
            case let d as Date: out[k.rawValue] = d
            case let u as URL: out[k.rawValue] = u.absoluteString
            default: break
            }
        }
        guard out[HTTPCookiePropertyKey.name.rawValue] != nil,
              out[HTTPCookiePropertyKey.value.rawValue] != nil,
              out[HTTPCookiePropertyKey.domain.rawValue] != nil else { return nil }
        return out
    }

    private static func deserialize(_ raw: [String: Any]) -> [HTTPCookiePropertyKey: Any] {
        var props: [HTTPCookiePropertyKey: Any] = [:]
        for (k, v) in raw {
            props[HTTPCookiePropertyKey(k)] = v
        }
        return props
    }
}
