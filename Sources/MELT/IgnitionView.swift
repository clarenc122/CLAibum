import SwiftUI
import AppKit

// MARK: - MELT IGNITION · runner
//
// One observable decides whether the film is on screen. RootView attaches the
// overlay above every other layer, the settings pane can replay it, and the
// overlay removes itself when the last stage ends or the user skips.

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

    /// Called by RootView once the library is already on screen: the film is an
    /// overlay, never a gate. Missing keys fall back to the shipped defaults.
    func beginIfNeeded(defaults: UserDefaults = .standard) {
        let env = ProcessInfo.processInfo.environment
        guard env["MELT_IGNITION_OFF"] != "1" else { return }
        // Automation shots of the library, the immersive stage or the settings
        // pane should not be covered by the film.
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
        FileHandle.standardError.write("IGNITION begin mode=\(mode.rawValue) speed=\(speed.rawValue)\n".data(using: .utf8)!)
        begin(mode: mode, speed: speed)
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
    @Environment(\.accessibilityReduceMotion) private var reduce

    @State private var origin: Double = CACurrentMediaTime()
    @State private var leadIn: Double = 0.10
    @State private var skipAt: Double?
    @State private var finished = false
    @State private var ignitionDebugTick = -1

    private var hold: Double? { ProcessInfo.processInfo.environment["MELT_IGNITION_HOLD"].flatMap(Double.init) }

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
            FileHandle.standardError.write("IGNITION overlay appear\n".data(using: .utf8)!)
            start()
        }
        .onDisappear { MeltIgnitionAudio.shared.stop(fade: 0.1) }
    }

    // MARK: Clock + audio

    private func start() {
        origin = Date().timeIntervalSinceReferenceDate
        leadIn = hold == nil ? 0.10 : 0
        if sound, timeline.mode != .direct {
            MeltIgnitionAudio.shared.start(timeline: timeline,
                                           volume: volumeSetting * 0.9,
                                           atHostTime: hostTicksFromNow(leadIn))
        }
        let deadline = leadIn + (hold == nil ? timeline.total + 0.06 : 0)
        guard hold == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + deadline) { finish() }
    }

    private func hostTicksFromNow(_ seconds: Double) -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = seconds * 1_000_000_000 * Double(timebase.denom) / Double(timebase.numer)
        return mach_absolute_time() + UInt64(max(0, ticks))
    }

    private func skip() {
        guard !finished, skipAt == nil else { return }
        MeltIgnitionAudio.shared.stop(fade: 0.16)
        skipAt = Date().timeIntervalSinceReferenceDate
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { finish() }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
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
            HStack(spacing: 6) {
                Text(tr("跳过", "Skip")).font(.system(size: 11.5, weight: .medium))
                Text("ESC").font(.system(size: 9, weight: .semibold)).tracking(0.6).opacity(0.5)
            }
            .foregroundStyle(.white.opacity(0.62))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(.white.opacity(0.06)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .padding(.trailing, 26)
        .padding(.bottom, 24)
        .opacity(timeline.total > 1.2 ? 1 : 0)
        .animation(.easeInOut(duration: 0.6), value: timeline.total)
    }

    private func logState(t: Double, state: IgnitionFilmState, size: CGSize) {
        guard ProcessInfo.processInfo.environment["MELT_IGNITION_DEBUG"] == "1" else { return }
        let tick = Int(t * 4)
        guard tick != ignitionDebugTick else { return }
        ignitionDebugTick = tick
        FileHandle.standardError.write("IGN t=\(t) alphas=\(state.sculpture.letterAlphas) veil=\(state.veil) size=\(size)\n".data(using: .utf8)!)
    }

    // MARK: Film

    @ViewBuilder
    private func film(t: Double, size: CGSize) -> some View {
        let state = IgnitionFilmState(timeline: timeline, time: t,
                                      spotlight: spotlight, glass: glass, particles: particles)
        let _ = logState(t: t, state: state, size: size)

        ZStack {
            Color.black

            // 01 · the unlit room
            IgnitionField(center: state.emitter, radius: max(size.width, size.height) * 0.62,
                          color: accent.primary, light: state.ambient)

            // 02 · almost-invisible dust
            IgnitionDust(time: t, amount: state.dust, size: size)

            // 03 · welcome typography
            if state.welcome.opacity > 0.002 {
                IgnitionWelcome(title: tr("欢迎来到新世界", "WELCOME TO A NEW WORLD"),
                                detail: tr("WELCOME TO A NEW WORLD", "欢迎来到新世界"),
                                style: state.welcome,
                                accent: accent.primary)
            }

            // 04 · spotlight + crystal sculpture + assembled lockup
            if state.sculpture.opacity > 0.002 {
                IgnitionSculpture(size: size, state: state.sculpture, accent: accent.primary, glass: glass)
            }

            // 05 · dissolution particles
            if state.emission > 0.001 {
                IgnitionEmission(time: t, start: state.emissionStart, amount: state.emission,
                                 region: state.emitter, size: size, color: accent.primary)
            }

            // 06 · vignette + grain keep the black cinematic
            IgnitionGrain(time: t)
            IgnitionVignette()

            skipButton
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .opacity(timeline.stage(at: t) == .handoff ? 0 : 1)
        }
        .compositingGroup()
        // 07 · handoff: the room opens onto the real library that was already
        // assembled underneath, so there is no second black screen.
        .opacity(state.veil)
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

// MARK: - Film state

/// Every animated quantity for one instant, derived from the single timeline.
/// Keeping this pure makes the film deterministic and screenshot-testable.
struct IgnitionFilmState {
    struct Welcome {
        var opacity: Double = 0
        var blur: Double = 0
        var tracking: Double = 0
        var rise: Double = 0
        var glow: Double = 0
    }
    struct Sculpture {
        var opacity: Double = 0
        var spotlight: Double = 0
        var heroAlpha: Double = 0
        var heroBlend: Double = 0     // 0 hero pose · 1 final slot
        var heroScale: Double = 1
        var letterAlphas: [Double] = [0, 0, 0, 0]
        var letterBlur: Double = 0
        var light: Double = 0
        var sweep: Double = -1
        var spread: Double = 0
        var tagline: Double = 0
        var ghost: Double = 0
        var flare: Double = 0
    }

    var ambient: Double = 0
    var dust: Double = 0
    var welcome = Welcome()
    var sculpture = Sculpture()
    var emission: Double = 0
    var emissionStart: Double = 0
    var emitter = CGPoint(x: 0.5, y: 0.48)
    var veil: Double = 1

    init(timeline: MeltIgnitionTimeline, time t: Double,
         spotlight: Double, glass: Double, particles: Double) {
        let e = MeltIgnitionEase.self
        emitter = CGPoint(x: 0.5, y: 0.47)

        // Void — a room that is felt, not seen.
        if let span = timeline.span(.void), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            ambient = 0.012 + 0.028 * e.smootherstep(p)
            dust = 0.25 + 0.35 * e.smootherstep(p)
        }

        // Welcome — kinetic, optical, then absorbed by the dark.
        if let span = timeline.span(.welcome), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            var w = Welcome()
            w.opacity = e.window(p, 0.02, 0.34) * (1 - e.window(p, 0.70, 0.98))
            w.blur = 9 * (1 - e.window(p, 0.02, 0.42)) + 5 * e.window(p, 0.74, 1)
            w.tracking = e.lerp(0.46, 0.06, e.easeOutCubic(p / 0.75)) * 40
            w.rise = e.lerp(10, 0, e.easeOutCubic(p / 0.6))
            w.glow = 0.10 * e.window(p, 0.05, 0.4) * (1 - e.window(p, 0.8, 1))
            welcome = w
            ambient = max(ambient, 0.012 + 0.05 * w.opacity)
            dust = max(dust, 0.30 + 0.25 * w.opacity)
        }

        // Anticipation — everything leans back; the M exists but is unlit.
        if let span = timeline.span(.anticipation), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            ambient = max(ambient, 0.010 * (1 - e.smootherstep(p)))
            sculpture.opacity = 1
            sculpture.ghost = 0.055 * e.window(p, 0.0, 0.45) * (1 - e.window(p, 0.8, 1))
        }

        // Ignition — the spotlight strikes.
        if let span = timeline.span(.ignition), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            let attack = min(1, p / 0.34)
            let settle = 0.78 + 0.22 * exp(-max(0, p - 0.34) * 4.4)
            sculpture.opacity = 1
            sculpture.spotlight = e.smootherstep(attack) * settle * spotlight
            sculpture.light = 0.20 + 0.80 * e.smootherstep(attack) * settle
            ambient = max(ambient, 0.02 + 0.06 * sculpture.spotlight)
            sculpture.letterAlphas = [0, 0, 0, 0]
            sculpture.heroAlpha = 1
        }

        // Assembly — M settles into the lockup, E · L · T latch on.
        if let span = timeline.span(.assembly), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            sculpture.opacity = 1
            sculpture.spotlight = max(sculpture.spotlight, 0.82 * spotlight)
            sculpture.light = 1
            sculpture.heroBlend = e.smootherstep(p / 0.66)
            sculpture.heroAlpha = 1 - e.window(p, 0.78, 0.95)
            let appear = [0.06, 0.13, 0.20]
            var alphas = [e.window(p, 0.72, 0.93)]     // the M glyph in the lockup
            for a in appear { alphas.append(e.window(p, a, a + 0.26)) }
            sculpture.letterAlphas = alphas
            sculpture.letterBlur = 7 * (1 - e.window(p, 0.0, 0.5))
            ambient = max(ambient, 0.05)
        }

        // Signature — crystal hold, one liquid light sweep.
        if let span = timeline.span(.signature), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            sculpture.opacity = 1
            sculpture.spotlight = max(sculpture.spotlight, 0.62 * spotlight)
            sculpture.light = 1.06 - 0.06 * cos(.pi * p)
            sculpture.heroAlpha = 0
            sculpture.heroBlend = 1
            sculpture.letterAlphas = [1, 1, 1, 1]
            sculpture.sweep = e.easeInOutSine(e.clamp((p - 0.06) / 0.78))
            sculpture.tagline = e.window(p, 0.34, 0.66) * 0.62
            ambient = max(ambient, 0.05)
        }

        // Dissolution — the mark turns back into light.
        if let span = timeline.span(.dissolution), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            sculpture.opacity = 1
            sculpture.spotlight = max(sculpture.spotlight, 0.40 * spotlight * (1 - p))
            sculpture.light = max(0, 1.02 - 1.0 * e.smootherstep(p))
            sculpture.heroAlpha = 0
            sculpture.heroBlend = 1
            sculpture.sweep = -1
            sculpture.spread = 10 * e.smootherstep(p)
            sculpture.letterBlur = 8 * e.smootherstep(p)
            sculpture.letterAlphas = (0..<4).map { index in
                let fade = 1 - e.smootherstep(e.clamp((p - 0.04 - 0.025 * Double(index)) / 0.88))
                return fade
            }
            sculpture.tagline = 0
            emission = particles * e.window(p, 0.02, 0.34) * (1 - e.window(p, 0.85, 1))
            sculpture.flare = e.window(p, 0.0, 0.16) * (1 - e.window(p, 0.16, 0.62))
            emissionStart = span.start
            ambient = max(ambient, 0.04 * (1 - p))
            dust = max(dust, 0.4)
        }

        // Handoff — the black curtain lifts onto the real library.
        if let span = timeline.span(.handoff), t >= span.start {
            let p = e.clamp((t - span.start) / span.duration)
            let lift = e.smootherstep(p / 0.86)
            veil = 1 - lift
            sculpture.opacity = max(0, 1 - e.window(p, 0.0, 0.34))
            emission = max(0, emission * (1 - e.smootherstep(p * 2)))
            ambient = max(ambient, 0.05 * (1 - lift * 0.5))
        }

        if timeline.total <= 0 || t >= timeline.total { veil = 0 }
    }
}

// MARK: - Ambient field

private struct IgnitionField: View {
    let center: CGPoint
    let radius: CGFloat
    let color: Color
    let light: Double

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [Color(red: 0.74, green: 0.82, blue: 0.94).opacity(0.55),
                                        Color(red: 0.42, green: 0.52, blue: 0.68).opacity(0.18),
                                        .clear],
                               center: .center, startRadius: 0, endRadius: radius * 0.62)
                    .frame(width: radius * 1.6, height: radius * 1.6)
                    .position(x: geo.size.width * center.x, y: geo.size.height * center.y)
                RadialGradient(colors: [color.opacity(0.30), .clear],
                               center: .center, startRadius: 0, endRadius: radius)
                    .frame(width: radius * 2.2, height: radius * 2.2)
                    .position(x: geo.size.width * center.x, y: geo.size.height * center.y)
            }
            .opacity(light * 4.2)
            .blur(radius: 30)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Dust

private struct IgnitionDust: View {
    let time: Double
    let amount: Double
    let size: CGSize

    var body: some View {
        Canvas(opaque: false) { context, canvas in
            guard amount > 0.001 else { return }
            let count = 90
            for index in 0..<count {
                let a = ignitionSeed(index, 1.7)
                let b = ignitionSeed(index, 5.3)
                let c = ignitionSeed(index, 9.1)
                let drift = time * (0.006 + 0.010 * c)
                let x = canvas.width * (a + 0.04 * sin(drift * 6 + b * 6.28))
                let y = canvas.height * ((b + drift).truncatingRemainder(dividingBy: 1))
                let radius = 0.5 + 1.4 * c
                let alpha = (0.05 + 0.20 * c) * amount * (0.6 + 0.4 * sin(time * 0.6 + b * 9))
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                             with: .color(.white.opacity(max(0, alpha))))
            }
        }
        .blur(radius: 0.4)
        .allowsHitTesting(false)
    }
}

// MARK: - Welcome typography

private struct IgnitionWelcome: View {
    let title: String
    let detail: String
    let style: IgnitionFilmState.Welcome
    let accent: Color

    var body: some View {
        VStack(spacing: 22) {
            Text(title)
                .font(.system(size: 34, weight: .light, design: .rounded))
                .tracking(style.tracking)
                .foregroundStyle(LinearGradient(colors: [.white.opacity(0.98), .white.opacity(0.78)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: .white.opacity(0.35), radius: 1)
                .blur(radius: style.blur)
                .background {
                    Ellipse()
                        .fill(RadialGradient(colors: [Color(red: 0.78, green: 0.86, blue: 0.99).opacity(0.5), .clear],
                                             center: .center, startRadius: 0, endRadius: 320))
                        .frame(width: 760, height: 260)
                        .blur(radius: 60)
                        .opacity(style.glow * 3)
                        .blendMode(.plusLighter)
                }
            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .tracking(6)
                .foregroundStyle(.white.opacity(0.34))
                .opacity(style.opacity)
        }
        .multilineTextAlignment(.center)
        .opacity(style.opacity)
        .offset(y: style.rise)
        .allowsHitTesting(false)
    }
}

// MARK: - Spotlight, sculpture, lockup

private struct IgnitionSculpture: View {
    let size: CGSize
    let state: IgnitionFilmState.Sculpture
    let accent: Color
    let glass: Double

    var body: some View {
        let metrics = IgnitionLockupMetrics(size: size)
        ZStack {
            // A last breath of light as the crystal gives way.
            if state.flare > 0.001 {
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.30), .white.opacity(0.06), .clear],
                                         center: .center, startRadius: 0, endRadius: size.height * 0.42))
                    .frame(width: size.width * 0.9, height: size.height * 0.8)
                    .position(x: size.width * 0.5, y: size.height * 0.47)
                    .blur(radius: 50)
                    .blendMode(.plusLighter)
                    .opacity(state.flare)
            }

            spotlight(metrics: metrics)

            // Unlit silhouette in the anticipation beat.
            if state.ghost > 0.001 {
                MeltCrystalGlyph(text: "M", size: metrics.heroFont, light: 0, sweep: -1, tint: accent)
                    .opacity(state.ghost)
                    .position(x: size.width * 0.5, y: size.height * 0.47)
            }

            // The hero M, lit by the spotlight, then flying into its slot.
            if state.heroAlpha > 0.002 {
                let heroCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.47)
                let slotCenter = CGPoint(x: size.width * 0.5 + metrics.mCenter, y: metrics.baselineY)
                let blend = state.heroBlend
                let scale = MeltIgnitionEase.lerp(metrics.heroScale, 1, blend)
                MeltCrystalGlyph(text: "M", size: metrics.heroFont, light: state.light, sweep: -1, tint: accent)
                    .scaleEffect(scale)
                    .position(x: MeltIgnitionEase.lerp(heroCenter.x, slotCenter.x, blend),
                              y: MeltIgnitionEase.lerp(heroCenter.y, slotCenter.y, blend))
                    .opacity(state.heroAlpha)
                    .blur(radius: state.letterBlur * 0.4 * blend)
            }

            // The complete lockup.
            if state.letterAlphas.contains(where: { $0 > 0.002 }) {
                IgnitionLockup(metrics: metrics, state: state, accent: accent, size: size)
            }

            if state.tagline > 0.002 {
                Text(tr("声音的新世界", "A NEW WORLD OF SOUND"))
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(7.5)
                    .foregroundStyle(.white.opacity(0.62))
                    .position(x: size.width * 0.5, y: metrics.taglineY)
                    .opacity(state.tagline)
            }
        }
        .opacity(state.opacity)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func spotlight(metrics: IgnitionLockupMetrics) -> some View {
        let intensity = state.spotlight
        if intensity > 0.001 {
            ZStack {
                // Volumetric-inspired cone: a soft directional wash, plusLighter.
                SpotlightCone(size: size, spread: size.width * 0.40, softness: 38, openAngle: 0.26)
                    .blendMode(.plusLighter)
                    .opacity(0.62 * intensity)
                    .blur(radius: 26)

                SpotlightCone(size: size, spread: size.width * 0.12, softness: 9, core: true, openAngle: 0.27)
                    .blendMode(.plusLighter)
                    .opacity(0.55 * intensity)
                    .blur(radius: 13)

                // The lamp itself, just off the top-left corner of the frame.
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.55), .white.opacity(0.12), .clear],
                                         center: .center, startRadius: 0, endRadius: size.width * 0.16))
                    .frame(width: size.width * 0.34, height: size.width * 0.34)
                    .position(x: size.width * 0.26, y: -size.height * 0.02)
                    .blur(radius: 40)
                    .blendMode(.plusLighter)
                    .opacity(intensity)

                // Pool of light where the beam lands.
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.18), .white.opacity(0.05), .clear],
                                         center: .center, startRadius: 0, endRadius: size.height * 0.38))
                    .frame(width: size.width * 0.86, height: size.height * 0.72)
                    .position(x: size.width * 0.5, y: size.height * 0.46)
                    .blendMode(.plusLighter)
                    .opacity(intensity)

                // Cool optical bounce under the mark.
                Ellipse()
                    .fill(RadialGradient(colors: [accent.opacity(0.22), .clear],
                                         center: .center, startRadius: 0, endRadius: size.height * 0.22))
                    .frame(width: size.width * 0.5, height: size.height * 0.2)
                    .position(x: size.width * 0.5, y: metrics.baselineY + size.height * 0.16)
                    .blur(radius: 40)
                    .blendMode(.plusLighter)
                    .opacity(intensity * 0.8)
            }
            .allowsHitTesting(false)
        }
    }
}

private struct SpotlightCone: View {
    let size: CGSize
    let spread: CGFloat
    let softness: CGFloat
    var core: Bool = false
    var openAngle: CGFloat = 0.30

    var body: some View {
        Canvas { context, canvas in
            let apex = CGPoint(x: canvas.width * openAngle, y: -canvas.height * 0.16)
            let floorY = canvas.height * 1.04
            let targetX = canvas.width * 0.5
            let targetY = canvas.height * 0.47
            let slope = (floorY - apex.y) / max(1, targetY - apex.y)
            let centerX = apex.x + (targetX - apex.x) * slope
            var path = Path()
            path.move(to: apex)
            path.addQuadCurve(to: CGPoint(x: centerX - spread, y: floorY),
                              control: CGPoint(x: centerX - spread * 0.55, y: canvas.height * 0.40))
            path.addLine(to: CGPoint(x: centerX + spread, y: floorY))
            path.addQuadCurve(to: apex,
                              control: CGPoint(x: centerX + spread * 0.55, y: canvas.height * 0.40))
            path.closeSubpath()
            context.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .white.opacity(core ? 0.55 : 0.30), location: 0.00),
                    .init(color: .white.opacity(core ? 0.26 : 0.13), location: 0.30),
                    .init(color: .white.opacity(core ? 0.10 : 0.05), location: 0.66),
                    .init(color: .clear, location: 1.00)
                ]),
                startPoint: apex,
                endPoint: CGPoint(x: centerX, y: floorY)))
        }
        .blur(radius: softness)
        .allowsHitTesting(false)
    }
}

// MARK: - Crystal glyph

struct MeltCrystalGlyph: View {
    let text: String
    let size: CGFloat
    var light: Double
    var sweep: Double
    var tint: Color

    private var font: Font { .system(size: size, weight: .heavy, design: .rounded) }

    /// Optical build-up: bloom → chromatic fringe → polished rim → inset glass
    /// body → directional specular → sweep. The body is deliberately darker
    /// than the rim so the letterform reads as something lit, not as flat paint.
    var body: some View {
        let inset = size * 0.010
        ZStack {
            if light > 0.01 {
                Text(text).font(font).foregroundStyle(.white)
                    .blur(radius: size * 0.13)
                    .opacity(0.13 * light)
                    .blendMode(.plusLighter)
            }

            Text(text).font(font)
                .foregroundStyle(Color(red: 0.56, green: 0.80, blue: 0.98))
                .offset(x: inset * 0.9, y: -inset * 0.7)
                .blur(radius: inset * 0.9)
                .blendMode(.plusLighter)
                .opacity(0.20 * light)

            // Polished edge.
            Text(text).font(font)
                .foregroundStyle(LinearGradient(stops: [
                    .init(color: Color(white: 1.00), location: 0.00),
                    .init(color: Color(white: 0.88), location: 0.30),
                    .init(color: Color(white: 0.96), location: 0.62),
                    .init(color: Color(white: 1.00), location: 1.00)
                ], startPoint: .top, endPoint: .bottom))
                .opacity(0.42 + 0.58 * light)

            // Glass body, inset so the rim stays visible.
            Text(text).font(font)
                .foregroundStyle(LinearGradient(stops: [
                    .init(color: Color(white: 0.70), location: 0.00),
                    .init(color: Color(white: 0.34), location: 0.22),
                    .init(color: Color(white: 0.13), location: 0.54),
                    .init(color: Color(white: 0.24), location: 0.80),
                    .init(color: Color(white: 0.66), location: 1.00)
                ], startPoint: .top, endPoint: .bottom))
                .scaleEffect(1 - 0.0035 * 2)
                .opacity(0.10 + 0.90 * light)

            // Reflection of the lamp inside the glass.
            Text(text).font(font)
                .foregroundStyle(RadialGradient(colors: [.white.opacity(0.62), .white.opacity(0.10), .clear],
                                                center: .topLeading, startRadius: 0, endRadius: size * 0.95))
                .scaleEffect(1 - 0.0035 * 2)
                .blendMode(.plusLighter)
                .opacity(0.75 * light)

            // Directional specular from the upper-left lamp.
            Text(text).font(font)
                .foregroundStyle(LinearGradient(stops: [
                    .init(color: .white.opacity(0.34), location: 0.00),
                    .init(color: .white.opacity(0.06), location: 0.28),
                    .init(color: .white.opacity(0.02), location: 0.58),
                    .init(color: .clear, location: 0.85)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                .scaleEffect(1 - 0.0035 * 2)
                .blendMode(.plusLighter)
                .opacity(0.85 * light)

            // Cool transmission band low in the glyph.
            Text(text).font(font)
                .foregroundStyle(LinearGradient(colors: [.clear, tint.opacity(0.26), .clear],
                                                startPoint: .top, endPoint: .bottom))
                .scaleEffect(1 - 0.0035 * 2)
                .blendMode(.plusLighter)
                .opacity(0.6 * light)

            if sweep >= 0 {
                Text(text).font(font)
                    .foregroundStyle(LinearGradient(stops: sweepStops, startPoint: .leading, endPoint: .trailing))
                    .blendMode(.plusLighter)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: size * 0.05, y: size * 0.03)
    }

    private var sweepStops: [Gradient.Stop] {
        let s = MeltIgnitionEase.clamp(sweep)
        let a = max(0, s - 0.22)
        let b = max(a, s - 0.07)
        let d = min(1, s + 0.05)
        let e = min(1, max(d, s + 0.16))
        return [
            .init(color: .clear, location: a),
            .init(color: .white.opacity(0.55), location: b),
            .init(color: .white.opacity(0.95), location: min(1, s)),
            .init(color: .white.opacity(0.35), location: d),
            .init(color: .clear, location: e)
        ]
    }
}

// MARK: - Lockup metrics

struct IgnitionLockupMetrics {
    let fontSize: CGFloat
    let gap: CGFloat
    let widths: [CGFloat]
    let totalWidth: CGFloat
    let centerY: CGFloat
    let heroFont: CGFloat
    let heroScale: CGFloat

    var baselineY: CGFloat { centerY }
    var mCenter: CGFloat { -totalWidth / 2 + widths[0] / 2 }
    var taglineY: CGFloat { centerY + fontSize * 0.98 }

    init(size: CGSize) {
        let unit = Self.measure(fontSize: 100)
        let unitTotal = unit.reduce(0, +) + 3 * (100 * 0.105)
        let byHeight = size.height * 0.205
        let byWidth = size.width * 0.62 * 100 / max(1, unitTotal)
        let fs = max(48, min(byHeight, byWidth, 210))
        fontSize = fs
        gap = fs * 0.105
        widths = unit.map { $0 * fs / 100 }
        totalWidth = widths.reduce(0, +) + gap * 3
        centerY = size.height * 0.47
        // The hero is the same type as the lockup, simply scaled up: one glyph,
        // one typeface, so it can fly into its slot without a morph.
        heroFont = fs
        heroScale = (size.height * 0.46) / max(1, fs * 0.72)
    }

    func center(at index: Int) -> CGFloat {
        let leading = -totalWidth / 2
        var cursor = leading
        for i in 0..<index { cursor += widths[i] + gap }
        return cursor + widths[index] / 2
    }

    /// Real AppKit metrics so the flying M lands exactly on the typeset M.
    static func measure(fontSize: CGFloat) -> [CGFloat] {
        let base = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
        let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
        let font = NSFont(descriptor: descriptor, size: fontSize) ?? base
        return ["M", "E", "L", "T"].map {
            ($0 as NSString).size(withAttributes: [.font: font]).width
        }
    }
}

private struct IgnitionLockup: View {
    let metrics: IgnitionLockupMetrics
    let state: IgnitionFilmState.Sculpture
    let accent: Color
    let size: CGSize

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                let alpha = state.letterAlphas.indices.contains(index) ? state.letterAlphas[index] : 0
                if alpha > 0.002 {
                    let direction: CGFloat = metrics.center(at: index) < 0 ? -1 : 1
                    MeltCrystalGlyph(text: ["M", "E", "L", "T"][index],
                                     size: metrics.fontSize,
                                     light: state.light,
                                     sweep: state.sweep,
                                     tint: accent)
                        .position(x: size.width / 2 + metrics.center(at: index) + direction * state.spread,
                                  y: metrics.baselineY)
                        .opacity(alpha)
                        .blur(radius: state.letterBlur * (1 - alpha * 0.4))
                }
            }
        }
    }
}

// MARK: - Dissolution particles

private struct IgnitionEmission: View {
    let time: Double
    let start: Double
    let amount: Double
    let region: CGPoint
    let size: CGSize
    let color: Color

    var body: some View {
        Canvas(opaque: false) { context, canvas in
            guard amount > 0.001 else { return }
            let count = Int(300 * amount) + 30
            let age = max(0, time - start)
            for index in 0..<count {
                let a = ignitionSeed(index, 3.1)
                let b = ignitionSeed(index, 7.7)
                let c = ignitionSeed(index, 11.3)
                let d = ignitionSeed(index, 19.9)
                let delay = d * 0.42
                let life = max(0, age - delay)
                guard life > 0 else { continue }
                let lifeSpan = 0.55 + 0.75 * c
                let progress = min(1, life / lifeSpan)
                guard progress < 1 else { continue }

                let originX = canvas.width * (0.5 + (a - 0.5) * 0.44)
                let originY = canvas.height * (region.y - 0.11 + b * 0.22)
                let outward = (a - 0.5) * 2
                let x = originX + outward * 170 * progress + 26 * sin(life * 3.1 + b * 6.28) * progress
                let y = originY - (60 + 190 * c) * progress + 14 * cos(life * 2.4 + a * 6.28)
                let fade = pow(1 - progress, 1.5)
                let radius = 1.0 + 2.6 * d
                let alpha = (0.30 + 0.65 * d) * fade * amount

                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                             with: .color(.white.opacity(max(0, alpha))))
                if d > 0.62 {
                    context.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: radius + 8, height: radius + 8)),
                                 with: .color(color.opacity(max(0, alpha * 0.34))))
                }
            }
        }
        .blendMode(.plusLighter)
        .blur(radius: 0.5)
        .allowsHitTesting(false)
    }
}

// MARK: - Grain + vignette

private struct IgnitionGrain: View {
    let time: Double
    @State private var tile = IgnitionNoiseTile.image

    var body: some View {
        GeometryReader { geo in
            if let tile {
                let step = Int(time * 12)
                Rectangle()
                    .fill(ImagePaint(image: Image(nsImage: tile), scale: 1))
                    .frame(width: geo.size.width, height: geo.size.height)
                    .opacity(0.05)
                    .blendMode(.overlay)
                    .offset(x: CGFloat((step * 37) % 128 - 64), y: CGFloat((step * 71) % 128 - 64))
                    .allowsHitTesting(false)
            }
        }
    }
}

private enum IgnitionNoiseTile {
    static let image: NSImage? = make()

    private static func make() -> NSImage? {
        let dim = 128
        var bytes = [UInt8](repeating: 0, count: dim * dim * 4)
        var state: UInt64 = 0x2F6B_1D93
        for index in 0..<(dim * dim) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let value = UInt8((state >> 33) & 0xFF)
            bytes[index * 4 + 0] = value
            bytes[index * 4 + 1] = value
            bytes[index * 4 + 2] = value
            bytes[index * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: dim, height: dim, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: dim * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false,
                               intent: .defaultIntent)
        else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: dim, height: dim))
    }
}

private struct IgnitionVignette: View {
    var body: some View {
        GeometryReader { geo in
            RadialGradient(colors: [.clear, .clear, Color.black.opacity(0.55)],
                           center: .center,
                           startRadius: min(geo.size.width, geo.size.height) * 0.30,
                           endRadius: max(geo.size.width, geo.size.height) * 0.78)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Deterministic noise helper

func ignitionSeed(_ index: Int, _ salt: Double) -> Double {
    let value = sin(Double(index) * 12.9898 + salt) * 43758.5453
    return value - value.rounded(.down)
}
