import SwiftUI
import AppKit

// MARK: - CRYSTAL ORBITAL IGNITION · runner
//
// One observable decides whether the cosmic sunrise splash is on screen.
// RootView attaches the overlay above every other layer, Settings can replay
// it on demand, and the overlay dissolves directly onto the live CRYSTAL UI.

@MainActor
final class MeltIgnitionRunner: ObservableObject {
    static let shared = MeltIgnitionRunner()

    @Published private(set) var token: UUID?
    private(set) var timeline: MeltIgnitionTimeline = .make(mode: .full)

    private init() {}

    var isPlaying: Bool { token != nil }

    func begin(mode: MeltIgnitionMode, speed: MeltIgnitionSpeed) {
        scenario = (mode, speed)
        timeline = .make(mode: mode, speed: speed)
        token = UUID()
    }

    private var scenario: (mode: MeltIgnitionMode, speed: MeltIgnitionSpeed) = (.full, .standard)

    func finish(_ id: UUID) {
        guard token == id else { return }
        token = nil
    }

    /// Called once the live library is already mounted underneath: the opening
    /// splash is an overlay, never a blocking gate.
    func beginIfNeeded(defaults: UserDefaults = .standard) {
        let env = ProcessInfo.processInfo.environment
        guard env["MELT_IGNITION_OFF"] != "1" else { return }
        if env["MELT_OPEN_SETTINGS"] == "1" || env["MELT_IMMERSIVE"] == "1" || env["MELT_IMMERSIVE_LAYOUT"] != nil {
            guard env["MELT_IGNITION_HOLD"] != nil else { return }
        }
        guard defaults.object(forKey: "ignitionEnabled") as? Bool ?? true else { return }

        var mode = MeltIgnitionMode(rawValue: env["MELT_IGNITION_MODE"] ?? defaults.string(forKey: "ignitionMode") ?? "") ?? .full
        var speed = MeltIgnitionSpeed(rawValue: env["MELT_IGNITION_SPEED"] ?? defaults.string(forKey: "ignitionSpeed") ?? "") ?? .standard

        if env["MELT_IGNITION_HOLD"] != nil { mode = .full; speed = .standard }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, mode == .full { mode = .lite }

        if defaults.bool(forKey: "ignitionOnlyFirst"), defaults.bool(forKey: "ignitionEverPlayed") { return }
        guard mode != .direct else { return }

        defaults.set(true, forKey: "ignitionEverPlayed")
        begin(mode: mode, speed: speed)
    }
}

// MARK: - Main-thread ESC key monitor (works even over WKWebView)

@MainActor
private final class IgnitionKeyMonitor: ObservableObject {
    private var monitor: Any?

    func start(onEscape: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape
                Task { @MainActor in
                    onEscape()
                }
                return nil
            }
            return event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    isolated deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}

// MARK: - Overlay

struct IgnitionOverlay: View {
    let token: UUID
    let timeline: MeltIgnitionTimeline
    let accent: AlbumAmbientColors
    let onFinish: () -> Void

    @AppStorage("ignitionSpotlight") private var spotlight = 1.0
    @AppStorage("ignitionGlass") private var glass = 0.85
    @AppStorage("ignitionParticles") private var particles = 0.65
    @AppStorage("ignitionSound") private var sound = true
    @AppStorage("ignitionVolume") private var volumeSetting = 0.72
    @AppStorage("ignitionTheme") private var ignitionTheme = "orbital"

    private var normSpotlight: Double { spotlight > 1.0 ? spotlight / 100.0 : spotlight }
    private var normGlass: Double { glass > 1.0 ? glass / 100.0 : glass }
    private var normParticles: Double { particles > 1.0 ? particles / 100.0 : particles }
    private var normVolume: Double { volumeSetting > 1.0 ? volumeSetting / 100.0 : volumeSetting }

    private var themedPalette: OrbitalPalette {
        OrbitalPalette.from(raw: ignitionTheme, fallbackAccent: accent.primary)
    }

    @StateObject private var keyMonitor = IgnitionKeyMonitor()
    @State private var origin: Double = Date().timeIntervalSinceReferenceDate
    @State private var leadIn: Double = 0.08
    @State private var skipAt: Double?
    @State private var finished = false
    @State private var skipHovered = false

    private var hold: Double? { ProcessInfo.processInfo.environment["MELT_IGNITION_HOLD"].flatMap(Double.init) }

    private var filmDuration: Double {
        let base: Double
        switch timeline.mode {
        case .full: base = 7.0
        case .lite: base = 4.8
        case .logoOnly: base = 2.8
        case .direct: base = 0.0
        }
        return base * timeline.speed.scale
    }

    private static let cachedCrystalLogo: NSImage? = {
        if let brandURL = Bundle.main.url(forResource: "BrandIcon", withExtension: "png"),
           let img = NSImage(contentsOf: brandURL) {
            return img
        }
        if let webLogoURL = Bundle.main.resourceURL?.appendingPathComponent("WebUI/crystal-logo.png"),
           let img = NSImage(contentsOf: webLogoURL) {
            return img
        }
        return NSApp.applicationIconImage
    }()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: finished)) { context in
                let now = context.date.timeIntervalSinceReferenceDate
                let t = hold ?? max(0, now - origin - leadIn)
                film(t: t, size: geo.size)
                    .opacity(exitOpacity(now: now))
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .focusable()
            .focusEffectDisabled()
            .onKeyPress(.escape) { skip(); return .handled }
            .onKeyPress(.space) { skip(); return .handled }
        }
        .ignoresSafeArea()
        .onAppear {
            start()
            keyMonitor.start {
                skip()
            }
        }
        .onDisappear {
            keyMonitor.stop()
            MeltIgnitionAudio.shared.stop(fade: 0.1)
        }
    }

    // MARK: Clock + audio

    private func start() {
        let total = filmDuration
        guard total > 0.05 else {
            finish()
            return
        }
        origin = Date().timeIntervalSinceReferenceDate
        leadIn = hold == nil ? 0.08 : 0
        if sound {
            MeltIgnitionAudio.shared.startOrbital(
                duration: total,
                logoOnly: timeline.mode == .logoOnly,
                volume: normVolume * 0.85,
                atHostTime: hostTicksFromNow(leadIn)
            )
        }
        guard hold == nil else { return }
        let deadline = leadIn + total + 0.06
        DispatchQueue.main.asyncAfter(deadline: .now() + deadline) {
            finish()
        }
    }

    private func hostTicksFromNow(_ seconds: Double) -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = seconds * 1_000_000_000 * Double(timebase.denom) / Double(timebase.numer)
        return mach_absolute_time() + UInt64(max(0, ticks))
    }

    private func skip() {
        guard !finished, skipAt == nil else { return }
        keyMonitor.stop()
        MeltIgnitionAudio.shared.stop(fade: 0.16)
        skipAt = Date().timeIntervalSinceReferenceDate
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        keyMonitor.stop()
        MeltIgnitionAudio.shared.stop(fade: 0.18)
        onFinish()
    }

    private func exitOpacity(now: Double) -> Double {
        guard let skipAt else { return 1 }
        return max(0, 1 - (now - skipAt) / 0.24)
    }

    // MARK: Skip affordance

    private var skipButton: some View {
        Button(action: skip) {
            HStack(spacing: 7) {
                Text("ESC")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(.white.opacity(0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(.white.opacity(0.24), lineWidth: 0.6)
                    )
                Text(tr("跳过", "Skip"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(
                Capsule(style: .continuous)
                    .fill(.white.opacity(skipHovered ? 0.16 : 0.08))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(.white.opacity(skipHovered ? 0.34 : 0.18), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.42), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            skipHovered = hovering
        }
        .padding(.trailing, 28)
        .padding(.bottom, 26)
        .accessibilityLabel(tr("跳过开屏动画 (ESC)", "Skip intro (ESC)"))
    }

    // MARK: Film

    @ViewBuilder
    private func film(t: Double, size: CGSize) -> some View {
        let palette = themedPalette
        let state = OrbitalSplashState(
            time: t,
            duration: max(0.1, filmDuration),
            logoOnly: timeline.mode == .logoOnly,
            spotlight: normSpotlight,
            glass: normGlass,
            particles: normParticles
        )

        ZStack {
            // Deep cosmic backdrop
            palette.backdrop

            // Acts 1-3: Deep-space Earth + Cosmic Sunrise illuminating the horizon -> Sunlight extinguishes
            if state.cosmosAlpha > 0.002 {
                OrbitalCosmosStage(
                    size: size,
                    state: state,
                    accent: palette.primary,
                    secondary: palette.secondary,
                    particleDensity: normParticles
                )
                .opacity(state.cosmosAlpha)
            }

            // Act 4: Official CRYSTAL Logo slowly emerges AFTER sunlight goes dark
            if state.logoAlpha > 0.002 {
                CrystalBrandReveal(
                    logo: Self.cachedCrystalLogo,
                    state: state,
                    accent: palette.primary,
                    secondary: palette.secondary,
                    size: size
                )
            }

            // Subtle film grain & cinema vignette
            OrbitalVignette()

            // Persistent bottom-right ESC Skip pill
            if state.skipAlpha > 0.01 {
                skipButton
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .opacity(state.skipAlpha)
            }
        }
        .compositingGroup()
        .opacity(state.veil)
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

// MARK: - Pure Orbital Timeline State

private struct OrbitalSplashState {
    var time: Double
    var u: Double

    // Acts 1-3 (Earth & Orbital Sunrise)
    var cosmosAlpha: Double = 0
    var starAlpha: Double = 0
    var earthRise: Double = 0
    var earthAlpha: Double = 0
    var horizonGlow: Double = 0
    var sunRise: Double = 0       // 0 = hidden below limb, 1 = crests horizon
    var sunIntensity: Double = 0  // corona & rays brightness
    var cityLightAlpha: Double = 0

    // Act 4 (CRYSTAL Logo reveal strictly AFTER sunlight extinguishes)
    var logoAlpha: Double = 0
    var logoScale: Double = 0.88
    var logoOffsetY: Double = 14
    var logoBlur: Double = 10
    var wordmarkAlpha: Double = 0
    var wordmarkTracking: Double = 14
    var subtitleAlpha: Double = 0
    var sweepProgress: Double = -0.35

    // Final veil & skip pill
    var veil: Double = 1
    var skipAlpha: Double = 1

    init(time: Double, duration: Double, logoOnly: Bool, spotlight: Double, glass: Double, particles: Double) {
        self.time = time
        let norm = MeltIgnitionEase.clamp(time / duration)
        self.u = norm

        if logoOnly {
            cosmosAlpha = 0
            logoAlpha = MeltIgnitionEase.window(norm, 0.08, 0.42)
            let rise = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp((norm - 0.08) / 0.40))
            logoScale = 0.90 + 0.10 * rise
            logoOffsetY = (1 - rise) * 12
            logoBlur = (1 - rise) * 8 * MeltIgnitionEase.clamp(glass)
            wordmarkAlpha = MeltIgnitionEase.window(norm, 0.24, 0.56)
            wordmarkTracking = 13.5 - 3.5 * wordmarkAlpha
            subtitleAlpha = MeltIgnitionEase.window(norm, 0.36, 0.68) * 0.55
            sweepProgress = -0.3 + 1.6 * MeltIgnitionEase.window(norm, 0.42, 0.80)
            veil = 1 - MeltIgnitionEase.window(norm, 0.84, 1.0)
            skipAlpha = MeltIgnitionEase.window(norm, 0.05, 0.18) * (1 - MeltIgnitionEase.window(norm, 0.80, 0.94))
            return
        }

        // Act 1: Deep space stars & Earth gently appear from below
        starAlpha = MeltIgnitionEase.window(norm, 0.01, 0.16)
            * (0.45 + 0.55 * MeltIgnitionEase.clamp(particles))
            * (1 - MeltIgnitionEase.window(norm, 0.54, 0.64))
        earthRise = MeltIgnitionEase.easeOutCubic(MeltIgnitionEase.clamp(norm / 0.28))
        earthAlpha = MeltIgnitionEase.window(norm, 0.02, 0.20) * (1 - MeltIgnitionEase.window(norm, 0.52, 0.64))
        cityLightAlpha = MeltIgnitionEase.window(norm, 0.06, 0.20) * (1 - MeltIgnitionEase.window(norm, 0.36, 0.54))

        // Act 2: Cosmic sun rises behind Earth's curved horizon & illuminates the limb
        sunRise = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp((norm - 0.17) / 0.31))
        let sunEnvelope = MeltIgnitionEase.window(norm, 0.16, 0.38) * (1 - MeltIgnitionEase.window(norm, 0.49, 0.635))
        horizonGlow = MeltIgnitionEase.window(norm, 0.14, 0.35) * (1 - MeltIgnitionEase.window(norm, 0.50, 0.64))
            * (0.45 + 0.55 * MeltIgnitionEase.clamp(spotlight))
        sunIntensity = sunEnvelope * (0.45 + 0.55 * MeltIgnitionEase.clamp(spotlight))

        // Overall cosmos fade-out guarantees complete darkness by u = 0.645
        cosmosAlpha = MeltIgnitionEase.window(norm, 0.00, 0.06) * (1 - MeltIgnitionEase.window(norm, 0.52, 0.645))

        // Act 4: Strictly after sunlight fades out (u >= 0.665), CRYSTAL Logo slowly reveals
        let emerge = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp((norm - 0.665) / 0.165))
        logoAlpha = emerge
        logoScale = 0.86 + 0.14 * emerge
        logoOffsetY = (1 - emerge) * 16
        logoBlur = (1 - emerge) * (10 * MeltIgnitionEase.clamp(glass) + 2)

        wordmarkAlpha = MeltIgnitionEase.window(norm, 0.72, 0.83)
        wordmarkTracking = 14.0 - 4.0 * wordmarkAlpha
        subtitleAlpha = MeltIgnitionEase.window(norm, 0.76, 0.86) * 0.52
        sweepProgress = -0.35 + 1.7 * MeltIgnitionEase.window(norm, 0.77, 0.90)

        // Act 5: Dissolve onto the live CRYSTAL window
        veil = 1 - MeltIgnitionEase.window(norm, 0.91, 1.0)
        skipAlpha = MeltIgnitionEase.window(norm, 0.04, 0.12) * (1 - MeltIgnitionEase.window(norm, 0.89, 0.96))
    }
}

// MARK: - Orbital Cosmos Canvas (Earth + Cosmic Sunrise)

private struct OrbitalPalette {
    let backdrop: Color
    let primary: Color
    let secondary: Color

    static func from(raw: String, fallbackAccent: Color) -> OrbitalPalette {
        switch raw {
        case "amethyst":
            return OrbitalPalette(
                backdrop: Color(red: 0.018, green: 0.008, blue: 0.036),
                primary: Color(red: 0.68, green: 0.44, blue: 1.0),
                secondary: Color(red: 0.90, green: 0.46, blue: 0.96)
            )
        case "sakura":
            return OrbitalPalette(
                backdrop: Color(red: 0.024, green: 0.009, blue: 0.026),
                primary: Color(red: 1.0, green: 0.48, blue: 0.78),
                secondary: Color(red: 0.72, green: 0.46, blue: 1.0)
            )
        case "solar":
            return OrbitalPalette(
                backdrop: Color(red: 0.022, green: 0.014, blue: 0.008),
                primary: Color(red: 1.0, green: 0.76, blue: 0.32),
                secondary: Color(red: 1.0, green: 0.46, blue: 0.28)
            )
        case "emerald":
            return OrbitalPalette(
                backdrop: Color(red: 0.006, green: 0.020, blue: 0.022),
                primary: Color(red: 0.24, green: 0.92, blue: 0.72),
                secondary: Color(red: 0.22, green: 0.74, blue: 0.98)
            )
        default:
            return OrbitalPalette(
                backdrop: Color(red: 0.008, green: 0.010, blue: 0.026),
                primary: fallbackAccent,
                secondary: Color(red: 0.22, green: 0.74, blue: 0.97)
            )
        }
    }
}

private struct OrbitalCosmosStage: View {
    let size: CGSize
    let state: OrbitalSplashState
    let accent: Color
    let secondary: Color
    let particleDensity: Double

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height

            // 1 · Deep-space starfield & cosmic nebula haze
            if state.starAlpha > 0.005 {
                let nebulaCenter = CGPoint(x: w * 0.5, y: h * 0.58)
                let nebula = Gradient(colors: [
                    accent.opacity(0.24 * state.starAlpha),
                    secondary.opacity(0.14 * state.starAlpha),
                    .clear
                ])
                context.fill(
                    Path(CGRect(origin: .zero, size: canvasSize)),
                    with: .radialGradient(nebula, center: nebulaCenter, startRadius: 10, endRadius: max(w, h) * 0.68)
                )

                var seed: UInt64 = 0xC415_7A10
                for i in 0..<170 {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let rx = Double((seed >> 16) & 0xFFFF) / 65535.0
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let ry = Double((seed >> 16) & 0xFFFF) / 65535.0
                    let x = rx * w
                    let y = ry * h * 0.86
                    let twinkle = 0.55 + 0.45 * sin(state.time * (1.2 + Double(i % 7) * 0.28) + Double(i))
                    let radius = (i % 9 == 0) ? 1.55 : ((i % 3 == 0) ? 1.05 : 0.7)
                    let starColor: Color = (i % 11 == 0)
                        ? Color(red: 0.72, green: 0.88, blue: 1.0)
                        : (i % 13 == 0 ? Color(red: 0.86, green: 0.78, blue: 1.0) : .white)
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(starColor.opacity(0.75 * twinkle * state.starAlpha)))
                }

                // Luminous drifting cosmic dust motes scaled by user particle density
                let moteCount = Int(18 + particleDensity * 42)
                for m in 0..<moteCount {
                    let fm = Double(m)
                    let mx = (fmod(fm * 0.6180339 + state.time * (0.012 + Double(m % 5) * 0.004), 1.0)) * w
                    let my = (fmod(fm * 0.3819660 - state.time * (0.018 + Double(m % 4) * 0.005) + 10.0, 1.0)) * h * 0.85
                    let mr = 1.6 + Double(m % 3) * 0.9
                    let pulse = 0.4 + 0.6 * sin(state.time * 2.4 + fm)
                    let col = (m % 2 == 0) ? accent : secondary
                    context.fill(
                        Path(ellipseIn: CGRect(x: mx - mr, y: my - mr, width: mr * 2, height: mr * 2)),
                        with: .color(col.opacity(0.45 * pulse * state.starAlpha * max(0.2, particleDensity)))
                    )
                }
            }

            // Earth geometry — grand planetary curvature sweeping across the bottom
            let earthRadius = max(w * 1.15, h * 1.48)
            let apexY = h * 0.69 + (1.0 - state.earthRise) * 44.0
            let earthCenter = CGPoint(x: w * 0.5, y: apexY + earthRadius)
            let earthRect = CGRect(
                x: earthCenter.x - earthRadius,
                y: earthCenter.y - earthRadius,
                width: earthRadius * 2,
                height: earthRadius * 2
            )
            let earthPath = Path(ellipseIn: earthRect)

            // Sun position behind Earth's apex — rises slowly from beneath the horizon into clear orbit
            let sunX = w * 0.5 + w * 0.04 * (state.sunRise - 0.5)
            let sunY = (apexY + 34.0) - state.sunRise * 62.0
            let sunCenter = CGPoint(x: sunX, y: sunY)

            // 2 · Outer atmospheric Rayleigh scatter & rising sun corona BEHIND Earth's limb
            if state.horizonGlow > 0.004 || state.sunIntensity > 0.004 {
                context.drawLayer { layer in
                    layer.blendMode = .plusLighter

                    // Broad upper-atmosphere blue/indigo glow curving over Earth's top arc
                    let atmoGrad = Gradient(stops: [
                        .init(color: Color(red: 0.78, green: 0.93, blue: 1.0).opacity(0.44 * state.horizonGlow), location: 0.0),
                        .init(color: Color(red: 0.22, green: 0.68, blue: 0.98).opacity(0.34 * state.horizonGlow), location: 0.22),
                        .init(color: Color(red: 0.45, green: 0.36, blue: 0.94).opacity(0.18 * state.horizonGlow), location: 0.54),
                        .init(color: .clear, location: 1.0)
                    ])
                    layer.fill(
                        Path(CGRect(origin: .zero, size: canvasSize)),
                        with: .radialGradient(atmoGrad, center: sunCenter, startRadius: 6, endRadius: w * 0.68)
                    )

                    // Volumetric sunbeams fanning upward into deep space
                    if state.sunIntensity > 0.01 {
                        let rayCount = 9
                        for idx in 0..<rayCount {
                            let frac = (Double(idx) / Double(rayCount - 1)) - 0.5 // -0.5 ... 0.5
                            let angle = -Double.pi / 2 + frac * 1.48
                            let rayLen = max(w, h) * (0.42 + (idx % 2 == 0 ? 0.16 : 0.0)) * (0.5 + 0.5 * state.sunRise)
                            let spread = 0.075
                            var ray = Path()
                            ray.move(to: sunCenter)
                            ray.addLine(to: CGPoint(x: sunCenter.x + cos(angle - spread) * rayLen,
                                                    y: sunCenter.y + sin(angle - spread) * rayLen))
                            ray.addLine(to: CGPoint(x: sunCenter.x + cos(angle + spread) * rayLen,
                                                    y: sunCenter.y + sin(angle + spread) * rayLen))
                            ray.closeSubpath()
                            let alpha = (0.045 * (1.0 - abs(frac) * 1.1)) * state.sunIntensity
                            layer.fill(
                                ray,
                                with: .radialGradient(
                                    Gradient(colors: [
                                        Color(red: 0.95, green: 0.97, blue: 1.0).opacity(alpha),
                                        Color(red: 0.38, green: 0.78, blue: 1.0).opacity(alpha * 0.4),
                                        .clear
                                    ]),
                                    center: sunCenter,
                                    startRadius: 4,
                                    endRadius: rayLen
                                )
                            )
                        }
                    }

                    // Solar core + diamond-ring bloom breaking over the curved limb
                    let solarCoronaRadius = 110.0 + 95.0 * state.sunRise
                    let solarGrad = Gradient(stops: [
                        .init(color: Color.white.opacity(0.98 * state.sunIntensity), location: 0.0),
                        .init(color: Color(red: 1.0, green: 0.96, blue: 0.86).opacity(0.86 * state.sunIntensity), location: 0.09),
                        .init(color: Color(red: 0.52, green: 0.84, blue: 1.0).opacity(0.50 * state.sunIntensity), location: 0.28),
                        .init(color: Color(red: 0.54, green: 0.38, blue: 0.96).opacity(0.20 * state.sunIntensity), location: 0.58),
                        .init(color: .clear, location: 1.0)
                    ])
                    layer.fill(
                        Path(ellipseIn: CGRect(
                            x: sunCenter.x - solarCoronaRadius,
                            y: sunCenter.y - solarCoronaRadius,
                            width: solarCoronaRadius * 2,
                            height: solarCoronaRadius * 2
                        )),
                        with: .radialGradient(solarGrad, center: sunCenter, startRadius: 1, endRadius: solarCoronaRadius)
                    )

                    // Crisp anamorphic horizontal lens gleam when sunlight peaks over the horizon
                    let streakAlpha = pow(state.sunIntensity, 1.35) * 0.72
                    let streakW = w * (0.42 + 0.36 * state.sunRise)
                    let streakRect = CGRect(x: sunCenter.x - streakW * 0.5, y: sunCenter.y - 3.0, width: streakW, height: 6.0)
                    layer.fill(
                        Path(ellipseIn: streakRect),
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: Color(red: 0.35, green: 0.76, blue: 1.0).opacity(0.35 * streakAlpha), location: 0.24),
                                .init(color: Color.white.opacity(0.92 * streakAlpha), location: 0.5),
                                .init(color: Color(red: 0.35, green: 0.76, blue: 1.0).opacity(0.35 * streakAlpha), location: 0.76),
                                .init(color: .clear, location: 1.0)
                            ]),
                            startPoint: CGPoint(x: streakRect.minX, y: sunCenter.y),
                            endPoint: CGPoint(x: streakRect.maxX, y: sunCenter.y)
                        )
                    )
                }
            }

            // 3 · Earth Sphere Body (silhouetted hemisphere + faint illuminated ocean/cloud surface + city lights)
            if state.earthAlpha > 0.004 {
                context.drawLayer { earthLayer in
                    earthLayer.clip(to: earthPath)

                    // Dark curved planetary body lit at top rim by the rising orbital sun
                    let planetGrad = Gradient(stops: [
                        .init(color: Color(red: 0.07, green: 0.20, blue: 0.42).opacity((0.45 + 0.55 * state.horizonGlow) * state.earthAlpha), location: 0.0),
                        .init(color: Color(red: 0.025, green: 0.065, blue: 0.16).opacity(state.earthAlpha), location: 0.055),
                        .init(color: Color(red: 0.010, green: 0.018, blue: 0.048).opacity(state.earthAlpha), location: 0.16),
                        .init(color: Color(red: 0.004, green: 0.006, blue: 0.015).opacity(state.earthAlpha), location: 1.0)
                    ])
                    earthLayer.fill(
                        earthPath,
                        with: .radialGradient(
                            planetGrad,
                            center: CGPoint(x: sunCenter.x, y: apexY - earthRadius * 0.03),
                            startRadius: earthRadius * 0.02,
                            endRadius: earthRadius * 0.46
                        )
                    )

                    // Subtle diagonal orbital cloud/continent sheen along Earth's top arc
                    let drift = state.time * 4.0
                    for band in 0..<4 {
                        let yBand = apexY + 18.0 + Double(band) * 26.0
                        let bandRect = CGRect(x: w * 0.12 + drift * Double(band + 1) * 0.25,
                                              y: yBand,
                                              width: w * 0.76,
                                              height: 18.0)
                        earthLayer.fill(
                            Path(ellipseIn: bandRect),
                            with: .linearGradient(
                                Gradient(colors: [
                                    .clear,
                                    Color(red: 0.48, green: 0.78, blue: 0.98).opacity(0.055 * (0.3 + 0.7 * state.horizonGlow) * state.earthAlpha),
                                    .clear
                                ]),
                                startPoint: CGPoint(x: bandRect.minX, y: bandRect.midY),
                                endPoint: CGPoint(x: bandRect.maxX, y: bandRect.midY)
                            )
                        )
                    }

                    // Delicate golden-amber & cyan orbital city lights scattered on night hemisphere
                    if state.cityLightAlpha > 0.005 {
                        var citySeed: UInt64 = 0xE477_9001
                        for c in 0..<48 {
                            citySeed = citySeed &* 6364136223846793005 &+ 1442695040888963407
                            let cx = 0.14 * w + (Double((citySeed >> 16) & 0xFFFF) / 65535.0) * 0.72 * w
                            citySeed = citySeed &* 6364136223846793005 &+ 1442695040888963407
                            let depth = 16.0 + (Double((citySeed >> 16) & 0xFFFF) / 65535.0) * (h * 0.22)
                            let dx = cx - earthCenter.x
                            let limbTopY = earthCenter.y - sqrt(max(0, earthRadius * earthRadius - dx * dx))
                            let cy = limbTopY + depth
                            let warm = c % 4 != 0
                            let color = warm
                                ? Color(red: 1.0, green: 0.78, blue: 0.44)
                                : Color(red: 0.48, green: 0.86, blue: 1.0)
                            let r = (c % 6 == 0) ? 1.4 : 0.85
                            let twinkle = 0.65 + 0.35 * sin(state.time * 2.1 + Double(c))
                            earthLayer.fill(
                                Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                                with: .color(color.opacity(0.45 * twinkle * state.cityLightAlpha))
                            )
                        }
                    }
                }

                // 4 · Razor-crisp Rayleigh Atmospheric Horizon Arc tracing Earth's curved silhouette
                let outerArcOpacity = (0.14 + 0.78 * state.horizonGlow) * state.earthAlpha
                let innerArcOpacity = (0.08 + 0.92 * state.horizonGlow) * state.earthAlpha

                context.drawLayer { rimLayer in
                    rimLayer.blendMode = .plusLighter

                    // Wide soft cyan-indigo atmospheric sheath
                    rimLayer.stroke(
                        earthPath,
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(innerArcOpacity), location: 0.0),
                                .init(color: Color(red: 0.36, green: 0.80, blue: 1.0).opacity(outerArcOpacity), location: 0.24),
                                .init(color: accent.opacity(outerArcOpacity * 0.65), location: 0.56),
                                .init(color: .clear, location: 1.0)
                            ]),
                            center: sunCenter,
                            startRadius: 12,
                            endRadius: w * 0.58
                        ),
                        lineWidth: 9.0
                    )

                    // Razor-thin bright orbital daylight rim
                    rimLayer.stroke(
                        earthPath,
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(innerArcOpacity), location: 0.0),
                                .init(color: Color(red: 0.62, green: 0.90, blue: 1.0).opacity(innerArcOpacity * 0.82), location: 0.20),
                                .init(color: Color(red: 0.38, green: 0.48, blue: 0.98).opacity(outerArcOpacity * 0.32), location: 0.48),
                                .init(color: .clear, location: 0.82)
                            ]),
                            center: sunCenter,
                            startRadius: 8,
                            endRadius: w * 0.52
                        ),
                        lineWidth: 2.2
                    )
                }
            }
        }
    }
}

// MARK: - CRYSTAL Brand Reveal (Post-Sunrise)

private struct CrystalBrandReveal: View {
    let logo: NSImage?
    let state: OrbitalSplashState
    let accent: Color
    let secondary: Color
    let size: CGSize

    var body: some View {
        ZStack {
            // Soft liquid-glass aura behind the CRYSTAL emblem
            RadialGradient(
                stops: [
                    .init(color: accent.opacity(0.36 * state.logoAlpha), location: 0.0),
                    .init(color: secondary.opacity(0.18 * state.logoAlpha), location: 0.42),
                    .init(color: .clear, location: 0.76)
                ],
                center: .center,
                startRadius: 8,
                endRadius: min(size.width, size.height) * 0.42
            )

            VStack(spacing: 22) {
                // High-resolution CRYSTAL squircle icon inside subtle frosted glass rim
                ZStack {
                    if let logo {
                        Image(nsImage: logo)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 116, height: 116)
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent, Color(red: 0.22, green: 0.74, blue: 0.97)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 116, height: 116)
                    }

                    // Diagonal liquid-glass light sweep across icon surface
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: max(0, state.sweepProgress - 0.18)),
                                    .init(color: .white.opacity(0.34), location: min(1, max(0, state.sweepProgress))),
                                    .init(color: .clear, location: min(1, state.sweepProgress + 0.18))
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 116, height: 116)
                        .blendMode(.plusLighter)

                    // Outer glass bezel glint
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.45), .white.opacity(0.08), Color(red: 0.52, green: 0.86, blue: 1.0).opacity(0.28)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.1
                        )
                        .frame(width: 116, height: 116)
                }
                .shadow(color: accent.opacity(0.38 * state.logoAlpha), radius: 28, y: 12)
                .shadow(color: .black.opacity(0.60 * state.logoAlpha), radius: 20, y: 10)
                .scaleEffect(state.logoScale)
                .offset(y: state.logoOffsetY)
                .blur(radius: state.logoBlur)
                .opacity(state.logoAlpha)

                // Wordmark: CLAibum · LIQUID AUDIO
                VStack(spacing: 8) {
                    Text("CLAibum")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .tracking(state.wordmarkTracking)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color(red: 0.88, green: 0.90, blue: 1.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: accent.opacity(0.30 * state.wordmarkAlpha), radius: 14, y: 3)
                        .opacity(state.wordmarkAlpha)

                    Text("LIQUID AUDIO")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(6.2)
                        .foregroundStyle(.white.opacity(0.82))
                        .opacity(state.subtitleAlpha)
                }
            }
        }
    }
}

// MARK: - Subtle Cinema Vignette

private struct OrbitalVignette: View {
    var body: some View {
        RadialGradient(
            colors: [.clear, .clear, .black.opacity(0.42)],
            center: .center,
            startRadius: 220,
            endRadius: 820
        )
        .allowsHitTesting(false)
    }
}
