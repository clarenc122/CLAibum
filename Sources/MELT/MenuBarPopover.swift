import AppKit
import SwiftUI

@MainActor
final class MenuBarPlayerState: ObservableObject {
    @Published var title: String = "CLAibum"
    @Published var artist: String = ""
    @Published var album: String = ""
    @Published var playing: Bool = false
    @Published var progress: Double = 0 {
        didSet { if progress != oldValue { lastMovement = .now } }
    }
    private(set) var lastMovement = Date.now
    @Published var usesLocalSpectrum = false
    @Published var duration: Double = 0
    @Published var volume: Double = 0.74
    @Published var artwork: NSImage?
    @Published var sleepRemainingSec: Int = 0
    private var lastArtURL: URL?
    private var lastArtData: Data?

    func update(
        title: String,
        artist: String,
        album: String,
        playing: Bool,
        progress: Double,
        duration: Double,
        volume: Double,
        usesLocalSpectrum: Bool,
        artworkData: Data?,
        artworkURL: URL?,
        sleepRemainingSec: Int
    ) {
        self.title = title.isEmpty ? "CLAibum" : title
        self.artist = artist
        self.album = album
        self.playing = playing
        self.progress = progress
        self.duration = duration
        self.volume = volume
        self.sleepRemainingSec = sleepRemainingSec
        self.usesLocalSpectrum = usesLocalSpectrum

        guard artworkData != lastArtData || artworkURL != lastArtURL else { return }
        lastArtData = artworkData
        lastArtURL = artworkURL
        artwork = nil
        if let data = artworkData, let img = NSImage(data: data) {
            self.artwork = img
        } else if let url = artworkURL {
            self.lastArtURL = url
            Task.detached(priority: .utility) {
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let img = NSImage(data: data) else { return }
                await MainActor.run {
                    if self.lastArtURL == url {
                        self.artwork = img
                    }
                }
            }
        }
    }
}

@MainActor
final class MenuBarMiniPlayerController: NSObject {
    static let shared = MenuBarMiniPlayerController()

    let state = MenuBarPlayerState()
    private let popover = NSPopover()

    var onTogglePlay: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?
    var onSeek: ((Double) -> Void)?
    var onVolumeChange: ((Double) -> Void)?
    var onOpenMainWindow: (() -> Void)?
    var onOpenVinyl3D: (() -> Void)?
    var onQuit: (() -> Void)?

    private override init() {
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 318, height: 248)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarMiniPlayerView(
                state: state,
                lyrics: DesktopLyricsController.shared,
                soundLab: SoundLabEngine.shared,
                controller: self
            )
        )
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func close() {
        popover.performClose(nil)
    }
}

/// Use the file's FFT when available. WebKit and MusicKit expose a clock
/// but no PCM here, so show playback activity only while that clock advances.
struct PlaybackActivityBars: View {
    @ObservedObject var state: MenuBarPlayerState
    @ObservedObject private var spectrum = MeltSpectraAnalyzer.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let measured = state.usesLocalSpectrum && spectrum.isAvailable
        let animated = state.playing && state.volume > 0 && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animated || measured)) { context in
            let age = max(0, context.date.timeIntervalSince(state.lastMovement))
            let phase = state.progress + min(1.5, age)
            HStack(spacing: 1.5) {
                ForEach(0..<5) { index in
                    let value = level(index, phase: phase, measured: measured, moving: age < 1.6)
                    Capsule().frame(width: 2, height: 3 + 12 * value)
                }
            }
            .frame(width: 16, height: 16)
            .animation(reduceMotion ? nil : .linear(duration: 0.09), value: spectrum.bands)
        }
        .accessibilityHidden(true)
    }

    private func level(_ index: Int, phase: Double, measured: Bool, moving: Bool) -> CGFloat {
        guard state.playing, state.volume > 0 else { return 0 }
        let gain = sqrt(min(1, state.volume))
        if reduceMotion { return index == 2 ? gain : gain * 0.42 }
        if measured { return min(1, sqrt(spectrum.bands[index + 1]) * 1.35) * gain }
        guard moving else { return 0 }
        return gain * (0.55 + 0.43 * sin(phase * (8 + Double(index)) + 1.7 * Double(index)))
    }
}

struct MenuBarMiniPlayerView: View {
    @ObservedObject var state: MenuBarPlayerState
    @ObservedObject var lyrics: DesktopLyricsController
    @ObservedObject var soundLab: SoundLabEngine
    unowned let controller: MenuBarMiniPlayerController

    private func formatClock(_ sec: Double) -> String {
        guard sec.isFinite, sec > 0 else { return "0:00" }
        let s = Int(sec.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        VStack(spacing: 12) {
            // Track Header
            HStack(spacing: 12) {
                Group {
                    if let img = state.artwork {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else if let brand = Bundle.main.image(forResource: "BrandIcon") {
                        Image(nsImage: brand).resizable().scaledToFit()
                    } else {
                        ZStack {
                            LinearGradient(
                                colors: [Color.purple.opacity(0.6), Color.indigo.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: "music.note")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.28), radius: 8, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    Text(state.artist.isEmpty ? "CLAibum" : state.artist)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    if state.sleepRemainingSec > 0 {
                        Text(tr("睡眠定时 \(state.sleepRemainingSec / 60)m \(state.sleepRemainingSec % 60)s", "Sleep \(state.sleepRemainingSec / 60)m \(state.sleepRemainingSec % 60)s"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.purple)
                    }
                }
                Spacer(minLength: 0)
                PlaybackActivityBars(state: state)
                    .foregroundStyle(.primary)
            }

            // Progress Scrubber
            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { state.duration > 0 ? min(state.duration, max(0, state.progress)) : 0 },
                        set: { controller.onSeek?($0) }
                    ),
                    in: 0...max(1, state.duration)
                )
                .controlSize(.mini)

                HStack {
                    Text(formatClock(state.progress))
                    Spacer()
                    Text(formatClock(state.duration))
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
            }

            // Transport Controls
            HStack(spacing: 22) {
                Button { controller.onPrevious?() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 16, weight: .semibold))
                }
                .buttonStyle(.plain)

                Button { controller.onTogglePlay?() } label: {
                    Image(systemName: state.playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 32, weight: .semibold))
                }
                .buttonStyle(.plain)

                Button { controller.onNext?() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 16, weight: .semibold))
                }
                .buttonStyle(.plain)
            }

            // Volume
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Slider(
                    value: Binding(
                        get: { state.volume },
                        set: { controller.onVolumeChange?($0) }
                    ),
                    in: 0...1
                )
                .controlSize(.mini)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Divider().opacity(0.35)

            // Quick Action Row
            HStack(spacing: 8) {
                pillButton(
                    icon: "captions.bubble",
                    title: tr("桌面歌词", "Lyrics"),
                    active: lyrics.isVisible
                ) {
                    lyrics.toggle()
                }
                pillButton(
                    icon: "opticaldisc",
                    title: tr("3D 黑胶", "3D Vinyl"),
                    active: false
                ) {
                    controller.close()
                    controller.onOpenVinyl3D?()
                }
                pillButton(
                    icon: "macwindow",
                    title: tr("主窗口", "Main"),
                    active: false
                ) {
                    controller.close()
                    controller.onOpenMainWindow?()
                }
                Button {
                    controller.onQuit?()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 26, height: 26)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(tr("退出 CLAibum", "Quit CLAibum"))
            }
        }
        .padding(14)
        .frame(width: 318)
        .background(.ultraThinMaterial)
    }

    private func pillButton(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                active ? Color.accentColor.opacity(0.28) : Color.primary.opacity(0.08),
                in: Capsule()
            )
            .foregroundColor(active ? .accentColor : .primary)
        }
        .buttonStyle(.plain)
    }
}
