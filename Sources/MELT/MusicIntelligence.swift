import SwiftUI
import AppKit
import WebKit

// MARK: - Capability vocabulary

/// Every capability is judged on its own. Reading never implies playing.
enum MusicCapabilityKind: String, CaseIterable, Identifiable, Hashable {
    case profileReading, playlistReading, albumMetadata, artwork, trackMetadata
    case search, directPlayback, playbackControl, playbackState, playlistSync, accountAuthorization

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profileReading: return tr("主页资料", "Profile")
        case .playlistReading: return tr("歌单读取", "Playlists")
        case .albumMetadata: return tr("专辑信息", "Album metadata")
        case .artwork: return tr("封面", "Artwork")
        case .trackMetadata: return tr("曲目信息", "Track metadata")
        case .search: return tr("音乐搜索", "Search")
        case .directPlayback: return tr("直接播放", "Playback")
        case .playbackControl: return tr("播放控制", "Playback control")
        case .playbackState: return tr("播放进度", "Playback state")
        case .playlistSync: return tr("歌单同步", "Playlist sync")
        case .accountAuthorization: return tr("账号授权", "Authorisation")
        }
    }
}

enum CapabilityState: String, Hashable {
    case available, limited, notConnected, unsupported, requiresAuth, temporarilyUnavailable, failed

    var label: String {
        switch self {
        case .available: return tr("可用", "Available")
        case .limited: return tr("有条件", "Limited")
        case .notConnected: return tr("未接入", "Not connected")
        case .unsupported: return tr("不支持", "Unsupported")
        case .requiresAuth: return tr("需授权", "Needs auth")
        case .temporarilyUnavailable: return tr("暂不可用", "Unavailable")
        case .failed: return tr("失败", "Failed")
        }
    }

    var tone: Color {
        switch self {
        case .available: return Color(red: 0.44, green: 0.78, blue: 0.62)
        case .limited: return Color(red: 0.86, green: 0.72, blue: 0.42)
        case .requiresAuth: return Color(red: 0.55, green: 0.66, blue: 0.90)
        case .notConnected: return Color.primary.opacity(0.42)
        case .unsupported: return Color(red: 0.80, green: 0.50, blue: 0.46).opacity(0.75)
        case .temporarilyUnavailable: return Color(red: 0.80, green: 0.62, blue: 0.40)
        case .failed: return Color(red: 0.85, green: 0.42, blue: 0.40)
        }
    }

    var isUsable: Bool { self == .available || self == .limited }
}

// MARK: - Provider adapters

enum ProviderIntegration: String, Hashable {
    case webSession     // isolated WKWebView reading the signed-in page
    case sessionOnly    // isolated WKWebView; no data path
    case musicKit       // system MusicKit library + ApplicationMusicPlayer
    case localLibrary   // files on disk
}

/// One adapter per service. A change in a single service touches one type only.
protocol MusicProviderAdapter: Identifiable {
    var id: String { get }
    var displayName: String { get }
    var website: URL { get }
    var bundleIDs: [String] { get }
    var integration: ProviderIntegration { get }
    var capabilityStates: [MusicCapabilityKind: CapabilityState] { get }
}

extension MusicProviderAdapter {
    func state(_ kind: MusicCapabilityKind) -> CapabilityState { capabilityStates[kind] ?? .notConnected }
}

struct QQMusicProvider: MusicProviderAdapter {
    let id = "qq"
    let displayName = "QQ 音乐"
    let website = URL(string: "https://y.qq.com")!
    let bundleIDs = ["com.tencent.QQMusic"]
    let integration = ProviderIntegration.webSession
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .available, .playlistReading: .available, .albumMetadata: .available,
        .artwork: .available, .trackMetadata: .available, .search: .notConnected,
        .directPlayback: .available, .playbackControl: .available, .playbackState: .available,
        .playlistSync: .available, .accountAuthorization: .available
    ]
}

struct NetEaseProvider: MusicProviderAdapter {
    let id = "netease"
    let displayName = "网易云音乐"
    let website = URL(string: "https://music.163.com")!
    let bundleIDs = ["com.netease.163music"]
    let integration = ProviderIntegration.webSession
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .available, .playlistReading: .available, .albumMetadata: .available,
        .artwork: .available, .trackMetadata: .available, .search: .notConnected,
        .directPlayback: .limited, .playbackControl: .limited, .playbackState: .limited,
        .playlistSync: .available, .accountAuthorization: .available
    ]
}

struct KugouProvider: MusicProviderAdapter {
    let id = "kugou"
    let displayName = "酷狗音乐"
    let website = URL(string: "https://www.kugou.com")!
    let bundleIDs = ["com.kugou.KuGouMac", "com.kugou.mac"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .limited, .albumMetadata: .limited,
        .artwork: .limited, .trackMetadata: .limited, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .notConnected
    ]
    static let acceptedHosts = ["kugou.com", "www.kugou.com", "m.kugou.com"]
}

struct SodaProvider: MusicProviderAdapter {
    let id = "soda"
    let displayName = "汽水音乐"
    let website = URL(string: "https://music.douyin.com")!
    let bundleIDs = ["com.bytedance.soda", "com.douyin.SodaMusic"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .limited, .albumMetadata: .limited,
        .artwork: .limited, .trackMetadata: .limited, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .notConnected
    ]
    static let acceptedHosts = ["music.douyin.com", "douyin.com", "www.douyin.com"]
}

struct AppleMusicProvider: MusicProviderAdapter {
    let id = "apple"
    let displayName = "Apple Music"
    let website = URL(string: "https://music.apple.com")!
    let bundleIDs = ["com.apple.Music"]
    let integration = ProviderIntegration.musicKit
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .requiresAuth, .albumMetadata: .requiresAuth,
        .artwork: .requiresAuth, .trackMetadata: .requiresAuth, .search: .notConnected,
        .directPlayback: .requiresAuth, .playbackControl: .requiresAuth, .playbackState: .requiresAuth,
        .playlistSync: .notConnected, .accountAuthorization: .requiresAuth
    ]
}

struct SpotifyProvider: MusicProviderAdapter {
    let id = "spotify"
    let displayName = "Spotify"
    let website = URL(string: "https://open.spotify.com")!
    let bundleIDs = ["com.spotify.client"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .notConnected, .albumMetadata: .notConnected,
        .artwork: .notConnected, .trackMetadata: .notConnected, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .limited
    ]
}

struct YouTubeMusicProvider: MusicProviderAdapter {
    let id = "youtube"
    let displayName = "YouTube Music"
    let website = URL(string: "https://music.youtube.com")!
    let bundleIDs = ["com.github.th-ch.youtube-music"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .notConnected, .albumMetadata: .notConnected,
        .artwork: .notConnected, .trackMetadata: .notConnected, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .limited
    ]
}

struct TidalProvider: MusicProviderAdapter {
    let id = "tidal"
    let displayName = "TIDAL"
    let website = URL(string: "https://tidal.com")!
    let bundleIDs = ["com.tidal.desktop"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .notConnected, .albumMetadata: .notConnected,
        .artwork: .notConnected, .trackMetadata: .notConnected, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .limited
    ]
}

struct AmazonMusicProvider: MusicProviderAdapter {
    let id = "amazon"
    let displayName = "Amazon Music"
    let website = URL(string: "https://music.amazon.com")!
    let bundleIDs = ["com.amazon.music"]
    let integration = ProviderIntegration.sessionOnly
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .notConnected, .playlistReading: .notConnected, .albumMetadata: .notConnected,
        .artwork: .notConnected, .trackMetadata: .notConnected, .search: .notConnected,
        .directPlayback: .unsupported, .playbackControl: .unsupported, .playbackState: .unsupported,
        .playlistSync: .notConnected, .accountAuthorization: .limited
    ]
}

struct LocalMusicProvider: MusicProviderAdapter {
    let id = "local"
    let displayName = "本地音乐"
    let website = URL(fileURLWithPath: "/")
    let bundleIDs: [String] = []
    let integration = ProviderIntegration.localLibrary
    let capabilityStates: [MusicCapabilityKind: CapabilityState] = [
        .profileReading: .unsupported, .playlistReading: .available, .albumMetadata: .available,
        .artwork: .available, .trackMetadata: .available, .search: .available,
        .directPlayback: .available, .playbackControl: .available, .playbackState: .available,
        .playlistSync: .available, .accountAuthorization: .unsupported
    ]
}

// MARK: - Registry

struct MusicProviderProfile: Identifiable, Hashable {
    let id: String
    let name: String
    let website: URL
    let bundleIDs: [String]
    let integration: ProviderIntegration
}

@MainActor final class MusicProviderRegistry: ObservableObject {
    static let shared = MusicProviderRegistry()

    /// Registration order drives presentation order. Add a service by appending
    /// one adapter — no other type needs to change.
    @Published private(set) var adapters: [any MusicProviderAdapter] = [
        QQMusicProvider(), NetEaseProvider(), KugouProvider(), SodaProvider(),
        AppleMusicProvider(), SpotifyProvider(), YouTubeMusicProvider(),
        TidalProvider(), AmazonMusicProvider(), LocalMusicProvider()
    ]

    func adapter(_ id: String) -> (any MusicProviderAdapter)? {
        adapters.first { $0.id == id }
    }

    func states(for id: String) -> [MusicCapabilityKind: CapabilityState] {
        adapter(id)?.capabilityStates ?? [:]
    }

    func state(_ kind: MusicCapabilityKind, for id: String) -> CapabilityState {
        adapter(id)?.state(kind) ?? .notConnected
    }

    func canReadProfile(_ id: String) -> Bool { state(.profileReading, for: id).isUsable }
    func canPlay(_ id: String) -> Bool { state(.directPlayback, for: id).isUsable }
    /// NetEase plays through its official embed: progress is approximate and not seekable.
    func playbackNote(_ id: String) -> String? {
        state(.directPlayback, for: id) == .limited
            ? tr("官方外链播放器 · 进度为近似值，不支持拖动", "Official embed · approximate progress, no seeking")
            : nil
    }
    func canImportPlaylistURL(_ id: String) -> Bool { state(.playlistReading, for: id) == .limited }

    func register(_ adapter: any MusicProviderAdapter) {
        if let index = self.adapters.firstIndex(where: { $0.id == adapter.id }) {
            self.adapters[index] = adapter
        } else {
            self.adapters.append(adapter)
        }
    }

    var profiles: [MusicProviderProfile] {
        adapters.map {
            MusicProviderProfile(id: $0.id, name: $0.displayName, website: $0.website,
                                 bundleIDs: $0.bundleIDs, integration: $0.integration)
        }
    }

    func profile(_ id: String) -> MusicProviderProfile? {
        guard let adapter = adapter(id) else { return nil }
        return MusicProviderProfile(id: adapter.id, name: adapter.displayName, website: adapter.website,
                                    bundleIDs: adapter.bundleIDs, integration: adapter.integration)
    }

    func providerID(forBundleID bundleID: String) -> String? {
        adapters.first { $0.bundleIDs.contains(bundleID) }?.id
    }

    /// Where the platform's own QR sign-in lives. MELT never fakes a QR code —
    /// it opens the service's real login surface inside that account's session.
    func loginURL(for id: String) -> URL? {
        switch id {
        case "qq": return URL(string: "https://y.qq.com/n/ryqq_v2/profile")
        case "netease": return URL(string: "https://music.163.com/#/login")
        default: return adapter(id)?.website
        }
    }
}

// MARK: - Application detection

/// Detection reads public bundle metadata only — never another app's library.
struct DetectedMusicApplication: Identifiable, Hashable {
    let bundleID: String
    let name: String
    let version: String
    let path: URL
    let running: Bool
    var id: String { bundleID }
}

@MainActor final class MusicApplicationDetector: ObservableObject {
    static let shared = MusicApplicationDetector()

    @Published private(set) var apps: [DetectedMusicApplication] = []
    @Published private(set) var scanned = false

    func scan() {
        var found: [String: DetectedMusicApplication] = [:]
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        for adapter in MusicProviderRegistry.shared.adapters {
            for bundleID in adapter.bundleIDs {
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { continue }
                let bundle = Bundle(url: url)
                let display = bundle?.infoDictionary?["CFBundleDisplayName"] as? String
                    ?? bundle?.infoDictionary?["CFBundleName"] as? String
                    ?? url.deletingPathExtension().lastPathComponent
                let version = bundle?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
                found[bundleID] = DetectedMusicApplication(bundleID: bundleID, name: display, version: version,
                                                           path: url, running: running.contains(bundleID))
            }
        }

        apps = found.values.sorted {
            $0.running != $1.running ? $0.running : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        scanned = true
    }

    func apps(for providerID: String) -> [DetectedMusicApplication] {
        guard let profile = MusicProviderRegistry.shared.profile(providerID) else { return [] }
        return apps.filter { profile.bundleIDs.contains($0.bundleID) }
    }
}

// MARK: - Capability matrix UI

struct CapabilityStatePill: View {
    let state: CapabilityState
    var body: some View {
        Text(state.label)
            .font(MeltFont.badge)
            .foregroundStyle(state.tone)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(state.tone.opacity(0.12)))
            .overlay(Capsule(style: .continuous).strokeBorder(state.tone.opacity(0.22), lineWidth: 0.6))
            .fixedSize()
    }
}

struct CapabilityMatrix: View {
    let providerID: String
    @ObservedObject private var registry = MusicProviderRegistry.shared

    private var states: [(MusicCapabilityKind, CapabilityState)] {
        let map = registry.states(for: providerID)
        return MusicCapabilityKind.allCases.map { ($0, map[$0] ?? .notConnected) }
    }

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MeltSpace.l), GridItem(.flexible(), spacing: MeltSpace.l)],
                  alignment: .leading, spacing: 2) {
            ForEach(states, id: \.0) { kind, state in
                HStack(spacing: MeltSpace.xs) {
                    Text(kind.title)
                        .font(.system(size: 11.5))
                        .foregroundStyle(meltColors(scheme).textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    CapabilityStatePill(state: state)
                }
                .frame(height: 26)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Desktop apps MELT recognised for this provider. Presence ≠ access.
struct DetectedApplications: View {
    let providerID: String
    @ObservedObject private var detector = MusicApplicationDetector.shared

    private var matches: [DetectedMusicApplication] { detector.apps(for: providerID) }

    var body: some View {
        VStack(alignment: .leading, spacing: MeltSpace.xs) {
            Text(tr("本机应用", "Desktop app")).font(MeltFont.micro)
                .foregroundStyle(.tertiary).tracking(0.5)
            if matches.isEmpty {
                Text(tr("未检测到桌面版。", "No desktop app found."))
                    .font(.system(size: 10.5)).foregroundStyle(.tertiary)
            } else {
                ForEach(matches) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path.path))
                            .resizable().frame(width: 18, height: 18)
                        Text(app.name).font(.system(size: 11, weight: .medium)).lineLimit(1)
                        Text("v" + app.version).font(.system(size: 9.5)).foregroundStyle(.tertiary)
                        Spacer(minLength: 6)
                        Circle().fill(app.running ? Color.green.opacity(0.7) : Color.primary.opacity(0.16))
                            .frame(width: 4.5, height: 4.5)
                        Text(app.running ? tr("运行中", "Running") : tr("已安装", "Installed"))
                            .font(.system(size: 9.5)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Cookie binding

/// The user supplies their own session cookie; MELT writes it into that account's
/// isolated WebKit store only. Nothing is extracted, uploaded or shared between accounts.
@MainActor final class CookieBinder: ObservableObject {
    @Published var busy = false
    @Published var message: String?

    static func parse(_ raw: String) -> [(name: String, value: String)] {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("cookie:") { text = String(text.dropFirst(7)) }
        var pairs: [(String, String)] = []
        for chunk in text.split(whereSeparator: { $0 == ";" || $0 == "\n" }) {
            let part = chunk.trimmingCharacters(in: .whitespaces)
            guard let eq = part.firstIndex(of: "=") else { continue }
            let name = String(part[part.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
            let value = String(part[part.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !value.isEmpty else { continue }
            pairs.append((name, value))
        }
        return pairs
    }

    func bind(raw: String, provider: MusicProvider, account: MusicAccount) async -> Bool {
        busy = true
        defer { busy = false }
        message = nil
        let pairs = Self.parse(raw)
        guard !pairs.isEmpty else {
            message = tr("没有识别到 Cookie，格式应为 name=value; name2=value2。", "No cookie found — expected name=value; name2=value2.")
            return false
        }
        guard let domain = provider.website.host else {
            message = tr("无法确定这个平台的域名。", "Couldn't determine the service domain.")
            return false
        }

        let store = WKWebsiteDataStore(forIdentifier: account.id)
        var written = 0
        for pair in pairs {
            guard let cookie = HTTPCookie(properties: [
                .domain: domain, .path: "/", .name: pair.name, .value: pair.value,
                .secure: "TRUE", .expires: Date().addingTimeInterval(60 * 60 * 24 * 30)
            ]) else { continue }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                store.httpCookieStore.setCookie(cookie) { continuation.resume() }
            }
            written += 1
        }
        guard written > 0 else {
            message = tr("Cookie 无法写入。", "The cookie couldn't be written.")
            return false
        }

        guard provider.id == "qq" || provider.id == "netease" else {
            message = tr("已写入 \(written) 条 Cookie。该平台未开放资料读取，无法自动验证，可在账号卡片里刷新确认。",
                         "Wrote \(written) cookies. This service exposes no metadata channel, so validity can't be checked automatically.")
            return true
        }

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let web = WKWebView(frame: .zero, configuration: configuration)
        let profile = provider.id == "qq"
            ? URL(string: "https://y.qq.com/n/ryqq_v2/profile")!
            : URL(string: "https://music.163.com/#/user/home")!
        web.load(URLRequest(url: profile))

        for tick in 0..<30 {
            try? await Task.sleep(for: .milliseconds(600))
            if tick == 6 || tick == 14 { web.reload() }
            guard let payload = try? await web.evaluateJavaScript(ServiceBrowserModel.profileScript) as? [String: Any],
                  let nickname = payload["nickname"] as? String, !nickname.isEmpty else { continue }
            ServiceBrowserModel.apply(payload, to: account)
            PlaylistImportService.shared.importMissing(accountID: account.id, force: true)
            message = tr("已绑定：\(nickname)。资料与歌单会在后台继续读取。", "Bound as \(nickname). Profile and playlists keep loading.")
            return true
        }

        message = tr("Cookie 已写入，但没有读到个人主页。可能已过期，或缺少关键的登录字段。",
                     "Cookies were written, but the profile didn't load. They may be expired or missing a required field.")
        return false
    }
}

struct CookieBindSheet: View {
    let provider: MusicProvider
    let account: MusicAccount
    @Environment(\.dismiss) private var dismiss
    @StateObject private var binder = CookieBinder()
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ServiceIcon(providerID: provider.id, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("用 Cookie 绑定 \(tr(provider.name))", "Bind \(tr(provider.name)) with a cookie"))
                        .font(.system(size: 16, weight: .semibold))
                    Text(account.nickname ?? tr(account.label)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Text(tr("在已登录该平台的浏览器里复制整段 Cookie，粘贴到这里。Cookie 等同于登录凭证：MELT 只把它写进这个账号自己的独立网页会话，不上传、不给其他账号用，也不会读取浏览器的其他数据。",
                    "Copy the cookie from a browser already signed in and paste it here. A cookie is a credential: MELT writes it only into this account's isolated web session — never uploaded, never shared with other accounts."))
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextEditor(text: $text)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))

            if let message = binder.message {
                Text(message).font(.system(size: 11)).foregroundStyle(binder.busy ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                if binder.busy { ProgressView().controlSize(.small) }
                Spacer()
                Button(tr("取消", "Cancel")) { dismiss() }.buttonStyle(ServiceQuietStyle())
                Button(binder.busy ? tr("绑定中…", "Binding…") : tr("绑定并读取", "Bind and read")) {
                    Task {
                        if await binder.bind(raw: text, provider: provider, account: account) {
                            try? await Task.sleep(for: .milliseconds(900))
                            dismiss()
                        }
                    }
                }
                .buttonStyle(ServicePillStyle())
                .disabled(binder.busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 520)
    }
}
