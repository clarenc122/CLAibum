import AppKit
import SwiftUI

// Normal AppKit window positioning avoids the menu bar. This panel needs
// screen coordinates even for an external display above or left of the main one.
private final class IslandPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

struct IslandSilhouette: Shape {
    var attached: Bool
    var open: Bool
    var shoulder: CGFloat { open ? 13 : 8 }
    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = min(open ? 25 : 13, rect.height / 2)
        if !attached { return RoundedRectangle(cornerRadius: open ? 26 : 16, style: .continuous).path(in: rect) }
        let lip = shoulder
        let x = rect.minX + lip, right = rect.maxX - lip, top = rect.minY, bottom = rect.maxY
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: top))
        path.addQuadCurve(to: CGPoint(x: x, y: top + lip), control: CGPoint(x: x, y: top))
        path.addLine(to: CGPoint(x: x, y: bottom - radius))
        path.addQuadCurve(to: CGPoint(x: x + radius, y: bottom), control: CGPoint(x: x, y: bottom))
        path.addLine(to: CGPoint(x: right - radius, y: bottom))
        path.addQuadCurve(to: CGPoint(x: right, y: bottom - radius), control: CGPoint(x: right, y: bottom))
        path.addLine(to: CGPoint(x: right, y: top + lip))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top), control: CGPoint(x: right, y: top))
        path.closeSubpath()
        return path
    }
}

// A single uninterrupted black surface joins the physical camera housing.
// The tint falls away at the bottom only. The glass and its edge light are
// separate from the artwork so even a white cover cannot reveal the cutout.
struct NotchBackdrop: View {
    let shape: IslandSilhouette
    let glass: IslandGlass
    let opaqueHeight: CGFloat
    let reduceTransparency: Bool

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let band = min(height * glass.fraction, height - opaqueHeight)
            if shape.open && glass.enabled && !reduceTransparency && band > 1 {
                ZStack {
                    if #available(macOS 26.0, *) {
                        // Keep the system lens inside the straight sides of the
                        // panel, away from the concave corners at the menu bar.
                        Color.clear
                            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                            .padding(.horizontal, shape.shoulder)
                            .opacity(0.24)
                    } else {
                        shape.fill(.ultraThinMaterial).opacity(0.3)
                    }
                    // Smooth attenuation, fully opaque above the start of the band.
                    LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black.opacity(0.96), location: 0.22),
                        .init(color: .black.opacity(0.78), location: 0.46),
                        .init(color: .black.opacity(0.42), location: 0.72),
                        .init(color: .black.opacity(0.08), location: 1)
                    ], startPoint: UnitPoint(x: 0.5, y: 1 - band / height), endPoint: .bottom)
                    reflection(band: band, height: height)
                }
                .transition(.identity)
            } else {
                Color.black.transition(.identity)
            }
        }
        .allowsHitTesting(false)
    }

    private func reflection(band: CGFloat, height: CGFloat) -> some View {
        let light = LinearGradient(stops: [
            .init(color: Color(red: 0.38, green: 0.73, blue: 1), location: 0),
            .init(color: Color(red: 0.69, green: 0.92, blue: 1), location: 0.15),
            .init(color: Color(red: 0.36, green: 0.48, blue: 1), location: 0.37),
            .init(color: Color(red: 0.76, green: 0.52, blue: 1), location: 0.62),
            .init(color: Color(red: 1, green: 0.69, blue: 0.78), location: 0.84),
            .init(color: Color(red: 1, green: 0.87, blue: 0.75), location: 1)
        ], startPoint: .leading, endPoint: .trailing)
        return ZStack {
            // Confine the glow to the last few points, including on a
            // short display. The hairline follows the rounded corners.
            light.mask(LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .white.opacity(0.09), location: 0.55),
                .init(color: .white.opacity(0.32), location: 0.88),
                .init(color: .white.opacity(0.6), location: 1)
            ], startPoint: UnitPoint(x: 0.5, y: 1 - min(18, band * 0.55) / height), endPoint: .bottom))
            shape.stroke(light, lineWidth: 1.8)
            shape.stroke(.white.opacity(0.62), lineWidth: 0.85)
        }
        .mask(LinearGradient(colors: [.clear, .white.opacity(0.38), .white],
                             startPoint: UnitPoint(x: 0.5, y: 1 - 0.72 * band / height), endPoint: .bottom))
    }
}

@MainActor final class IslandSurface: ObservableObject {
    weak var playlist: UnifiedPlaylist?
    private var panel: NSPanel?
    private var pulse: Timer?
    private var leaveAt: Date?
    private var hoveredAt: Date?
    private var compactFrame: NSRect { geometry.compact }
    private var expandedFrame: NSRect { geometry.expanded }
    private var shrink: Task<Void, Never>?
    @Published private(set) var expanded = false
    @Published private(set) var saved = false
    @Published private(set) var geometry: IslandGeometry

    @Published private(set) var glass = IslandGlass()
    @Published private(set) var preview = false

    init(geometry: IslandGeometry) {
        self.geometry = geometry
    }

    private var holdUntil = Date.distantPast
    private let sample = MenuBarPlayerState()

    func hide() {
        shrink?.cancel()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        pulse?.invalidate()
        pulse = nil
        expanded = false
        hoveredAt = nil
        leaveAt = nil
        holdUntil = .distantPast
    }

    func present(_ next: IslandGeometry, preview: Bool, glass: IslandGlass) {
        if self.glass != glass { self.glass = glass }
        if self.preview != preview {
            hide()
            self.preview = preview
        }
        let moved = geometry != next
        if moved {
            geometry = next
            shrink?.cancel()
            expanded = false
            leaveAt = nil
            hoveredAt = nil
        }
        if panel == nil {
            let p = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.isMovable = false
            p.isFloatingPanel = true
            p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            if preview {
                sample.title = "CLAibum"
                sample.artist = tr("显示器预览", "Display preview")
                sample.artwork = NSApp.applicationIconImage
            }
            let host = NSHostingView(rootView: IslandTransport(island: self,
                state: preview ? sample : MenuBarMiniPlayerController.shared.state, lyrics: LyricsEngine.shared))
            host.sizingOptions = []
            p.contentView = host
            panel = p
        }
        if moved || panel?.isVisible != true {
            panel?.setFrame(expanded ? expandedFrame : compactFrame, display: true)
            panel?.ignoresMouseEvents = next.notch && !expanded
        }
        if panel?.isVisible != true { panel?.orderFrontRegardless() }
        refreshBookmark()
        if pulse == nil {
            let timer = Timer(timeInterval: 0.09, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.trackPointer() }
            }
            timer.tolerance = 0.025
            RunLoop.main.add(timer, forMode: .common)
            pulse = timer
        }
    }

    private func trackPointer() {
        let pointer = NSEvent.mouseLocation
        let area = expanded ? expandedFrame.insetBy(dx: -6, dy: -6) : compactFrame
        if area.contains(pointer) {
            leaveAt = nil
            if hoveredAt == nil { hoveredAt = Date() }
            if !expanded, let hoveredAt, Date().timeIntervalSince(hoveredAt) > 0.12 { expand() }
        } else {
            hoveredAt = nil
            guard expanded, Date() >= holdUntil, NSEvent.pressedMouseButtons == 0 else { return }
            if leaveAt == nil { leaveAt = Date() }
            if let leaveAt, Date().timeIntervalSince(leaveAt) > 0.38 {
                expanded = false
                shrink = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(250))
                    guard let self, !Task.isCancelled, !self.expanded else { return }
                    self.panel?.setFrame(self.compactFrame, display: true)
                    self.panel?.ignoresMouseEvents = self.geometry.notch
                }
            }
        }
    }

    func expand(forPreview: Bool = false) {
        shrink?.cancel()
        holdUntil = forPreview ? Date().addingTimeInterval(2.6) : .distantPast
        panel?.ignoresMouseEvents = false
        panel?.setFrame(expandedFrame, display: true)
        expanded = true
        leaveAt = nil
    }

    private func refreshBookmark() {
        let selected = playlist?.entries.contains(where: { $0.id == playlist?.liveID }) == true
        if saved != selected { saved = selected }
    }

    func bookmark() {
        guard let playlist, let entry = playlist.nowPlayingEntry() else { return }
        playlist.toggle(entry)
        refreshBookmark()
    }
}

struct IslandTransport: View {
    @ObservedObject var island: IslandSurface
    @ObservedObject var state: MenuBarPlayerState
    @ObservedObject var lyrics: LyricsEngine
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var editing: Double?
    @State private var editingTrack: String?
    private var controls: MenuBarMiniPlayerController { .shared }

    @ViewBuilder private func art(_ side: CGFloat) -> some View {
        Group {
            if let artwork = state.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else if let brand = Bundle.main.image(forResource: "BrandIcon") {
                Image(nsImage: brand).resizable().scaledToFit()
            } else {
                ZStack {
                    LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: side * 0.48, weight: .semibold))
                }
            }
        }.frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * 0.23))
    }

    private func control(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .frame(width: 34, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }

    var body: some View {
        let geometry = island.geometry
        let compactHeight = geometry.compact.height
        let open = island.expanded
        let shape = IslandSilhouette(attached: geometry.notch, open: open)
        ZStack(alignment: .top) {
            if open {
                VStack(spacing: 9) {
                    HStack(spacing: 12) {
                        Button { controls.onOpenMainWindow?() } label: { art(52) }
                            .buttonStyle(.plain).accessibilityLabel(tr("打开主窗口", "Show window"))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(state.title).font(.system(size: 15, weight: .semibold))
                            Text(state.artist).font(.system(size: 12)).foregroundStyle(.secondary)
                            if !island.preview, lyrics.lines.indices.contains(lyrics.activeIndex) {
                                Text(lyrics.currentLineText).font(.system(size: 12, weight: .medium)).foregroundStyle(.cyan)
                            }
                        }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        PlaybackActivityBars(state: state).foregroundStyle(.white)
                        control(island.saved ? "heart.fill" : "heart",
                                island.saved ? tr("从统一歌单移除", "Remove from Unified Playlist") : tr("加入统一歌单", "Add to Unified Playlist")) {
                            island.bookmark()
                        }.foregroundStyle(island.saved ? Color.pink : .white)
                    }
                    HStack(spacing: 9) {
                        Text(clock(editing ?? state.progress))
                        Slider(value: Binding(get: { min(max(0, editing ?? state.progress), max(1, state.duration)) },
                                              set: { editing = $0 }), in: 0...max(1, state.duration)) { dragging in
                            if dragging {
                                editingTrack = island.playlist?.liveID
                            } else {
                                if let target = editing, editingTrack == island.playlist?.liveID { controls.onSeek?(target) }
                                editing = nil
                                editingTrack = nil
                            }
                        }.controlSize(.mini).tint(.white).disabled(state.duration <= 0)
                            .accessibilityLabel(tr("进度", "Position"))
                        Text(clock(state.duration))
                    }.font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
                    HStack(spacing: 22) {
                        control("backward.fill", tr("上一首", "Previous")) { controls.onPrevious?() }
                        control(state.playing ? "pause.fill" : "play.fill", state.playing ? tr("暂停", "Pause") : tr("播放", "Play")) { controls.onTogglePlay?() }
                        control("forward.fill", tr("下一首", "Next")) { controls.onNext?() }
                    }.padding(.horizontal, 10)
                        .background(.white.opacity(0.09), in: Capsule())
                        .background(.black.opacity(geometry.notch ? 0.6 : 0), in: Capsule())
                }.padding(.horizontal, geometry.notch ? 26 : 19).padding(.top, geometry.cameraInset + 13)
                    .allowsHitTesting(!island.preview)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                Button { island.expand() } label: {
                    HStack(spacing: 6) {
                        art(21)
                        if geometry.cameraInset == 0 {
                            Text(state.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if state.playing {
                            PlaybackActivityBars(state: state).foregroundStyle(.white)
                        } else {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        }
                    }.padding(.horizontal, geometry.notch ? 20 : 12).frame(height: compactHeight).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tr("展开播放器", "Expand player"))
            }
        }
        .frame(width: open ? geometry.expanded.width : geometry.compact.width,
               height: open ? geometry.expanded.height : compactHeight, alignment: .top)
        .background {
            if geometry.notch {
                NotchBackdrop(shape: shape, glass: island.glass, opaqueHeight: compactHeight,
                              reduceTransparency: reduceTransparency)
            } else {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    Color.black.opacity(open ? 0.83 : 0.97)
                    if open, let artwork = state.artwork {
                        Image(nsImage: artwork).resizable().scaledToFill().blur(radius: 45).opacity(0.21)
                            .mask(LinearGradient(colors: [.clear, .white, .white], startPoint: .top, endPoint: .bottom))
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(.white.opacity(geometry.notch ? 0 : (open ? 0.2 : 0.09)), lineWidth: 0.8))
        .animation(reduceMotion ? nil : .spring(response: 0.29, dampingFraction: 0.86), value: open)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .onChange(of: state.title) { _, _ in editing = nil }
    }

    private func clock(_ value: Double) -> String {
        let sec = value.isFinite ? max(0, Int(value)) : 0
        return String(format: "%d:%02d", sec/60, sec%60)
    }
}
