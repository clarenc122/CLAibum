import SwiftUI

/// The listening dock. Its shape and structure come from MELT's own quiet
/// system; the light is adapted from the supplied `QuietSiriWave` reference:
/// five layered sine ribbons, a blurred body plus a crisp crest, additive
/// blending, and a spring-driven swell under the pointer. It stays inside a
/// floating card instead of taking over the window, so the app stays readable.
struct VoiceDock: View {
    let level: Double
    let transcript: String
    let palette: VoicePalette
    let onStop: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var physics = VoiceDockPhysics()

    private let width: CGFloat = 620
    private let bleed: CGFloat = 30

    var body: some View {
        ZStack {
            waveField
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.34),
                            .init(color: .black, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point):
                        physics.targetX = point.x + bleed
                        physics.targetY = point.y
                        physics.inside = true
                    case .ended:
                        physics.inside = false
                    }
                }
                .accessibilityHidden(true)

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.30), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(spacing: QSpace.s) {
                let clean = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    Text(clean)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, QSpace.xl)
                        .shadow(color: .black.opacity(0.35), radius: 6)
                }

                Button(action: onStop) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.92)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.6))
                        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                }
                .buttonStyle(QuietPressStyle())
                .accessibilityLabel("停止聆听")
            }
        }
        .frame(width: width, height: 152)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: QRadius.panel, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: QRadius.panel, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.black.opacity(0.42), Color.black.opacity(0.66)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: QRadius.panel, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.24), radius: 26, y: 12)
        .clipShape(RoundedRectangle(cornerRadius: QRadius.panel, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private var waveField: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            let time = reduceMotion ? 0 : now
            let frame = physics.advance(
                now: now,
                level: pow(max(0, min(1, level)), 0.7),
                reduceMotion: reduceMotion
            )
            ZStack {
                Canvas { graphics, size in
                    drawBody(&graphics, size: size, time: time, frame: frame)
                }
                .blur(radius: 26)
                Canvas { graphics, size in
                    drawCrest(&graphics, size: size, time: time, frame: frame)
                }
                .blur(radius: 1.6)
            }
            .padding(.horizontal, -bleed)
            .padding(.bottom, -bleed)
        }
    }

    // MARK: Drawing

    private func wavePath(size: CGSize, time: Double, frame: VoiceDockPhysics.Frame, layer: VoiceWaveLayer, closed: Bool) -> Path {
        var path = Path()
        let w = size.width
        let h = size.height
        guard w > 1 else { return path }

        let amplitude = 1 + 0.55 * frame.level
        let speed = 1 + 0.12 * frame.level
        let breathe = 1 + 0.10 * sin(time * 0.22 + layer.phase)
        let step: CGFloat = 7
        var x: CGFloat = 0
        var first = true

        while x <= w + step {
            let u = Double(x / w)
            let value = sin(2 * .pi * layer.f1 * u + time * layer.s1 * speed + layer.phase)
                + 0.6 * sin(2 * .pi * layer.f2 * u - time * layer.s2 * speed + layer.phase * 1.7)
                + 0.3 * sin(2 * .pi * layer.f3 * u + time * layer.s3)

            var bump = 0.0
            if frame.swell > 0.001 {
                let distance = (Double(x) - frame.px) / (Double(w) * 0.14)
                bump = frame.swell * exp(-distance * distance) * 0.16
            }

            let y = h * (layer.base - bump) + h * layer.amplitude * amplitude * breathe * value
            let point = CGPoint(x: x, y: CGFloat(y))
            if first { path.move(to: point); first = false } else { path.addLine(to: point) }
            x += step
        }

        if closed {
            path.addLine(to: CGPoint(x: w + step, y: h + 80))
            path.addLine(to: CGPoint(x: 0, y: h + 80))
            path.closeSubpath()
        }
        return path
    }

    private func shading(for layer: VoiceWaveLayer, time: Double, width: CGFloat) -> GraphicsContext.Shading {
        if palette == .siri {
            return QSiriPalette.horizontalShading(at: time, colorOffset: layer.colorOffset, width: width, alpha: 0.92)
        }
        let colors = palette.colors
        let count = Double(colors.count)
        let stops: [Gradient.Stop] = (0..<5).map { index in
            var slot = (time / 7 + layer.colorOffset + Double(index) * 0.9).truncatingRemainder(dividingBy: count)
            if slot < 0 { slot += count }
            let color = colors[Int(slot) % colors.count]
            return .init(color: color.opacity(0.92), location: Double(index) / 4)
        }
        return .linearGradient(
            Gradient(stops: stops),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: width, y: 0)
        )
    }

    private func drawBody(_ graphics: inout GraphicsContext, size: CGSize, time: Double, frame: VoiceDockPhysics.Frame) {
        graphics.blendMode = .plusLighter
        for layer in VoiceWaveLayer.all {
            graphics.opacity = layer.opacity * (0.90 + 0.20 * frame.level)
            let path = wavePath(size: size, time: time, frame: frame, layer: layer, closed: true)
            graphics.fill(path, with: shading(for: layer, time: time, width: size.width))
        }
    }

    private func drawCrest(_ graphics: inout GraphicsContext, size: CGSize, time: Double, frame: VoiceDockPhysics.Frame) {
        graphics.blendMode = .plusLighter
        for layer in VoiceWaveLayer.all {
            graphics.opacity = 0.30 + 0.15 * frame.level
            let path = wavePath(size: size, time: time, frame: frame, layer: layer, closed: false)
            graphics.stroke(
                path,
                with: shading(for: layer, time: time, width: size.width),
                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

private struct VoiceWaveLayer {
    var base: Double
    var amplitude: Double
    var f1: Double, f2: Double, f3: Double
    var s1: Double, s2: Double, s3: Double
    var phase: Double
    var colorOffset: Double
    var opacity: Double

    static let all: [VoiceWaveLayer] = [
        .init(base: 0.46, amplitude: 0.075, f1: 0.60, f2: 1.15, f3: 1.70, s1: 0.28, s2: 0.32, s3: 0.18, phase: 0.0, colorOffset: 0.0, opacity: 0.32),
        .init(base: 0.57, amplitude: 0.082, f1: 0.72, f2: 1.35, f3: 2.00, s1: 0.34, s2: 0.26, s3: 0.22, phase: 1.9, colorOffset: 1.2, opacity: 0.32),
        .init(base: 0.68, amplitude: 0.070, f1: 0.55, f2: 1.20, f3: 1.85, s1: 0.24, s2: 0.36, s3: 0.16, phase: 3.4, colorOffset: 2.4, opacity: 0.29),
        .init(base: 0.79, amplitude: 0.060, f1: 0.82, f2: 1.50, f3: 2.10, s1: 0.38, s2: 0.22, s3: 0.20, phase: 4.9, colorOffset: 3.6, opacity: 0.26),
        .init(base: 0.89, amplitude: 0.048, f1: 0.65, f2: 1.30, f3: 1.95, s1: 0.30, s2: 0.28, s3: 0.18, phase: 6.1, colorOffset: 4.8, opacity: 0.22)
    ]
}

/// Spring-driven state for the dock. Advanced only inside the timeline canvas,
/// so it never invalidates the rest of the view tree.
final class VoiceDockPhysics {
    private var swellSpring = VoiceSpring()
    private var xSpring = VoiceSpring()
    private var ySpring = VoiceSpring()
    private var smoother = VoiceLevelSmoother()
    var targetX = 0.0
    var targetY = 0.0
    var inside = false
    private var last: Double?

    struct Frame {
        var level: Double
        var swell: Double
        var px: Double
        var py: Double
    }

    func advance(now: Double, level target: Double, reduceMotion: Bool) -> Frame {
        let dt = now - (last ?? now - 1.0 / 30.0)
        last = now
        let level = smoother.step(target, at: now)
        if reduceMotion {
            return Frame(level: level, swell: 0, px: targetX, py: targetY)
        }
        xSpring.step(to: targetX, dt: dt, stiffness: 220, damping: 24)
        ySpring.step(to: targetY, dt: dt, stiffness: 220, damping: 24)
        swellSpring.step(to: inside ? 1 : 0, dt: dt)
        return Frame(level: level, swell: swellSpring.value, px: xSpring.value, py: ySpring.value)
    }
}

struct VoiceSpring {
    var value = 0.0
    var velocity = 0.0

    mutating func step(to target: Double, dt: Double, stiffness: Double = 140, damping: Double = 10) {
        let delta = min(dt, 1.0 / 30.0)
        let acceleration = stiffness * (target - value) - damping * velocity
        velocity += acceleration * delta
        value += velocity * delta
    }
}

struct VoiceLevelSmoother {
    private var value = 0.0
    private var last: Double?

    mutating func step(_ target: Double, at now: Double) -> Double {
        let dt = min(now - (last ?? now - 1.0 / 30.0), 0.1)
        last = now
        let attack = 0.055
        let release = 0.030
        value += (target - value) * (target > value ? attack : release) * (dt / (1.0 / 30.0))
        return max(0, min(1, value))
    }
}
