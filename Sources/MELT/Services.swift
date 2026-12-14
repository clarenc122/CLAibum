import SwiftUI
import AppKit
import Security
import UniformTypeIdentifiers

struct AccountDestination: Identifiable { let id = UUID(); let account: MusicAccount; let url: URL? }

struct ServicesView: View {
    let player: Player
    @Environment(\.modelContext) private var context
    @AppStorage("providerOrder") private var order = "qq,netease,kugou,soda,apple,local"
    @AppStorage("hiddenProviders") private var hidden = ""
    @State private var selected = ProcessInfo.processInfo.environment["MELT_SERVICES_PROVIDER"] ?? "qq"
    @State private var webAccount: AccountDestination?
    @ObservedObject private var accounts = MusicAccounts.shared
    @ObservedObject private var registry = MusicProviderRegistry.shared
    @ObservedObject private var detector = MusicApplicationDetector.shared
    @State private var showApple = false
    @State private var importSheet = false
    @State private var bindTarget: MusicAccount?
    var providers: [MusicProvider] {
        var seen = Set<String>()
        return (order.split(separator: ",").map(String.init) + MusicProvider.all.map(\.id)).compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return MusicProvider.all.first { $0.id == id }
        }
    }
    var provider: MusicProvider { MusicProvider.all.first { $0.id == selected } ?? MusicProvider.all[0] }
    @Environment(\.colorScheme) private var scheme
    private var colors: MeltColors { meltColors(scheme) }

    var body: some View {
        HStack(alignment: .top, spacing: MeltSpace.l) {
            sidebar
            detail
        }
        .padding(.horizontal, MeltSpace.xl)
        .padding(.bottom, MeltSpace.l)
        .onAppear {
            detector.scan()
            if let id = accounts.current("qq")?.id {
                Task { _ = await QQMusicLocal.importIntoAsync(accountID: id) }
            }
            if let id = ProcessInfo.processInfo.environment["MELT_SERVICE_BROWSER"],
               let account = accounts.current(id) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    webAccount = AccountDestination(account: account, url: nil)
                }
            }
        }
        .sheet(item: $webAccount) { destination in
            if let provider = MusicProvider.all.first(where: { $0.id == destination.account.providerID }) { ServiceBrowser(provider: provider, account: destination.account, startURL: destination.url) }
        }
        .sheet(isPresented: $showApple) { AppleMusicLibraryView(localPlayer: player) }
        .sheet(isPresented: $importSheet) { PlaylistLinkSheet(player: player) { _ in } }
        .sheet(item: $bindTarget) { account in CookieBindSheet(provider: provider, account: account) }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                Text(tr("平台", "Platforms"))
                    .font(MeltFont.micro)
                    .foregroundStyle(colors.textTertiary)
                    .tracking(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                ForEach(providers) { item in
                    ServiceRow(
                        provider: item,
                        selected: selected == item.id,
                        subtitle: item.id == "local" ? tr("可导入 · 可播放", "Import · play") : (accounts.current(item.id)?.nickname ?? tr("未连接", "Not connected")),
                        visible: !hidden.split(separator: ",").contains(Substring(item.id)),
                        toggle: { on in
                            var values = Set(hidden.split(separator: ",").map(String.init))
                            if on { values.remove(item.id) } else { values.insert(item.id) }
                            hidden = values.sorted().joined(separator: ",")
                        },
                        select: { selected = item.id }
                    )
                    .onDrag { NSItemProvider(object: item.id as NSString) }
                    .onDrop(of: [.text], delegate: ServiceRowDrop(target: item.id, providers: providers) { ids in
                        order = ids.joined(separator: ",")
                    })
                }
            }
            .padding(6)
        }
        .scrollIndicators(.never)
        .scrollContentBackground(.hidden)
        .transparentScrollBackground()
        .frame(width: 252)
        .meltGlass(.subtle, radius: MeltRadius.cardLarge, shadow: false)
    }

    // MARK: Detail

    private var detail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MeltSpace.l) {
                header
                if provider.id == "local" {
                    localCard
                } else {
                    MusicAccountCard(provider: provider, open: { account, url in
                        player.pause(); webAccount = AccountDestination(account: account, url: url)
                    }, bindCookie: { account in bindTarget = account })

                    if provider.id == "apple" {
                        Button(tr("连接 Apple Music 原生资料库", "Connect the Apple Music library")) { showApple = true }
                            .buttonStyle(ServiceQuietStyle())
                    }
                    capabilitiesCard
                    if registry.canImportPlaylistURL(provider.id) {
                        HStack(spacing: MeltSpace.xs) {
                            Button(tr("导入歌单链接…", "Import playlist link…")) { importSheet = true }
                                .buttonStyle(ServiceQuietStyle())
                            Text(tr("先校验域名，再读取并确认入库。", "Domain is checked first, then previewed before saving."))
                                .font(MeltFont.caption).foregroundStyle(colors.textTertiary)
                        }
                    }
                    DetectedApplications(providerID: provider.id)
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 2)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .scrollContentBackground(.hidden)
        .background {
            // SwiftUI's ScrollView paints its own opaque surface on macOS 26.
            // Rather than fight it, the column becomes a deliberate pane and
            // every card inside is a solid level-0 surface.
            RoundedRectangle(cornerRadius: MeltRadius.panel, style: .continuous)
                .fill(colors.surfaceSunken)
        }
        .clipShape(RoundedRectangle(cornerRadius: MeltRadius.panel, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MeltRadius.panel, style: .continuous)
                .strokeBorder(colors.separator, lineWidth: 0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.bottom, 2)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: MeltSpace.s) {
            ServiceIcon(providerID: provider.id, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(provider.name))
                    .font(MeltFont.sectionTitle)
                    .foregroundStyle(colors.textPrimary)
                Text(provider.website.host ?? "")
                    .font(MeltFont.caption)
                    .foregroundStyle(colors.textTertiary)
            }
            Spacer(minLength: MeltSpace.xs)
            if provider.id == "local" {
                MeltStatusBadge(text: tr("本机", "On this Mac"), tone: colors.success)
            } else if accounts.current(provider.id)?.nickname != nil {
                MeltStatusBadge(text: tr("已连接", "Connected"), tone: colors.success)
            } else {
                MeltStatusBadge(text: tr("未连接", "Not connected"), tone: colors.textTertiary)
            }
        }
    }

    private var localCard: some View {
        VStack(alignment: .leading, spacing: MeltSpace.s) {
            Text(tr("直接导入你的音乐文件", "Import your own audio files"))
                .font(MeltFont.bodyMedium).foregroundStyle(colors.textPrimary)
            Text(tr("MELT 只记录路径，文件留在原位置，不复制、不上传。", "MELT records the path only; files stay where they are."))
                .font(MeltFont.caption).foregroundStyle(colors.textSecondary)
            Button(tr("选择音乐文件…", "Choose audio files…")) { player.importFiles(context: context) }
                .buttonStyle(ServicePillStyle())
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MeltSpace.m)
        .meltGlass(.solid, radius: MeltRadius.cardLarge)
    }

    private var capabilitiesCard: some View {
        VStack(alignment: .leading, spacing: MeltSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("功能支持", "Capabilities"))
                    .font(MeltFont.cardTitle).foregroundStyle(colors.textPrimary)
                Spacer(minLength: MeltSpace.xs)
                Text(tr("每项独立判断", "Judged one by one"))
                    .font(MeltFont.caption).foregroundStyle(colors.textTertiary)
            }
            Text(tr("读取资料不等于可以直接播放，播放能力单独标注。", "Reading a profile never implies playback; each is marked separately."))
                .font(MeltFont.caption).foregroundStyle(colors.textSecondary)
                .padding(.bottom, 2)
            CapabilityMatrix(providerID: provider.id)
            if let note = registry.playbackNote(provider.id) {
                Text(note)
                    .font(MeltFont.caption).foregroundStyle(colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MeltSpace.m)
        .meltGlass(.solid, radius: MeltRadius.cardLarge)
    }
}
enum MeltSettingsTab: String, CaseIterable, Identifiable {
    case general, appearance, aura, crystal, space, playback, accounts, library, about

    var id: String { rawValue }

    static func resolve(_ raw: String) -> MeltSettingsTab {
        if let direct = MeltSettingsTab(rawValue: raw) { return direct }
        switch raw {
        case "lighting": return .aura
        case "studio", "immersive": return .crystal
        case "performance": return .library
        default: return .crystal
        }
    }

    var title: String {
        switch self {
        case .general: return tr("通用", "General")
        case .appearance: return tr("外观", "Appearance")
        case .aura: return tr("浮光视界", "Aura Environment")
        case .crystal: return tr("晶透材质", "Crystal & Studio")
        case .space: return tr("空间引擎", "Space Engine")
        case .playback: return tr("音频与播放", "Audio & Playback")
        case .accounts: return tr("音乐服务", "Music Services")
        case .library: return tr("资料库与性能", "Library & Performance")
        case .about: return tr("辅助与关于", "Accessibility & About")
        }
    }

    var keywords: String {
        switch self {
        case .general: return "通用 general 语言 language 来源 source 导入 import 启动 ignition 恢复"
        case .appearance: return "外观 appearance 主题 theme 浅色 深色 light dark 预设 preset 配置 profile json 导出 导入"
        case .aura: return "浮光视界 aura environment 光晕 glow 亮度 brightness 扩散 饱和 纯黑 自定义 颜色 壁纸 渐变"
        case .crystal: return "晶透 crystal studio 工坊 光学工作室 light lab 预览 preview 对比 compare 透射 transmittance 通透 雾度 haze 高光 specular 边缘 弹性 沉浸 immersive 歌词"
        case .space: return "空间 space cover flow 角度 间距 倒影 惯性 黑胶 vinyl 鼠标 pointer 粒子 particles"
        case .playback: return "音频 audio 播放 playback 设备 device 输出 频谱 spectra 历史 history 睡眠 sleep"
        case .accounts: return "音乐服务 账号 account 登录 qq 网易云 同步"
        case .library: return "资料库 library 健康 health 检查 性能 performance 内存 memory 质量 quality"
        case .about: return "辅助 accessibility 关于 about 重置 reset 默认 更新日志 changelog 用户协议 terms 隐私 privacy 版本"
        }
    }

    var icon: String {
        switch self {
        case .general: return "gearshape.fill"
        case .appearance: return "paintbrush.fill"
        case .aura: return "sun.max.fill"
        case .crystal: return "diamond.fill"
        case .space: return "square.stack.3d.down.right.fill"
        case .playback: return "speaker.wave.2.fill"
        case .accounts: return "person.crop.circle.fill"
        case .library: return "gauge.with.dots.needle.33percent"
        case .about: return "info.circle.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .general: return Color(red: 0.48, green: 0.50, blue: 0.56)
        case .appearance: return Color(red: 0.54, green: 0.46, blue: 0.92)
        case .aura: return Color(red: 0.94, green: 0.58, blue: 0.24)
        case .crystal: return Color(red: 0.34, green: 0.68, blue: 0.98)
        case .space: return Color(red: 0.24, green: 0.72, blue: 0.82)
        case .playback: return Color(red: 0.90, green: 0.36, blue: 0.48)
        case .accounts: return Color(red: 0.28, green: 0.72, blue: 0.52)
        case .library: return Color(red: 0.44, green: 0.54, blue: 0.92)
        case .about: return Color(red: 0.38, green: 0.56, blue: 0.86)
        }
    }
}

struct SettingsView: View {
    @AppStorage("sweepEnabled") private var sweepEnabled = true
    @AppStorage("albumGlow") private var albumGlow = true
    @AppStorage("swipePlayback") private var swipePlayback = true
    let player: Player
    let importMusic: () -> Void
    @State private var selectedTab: MeltSettingsTab =
        MeltSettingsTab.resolve(ProcessInfo.processInfo.environment["MELT_SETTINGS_TAB"] ?? "crystal")
    @State private var searchQuery = ""
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("homeMusicSource") private var source = ""
    @AppStorage("restoreLastSection") private var restoreLastSection = false
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("glowLevel") private var glowRaw = MeltGlowLevel.balanced.rawValue
    @AppStorage("glowStrength") private var glowStrength = 0.5
    @AppStorage("auraEnabled") private var auraEnabled = true
    @AppStorage("auraDiffusion") private var auraDiffusion = 1.0
    @AppStorage("auraSaturation") private var auraSaturation = 1.0
    @AppStorage("auraTransitionSpeed") private var auraTransitionSpeed = 1.0
    @AppStorage("deepBlackPreserve") private var deepBlackPreserve = true
    @AppStorage("optFadeEnabled") private var optFadeEnabled = true
    @AppStorage("optFadeWidth") private var optFadeWidth = 180.0
    @AppStorage("optFadeSoftness") private var optFadeSoftness = 90.0
    @AppStorage("optFadeSilver") private var optFadeSilver = 35.0
    @AppStorage("optFadeBlack") private var optFadeBlack = 100.0
    @AppStorage("optFadeDissolve") private var optFadeDissolve = 85.0
    @AppStorage("optFadeDuration") private var optFadeDuration = 900.0
    @AppStorage("optFadeOrganic") private var optFadeOrganic = 12.0
    @AppStorage("optFadeLens") private var optFadeLens = 40.0
    @AppStorage("appBrightness") private var appBrightness = 1.0
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue
    @AppStorage("particleMode") private var particleRaw = MeltParticles.off.rawValue
    @AppStorage("pointerMode") private var pointerRaw = MeltPointer.subtle.rawValue
    @AppStorage("visualPreset") private var presetRaw = ""
    @AppStorage("crystalEnabled") private var crystalEnabled = true
    @AppStorage("crystalTransmittance") private var crystalTransmittance = 0.85
    @AppStorage("crystalHaze") private var crystalHaze = 0.14
    @AppStorage("crystalSpecular") private var crystalSpecular = 1.0
    @AppStorage("crystalEdgeReflection") private var crystalEdgeReflection = 0.65
    @AppStorage("crystalElasticity") private var crystalElasticity = 0.75
    @AppStorage("spaceCoverScale") private var spaceCoverScale = 1.0
    @AppStorage("spaceCoverSpacing") private var spaceCoverSpacing = 0.64
    @AppStorage("spaceCoverAngle") private var spaceCoverAngle = 55.0
    @AppStorage("spaceReflection") private var spaceReflection = 0.18
    @AppStorage("spaceInertia") private var spaceInertia = 1.0
    @AppStorage("spaceVinylScale") private var spaceVinylScale = 1.0
    @AppStorage("spectraEnabled") private var spectraEnabled = true
    @AppStorage("historyEnabled") private var historyEnabled = true
    @AppStorage("immersiveLayout") private var immersiveRaw = MeltImmersiveLayout.particleLyrics.rawValue
    @AppStorage("immersiveAutoHide") private var immersiveAutoHide = true
    @AppStorage("customAccentEnabled") private var customAccentEnabled = false
    @AppStorage("customAccentR") private var customAccentR = 0.36
    @AppStorage("customAccentG") private var customAccentG = 0.68
    @AppStorage("customAccentB") private var customAccentB = 0.98
    @AppStorage("customWallpaperPath") private var customWallpaperPath = ""
    @AppStorage("customWallpaperOpacity") private var customWallpaperOpacity = 0.55
    @AppStorage("customWallpaperBlur") private var customWallpaperBlur = 8.0
    @AppStorage("bounceStrength") private var bounceStrength = 0.78
    @AppStorage("waveRippleIntensity") private var waveRippleIntensity = 0.80
    @AppStorage("appearanceProfilesJSON") private var profilesJSON = "[]"

    @State private var studioSwitchPreview = true
    @State private var studioSliderPreview = 0.68
    @State private var newProfileName = ""
    @State private var ioStatus: String?
    @State private var healthReport: LibraryHealthReport?
    @State private var outputDeviceName = MeltAudioDeviceReader.defaultOutputDeviceName()
    @State private var residentMB = MeltAudioDeviceReader.residentMemoryMB()

    @ObservedObject private var accounts = MusicAccounts.shared
    @ObservedObject private var history = MeltHistoryStore.shared
    @ObservedObject private var sleepTimer = MeltSleepTimer.shared
    @ObservedObject private var visibility = MeltVisibility.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var schemeContrast

    private var colors: MeltColors { meltColors(scheme) }
    private var increaseContrast: Bool { schemeContrast == .increased }
    private var filteredTabs: [MeltSettingsTab] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return MeltSettingsTab.allCases }
        return MeltSettingsTab.allCases.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.keywords.localizedCaseInsensitiveContains(q) }
    }

    private var savedProfiles: [MeltAppearanceProfile] {
        guard let data = profilesJSON.data(using: .utf8),
              let list = try? JSONDecoder().decode([MeltAppearanceProfile].self, from: data) else {
            return []
        }
        return list
    }

    var body: some View {
        HStack(spacing: MeltSpace.m) {
            VStack(alignment: .leading, spacing: 5) {
                MeltBrandMark(iconSize: 22, showWordmark: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 4)
                    .padding(.bottom, 6)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(colors.textTertiary)
                    TextField(tr("搜索控制中心", "Search settings"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(MeltFont.caption)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(colors.textTertiary)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous).fill(colors.surfaceSunken))
                .overlay(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous).strokeBorder(colors.separator, lineWidth: 0.6))
                .padding(.bottom, 6)
                .onChange(of: searchQuery) { _, _ in
                    if let first = filteredTabs.first, !filteredTabs.contains(selectedTab) {
                        selectedTab = first
                    }
                }

                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredTabs) { tab in
                            let active = selectedTab == tab
                            Button {
                                withAnimation(reduceMotion ? nil : MeltMotion.bouncy) { selectedTab = tab }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tab.badgeColor))
                                    Text(tab.title)
                                        .font(MeltFont.bodyMedium)
                                        .foregroundStyle(active ? colors.textPrimary : colors.textSecondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.5)
                                .background {
                                    if active {
                                        RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous)
                                            .fill(colors.selected)
                                            .overlay(RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous)
                                                .strokeBorder(colors.glassRimTop, lineWidth: 0.8))
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: MeltRadius.row, style: .continuous))
                            }
                            .buttonStyle(MeltBouncyButtonStyle())
                        }
                    }
                }
                .scrollIndicators(.never)
                Spacer(minLength: 0)
            }
            .padding(MeltSpace.s)
            .frame(width: 218)
            .frame(maxHeight: .infinity)
            .meltGlass(.floating, radius: MeltRadius.panel)

            ScrollView {
                VStack(alignment: .leading, spacing: MeltSpace.l) {
                    header
                    switch selectedTab {
                    case .general: general
                    case .appearance: appearanceSection
                    case .aura:
                        lightingSection
                        customStudioSection
                        auraSection
                    case .crystal:
                        crystalStudioSection
                        immersiveSection
                    case .space: spaceEngineSection
                    case .playback: playbackSection
                    case .accounts: accountsSection
                    case .library: libraryPerformanceSection
                    case .about:
                        aboutSection
                        accessibilitySection
                        resetSection
                    }
                }
                .padding(MeltSpace.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .scrollContentBackground(.hidden)
            .transparentScrollBackground()
            .meltGlass(.subtle, radius: MeltRadius.panel, shadow: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(MeltSpace.m)
        .background {
            MeltEnvironment(
                colors: AlbumAmbientStore.shared.colors(for: player.current),
                scheme: scheme,
                playing: true
            )
        }
        .frame(minWidth: 820, minHeight: 620)
    }

    private var subtitle: String {
        switch selectedTab {
        case .about: return tr("版本、更新日志、用户协议、隐私与许可，全部随应用离线提供。",
                               "Version, release notes, terms, privacy and licences — all bundled and readable offline.")
        case .playback: return tr("音频输出设备、实时本地频谱与播放偏好设置。", "CoreAudio output, local PCM spectra, sleep timer and playback preferences.")
        case .accounts: return tr("平台账号、最近同步时间与状态摘要。", "Connected platforms, last sync time and status summary.")
        case .library: return tr("非破坏性资料库健康扫描与实时运行内存监控。", "Non-destructive library health check and runtime performance diagnostics.")
        case .aura: return tr("浮光视界光场扩散、纯黑保留、自定义色调与光学过渡。", "Aura Environment light diffusion, deep-black preservation and optical fade.")
        case .crystal: return tr("光学工作室实时预览与 MELT CRYSTAL 5.0 参数、沉浸展厅布局。", "Light Lab live preview, CRYSTAL 5.0 optics & Immersive Space layout.")
        case .space: return tr("Cover Flow 空间透视、倒影、黑胶比例与桌面粒子场。", "Cover Flow geometry, reflections, vinyl scale, pointer light & particles.")
        default: return tr("所有外观、晶透玻璃与光场配置均实时生效。", "Appearance, Crystal Glass and Aura Environment changes apply live.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(selectedTab.title).font(MeltFont.pageTitle).foregroundStyle(colors.textPrimary)
            Text(subtitle).font(MeltFont.caption).foregroundStyle(colors.textTertiary)
        }
    }

    // MARK: 1. General

    private var general: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("通用", "General")) {
                MeltSettingsRow(title: tr("语言", "Language"), detail: tr("整个界面立即切换，无需重启。", "The whole interface updates without a restart.")) {
                    GlassLanguagePicker()
                }
                MeltSettingsRow(title: tr("主页音乐来源", "Home music source"), detail: tr("主页 Cover Flow 读取这个来源。", "Home Cover Flow reads from this source.")) {
                    Menu {
                        Button(tr("本地音乐", "Local music")) { source = "local" }
                        ForEach(accounts.accounts.filter { $0.providerID == "qq" && !$0.songs.isEmpty }) { account in
                            Button(tr("QQ 音乐", "QQ Music") + " · " + (account.nickname ?? tr(account.label))) { source = account.id.uuidString }
                        }
                    } label: {
                        Text(accounts.accounts.first { $0.id.uuidString == source }.map { tr("QQ 音乐", "QQ Music") + " · " + ($0.nickname ?? tr($0.label)) } ?? tr("本地音乐", "Local music"))
                            .font(MeltFont.control)
                            .foregroundStyle(colors.textPrimary)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(Capsule(style: .continuous).fill(colors.surfaceSunken))
                            .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }
                MeltSettingsRow(title: tr("启动时恢复上次页面", "Restore last visited space"), detail: tr("下次打开直接回到上次浏览的空间。", "Return to the last visited space at launch.")) {
                    MeltLiquidSwitch(isOn: $restoreLastSection)
                }
                MeltSettingsRow(title: tr("导入音乐", "Import music"), detail: tr("文件保留在原位置，不复制。", "Files stay where they are; nothing is copied."), showsDivider: false) {
                    Button(action: importMusic) {
                        Label(tr("选择文件", "Choose files"), systemImage: "plus")
                            .font(MeltFont.control)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(Capsule(style: .continuous).fill(colors.surfaceSunken))
                            .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
                    }
                    .buttonStyle(MeltBouncyButtonStyle())
                    .disabled(player.importing)
                }
            }
            MeltIgnitionSettingsSection()
        }
    }

    // MARK: 2. Appearance + 10 Presets + Profiles + JSON Export/Import

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("主题外观", "Appearance")) {
                HStack(spacing: 14) {
                    themeCard(key: "light", title: tr("浅色", "Light"), bgTop: Color(white: 0.96), bgBottom: Color(white: 0.90), cardFill: .white)
                    themeCard(key: "dark", title: tr("深色", "Dark"), bgTop: Color(white: 0.16), bgBottom: Color(white: 0.10), cardFill: Color(white: 0.22))
                    themeCard(key: "system", title: tr("自动", "Auto"), bgTop: Color(white: 0.94), bgBottom: Color(white: 0.14), cardFill: Color(white: 0.55))
                }
                .padding(MeltSpace.m)
            }

            MeltSettingsSection(title: tr("视觉预设（10 套风格）", "Visual Presets (10 Styles)"),
                                footnote: tr("每套预设都会协同设置晶透材质、浮光视界、空间深度与渲染质量。",
                                             "Each preset coordinates Crystal Glass, Aura Environment, Space depth & quality.")) {
                let resolvedPreset = MeltVisualPreset.resolve(presetRaw)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 152, maximum: 220), spacing: 10)], spacing: 10) {
                    ForEach(MeltVisualPreset.allCases) { preset in
                        let active = resolvedPreset == preset
                        Button {
                            withAnimation(reduceMotion ? nil : MeltMotion.bouncy) { preset.apply() }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(preset.title)
                                        .font(MeltFont.bodyMedium)
                                        .foregroundStyle(colors.textPrimary)
                                    Spacer(minLength: 4)
                                    if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(colors.accent)
                                    }
                                }
                                Text(preset.detail)
                                    .font(MeltFont.micro)
                                    .foregroundStyle(colors.textTertiary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous)
                                .fill(active ? colors.selected : colors.surfaceSunken))
                            .overlay(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous)
                                .strokeBorder(active ? colors.accent : colors.separator, lineWidth: active ? 1.2 : 0.7))
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }
                }
                .padding(MeltSpace.m)

                MeltSettingsRow(title: tr("玻璃材质等级", "Glass material"), detail: material.detail, showsDivider: false) {
                    MeltSegmented(options: MeltMaterial.allCases.map { ($0.rawValue, $0.title) },
                                  selection: $materialRaw, compact: true)
                }
            }

            MeltSettingsSection(title: tr("外观配置方案与 JSON 导出", "Appearance Profiles & JSON Config"),
                                footnote: tr("仅保存安全校验后的视觉参数；绝不包含账号 Cookie、密钥或本地文件路径。",
                                             "Stores validated visual parameters only; never contains cookies, keys or file paths.")) {
                HStack(spacing: 8) {
                    TextField(tr("配置名称（如：夜间黑胶）", "Profile name (e.g. Night Vinyl)"), text: $newProfileName)
                        .textFieldStyle(.plain)
                        .font(MeltFont.control)
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous).fill(colors.surfaceSunken))
                        .overlay(RoundedRectangle(cornerRadius: MeltRadius.small, style: .continuous).strokeBorder(colors.separator, lineWidth: 0.6))
                    Button(tr("保存当前方案", "Save Profile")) {
                        saveCurrentProfile()
                    }
                    .font(MeltFont.control)
                    .padding(.horizontal, 12).frame(height: 30)
                    .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                    .buttonStyle(MeltBouncyButtonStyle())
                }
                .padding(.horizontal, MeltSpace.s + 2)
                .padding(.vertical, 10)

                ForEach(savedProfiles) { profile in
                    MeltSettingsRow(title: profile.name, detail: "\(profile.config.appearance) · \(profile.config.materialMode)") {
                        HStack(spacing: 8) {
                            Button(tr("应用", "Apply")) {
                                withAnimation(reduceMotion ? nil : MeltMotion.bouncy) {
                                    profile.config.apply()
                                }
                            }
                            .font(MeltFont.control)
                            .padding(.horizontal, 10).frame(height: 26)
                            .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                            .buttonStyle(MeltBouncyButtonStyle())

                            Button {
                                deleteProfile(profile.id)
                            } label: {
                                Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(colors.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                MeltSettingsRow(title: tr("配置导入 / 导出", "Import / Export JSON"),
                                detail: ioStatus ?? tr("支持与团队或另一台 Mac 分享纯视觉配置。", "Share pure visual presets as validated JSON."),
                                showsDivider: false) {
                    HStack(spacing: 8) {
                        Button(tr("导入 JSON…", "Import…")) { importConfigJSON() }
                            .font(MeltFont.control)
                            .padding(.horizontal, 11).frame(height: 28)
                            .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                            .buttonStyle(MeltBouncyButtonStyle())
                        Button(tr("导出 JSON…", "Export…")) { exportConfigJSON() }
                            .font(MeltFont.control)
                            .padding(.horizontal, 11).frame(height: 28)
                            .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                            .buttonStyle(MeltBouncyButtonStyle())
                    }
                }
            }
        }
    }

    private func saveCurrentProfile() {
        let name = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var list = savedProfiles
        list.insert(MeltAppearanceProfile(id: UUID().uuidString, name: name, config: .captureCurrent()), at: 0)
        if let data = try? JSONEncoder().encode(list), let str = String(data: data, encoding: .utf8) {
            profilesJSON = str
            newProfileName = ""
            ioStatus = tr("已保存外观方案「\(name)」", "Saved profile \"\(name)\"")
        }
    }

    private func deleteProfile(_ id: String) {
        let next = savedProfiles.filter { $0.id != id }
        if let data = try? JSONEncoder().encode(next), let str = String(data: data, encoding: .utf8) {
            profilesJSON = str
        }
    }

    private func exportConfigJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MELT-Visual-Preset.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(MeltVisualConfiguration.captureCurrent())
            try data.write(to: url, options: .atomic)
            ioStatus = tr("已导出至 \(url.lastPathComponent)", "Exported \(url.lastPathComponent)")
        } catch {
            ioStatus = tr("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)")
        }
    }

    private func importConfigJSON() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(MeltVisualConfiguration.self, from: data)
            decoded.apply()
            ioStatus = tr("已校验并应用 \(url.lastPathComponent)", "Validated & applied \(url.lastPathComponent)")
        } catch {
            ioStatus = tr("无效预设 JSON：\(error.localizedDescription)", "Invalid preset JSON: \(error.localizedDescription)")
        }
    }

    private func themeCard(key: String, title: String, bgTop: Color, bgBottom: Color, cardFill: Color) -> some View {
        let active = appearance == key
        return Button {
            withAnimation(reduceMotion ? nil : MeltMotion.theme) { appearance = key }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [bgTop, bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(height: 62)
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(cardFill.opacity(0.9))
                            .frame(width: 24, height: 38)
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(colors.accent.opacity(0.75))
                                .frame(width: 26, height: 22)
                            Capsule().fill(cardFill.opacity(0.85)).frame(height: 7)
                        }
                    }
                    .padding(8)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(active ? colors.accent : colors.separator, lineWidth: active ? 2 : 0.8)
                )

                Text(title)
                    .font(.system(size: 12, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? colors.textPrimary : colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MeltBouncyButtonStyle())
    }

    // MARK: 3. Aura Environment (浮光视界)

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(red: customAccentR, green: customAccentG, blue: customAccentB) },
            set: { newColor in
                if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                    customAccentR = Double(ns.redComponent)
                    customAccentG = Double(ns.greenComponent)
                    customAccentB = Double(ns.blueComponent)
                    customAccentEnabled = true
                }
            }
        )
    }

    private var lightingSection: some View {
        MeltSettingsSection(title: tr("浮光视界 · 环境光场", "Aura Environment"),
                            footnote: tr("应用内环境亮度仅调节 MELT 内部光场，不改变 macOS 硬件屏幕亮度。黑胶页面强制保持纯黑基底。",
                                         "Adjusts internal MELT Aura only without changing macOS display brightness. Vinyl keeps pure black.")) {
            MeltSettingsRow(title: tr("启用浮光视界", "Enable Aura Environment"),
                            detail: tr("根据当前封面自动投影极低对比环境漫射光。", "Projects gentle album-derived ambient aura."),
                            showsDivider: true) {
                MeltLiquidSwitch(isOn: $auraEnabled)
            }
            MeltSettingsRow(title: tr("纯黑保留（暗色防发灰）", "Preserve Deep Black"),
                            detail: tr("压暗深色基底并保护高对比文字区域不被光场雾化。", "Protects deep black stage from grey wash."),
                            showsDivider: auraEnabled) {
                MeltLiquidSwitch(isOn: $deepBlackPreserve)
            }
            if auraEnabled {
                auraSlider(tr("应用内环境亮度", "In-app ambient brightness"), value: $appBrightness, range: 0.35...1.45, unit: "%", scaleDisplay: 100)
                MeltSettingsRow(title: tr("光晕等级", "Glow level"), detail: glow.detail, showsDivider: false) {
                    MeltSegmented(options: MeltGlowLevel.allCases.map { ($0.rawValue, $0.title) },
                                  selection: $glowRaw, compact: true)
                }
                if glow == .custom {
                    auraSlider(tr("自定义强度", "Custom strength"), value: $glowStrength, range: 0...1, unit: "%", scaleDisplay: 100)
                }
                DisclosureGroup {
                    VStack(spacing: 0) {
                        auraSlider(tr("光场扩散范围", "Aura diffusion"), value: $auraDiffusion, range: 0.5...1.6, unit: "%", scaleDisplay: 100)
                        auraSlider(tr("环境色彩饱和度", "Aura saturation"), value: $auraSaturation, range: 0.4...1.4, unit: "%", scaleDisplay: 100)
                        auraSlider(tr("切歌渐变速度", "Transition speed"), value: $auraTransitionSpeed, range: 0.5...2.0, unit: "x", decimals: 1)
                    }
                    .padding(.top, 4)
                } label: {
                    Text(tr("高级光场参数", "Advanced field"))
                        .font(MeltFont.body).foregroundStyle(colors.textSecondary)
                }
                .tint(colors.accent)
                .padding(.horizontal, MeltSpace.s + 2)
                .padding(.vertical, 8)
            }
        }
    }

    private var customStudioSection: some View {
        let swatches: [(String, Double, Double, Double)] = [
            (tr("冰川蓝", "Glacier"), 0.34, 0.68, 0.98),
            (tr("极光青", "Aurora"), 0.22, 0.84, 0.76),
            (tr("樱花粉", "Sakura"), 0.96, 0.48, 0.72),
            (tr("紫晶魅", "Amethyst"), 0.64, 0.46, 0.98),
            (tr("琥珀金", "Amber"), 0.96, 0.68, 0.26),
            (tr("翡翠绿", "Emerald"), 0.28, 0.82, 0.52)
        ]

        return VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("自定义主题色与背景图片", "Custom Accent & Wallpaper"),
                                footnote: tr("可选固定主题色调，或设置一张底层透光壁纸穿透所有晶透玻璃。",
                                             "Optionally lock a custom accent tint or set a subtle backdrop image behind Crystal Glass.")) {
                MeltSettingsRow(title: tr("固定自定义光色", "Lock custom aura color"),
                                detail: tr("关闭时随播放专辑自动提取。", "Off: adapts automatically to album art.")) {
                    HStack(spacing: 10) {
                        ColorPicker("", selection: customColorBinding, supportsOpacity: false).labelsHidden()
                        MeltLiquidSwitch(isOn: $customAccentEnabled)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(swatches, id: \.0) { name, r, g, b in
                            Button {
                                withAnimation(MeltMotion.bouncy) {
                                    customAccentR = r; customAccentG = g; customAccentB = b
                                    customAccentEnabled = true
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Circle().fill(Color(red: r, green: g, blue: b)).frame(width: 10, height: 10)
                                    Text(name).font(MeltFont.micro).foregroundStyle(colors.textPrimary)
                                }
                                .padding(.horizontal, 9)
                                .frame(height: 26)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                            }
                            .buttonStyle(MeltBouncyButtonStyle())
                        }
                    }
                    .padding(.horizontal, MeltSpace.s + 2)
                    .padding(.vertical, 8)
                }

                MeltSettingsRow(title: tr("背景壁纸", "Wallpaper image"),
                                detail: customWallpaperPath.isEmpty ? tr("未设置背景图片", "No wallpaper image selected") : URL(fileURLWithPath: customWallpaperPath).lastPathComponent) {
                    HStack(spacing: 8) {
                        if !customWallpaperPath.isEmpty {
                            Button(tr("清除", "Clear")) { customWallpaperPath = "" }
                                .font(MeltFont.control)
                                .padding(.horizontal, 11).frame(height: 28)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                                .buttonStyle(MeltBouncyButtonStyle())
                        }
                        Button(tr("选择图片…", "Choose Image…")) { pickWallpaper() }
                            .font(MeltFont.control)
                            .padding(.horizontal, 12).frame(height: 28)
                            .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                            .buttonStyle(MeltBouncyButtonStyle())
                    }
                }
                auraSlider(tr("图片透光度", "Wallpaper opacity"), value: $customWallpaperOpacity, range: 0.10...1.0, unit: "%", scaleDisplay: 100)
                auraSlider(tr("液态模糊度", "Backdrop blur"), value: $customWallpaperBlur, range: 0...40, unit: "pt")
            }
        }
    }

    private func pickWallpaper() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url {
            customWallpaperPath = url.path
        }
    }

    private var opticalPreview: some View {
        ZStack(alignment: .leading) {
            Color.black
            HStack(spacing: 0) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 84)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(LinearGradient(colors: [.white.opacity(0.22), .clear],
                                                        startPoint: .leading, endPoint: .trailing))
                            .frame(width: 18)
                    }
                Spacer(minLength: 0)
            }
            OpticalFade(boundaryX: 84, colors: AlbumAmbientColors.fallback,
                        scheme: .dark, previewScale: 0.5)
        }
        .frame(height: 84)
        .clipShape(RoundedRectangle(cornerRadius: MeltRadius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MeltRadius.card, style: .continuous)
                .strokeBorder(colors.separator, lineWidth: 0.7)
        }
    }

    private var auraSection: some View {
        MeltSettingsSection(title: tr("光学材质过渡", "Optical Material Transition"),
                            footnote: tr("侧栏玻璃与内容区之间的柔和渐隐边界。",
                                         "Dissolves the crystal sidebar cleanly into the deep stage.")) {
            opticalPreview
            MeltSettingsRow(title: tr("渐变材质过渡", "Optical transition"),
                            detail: tr("关闭后不再叠加材质消融层", "Off removes the dissolution layer")) {
                MeltLiquidSwitch(isOn: $optFadeEnabled)
            }
            auraSlider(tr("过渡范围", "Transition width"), value: $optFadeWidth, range: 40...320, unit: "pt")
            auraSlider(tr("渐变柔和度", "Transition softness"), value: $optFadeSoftness, range: 0...100, unit: "%")
            auraSlider(tr("银白光学高光", "Silver reflection"), value: $optFadeSilver, range: 0...100, unit: "%")
            auraSlider(tr("纯黑保留", "Pure black preservation"), value: $optFadeBlack, range: 0...100, unit: "%")
            auraSlider(tr("光学消融强度", "Material dissolution"), value: $optFadeDissolve, range: 0...100, unit: "%")
            auraSlider(tr("边缘透镜", "Edge lensing"), value: $optFadeLens, range: 0...100, unit: "%")
        }
    }

    // MARK: 4. Crystal & Studio (MELT CRYSTAL 3.0)

    private var crystalStudioSection: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltLightLab(artwork: player.current?.artwork.flatMap { NSImage(data: $0) },
                         ambient: AlbumAmbientStore.shared.colors(for: player.current))

            MeltSettingsSection(title: tr("晶透材质", "Crystal Material"),
                                footnote: tr("关闭后全应用改用实色面板，相关选项随之隐藏。",
                                             "When off, the app uses solid panels and these options hide.")) {
                MeltSettingsRow(title: tr("启用液态玻璃", "Liquid Glass"),
                                detail: tr("macOS 26 实时光学透射。", "macOS 26 live optical transmission."),
                                showsDivider: crystalEnabled) {
                    MeltLiquidSwitch(isOn: $crystalEnabled)
                }
                if crystalEnabled {
                    auraSlider(tr("通透度", "Transparency"), value: $crystalTransmittance, range: 0.10...1.0, unit: "%", scaleDisplay: 100)
                    auraSlider(tr("雾度", "Haze"), value: $crystalHaze, range: 0.0...0.60, unit: "%", scaleDisplay: 100)
                    DisclosureGroup {
                        VStack(spacing: 0) {
                            auraSlider(tr("镜面高光", "Specular highlight"), value: $crystalSpecular, range: 0.0...1.5, unit: "%", scaleDisplay: 100)
                            auraSlider(tr("边缘反射", "Edge reflection"), value: $crystalEdgeReflection, range: 0.0...1.0, unit: "%", scaleDisplay: 100)
                            auraSlider(tr("物理弹性", "Elasticity"), value: $crystalElasticity, range: 0.0...1.0, unit: "%", scaleDisplay: 100)
                            auraSlider(tr("震动波纹", "Wave ripple"), value: $waveRippleIntensity, range: 0.1...1.5, unit: "%", scaleDisplay: 100)
                        }
                        .padding(.top, 4)
                    } label: {
                        Text(tr("高级光学参数", "Advanced optics"))
                            .font(MeltFont.body).foregroundStyle(colors.textSecondary)
                    }
                    .tint(colors.accent)
                    .padding(.horizontal, MeltSpace.s + 2)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private var immersiveSection: some View {
        MeltSettingsSection(title: tr("沉浸展厅", "Immersive Space"),
                            footnote: tr("播放栏右侧按钮或 ⌘⇧F 进入，Esc 退出。切换时保持音频连续不中断。",
                                         "Enter from the dock or ⌘⇧F, press Esc to exit without interrupting audio.")) {
            MeltSettingsRow(title: tr("默认展厅布局", "Default layout"),
                            detail: (MeltImmersiveLayout(rawValue: immersiveRaw) ?? .particleLyrics).detail) {
                MeltSegmented(options: MeltImmersiveLayout.allCases.map { ($0.rawValue, $0.title) },
                              selection: $immersiveRaw, compact: true)
            }
            MeltSettingsRow(title: tr("控件自动沉降隐藏", "Auto-hide & sink controls"),
                            detail: tr("无操作后进度条与控件优雅沉底，移动鼠标立即浮现。", "Controls fade and progress bar sinks when idle; move pointer to wake."), showsDivider: false) {
                MeltLiquidSwitch(isOn: $immersiveAutoHide)
            }
        }
    }

    // MARK: 5. Space Engine

    private var spaceEngineSection: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("Cover Flow 与黑胶空间物理", "Cover Flow & Vinyl Spatial Physics"),
                                footnote: tr("实时调节主页 Cover Flow 的封面尺度、扇形倾角、地面倒影与滑动惯性。",
                                             "Tune Home Cover Flow cover scale, tilt angle, floor reflection and drag inertia live.")) {
                auraSlider(tr("封面尺寸倍率", "Cover size scale"), value: $spaceCoverScale, range: 0.80...1.25, unit: "%", scaleDisplay: 100)
                auraSlider(tr("横向间距系数", "Cover spacing"), value: $spaceCoverSpacing, range: 0.50...0.82, unit: "%", scaleDisplay: 100)
                auraSlider(tr("侧翼旋转倾角", "Wing tilt angle"), value: $spaceCoverAngle, range: 28...68, unit: "°")
                auraSlider(tr("地面镜像倒影", "Floor reflection"), value: $spaceReflection, range: 0.0...0.40, unit: "%", scaleDisplay: 100)
                auraSlider(tr("滑动惯性系数", "Scroll inertia"), value: $spaceInertia, range: 0.6...1.5, unit: "x", decimals: 1)
                auraSlider(tr("黑胶唱盘比例", "Vinyl record scale"), value: $spaceVinylScale, range: 0.85...1.20, unit: "%", scaleDisplay: 100)
            }

            MeltSettingsSection(title: tr("桌面微光粒子与指针场", "Particles & Pointer Field")) {
                MeltSettingsRow(title: tr("背景粒子特效", "Background particles"), detail: (MeltParticles(rawValue: particleRaw) ?? .off).detail) {
                    MeltSegmented(options: MeltParticles.allCases.map { ($0.rawValue, $0.title) },
                                  selection: $particleRaw, compact: true)
                }
                MeltSettingsRow(title: tr("鼠标光线场", "Pointer light field"), detail: (MeltPointer(rawValue: pointerRaw) ?? .subtle).detail, showsDivider: false) {
                    MeltSegmented(options: MeltPointer.allCases.map { ($0.rawValue, $0.title) },
                                  selection: $pointerRaw, compact: true)
                }
            }
        }
    }

    // MARK: 6. Audio & Playback

    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("音频输出与实时分析", "Audio Output & Real-time Analysis")) {
                MeltSettingsRow(title: tr("当前输出设备", "Current output device"),
                                detail: tr("通过 macOS CoreAudio 实时读取系统默认音频硬件。", "Read directly from macOS CoreAudio default output device.")) {
                    HStack(spacing: 8) {
                        Text(outputDeviceName)
                            .font(MeltFont.control)
                            .foregroundStyle(colors.textPrimary)
                            .lineLimit(1)
                        Button {
                            outputDeviceName = MeltAudioDeviceReader.defaultOutputDeviceName()
                        } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11))
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }
                }
                MeltSettingsRow(title: tr("本地音频实时频谱", "Local PCM real FFT spectra"),
                                detail: tr("仅对本地文件使用 Accelerate vDSP 计算真实 8 频段能量；在线网页播放自动关闭，绝不伪造。",
                                           "Uses Accelerate vDSP on local files only; automatically off on web streams (zero fake data).")) {
                    MeltLiquidSwitch(isOn: $spectraEnabled)
                }
                MeltSettingsRow(title: tr("记录播放历史", "Track listening history"),
                                detail: tr("当前已记录 \(history.entries.count) 条，可在资料库「最近播放」查看。",
                                           "\(history.entries.count) entries saved for Recently Played."), showsDivider: false) {
                    HStack(spacing: 10) {
                        if !history.entries.isEmpty {
                            Button(tr("清空历史", "Clear")) { history.clear() }
                                .font(MeltFont.caption)
                                .foregroundStyle(colors.textSecondary)
                                .buttonStyle(.plain)
                        }
                        MeltLiquidSwitch(isOn: $historyEnabled)
                    }
                }
            }

            MeltSettingsSection(title: tr("睡眠定时与交互行为", "Sleep Timer & Behavior")) {
                MeltSettingsRow(title: tr("睡眠定时", "Sleep timer"),
                                detail: sleepTimer.isActive ? tr("剩余：", "Remaining: ") + sleepTimer.label : tr("未开启", "Off")) {
                    HStack(spacing: 6) {
                        ForEach([15, 30, 60], id: \.self) { m in
                            Button("\(m)m") { sleepTimer.start(minutes: m, player: player) }
                                .font(MeltFont.micro)
                                .padding(.horizontal, 8).frame(height: 24)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                                .buttonStyle(MeltBouncyButtonStyle())
                        }
                        Button(tr("曲末", "End")) { sleepTimer.startEndOfTrack() }
                            .font(MeltFont.micro)
                            .padding(.horizontal, 8).frame(height: 24)
                            .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                            .buttonStyle(MeltBouncyButtonStyle())
                        if sleepTimer.isActive {
                            Button(tr("停止", "Stop")) { sleepTimer.cancel() }
                                .font(MeltFont.micro)
                                .foregroundStyle(colors.warning)
                                .buttonStyle(.plain)
                        }
                    }
                }
                toggleRow(tr("滑动专辑时切换播放", "Play on swipe"), detail: tr("关闭后可先浏览再点击播放。", "Off: browse first, then press play."), isOn: $swipePlayback)
                toggleRow(tr("切换页面时的光晕过渡", "Glow transition between pages"), detail: tr("在页面切换时保留一次柔和的光晕。", "Keeps one soft glow pass when pages change."), isOn: $sweepEnabled)
                toggleRow(tr("主页封面柔光背景", "Artwork glow on Home"), detail: tr("用当前封面投影环境光。", "Uses the current cover for Aura glow."), isOn: $albumGlow, showsDivider: false)
            }
        }
    }

    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>, showsDivider: Bool = true) -> some View {
        MeltSettingsRow(title: title, detail: detail, showsDivider: showsDivider) {
            MeltLiquidSwitch(isOn: isOn)
        }
    }

    // MARK: 7. Accounts

    private var accountsSection: some View {
        MeltSettingsSection(title: tr("音乐服务账号", "Music Services"),
                            footnote: tr("账号登录、扫码与 Cookie 绑定在主界面的「音乐服务」页面完成；这里汇总同步时间与状态。",
                                         "Sign-in and Cookie binding stay in Music Services; this shows sync times & status.")) {
            let connected = accounts.accounts.filter { $0.nickname != nil || !$0.playlists.isEmpty }
            if connected.isEmpty {
                MeltSettingsRow(title: tr("尚未连接账号", "No account connected"),
                                detail: tr("前往侧边栏「音乐服务」登录平台或导入歌单链接。", "Open Music Services in the sidebar to connect."), showsDivider: false) {
                    Button(tr("打开 MELT 主窗口", "Focus Main Window")) { NSApp.activate(ignoringOtherApps: true) }
                        .font(MeltFont.control).buttonStyle(.plain)
                        .foregroundStyle(colors.accent)
                }
            } else {
                ForEach(Array(connected.enumerated()), id: \.element.id) { idx, account in
                    let syncText = account.updated.map {
                        tr("上次同步：", "Last sync: ") + RelativeDateTimeFormatter().localizedString(for: $0, relativeTo: Date())
                    } ?? tr("尚未同步", "Not synced yet")
                    MeltSettingsRow(title: account.nickname ?? tr(account.label),
                                    detail: "\(account.statsLine) · \(syncText)",
                                    showsDivider: idx < connected.count - 1) {
                        MeltStatusBadge(text: tr("已连接", "Connected"), tone: colors.success)
                    }
                }
            }
        }
    }

    // MARK: 8. Library Health & Performance

    private var libraryPerformanceSection: some View {
        VStack(alignment: .leading, spacing: MeltSpace.l) {
            MeltSettingsSection(title: tr("资料库健康检查（只读安全扫描）", "Library Health Check (Read-only)"),
                                footnote: tr("扫描本地曲目路径有效性、缺失封面、重复项与异常时长，绝不自动删除磁盘上的任何文件。",
                                             "Scans file paths, missing art, duplicates and duration without deleting files on disk.")) {
                MeltSettingsRow(title: tr("检查本地资料库", "Scan local library"),
                                detail: healthReport.map {
                                    tr("总计 \($0.totalTracks) 首 · 失效路径 \($0.missingFileIDs.count) · 缺封面 \($0.missingArtworkCount) · 疑似重复 \($0.duplicateCount)",
                                       "\($0.totalTracks) tracks · \($0.missingFileIDs.count) missing · \($0.missingArtworkCount) no art · \($0.duplicateCount) dupes")
                                } ?? tr("点击运行健康诊断", "Click to scan local tracks"),
                                showsDivider: false) {
                    Button(tr("开始扫描", "Scan Now")) {
                        #if MELT_PORTABLE
                        healthReport = LibraryHealthReport.scan(modelContext.tracks)
                        #else
                        healthReport = LibraryHealthReport.scan(player.queue)
                        #endif
                    }
                    .font(MeltFont.control)
                    .padding(.horizontal, 12).frame(height: 28)
                    .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
                    .buttonStyle(MeltBouncyButtonStyle())
                }
            }

            MeltSettingsSection(title: tr("渲染性能与运行时状态", "Rendering Performance & Runtime")) {
                MeltSettingsRow(title: tr("渲染质量等级", "Rendering quality"), detail: quality.detail) {
                    MeltSegmented(options: MeltQuality.allCases.map { ($0.rawValue, $0.title) },
                                  selection: $qualityRaw, compact: true)
                }
                MeltSettingsRow(title: tr("实时常驻内存占用", "Resident memory footprint"),
                                detail: tr("通过 Mach task_info 实时采集当前进程物理内存。", "Measured live via Mach task_info resident_size.")) {
                    HStack(spacing: 8) {
                        Text(String(format: "%.1f MB", residentMB))
                            .font(MeltFont.number(12))
                            .foregroundStyle(colors.textPrimary)
                        Button {
                            residentMB = MeltAudioDeviceReader.residentMemoryMB()
                        } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11))
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }
                }
                MeltSettingsRow(title: tr("窗口遮挡自动休眠", "Occlusion auto-pause"),
                                detail: visibility.visible ? tr("窗口可见，实时渲染激活中", "Window visible, live effects active") : tr("窗口已最小化或遮挡，后台渲染已休眠", "Occluded, animations paused"),
                                showsDivider: false) {
                    MeltStatusBadge(text: visibility.visible ? tr("活跃", "Active") : tr("休眠", "Paused"),
                                    tone: visibility.visible ? colors.success : colors.textTertiary)
                }
            }
        }
    }

    // MARK: 9. Accessibility & About & Reset

    private var accessibilitySection: some View {
        MeltSettingsSection(title: tr("辅助功能", "Accessibility"),
                            footnote: tr("以上状态直接读取 macOS 系统设置，并在应用内即时生效。",
                                         "These states come from macOS and take effect immediately.")) {
            MeltSettingsRow(title: tr("减少动态效果", "Reduce Motion"),
                            detail: reduceMotion ? tr("已开启：动画改为淡入淡出。", "On: motion becomes a cross-fade.") : tr("跟随系统：未开启。", "Following the system: off.")) {
                MeltStatusBadge(text: reduceMotion ? tr("开启", "On") : tr("关闭", "Off"), tone: reduceMotion ? colors.success : colors.textTertiary)
            }
            MeltSettingsRow(title: tr("减少透明度", "Reduce Transparency"),
                            detail: reduceTransparency ? tr("已开启：所有玻璃回退为不透明材质。", "On: every glass surface becomes solid.") : tr("跟随系统：未开启。", "Following the system: off.")) {
                MeltStatusBadge(text: reduceTransparency ? tr("开启", "On") : tr("关闭", "Off"), tone: reduceTransparency ? colors.success : colors.textTertiary)
            }
            MeltSettingsRow(title: tr("增强对比度", "Increase Contrast"),
                            detail: increaseContrast ? tr("已开启：边框与文字对比增强。", "On: stronger borders and text.") : tr("跟随系统：未开启。", "Following the system: off."),
                            showsDivider: false) {
                MeltStatusBadge(text: increaseContrast ? tr("开启", "On") : tr("关闭", "Off"), tone: increaseContrast ? colors.success : colors.textTertiary)
            }
        }
    }

    private var resetSection: some View {
        MeltSettingsSection(title: tr("恢复默认", "Reset"),
                            footnote: tr("仅恢复外观、晶透玻璃与浮光视界为默认配置，绝不会删除音乐资料库或已连接账号。",
                                         "Resets appearance, Crystal & Aura only; never touches your library or accounts.")) {
            MeltSettingsRow(title: tr("恢复默认视觉设置", "Reset visual defaults"), showsDivider: false) {
                Button(tr("恢复默认", "Reset")) {
                    appearance = "dark"
                    MeltVisualPreset.signature.apply()
                    glowStrength = 0.5
                    optFadeEnabled = true
                    optFadeWidth = 180
                    optFadeSoftness = 90
                    optFadeSilver = 35
                    optFadeBlack = 100
                    optFadeDissolve = 85
                    optFadeDuration = 900
                    optFadeOrganic = 12
                    optFadeLens = 40
                    appBrightness = 1.0
                    auraDiffusion = 1.0
                    auraSaturation = 1.0
                    auraTransitionSpeed = 1.0
                    deepBlackPreserve = true
                    crystalEdgeReflection = 0.65
                    crystalElasticity = 0.75
                    spaceCoverScale = 1.0
                    spaceCoverSpacing = 0.64
                    spaceCoverAngle = 55.0
                    spaceReflection = 0.18
                    spaceInertia = 1.0
                    spaceVinylScale = 1.0
                    customAccentEnabled = false
                    customWallpaperPath = ""
                    bounceStrength = 0.78
                    waveRippleIntensity = 0.80
                }
                .font(MeltFont.control)
                .padding(.horizontal, 12).frame(height: 28)
                .background(Capsule(style: .continuous).fill(colors.surfaceSunken))
                .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
                .buttonStyle(MeltBouncyButtonStyle())
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            MeltSettingsSection(title: tr("关于 MELT", "About MELT")) {
                MeltSettingsRow(title: "MELT \(MeltLegalCopy.version)",
                                detail: tr("构建 \(MeltLegalCopy.build) · \(bundleID)", "Build \(MeltLegalCopy.build) · \(bundleID)")) {
                    MeltStatusBadge(text: tr("本机版", "On-device"), tone: colors.success)
                }
                MeltSettingsRow(title: tr("运行环境", "Environment"), detail: environmentSummary) { EmptyView() }
                MeltSettingsRow(title: tr("资料库位置", "Library location"), detail: libraryPath, showsDivider: false) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: libraryPath)])
                    } label: {
                        Image(systemName: "folder").font(.system(size: 11, weight: .medium)).foregroundStyle(colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(tr("在访达中显示", "Reveal in Finder"))
                }
            }
            MeltLegalSection()
        }
    }

    private func auraSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        unit: String,
        decimals: Int = 0,
        scaleDisplay: Double = 1
    ) -> some View {
        let shown = value.wrappedValue * scaleDisplay
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(MeltFont.body).foregroundStyle(colors.textPrimary)
                Spacer()
                Text(decimals == 0 ? "\(Int(shown.rounded()))\(unit)" : String(format: "%.\(decimals)f\(unit)", shown))
                    .font(MeltFont.number(11)).foregroundStyle(colors.textSecondary)
            }
            QuietSlider(value: value, range: range, accent: colors.accent)
                .frame(height: 20)
        }
        .padding(.horizontal, MeltSpace.s + 2)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.separator).frame(height: 0.6).padding(.leading, MeltSpace.s + 2)
        }
    }

    private var bundleID: String { Bundle.main.bundleIdentifier ?? "com.melt.music" }

    private var environmentSummary: String {
        let version = ProcessInfo.processInfo.operatingSystemVersionString
            .replacingOccurrences(of: "Version ", with: "")
        #if arch(arm64)
        let chip = tr("Apple 芯片", "Apple silicon")
        #else
        let chip = tr("Intel", "Intel")
        #endif
        return "macOS \(version.components(separatedBy: " (").first ?? version) · \(chip)"
    }

    private var libraryPath: String {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MELT").path ?? "~/Library/Application Support/MELT"
    }

    private var material: MeltMaterial { MeltMaterial(rawValue: materialRaw) ?? .adaptive }
    private var glow: MeltGlowLevel { MeltGlowLevel(rawValue: glowRaw) ?? .balanced }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }
}

/// Infrastructure only: call after provider-side verification, never upon text entry.
struct KeychainStore {
    let service = "com.melt.music"
    func store(_ value: Data, account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: value] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query; item[kSecValueData as String] = value; item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            try check(SecItemAdd(item as CFDictionary, nil))
        } else { try check(status) }
    }
    func delete(account: String) throws {
        let status = SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
    private func check(_ status: OSStatus) throws { if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) } }
}
