import SwiftUI
import AppKit

// MARK: - Documents
//
// Changelog, terms, disclaimer, privacy and credits live here as plain data so
// the About tab can render them without duplicating copy in two places. Every
// statement below describes what this build actually does; nothing is aspirational.

enum MeltLegalDoc: String, CaseIterable, Identifiable {
    case changelog, terms, disclaimer, privacy, credits

    var id: String { rawValue }

    var title: String {
        switch self {
        case .changelog: return tr("更新日志", "Release notes")
        case .terms: return tr("用户协议", "Terms of use")
        case .disclaimer: return tr("免责声明", "Disclaimer")
        case .privacy: return tr("隐私说明", "Privacy")
        case .credits: return tr("致谢与许可", "Credits & licences")
        }
    }

    var summary: String {
        switch self {
        case .changelog: return tr("0.1.0 起每个构建做了什么", "What each build changed, from 0.1.0")
        case .terms: return tr("许可范围、你的内容、第三方服务", "Licence scope, your files, third-party services")
        case .disclaimer: return tr("版权、可用性、与 Apple 无关", "Copyright, availability, no Apple affiliation")
        case .privacy: return tr("不上传、不追踪，数据都在本机", "Nothing uploaded, nothing tracked, all local")
        case .credits: return tr("框架、字体与音效来源", "Frameworks, type and where the sound comes from")
        }
    }

    var icon: String {
        switch self {
        case .changelog: return "clock.arrow.circlepath"
        case .terms: return "doc.text"
        case .disclaimer: return "exclamationmark.shield"
        case .privacy: return "lock.shield"
        case .credits: return "sparkles"
        }
    }

    var blocks: [MeltLegalBlock] {
        switch self {
        case .changelog: return MeltLegalCopy.changelog
        case .terms: return MeltLegalCopy.terms
        case .disclaimer: return MeltLegalCopy.disclaimer
        case .privacy: return MeltLegalCopy.privacy
        case .credits: return MeltLegalCopy.credits
        }
    }

    /// Long-form text, used by the "copy" affordance so a user can keep their own
    /// record of what they agreed to.
    var plainText: String {
        ([title, ""] + blocks.map { block in
            var lines: [String] = []
            if let heading = block.heading { lines.append(heading) }
            lines.append(contentsOf: block.bullets ? block.lines.map { "· \($0)" } : block.lines)
            return lines.joined(separator: "\n")
        }).joined(separator: "\n\n")
    }
}

struct MeltLegalBlock: Identifiable {
    let id = UUID()
    var heading: String?
    var lines: [String]
    var bullets: Bool

    init(_ heading: String? = nil, _ lines: [String], bullets: Bool = false) {
        self.heading = heading
        self.lines = lines
        self.bullets = bullets
    }
}

enum MeltLegalCopy {
    static let version = "0.1.0"
    static let build = "2"

    // MARK: Changelog

    static var changelog: [MeltLegalBlock] {
        [
            MeltLegalBlock("0.1.0 · \(tr("当前构建", "current build"))", [
                tr("MELT IGNITION 开屏：一条 4.2 秒时间轴走完虚空、欢迎、聚光灯点亮巨型 M、M·E·L·T 组装、晶透定格与扫光、液态消融、无缝交接主页。",
                   "MELT IGNITION: one 4.2 s timeline covers the void, the welcome line, a spotlight striking the giant M, M·E·L·T assembly, the crystal hold and sweep, liquid dissolution, and the handoff into the library."),
                tr("开屏音效全部由代码实时合成，与视觉共用同一时钟基准；跳过时整体淡出，关闭音效后不发声，也不打断正在播放的音乐。",
                   "The startup score is synthesised in code and shares one clock with the picture. Skipping fades it out, muting it silences it, and local playback is never interrupted."),
                tr("设置 → 通用 → MELT IGNITION：开关、四种启动模式、三档速度、仅首次播放，以及音量、聚光灯、玻璃质感、粒子四个 0–100 滑杆与实时预览。",
                   "Settings → General → MELT IGNITION: on/off, four start modes, three speeds, first-launch-only, four 0–100 sliders for level, spotlight, glass and particles, plus live preview."),
                tr("AURA 光场：侧栏与内容区改为整窗连续过渡，删掉页内遮罩并把黑胶渲染层的 backing layer 设为非不透明，竖直硬边消失。",
                   "AURA light field: sidebar and content now share one continuous window-wide fade; the in-page masks were removed and the vinyl layer's backing layer made non-opaque, so the vertical seam is gone."),
                tr("黑胶页固定为深色舞台：封面双面补光、唱臂与转盘联动，浅色主题下也不再发白。",
                   "The vinyl page always runs a dark stage: two-sided sleeve lighting, tonearm and platter linked, no more washed-out look in the light theme."),
                tr("沉浸模式收敛为粒子歌词、封面、氛围三种布局，去掉多余描边与焦点环。",
                   "Immersive mode settled on three layouts — particle lyrics, artwork, atmosphere — without the stray rim or focus ring."),
                tr("资料库、队列、封面流、导入与双语界面维持稳定；启动动画不阻塞资料库装载。",
                   "Library, queue, cover flow, import and the bilingual interface stay stable; the film never blocks the library from loading.")
            ], bullets: true),
            MeltLegalBlock("0.0.x · \(tr("内部构建", "internal builds"))", [
                tr("封面流、播放引擎、队列与音量、音乐服务连接、语言切换、外观与光效设置逐项落地。",
                   "Cover flow, the playback engine, queue and volume, the music-service connection, language switching, and the appearance and lighting settings landed one by one.")
            ], bullets: true)
        ]
    }

    // MARK: Terms

    static var terms: [MeltLegalBlock] {
        [
            MeltLegalBlock(tr("许可", "Licence"), [
                tr("MELT 授予你个人的、非独占的、不可转让的许可，在你自有的 Mac 上安装并使用本应用。",
                   "MELT grants you a personal, non-exclusive, non-transferable licence to install and use this app on a Mac you own."),
                tr("你可以为备份目的保留副本。除此之外，不得转售、出租、再分发、拆分组件单独分发，或对本应用进行反向工程——法律明确允许的情形除外。",
                   "You may keep copies for backup. Otherwise you may not resell, rent, redistribute, ship components separately, or reverse engineer the app, except where law expressly permits it.")
            ], bullets: true),
            MeltLegalBlock(tr("你的内容", "Your content"), [
                tr("你导入的音乐文件、封面与元数据，版权归你或原权利人所有，MELT 不主张任何权利。",
                   "The music files, artwork and metadata you import remain yours or their rightsholders'; MELT claims no rights over them."),
                tr("MELT 只记录文件在本机的位置与读取到的元数据，不复制、不转码、不上传你的音频。",
                   "MELT records only where a file sits on this Mac and the metadata it can read. It does not copy, transcode or upload your audio.")
            ], bullets: true),
            MeltLegalBlock(tr("第三方服务", "Third-party services"), [
                tr("连接音乐服务需要使用你自己的账号与授权，访问行为同时受该服务方的条款与隐私政策约束。",
                   "Connecting a music service uses your own account and authorisation, and that access is also governed by the provider's terms and privacy policy."),
                tr("MELT 不是任何音乐服务商的官方客户端，也不代表其立场。",
                   "MELT is not an official client of any music service and does not speak for one.")
            ], bullets: true),
            MeltLegalBlock(tr("不提供音源", "No catalogue included"), [
                tr("本应用不提供、不搜索、不下载任何音乐内容，也不绕过任何付费或地区限制。",
                   "The app does not provide, search for or download music, and does not circumvent any paywall or regional restriction.")
            ], bullets: true),
            MeltLegalBlock(tr("终止与变更", "Termination and changes"), [
                tr("你可以随时停止使用并删除应用与本地资料库。条款如有更新，随新版本一同发布，继续使用即视为接受。",
                   "You may stop using the app and delete it and its local library at any time. Updated terms ship with new builds; continuing to use the app means accepting them."),
                tr("本条款不排除你所在司法辖区赋予消费者的强制性法定权利。",
                   "Nothing here excludes mandatory consumer rights granted by your jurisdiction.")
            ], bullets: true)
        ]
    }

    // MARK: Disclaimer

    static var disclaimer: [MeltLegalBlock] {
        [
            MeltLegalBlock(tr("版权", "Copyright"), [
                tr("所有音乐、封面与相关素材的权利归各自权利人。你需要自行确认对所用内容拥有合法访问权。",
                   "All music, artwork and related material belongs to its rightsholders. You are responsible for making sure you may legally access what you play.")
            ], bullets: true),
            MeltLegalBlock(tr("可用性", "Availability"), [
                tr("第三方服务的曲库、接口与授权可能随时变化或中断，MELT 无法保证其持续可用。",
                   "A third-party catalogue, API or licence may change or stop at any time; MELT cannot guarantee continued availability."),
                tr("离线播放依赖你本机的文件；文件被移动或删除后，条目会显示为不可用而不是伪造播放。",
                   "Offline playback depends on files on this Mac. If a file moves or disappears, the entry shows as unavailable instead of pretending to play.")
            ], bullets: true),
            MeltLegalBlock(tr("与 Apple 无关", "No affiliation with Apple"), [
                tr("MELT 是独立应用，未获 Apple Inc. 赞助、认可或关联。Apple Music、macOS、Metal、SwiftUI 等名称与商标归 Apple Inc. 所有。",
                   "MELT is independent and is not sponsored, endorsed by or affiliated with Apple Inc. Apple Music, macOS, Metal and SwiftUI are trademarks of Apple Inc."),
                tr("开屏与界面音效为代码实时合成，未采样任何品牌启动音或影视素材。",
                   "The startup and interface sounds are synthesised in code; no brand chime or film audio was sampled.")
            ], bullets: true),
            MeltLegalBlock(tr("听力与设备", "Hearing and hardware"), [
                tr("长时间高音量播放可能损伤听力，请在安全音量下使用，并注意输出设备的能力。",
                   "Sustained high volume can damage hearing. Listen at a safe level and mind the limits of your output device."),
                tr("本应用按「现状」提供，不作任何明示或暗示担保；因使用造成的间接损失，在法律允许范围内不承担责任。",
                   "The app is provided as is, without warranties of any kind; to the extent the law allows, no liability is accepted for indirect loss arising from its use.")
            ], bullets: true)
        ]
    }

    // MARK: Privacy

    static var privacy: [MeltLegalBlock] {
        [
            MeltLegalBlock(tr("不收集", "What is not collected"), [
                tr("没有账号体系、没有遥测、没有广告或分析 SDK，也不生成用户画像。",
                   "There is no account system, no telemetry, no advertising or analytics SDK, and no profiling."),
                tr("应用的网络请求只发生在你主动使用在线服务时，且只与你配置的服务方通信。",
                   "Network requests happen only when you actively use an online service, and only with the provider you configured.")
            ], bullets: true),
            MeltLegalBlock(tr("保存在本机的内容", "Stored on this Mac"), [
                tr("资料库数据库位于 ~/Library/Application Support/MELT，包含曲目元数据、播放列表与播放统计。",
                   "The library database lives in ~/Library/Application Support/MELT and holds track metadata, playlists and play counts."),
                tr("界面偏好（主题、光效、开屏参数等）保存在系统偏好设置中；删除应用时可一并清除。",
                   "Interface preferences — theme, lighting, startup parameters — sit in system preferences and can be cleared with the app."),
                tr("音乐服务的登录凭据存入 macOS 钥匙串，标记为仅本机、解锁后可用。",
                   "Music-service credentials go into the macOS Keychain, marked device-only and available only while unlocked.")
            ], bullets: true),
            MeltLegalBlock(tr("麦克风与语音", "Microphone and speech"), [
                tr("语音搜索需要麦克风权限；识别在本机完成，不保存录音，也不把音频发送到外部。",
                   "Voice search needs microphone access. Recognition runs on this Mac, recordings are not kept, and audio is not sent anywhere."),
                tr("拒绝麦克风权限不影响其他功能，你仍然可以手动输入搜索。",
                   "Declining the microphone leaves everything else intact; you can still type your search.")
            ], bullets: true)
        ]
    }

    // MARK: Credits

    static var credits: [MeltLegalBlock] {
        [
            MeltLegalBlock(tr("框架", "Frameworks"), [
                tr("SwiftUI、AppKit、Metal 与 SceneKit、AVFoundation、Core Audio、SwiftData——均为 Apple 提供的系统框架。",
                   "SwiftUI, AppKit, Metal and SceneKit, AVFoundation, Core Audio and SwiftData are Apple system frameworks."),
                tr("工程没有第三方运行时依赖，Swift Package 只链接系统框架。",
                   "The project has no third-party runtime dependencies; the Swift package links system frameworks only.")
            ], bullets: true),
            MeltLegalBlock(tr("字体与图形", "Type and graphics"), [
                tr("界面使用系统字体与自绘图形，未内嵌商业字体或第三方图标集。",
                   "The interface uses system type and vectors drawn in code; no commercial font or third-party icon set is bundled.")
            ], bullets: true),
            MeltLegalBlock(tr("声音", "Sound"), [
                tr("开屏的次低频氛围、聚光灯冲击、组装机械音、晶体共鸣与消融气流，全部由振荡器、滤波噪声与包络实时生成。",
                   "The opening's sub-bass bed, spotlight strike, assembly latches, crystal chime and dissolve air are generated live from oscillators, filtered noise and envelopes."),
                tr("没有任何一段音频来自其他品牌的启动音、影片或商业采样库。",
                   "None of it comes from another brand's startup sound, a film, or a commercial sample library.")
            ], bullets: true)
        ]
    }
}

// MARK: - Section

struct MeltLegalSection: View {
    @Environment(\.colorScheme) private var scheme
    @State private var expanded: MeltLegalDoc? =
        MeltLegalDoc(rawValue: ProcessInfo.processInfo.environment["MELT_LEGAL_DOC"] ?? "")

    private var colors: MeltColors { meltColors(scheme) }

    var body: some View {
        MeltSettingsSection(title: tr("文档与条款", "Documents & terms"),
                            footnote: tr("这些文本随应用离线提供，不联网加载；点开任意一条可读全文，复制后可以自己留存。",
                                         "These documents ship inside the app and load offline. Open one to read it in full, or copy it for your own records.")) {
            ForEach(Array(MeltLegalDoc.allCases.enumerated()), id: \.element.id) { index, doc in
                MeltSettingsRow(title: doc.title,
                                detail: doc.summary,
                                showsDivider: index < MeltLegalDoc.allCases.count - 1 || expanded != nil) {
                    HStack(spacing: 8) {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(doc.plainText, forType: .string)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(colors.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .help(tr("复制全文", "Copy the full text"))

                        Image(systemName: expanded == doc ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(colors.textTertiary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        expanded = expanded == doc ? nil : doc
                    }
                }

                if expanded == doc {
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(doc.blocks) { block in
                            VStack(alignment: .leading, spacing: 4) {
                                if let heading = block.heading {
                                    Text(heading)
                                        .font(MeltFont.control)
                                        .foregroundStyle(colors.textSecondary)
                                }
                                ForEach(block.lines, id: \.self) { line in
                                    HStack(alignment: .top, spacing: 7) {
                                        if block.bullets {
                                            Text("·")
                                                .font(MeltFont.caption)
                                                .foregroundStyle(colors.textTertiary)
                                        }
                                        Text(line)
                                            .font(MeltFont.caption)
                                            .foregroundStyle(colors.textTertiary)
                                            .lineSpacing(2.5)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, MeltSpace.s + 2)
                    .padding(.vertical, 10)
                    .background(colors.surfaceSunken.opacity(0.55))
                    .overlay(alignment: .top) {
                        Rectangle().fill(colors.separator).frame(height: 0.6)
                    }
                    .transition(.opacity)
                }
            }
        }
    }
}
