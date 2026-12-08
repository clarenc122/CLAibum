import SwiftUI

// MARK: - Settings · MELT IGNITION
//
// Every control here is a real, persisted parameter consumed by the film. The
// preview button replays it over the live library, so tuning never requires a
// relaunch.

struct MeltIgnitionSettingsSection: View {
    @AppStorage("ignitionEnabled") private var enabled = true
    @AppStorage("ignitionSound") private var sound = true
    @AppStorage("ignitionVolume") private var volume = 72.0
    @AppStorage("ignitionSpotlight") private var spotlight = 100.0
    @AppStorage("ignitionGlass") private var glass = 85.0
    @AppStorage("ignitionParticles") private var particles = 65.0
    @AppStorage("ignitionSpeed") private var speedRaw = MeltIgnitionSpeed.standard.rawValue
    @AppStorage("ignitionMode") private var modeRaw = MeltIgnitionMode.full.rawValue
    @AppStorage("ignitionOnlyFirst") private var onlyFirst = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: MeltColors { meltColors(scheme) }
    private var mode: MeltIgnitionMode { MeltIgnitionMode(rawValue: modeRaw) ?? .full }
    private var speed: MeltIgnitionSpeed { MeltIgnitionSpeed(rawValue: speedRaw) ?? .standard }

    private var duration: String {
        let total = MeltIgnitionTimeline.make(mode: mode, speed: speed).total
        if total <= 0.01 { return tr("不播放", "Off") }
        return String(format: "%.1f s", total)
    }

    var body: some View {
        MeltSettingsSection(title: tr("MELT IGNITION · 开屏", "Melt Ignition"),
                            footnote: tr("黑暗、聚光灯、晶透品牌标识与原创空间音效，视觉与声音共用一条时间轴；按 Esc 或点击「跳过」随时中断，不会阻塞资料库加载。",
                                         "Darkness, a spotlight, a crystal wordmark and an original spatial score share one timeline. Esc or Skip interrupts instantly; the library never waits for the film.")) {
            MeltSettingsRow(title: tr("开屏动画", "Opening film"),
                            detail: "\(mode.title) · \(duration) · \(tr("光启新世界", "Welcome to a new world"))") {
                Toggle("", isOn: $enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            MeltSettingsRow(title: tr("启动模式", "Start mode"), detail: mode.detail) {
                MeltSegmented(options: MeltIgnitionMode.allCases.map { ($0.rawValue, $0.title) },
                              selection: $modeRaw,
                              compact: true)
                    .disabled(!enabled)
                    .fixedSize()
            }

            MeltSettingsRow(title: tr("动画速度", "Film speed"),
                            detail: tr("电影级会放慢每一个停留与消融。", "Cinematic stretches every hold and dissolve.")) {
                MeltSegmented(options: MeltIgnitionSpeed.allCases.map { ($0.rawValue, $0.title) },
                              selection: $speedRaw,
                              compact: true)
                    .disabled(!enabled)
                    .fixedSize()
            }

            MeltSettingsRow(title: tr("仅首次启动播放", "First launch only"),
                            detail: tr("之后启动直接进入主页，不影响手动预览。", "Later launches go straight in; manual preview still works.")) {
                Toggle("", isOn: $onlyFirst)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(!enabled)
            }

            MeltSettingsRow(title: tr("启动音效", "Startup sound"),
                            detail: tr("低频氛围、聚光灯启动、组装机械音、晶体共鸣与消融气流，全部实时合成。",
                                       "Sub-bass air, spotlight strike, assembly latches, crystal chime and dissolve are synthesised live.")) {
                Toggle("", isOn: $sound)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(!enabled)
            }

            slider(tr("音效音量", "Sound level"), $volume, unit: "%")
                .disabled(!enabled || !sound)
            slider(tr("聚光灯强度", "Spotlight"), $spotlight, unit: "%")
                .disabled(!enabled)
            slider(tr("光学玻璃质感", "Optical glass"), $glass, unit: "%")
                .disabled(!enabled)
            slider(tr("粒子消融强度", "Dissolve particles"), $particles, unit: "%")
                .disabled(!enabled)

            MeltSettingsRow(title: tr("实时预览", "Live preview"),
                            detail: reduceMotion
                                ? tr("系统已开启「减少动态效果」，预览会使用精简版本。", "Reduce Motion is on, so the preview uses the lite cut.")
                                : tr("在当前窗口叠加播放一次，预览不写入「仅首次」记录。", "Plays once over this window and is not counted as a first launch."),
                            showsDivider: false) {
                Button {
                    MeltIgnitionRunner.shared.begin(mode: mode, speed: speed)
                } label: {
                    Label(tr("播放", "Play"), systemImage: "play.fill")
                        .font(MeltFont.control)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(Capsule(style: .continuous).fill(colors.surfaceSunken))
                        .overlay(Capsule(style: .continuous).strokeBorder(colors.separator, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
            }
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(MeltFont.body).foregroundStyle(colors.textPrimary)
                Spacer()
                Text("\(Int(value.wrappedValue))\(unit)")
                    .font(MeltFont.number(11))
                    .foregroundStyle(colors.textSecondary)
            }
            Slider(value: value, in: 0...100)
                .controlSize(.small)
        }
        .padding(.horizontal, MeltSpace.s + 2)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.separator).frame(height: 0.6).padding(.leading, MeltSpace.s + 2)
        }
    }
}
