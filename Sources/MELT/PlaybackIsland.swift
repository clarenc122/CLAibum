import AppKit
import SwiftUI

// Normal AppKit window positioning avoids the menu bar. This panel needs
// screen coordinates even for an external display above or left of the main one.
private final class IslandPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Ensures the very first click or scrub drag hits SwiftUI controls immediately
/// even while another app holds focus (without activating CLAibum).
private final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Continuously morphing Dynamic Island silhouette.
/// Conforms to Animatable so notch shoulders & bottom squircle radii smoothly flow
/// during Apple fluid spring expand/collapse instead of snapping on frame 0.
struct IslandSilhouette: Shape, Animatable {
    var attached: Bool
    var openProgress: CGFloat

    var open: Bool { openProgress > 0.5 }

    init(attached: Bool, open: Bool) {
        self.attached = attached
        self.openProgress = open ? 1 : 0
    }

    init(attached: Bool, openProgress: CGFloat) {
        self.attached = attached
        self.openProgress = openProgress
    }

    var animatableData: CGFloat {
        get { openProgress }
        set { openProgress = newValue }
    }

    private var clampedProgress: CGFloat { min(1.06, max(0, openProgress)) }

    var shoulder: CGFloat {
        let t = min(1, max(0, openProgress))
        return 7.5 + (14.5 - 7.5) * t
    }

    func path(in rect: CGRect) -> Path {
        let t = min(1, max(0, clampedProgress))
        if !attached {
            let corner = min(16 + (28 - 16) * t, rect.height / 2)
            return RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: rect)
        }
        let lip = min(shoulder, rect.width * 0.12, rect.height * 0.45)
        let radius = min(13 + (28 - 13) * t, rect.height / 2, (rect.width - lip * 2) / 2)
        let x = rect.minX + lip
        let right = rect.maxX - lip
        let top = rect.minY
        let bottom = rect.maxY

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

/// Realistic obsidian Liquid Glass backdrop fused seamlessly to the MacBook notch.
/// - Above the glass band: 100% pure opaque OLED black (invisible camera seam).
/// - Inside the lower glass band: authentic macOS 26 optical lens + dark smoked refraction +
///   soft blurred corner Fresnel crescents + subtle pointer-tracking studio light sheen
///   (zero fake rainbow stripes, zero harsh uniform white outline).
struct NotchBackdrop: View {
    let shape: IslandSilhouette
    let glass: IslandGlass
    let opaqueHeight: CGFloat
    let reduceTransparency: Bool
    var pointerX: CGFloat = 0.5
    var ambientTint: Color = .clear

    var body: some View {
        GeometryReader { proxy in
            let height = max(1, proxy.size.height)
            let width = max(1, proxy.size.width)
            let band = min(height * glass.fraction, max(0, height - opaqueHeight))
            let showGlass = shape.openProgress > 0.04 && glass.enabled && !reduceTransparency && band > 1

            if showGlass {
                let glassAlpha = min(1, max(0, (shape.openProgress - 0.04) / 0.96))
                let bandStart = max(0, 1 - band / height)

                ZStack {
                    if #available(macOS 26.0, *) {
                        // Authentic macOS 26 Liquid Glass lens tucked cleanly inside the straight notch sides.
                        Color.clear
                            .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                            .padding(.horizontal, shape.shoulder)
                            .opacity(0.32 * glassAlpha)
                    } else {
                        shape.fill(.ultraThinMaterial).opacity(0.30 * glassAlpha)
                    }

                    // Smooth exponential optical attenuation from pure pitch-black notch into smoky refractive crystal.
                    LinearGradient(stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black.opacity(0.97), location: 0.20),
                        .init(color: .black.opacity(0.80), location: 0.52),
                        .init(color: .black.opacity(0.46), location: 0.80),
                        .init(color: .black.opacity(0.20), location: 1.0)
                    ], startPoint: UnitPoint(x: 0.5, y: bandStart), endPoint: .bottom)

                    // Whisper-subtle optical color bleed from the playing album cover inside the glass thickness
                    if ambientTint != .clear {
                        RadialGradient(
                            colors: [ambientTint.opacity(0.11 * glassAlpha), .clear],
                            center: UnitPoint(x: 0.5, y: 1.08),
                            startRadius: 4,
                            endRadius: max(70, band * 2.0)
                        )
                        .mask(
                            LinearGradient(
                                colors: [.clear, .white.opacity(0.5), .white],
                                startPoint: UnitPoint(x: 0.5, y: bandStart),
                                endPoint: .bottom
                            )
                        )
                    }

                    realisticGlassMeniscus(width: width, height: height, band: band, bandStart: bandStart, strength: glassAlpha)
                }
                .transition(.identity)
            } else {
                Color.black.transition(.identity)
            }
        }
        .allowsHitTesting(false)
    }

    private func realisticGlassMeniscus(
        width: CGFloat,
        height: CGFloat,
        band: CGFloat,
        bandStart: CGFloat,
        strength: CGFloat
    ) -> some View {
        let clampedPtr = min(0.92, max(0.08, pointerX))

        return ZStack {
            // 1 · Soft recessed curved inner light absorption along bottom glass meniscus (blurred, never a hard line)
            LinearGradient(stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .white.opacity(0.025 * strength), location: 0.52),
                .init(color: .white.opacity(0.085 * strength), location: 0.88),
                .init(color: .white.opacity(0.15 * strength), location: 1.0)
            ], startPoint: UnitPoint(x: 0.5, y: max(0, 1 - min(14, band * 0.45) / height)), endPoint: .bottom)

            // 2 · Curvature-weighted Fresnel corner specular crescents (real curved glass reflects strongest on bends)
            RadialGradient(
                colors: [.white.opacity(0.24 * strength), .white.opacity(0.05 * strength), .clear],
                center: UnitPoint(x: 0.04, y: 0.98),
                startRadius: 2,
                endRadius: max(36, width * 0.20)
            )
            .blendMode(.plusLighter)

            RadialGradient(
                colors: [.white.opacity(0.22 * strength), .white.opacity(0.04 * strength), .clear],
                center: UnitPoint(x: 0.96, y: 0.98),
                startRadius: 2,
                endRadius: max(36, width * 0.20)
            )
            .blendMode(.plusLighter)

            // 3 · Pointer-reactive studio softbox reflection gliding smoothly across the bottom glass lip
            RadialGradient(
                colors: [
                    .white.opacity(0.16 * strength),
                    Color(red: 0.88, green: 0.94, blue: 1.0).opacity(0.06 * strength),
                    .clear
                ],
                center: UnitPoint(x: clampedPtr, y: 1.02),
                startRadius: 2,
                endRadius: max(54, width * 0.26)
            )
            .blendMode(.plusLighter)

            // 4 · Ultra-restrained subpixel Fresnel edge hairline (almost invisible on straight edge, subtle on curves)
            shape.stroke(
                LinearGradient(stops: [
                    .init(color: .white.opacity(0.26 * strength), location: 0.0),
                    .init(color: .white.opacity(0.07 * strength), location: 0.20),
                    .init(color: .white.opacity(0.03 * strength), location: 0.50),
                    .init(color: .white.opacity(0.07 * strength), location: 0.80),
                    .init(color: .white.opacity(0.24 * strength), location: 1.0)
                ], startPoint: .leading, endPoint: .trailing),
                lineWidth: 0.65
            )
        }
        .mask(
            LinearGradient(
                colors: [.clear, .white.opacity(0.25), .white],
                startPoint: UnitPoint(x: 0.5, y: max(0, 1 - 0.76 * band / height)),
                endPoint: .bottom
            )
        )
        // Outer dark refractive lip so translucent glass still has crisp physical separation over light wallpapers
        .overlay(
            shape.stroke(Color.black.opacity(0.32 * strength), lineWidth: 0.75)
                .mask(
                    LinearGradient(
                        colors: [.clear, .white],
                        startPoint: UnitPoint(x: 0.5, y: bandStart),
                        endPoint: .bottom
                    )
                )
        )
    }
}

/// Extracts a bright, luminous Apple Music style accent color from album artwork
/// for the Dynamic Island's 6-bar waveform (matching iOS Dynamic Island tinting).
@MainActor
private enum ArtworkTintExtractor {
    private static var cache: [ObjectIdentifier: Color] = [:]

    static func tint(for image: NSImage?) -> Color {
        guard let image else { return Color(red: 0.62, green: 0.68, blue: 1.0) }
        let key = ObjectIdentifier(image)
        if let hit = cache[key] { return hit }

        let size = NSSize(width: 12, height: 12)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 12,
            pixelsHigh: 12,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep, let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            return Color(red: 0.62, green: 0.68, blue: 1.0)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()

        var bestR: CGFloat = 0.62
        var bestG: CGFloat = 0.68
        var bestB: CGFloat = 1.0
        var bestScore: CGFloat = -1

        for y in 1..<11 {
            for x in 1..<11 {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let h = c.hueComponent
                let s = c.saturationComponent
                let b = c.brightnessComponent
                let score = s * 1.45 + b * 0.55
                if score > bestScore && b > 0.25 {
                    bestScore = score
                    let lifted = NSColor(
                        calibratedHue: h,
                        saturation: min(0.78, max(0.32, s * 1.05)),
                        brightness: min(1.0, max(0.78, b * 1.18)),
                        alpha: 1.0
                    ).usingColorSpace(.sRGB) ?? c
                    bestR = lifted.redComponent
                    bestG = lifted.greenComponent
                    bestB = lifted.blueComponent
                }
            }
        }

        let resolved = Color(red: bestR, green: bestG, blue: bestB)
        if cache.count > 24 { cache.removeAll() }
        cache[key] = resolved
        return resolved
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
    private var dismissTask: Task<Void, Never>?

    /// Extra transparent breathing margin around expandedFrame so the NSPanel NEVER resizes
    /// during spring overshoot/retract — eliminating macOS WindowServer frame-resize stutter.
    static let horizontalPadding: CGFloat = 28
    static let bottomPadding: CGFloat = 30

    private var canvasFrame: NSRect {
        NSRect(
            x: expandedFrame.minX - Self.horizontalPadding,
            y: expandedFrame.minY - Self.bottomPadding,
            width: expandedFrame.width + Self.horizontalPadding * 2,
            height: expandedFrame.height + Self.bottomPadding
        )
    }

    @Published private(set) var expanded = false
    @Published private(set) var presented = true
    @Published private(set) var hoveringCompact = false
    @Published private(set) var pointerNormalizedX: CGFloat = 0.5
    @Published private(set) var saved = false
    @Published private(set) var geometry: IslandGeometry

    @Published private(set) var glass = IslandGlass()
    @Published private(set) var preview = false

    init(geometry: IslandGeometry) {
        self.geometry = geometry
    }

    private var holdUntil = Date.distantPast
    private let sample = MenuBarPlayerState()
    private var lastHitIgnoring = true

    func hide() {
        dismissTask?.cancel()
        pulse?.invalidate()
        pulse = nil
        hoveredAt = nil
        leaveAt = nil
        hoveringCompact = false
        holdUntil = .distantPast

        guard let existing = panel else {
            expanded = false
            presented = false
            return
        }

        expanded = false
        presented = false
        existing.ignoresMouseEvents = true
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            guard let self, !Task.isCancelled, !self.presented else { return }
            self.panel?.orderOut(nil)
            self.panel?.contentView = nil
            self.panel = nil
        }
    }

    func present(_ next: IslandGeometry, preview: Bool, glass: IslandGlass) {
        dismissTask?.cancel()
        dismissTask = nil

        if self.glass != glass { self.glass = glass }
        if self.preview != preview {
            panel?.orderOut(nil)
            panel?.contentView = nil
            panel = nil
            self.preview = preview
            expanded = false
            presented = false
        }
        let moved = geometry != next
        if moved {
            geometry = next
            expanded = false
            leaveAt = nil
            hoveredAt = nil
            hoveringCompact = false
        }
        if panel == nil {
            let p = IslandPanel(contentRect: canvasFrame, styleMask: [.borderless, .nonactivatingPanel],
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
            let host = IslandHostingView(rootView: IslandTransport(
                island: self,
                state: preview ? sample : MenuBarMiniPlayerController.shared.state,
                lyrics: LyricsEngine.shared
            ))
            host.sizingOptions = []
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            p.contentView = host
            p.ignoresMouseEvents = true
            lastHitIgnoring = true
            panel = p
        }
        if moved || panel?.isVisible != true {
            panel?.setFrame(canvasFrame, display: true)
        }
        if panel?.isVisible != true {
            presented = false
            panel?.orderFrontRegardless()
            DispatchQueue.main.async { [weak self] in
                self?.presented = true
            }
        } else if !presented {
            presented = true
        }
        refreshBookmark()
        if pulse == nil {
            // Crisp 60Hz lightweight rect check for zero-latency hover & smooth optical light tracking
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.trackPointer() }
            }
            timer.tolerance = 0.004
            RunLoop.main.add(timer, forMode: .common)
            pulse = timer
        }
    }

    private func setMouseIgnoring(_ ignore: Bool) {
        guard lastHitIgnoring != ignore else { return }
        lastHitIgnoring = ignore
        panel?.ignoresMouseEvents = ignore
    }

    private func trackPointer() {
        guard presented else {
            setMouseIgnoring(true)
            return
        }
        let pointer = NSEvent.mouseLocation
        if !expanded && !canvasFrame.insetBy(dx: -18, dy: -18).contains(pointer) {
            hoveredAt = nil
            if hoveringCompact { hoveringCompact = false }
            setMouseIgnoring(true)
            return
        }

        let interactiveRect = expanded
            ? expandedFrame.insetBy(dx: -8, dy: -8)
            : compactFrame.insetBy(dx: -5, dy: -4)

        if interactiveRect.contains(pointer) {
            leaveAt = nil
            setMouseIgnoring(false)

            // Smoothly update normalized pointer X for realistic obsidian glass specular reflection
            if expanded && expandedFrame.width > 1 {
                let norm = min(1, max(0, (pointer.x - expandedFrame.minX) / expandedFrame.width))
                if abs(norm - pointerNormalizedX) > 0.008 {
                    pointerNormalizedX = pointerNormalizedX + (norm - pointerNormalizedX) * 0.28
                }
            }

            if !expanded {
                if !hoveringCompact { hoveringCompact = true }
                if hoveredAt == nil { hoveredAt = Date() }
                if let hoveredAt, Date().timeIntervalSince(hoveredAt) > 0.05 {
                    expand()
                }
            }
        } else {
            hoveredAt = nil
            if hoveringCompact { hoveringCompact = false }
            if !expanded {
                setMouseIgnoring(true)
                return
            }
            guard Date() >= holdUntil, NSEvent.pressedMouseButtons == 0 else { return }
            if leaveAt == nil { leaveAt = Date() }
            if let leaveAt, Date().timeIntervalSince(leaveAt) > 0.26 {
                collapse()
            }
        }
    }

    func expand(forPreview: Bool = false) {
        dismissTask?.cancel()
        holdUntil = forPreview ? Date().addingTimeInterval(2.8) : .distantPast
        setMouseIgnoring(false)
        hoveringCompact = false
        leaveAt = nil
        if !presented { presented = true }
        if !expanded { expanded = true }
    }

    func collapse() {
        leaveAt = nil
        hoveredAt = nil
        hoveringCompact = false
        if expanded { expanded = false }
        setMouseIgnoring(true)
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

/// Authentic Apple Dynamic Island 6-bar album-tinted audio waveform.
private struct AppleIslandWaveform: View {
    @ObservedObject var state: MenuBarPlayerState
    @ObservedObject private var spectrum = MeltSpectraAnalyzer.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tint: Color
    let compact: Bool

    var body: some View {
        let measured = state.usesLocalSpectrum && spectrum.isAvailable
        let active = state.playing && state.volume > 0 && !reduceMotion
        let barW: CGFloat = compact ? 2.0 : 2.4
        let spacing: CGFloat = compact ? 1.6 : 2.1
        let maxH: CGFloat = compact ? 12.5 : 17
        let minH: CGFloat = compact ? 2.2 : 2.8

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { context in
            let age = max(0, context.date.timeIntervalSince(state.lastMovement))
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: spacing) {
                ForEach(0..<6, id: \.self) { index in
                    let amp = amplitude(index: index, time: t, age: age, measured: measured)
                    Capsule(style: .continuous)
                        .fill(tint.opacity(state.playing ? 0.96 : 0.44))
                        .frame(width: barW, height: minH + (maxH - minH) * amp)
                }
            }
            .frame(height: maxH, alignment: .center)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: state.playing)
        }
        .accessibilityHidden(true)
    }

    private func amplitude(index: Int, time: Double, age: Double, measured: Bool) -> CGFloat {
        guard state.playing, state.volume > 0 else { return 0 }
        let gain = sqrt(min(1, state.volume))
        if reduceMotion {
            let staticProfile: [CGFloat] = [0.35, 0.72, 0.95, 0.60, 0.82, 0.42]
            return staticProfile[index] * gain
        }
        if measured {
            let bandIdx = min(spectrum.bands.count - 1, index)
            return min(1, sqrt(max(0, spectrum.bands[bandIdx])) * 1.45) * gain
        }
        guard age < 2.2 else { return 0.08 }
        let envelope: [Double] = [0.58, 0.88, 1.0, 0.94, 0.82, 0.56]
        let freq: [Double] = [6.4, 7.9, 5.7, 8.6, 6.9, 7.3]
        let phase: [Double] = [0.2, 1.7, 3.1, 0.9, 2.4, 4.2]
        let w1 = sin(time * freq[index] + phase[index])
        let w2 = cos(time * (freq[index] * 0.53) - phase[index] * 0.7)
        let norm = max(0.08, min(1.0, 0.48 + 0.34 * w1 + 0.22 * w2))
        return CGFloat(norm * envelope[index]) * gain
    }
}

/// Authentic Apple Dynamic Island knobless capsule progress scrubber.
/// Smoothly thickens on hover/drag and supports both click and drag seeking.
private struct AppleIslandScrubber: View {
    let progress: Double
    let duration: Double
    let onEditingChanged: (Double?) -> Void
    let onCommit: (Double) -> Void

    @State private var hovering = false
    @State private var dragging = false
    @State private var dragFraction: Double = 0

    var body: some View {
        let safeDuration = max(0.001, duration)
        let fraction = dragging
            ? dragFraction
            : min(1, max(0, duration > 0 ? progress / safeDuration : 0))
        let trackHeight: CGFloat = (dragging || hovering) ? 6.8 : 4.2

        GeometryReader { geo in
            let w = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(dragging || hovering ? 0.28 : 0.20))
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(dragging || hovering ? 0.96 : 0.78))
                    .frame(width: max(trackHeight, w * fraction))
            }
            .frame(height: trackHeight)
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .animation(.spring(duration: 0.24, bounce: 0.22), value: trackHeight)
            .onHover { hovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard duration > 0 else { return }
                        let f = min(1, max(0, value.location.x / w))
                        dragging = true
                        dragFraction = f
                        onEditingChanged(f * duration)
                    }
                    .onEnded { value in
                        guard duration > 0 else { return }
                        let f = min(1, max(0, value.location.x / w))
                        dragging = false
                        onCommit(f * duration)
                        onEditingChanged(nil)
                    }
            )
        }
        .frame(height: 15)
        .accessibilityLabel(tr("进度", "Position"))
    }
}

/// Apple Dynamic Island tactile spring button style (clean floating SF Symbol, no homemade box).
private struct AppleIslandButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.82 : 1.0)
            .opacity(configuration.isPressed ? 0.68 : 1.0)
            .animation(.spring(duration: 0.24, bounce: 0.32), value: configuration.isPressed)
    }
}

@MainActor final class ProAppearanceStore: ObservableObject {
    static let shared = ProAppearanceStore()

    @Published var enabled: Bool = (UserDefaults.standard.object(forKey: "crystal.proEnabled") as? Bool) ?? true
    @Published var finish: String = UserDefaults.standard.string(forKey: "crystal.ultraFinish") ?? "iridescent"
    @Published var islandGlow: Bool = (UserDefaults.standard.object(forKey: "crystal.proIslandGlow") as? Bool) ?? true
    @Published var customColors: [String] = UserDefaults.standard.stringArray(forKey: "crystal.ultraCustomColors") ?? ["#8b5cf6", "#06b6d4", "#ec4899"]

    func reload() {
        enabled = (UserDefaults.standard.object(forKey: "crystal.proEnabled") as? Bool) ?? true
        finish = UserDefaults.standard.string(forKey: "crystal.ultraFinish") ?? "iridescent"
        islandGlow = (UserDefaults.standard.object(forKey: "crystal.proIslandGlow") as? Bool) ?? true
        customColors = UserDefaults.standard.stringArray(forKey: "crystal.ultraCustomColors") ?? ["#8b5cf6", "#06b6d4", "#ec4899"]
    }

    static func colorFromHex(_ hex: String) -> Color? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

struct IslandTransport: View {
    @ObservedObject var island: IslandSurface
    @ObservedObject var state: MenuBarPlayerState
    @ObservedObject var lyrics: LyricsEngine
    @ObservedObject private var desktopLyrics = DesktopLyricsController.shared
    @ObservedObject private var pro = ProAppearanceStore.shared
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var editing: Double?
    @State private var editingTrack: String?
    @State private var recoilScale: CGFloat = 1.0
    private var controls: MenuBarMiniPlayerController { .shared }

    private func triggerTactileRecoil() {
        guard !reduceMotion else { return }
        withAnimation(.spring(duration: 0.14, bounce: 0.2)) {
            recoilScale = 0.982
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            withAnimation(.spring(duration: 0.30, bounce: 0.34)) {
                recoilScale = 1.0
            }
        }
    }

    @ViewBuilder private func art(_ side: CGFloat, corner: CGFloat) -> some View {
        Group {
            if let artwork = state.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else if let brand = Bundle.main.image(forResource: "BrandIcon") {
                Image(nsImage: brand).resizable().scaledToFit()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.24, green: 0.26, blue: 0.35), Color(red: 0.11, green: 0.12, blue: 0.17)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: side * 0.44, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 0.5)
        )
    }

    var body: some View {
        let geometry = island.geometry
        let compactHeight = geometry.compact.height
        let open = island.expanded
        let shown = island.presented || open
        let shape = IslandSilhouette(attached: geometry.notch, openProgress: open ? 1 : 0)
        let accentTint = ArtworkTintExtractor.tint(for: state.artwork)

        let targetWidth = open
            ? geometry.expanded.width
            : geometry.compact.width + (island.hoveringCompact ? 9 : 0)
        let targetHeight = open
            ? geometry.expanded.height
            : compactHeight + (island.hoveringCompact ? 1.5 : 0)

        // Authentic Apple fluid liquid spring: buoyant elastic pop-out, silky weightless retract
        let morphSpring: Animation = open
            ? .spring(duration: 0.44, bounce: 0.24)
            : .spring(duration: 0.34, bounce: 0.08)

        ZStack(alignment: .top) {
            // LAYER 1: Compact Wing Bar (permanently mounted & blur-morphs smoothly out on expand!)
            Button { island.expand() } label: {
                HStack(spacing: 6) {
                    art(20, corner: 5.5)
                    if geometry.cameraInset == 0 {
                        Text(state.title)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    AppleIslandWaveform(state: state, tint: accentTint, compact: true)
                }
                .padding(.horizontal, geometry.notch ? 17 : 11)
                .frame(height: compactHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("展开播放器", "Expand player"))
            .opacity(open ? 0.0 : 1.0)
            .scaleEffect(x: open ? 1.12 : 1.0, y: open ? 0.85 : 1.0, anchor: .top)
            .blur(radius: open ? 7 : 0)
            .allowsHitTesting(!open && !island.preview)

            // LAYER 2: Expanded Apple Music Live Activity (permanently mounted & blur-morphs smoothly in!)
            VStack(spacing: 0) {
                // Row 1: Album Art + Title/Artist + Album-Tinted 6-Bar Waveform
                HStack(alignment: .center, spacing: 11) {
                    Button {
                        triggerTactileRecoil()
                        controls.onOpenMainWindow?()
                    } label: {
                        art(48, corner: 11)
                            .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                    }
                    .buttonStyle(AppleIslandButtonStyle())
                    .accessibilityLabel(tr("打开主窗口", "Show window"))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(state.artist.isEmpty ? "CLAibum" : state.artist)
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    AppleIslandWaveform(state: state, tint: accentTint, compact: false)
                        .padding(.trailing, 1)
                }

                Spacer(minLength: 9)

                // Row 2: Authentic Apple Elapsed / Knobless Capsule Scrubber / -Remaining
                HStack(spacing: 7) {
                    let liveProgress = min(max(0, editing ?? state.progress), max(0, state.duration))
                    let remaining = max(0, state.duration - liveProgress)
                    Text(clock(liveProgress))
                        .frame(minWidth: 30, alignment: .leading)
                    AppleIslandScrubber(
                        progress: liveProgress,
                        duration: state.duration,
                        onEditingChanged: { val in
                            if val != nil && editing == nil {
                                editingTrack = island.playlist?.liveID ?? state.title
                            } else if val == nil {
                                editingTrack = nil
                            }
                            editing = val
                        },
                        onCommit: { target in
                            let currentKey = island.playlist?.liveID ?? state.title
                            if editingTrack == nil || editingTrack == currentKey {
                                controls.onSeek?(target)
                            }
                            editing = nil
                            editingTrack = nil
                        }
                    )
                    Text(state.duration > 0 ? "-\(clock(remaining))" : "-0:00")
                        .frame(minWidth: 34, alignment: .trailing)
                }
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.48))

                Spacer(minLength: 7)

                // Row 3: Authentic Apple Floating Transport Row (zero fake boxes, 100% real actions)
                HStack(spacing: 0) {
                    Button {
                        triggerTactileRecoil()
                        island.bookmark()
                    } label: {
                        Image(systemName: island.saved ? "star.fill" : "star")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(island.saved ? accentTint : .white.opacity(0.46))
                            .frame(width: 32, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(AppleIslandButtonStyle())
                    .accessibilityLabel(island.saved ? tr("取消收藏", "Remove Favorite") : tr("加入统一歌单", "Favorite"))

                    Spacer(minLength: 0)

                    HStack(spacing: 24) {
                        Button {
                            triggerTactileRecoil()
                            controls.onPrevious?()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(AppleIslandButtonStyle())
                        .accessibilityLabel(tr("上一首", "Previous"))

                        Button {
                            triggerTactileRecoil()
                            controls.onTogglePlay?()
                        } label: {
                            Image(systemName: state.playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 25, weight: .bold))
                                .foregroundStyle(.white)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 40, height: 34)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(AppleIslandButtonStyle())
                        .accessibilityLabel(state.playing ? tr("暂停", "Pause") : tr("播放", "Play"))

                        Button {
                            triggerTactileRecoil()
                            controls.onNext?()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(AppleIslandButtonStyle())
                        .accessibilityLabel(tr("下一首", "Next"))
                    }

                    Spacer(minLength: 0)

                    Button {
                        triggerTactileRecoil()
                        desktopLyrics.toggle()
                    } label: {
                        Image(systemName: desktopLyrics.isVisible ? "quote.bubble.fill" : "quote.bubble")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(desktopLyrics.isVisible ? accentTint : .white.opacity(0.46))
                            .frame(width: 32, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(AppleIslandButtonStyle())
                    .accessibilityLabel(desktopLyrics.isVisible ? tr("关闭桌面歌词", "Hide Desktop Lyrics") : tr("开启桌面歌词", "Show Desktop Lyrics"))
                    .help(desktopLyrics.isVisible ? tr("关闭桌面歌词", "Hide Desktop Lyrics") : tr("开启桌面歌词", "Show Desktop Lyrics"))
                }
            }
            .padding(.horizontal, geometry.notch ? 25 : 18)
            .padding(.top, geometry.cameraInset + (geometry.notch ? 11 : 12))
            .padding(.bottom, geometry.notch ? 13 : 12)
            .opacity(open ? 1.0 : 0.0)
            .scaleEffect(x: open ? 1.0 : 0.86, y: open ? 1.0 : 0.72, anchor: .top)
            .offset(y: open ? 0 : -12)
            .blur(radius: open ? 0 : 8)
            .allowsHitTesting(open && !island.preview)
        }
        .frame(width: targetWidth, height: targetHeight, alignment: .top)
        .background {
            if geometry.notch {
                NotchBackdrop(
                    shape: shape,
                    glass: island.glass,
                    opaqueHeight: compactHeight,
                    reduceTransparency: reduceTransparency,
                    pointerX: island.pointerNormalizedX,
                    ambientTint: accentTint
                )
            } else {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    Color.black.opacity(open ? 0.86 : 0.96)
                    if open {
                        RadialGradient(
                            colors: [accentTint.opacity(0.12), .clear],
                            center: UnitPoint(x: island.pointerNormalizedX, y: 1.02),
                            startRadius: 8,
                            endRadius: 150
                        )
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay {
            if pro.enabled && pro.islandGlow && (open || state.playing) {
                let rimColors: [Color] = {
                    switch pro.finish {
                    case "cyberHolo": // Crimson Ember
                        return [Color(red: 0.75, green: 0.07, blue: 0.24), Color(red: 0.96, green: 0.25, blue: 0.37), Color(red: 0.98, green: 0.57, blue: 0.24), Color(red: 0.99, green: 0.64, blue: 0.69)]
                    case "auroraMint": // Nordic Jade
                        return [Color(red: 0.02, green: 0.47, blue: 0.34), Color(red: 0.08, green: 0.72, blue: 0.65), Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.65, green: 0.95, blue: 0.82)]
                    case "chameleon": // Adaptive Album
                        return [accentTint.opacity(0.95), .white.opacity(0.72), accentTint.opacity(0.78)]
                    case "custom": // Obsidian Champagne Titanium
                        return [Color(red: 0.39, green: 0.45, blue: 0.55), Color(red: 0.80, green: 0.84, blue: 0.88), Color(red: 0.84, green: 0.72, blue: 0.59), Color(red: 0.69, green: 0.54, blue: 0.41)]
                    default: // iridescent: Glacier Opal Sapphire
                        return [Color(red: 0.15, green: 0.39, blue: 0.92), Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.51, green: 0.55, blue: 0.97), Color(red: 0.80, green: 0.84, blue: 0.88)]
                    }
                }()
                shape.stroke(
                    LinearGradient(colors: rimColors, startPoint: .leading, endPoint: .trailing),
                    lineWidth: open ? 1.1 : 0.85
                )
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .clear, location: 0.48),
                            .init(color: .white.opacity(0.55), location: 0.72),
                            .init(color: .white, location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(geometry.notch ? (open ? 0.65 : 0.0) : (open ? 0.72 : 0.42))
            } else {
                shape.stroke(
                    .white.opacity(geometry.notch ? 0 : (open ? 0.14 : 0.07)),
                    lineWidth: 0.65
                )
            }
        }
        .shadow(
            color: .black.opacity(open ? 0.40 : 0.22),
            radius: open ? 16 : 5,
            x: 0,
            y: open ? 8 : 2
        )
        .scaleEffect(
            x: (shown ? 1.0 : 0.72) * recoilScale,
            y: (shown ? 1.0 : 0.40) * recoilScale,
            anchor: .top
        )
        .opacity(shown ? 1.0 : 0.0)
        .animation(reduceMotion ? nil : morphSpring, value: open)
        .animation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.18), value: shown)
        .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.24), value: island.hoveringCompact)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .onChange(of: state.title) { _, _ in
            editing = nil
            editingTrack = nil
        }
    }

    private func clock(_ value: Double) -> String {
        let sec = value.isFinite ? max(0, Int(value)) : 0
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }
}
