import SwiftUI

// MARK: - Siri AI 2026-09 Palette (Deep Blue -> Violet -> Pink -> Amber -> Pink -> Violet)

/// Smooth Hermite-interpolated Siri AI palette adapted from `Prototypes/QuietUI/QuietSiriWave.swift`.
/// Loops back through pink and violet so amber never mixes directly into blue.
enum QSiriPalette {
    private static let stops: [(r: Double, g: Double, b: Double)] = [
        (96, 128, 245),    // deep blue
        (170, 120, 245),   // violet
        (247, 150, 205),   // pink
        (255, 166, 100),   // amber
        (247, 150, 205),   // pink
        (170, 120, 245)    // violet
    ]
    static let segment: Double = 7.0

    static func pos(at t: Double, offset: Double = 0) -> Double {
        let n = Double(stops.count)
        var p = (t / segment + offset).truncatingRemainder(dividingBy: n)
        if p < 0 { p += n }
        return p
    }

    static func color(_ pos: Double) -> Color {
        let n = stops.count
        let i = Int(pos) % n
        let f = pos - Double(Int(pos))
        let ease = f * f * (3 - 2 * f)
        let a = stops[i]
        let b = stops[(i + 1) % n]
        return Color(
            red: (a.r + (b.r - a.r) * ease) / 255.0,
            green: (a.g + (b.g - a.g) * ease) / 255.0,
            blue: (a.b + (b.b - a.b) * ease) / 255.0
        )
    }

    static func horizontalShading(at t: Double, colorOffset: Double, width: CGFloat, alpha: Double = 0.92) -> GraphicsContext.Shading {
        let stops: [Gradient.Stop] = (0..<5).map { index in
            let p = pos(at: t, offset: colorOffset + Double(index) * 0.9)
            return .init(color: color(p).opacity(alpha), location: Double(index) / 4.0)
        }
        return .linearGradient(
            Gradient(stops: stops),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: width, y: 0)
        )
    }
}

// MARK: - Full-Width Siri Wave Component

private struct QSiriWaveLayer {
    var base: Double
    var amp: Double
    var f1: Double, f2: Double, f3: Double
    var s1: Double, s2: Double, s3: Double
    var phase: Double
    var colorOffset: Double
    var opacity: Double

    static let all: [QSiriWaveLayer] = [
        .init(base: 0.36, amp: 0.080, f1: 0.85, f2: 1.55, f3: 2.30, s1: 0.38, s2: 0.50, s3: 0.25, phase: 0.0, colorOffset: 0.0, opacity: 0.50),
        .init(base: 0.46, amp: 0.088, f1: 1.00, f2: 1.85, f3: 2.70, s1: 0.48, s2: 0.40, s3: 0.32, phase: 1.7, colorOffset: 1.2, opacity: 0.50),
        .init(base: 0.56, amp: 0.074, f1: 0.78, f2: 1.70, f3: 2.50, s1: 0.32, s2: 0.58, s3: 0.22, phase: 3.1, colorOffset: 2.4, opacity: 0.45),
        .init(base: 0.66, amp: 0.064, f1: 1.15, f2: 2.05, f3: 2.90, s1: 0.54, s2: 0.38, s3: 0.35, phase: 4.6, colorOffset: 3.6, opacity: 0.40),
        .init(base: 0.78, amp: 0.050, f1: 0.92, f2: 1.75, f3: 2.60, s1: 0.42, s2: 0.48, s3: 0.28, phase: 5.8, colorOffset: 4.8, opacity: 0.35)
    ]
}

/// Reusable Siri AI wave ribbon view built on MELT's existing `VoiceDockPhysics` and `QuietDesign` tokens.
struct QSiriWave: View {
    var level: Double
    var transcript: String
    var onStop: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var physics = VoiceDockPhysics()

    private let bleed: CGFloat = 48

    private var cleanTranscript: String {
        transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            visuals
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.5),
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

            VStack(spacing: QSpace.l) {
                if !cleanTranscript.isEmpty {
                    Text(cleanTranscript)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 48)
                        .shadow(color: .black.opacity(0.35), radius: 8)
                }

                Button(action: onStop) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.90)))
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.6))
                        .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
                }
                .buttonStyle(QuietPressStyle())
                .accessibilityLabel("停止聆听")
            }
            .padding(.bottom, QSpace.xl)
        }
        .environment(\.colorScheme, .dark)
    }

    private var visuals: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.62)],
                startPoint: .top,
                endPoint: .bottom
            )

            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { ctx in
                let now = ctx.date.timeIntervalSinceReferenceDate
                let t = reduceMotion ? 0 : now
                let frame = physics.advance(
                    now: now,
                    level: pow(max(0, min(1, level)), 0.7),
                    reduceMotion: reduceMotion
                )
                ZStack {
                    Canvas { gc, size in drawBody(&gc, size: size, t: t, f: frame) }
                        .blur(radius: 26)
                    Canvas { gc, size in drawCrest(&gc, size: size, t: t, f: frame) }
                        .blur(radius: 1.2)
                }
                .padding(.horizontal, -bleed)
                .padding(.bottom, -bleed)
            }
        }
    }

    private func wavePath(size: CGSize, t: Double, f: VoiceDockPhysics.Frame, layer: QSiriWaveLayer, closed: Bool) -> Path {
        var path = Path()
        let width = size.width
        let height = size.height
        guard width > 1 else { return path }

        let ampK = 1 + 1.2 * f.level
        let speedK = 1 + 0.55 * f.level
        let breathe = 1 + 0.12 * sin(t * 0.65 + layer.phase)
        let step: CGFloat = 6
        var x: CGFloat = 0
        var first = true

        while x <= width + step {
            let u = Double(x / width)
            let wave = sin(2 * .pi * layer.f1 * u + t * layer.s1 * speedK + layer.phase)
                + 0.6 * sin(2 * .pi * layer.f2 * u - t * layer.s2 * speedK + layer.phase * 1.7)
                + 0.3 * sin(2 * .pi * layer.f3 * u + t * layer.s3)

            var bump = 0.0
            if f.swell > 0.001 {
                let d = (Double(x) - f.px) / (Double(width) * 0.12)
                bump = f.swell * exp(-d * d) * 0.14
            }

            let y = height * (layer.base - bump) + height * layer.amp * ampK * breathe * wave
            let point = CGPoint(x: x, y: CGFloat(y))
            if first { path.move(to: point); first = false } else { path.addLine(to: point) }
            x += step
        }

        if closed {
            path.addLine(to: CGPoint(x: width + step, y: height + 80))
            path.addLine(to: CGPoint(x: 0, y: height + 80))
            path.closeSubpath()
        }
        return path
    }

    private func drawBody(_ gc: inout GraphicsContext, size: CGSize, t: Double, f: VoiceDockPhysics.Frame) {
        gc.blendMode = .plusLighter
        for layer in QSiriWaveLayer.all {
            gc.opacity = layer.opacity * (0.85 + 0.30 * f.level)
            let path = wavePath(size: size, t: t, f: f, layer: layer, closed: true)
            gc.fill(path, with: QSiriPalette.horizontalShading(at: t, colorOffset: layer.colorOffset, width: size.width))
        }
    }

    private func drawCrest(_ gc: inout GraphicsContext, size: CGSize, t: Double, f: VoiceDockPhysics.Frame) {
        gc.blendMode = .plusLighter
        for layer in QSiriWaveLayer.all {
            gc.opacity = 0.45 + 0.30 * f.level
            let path = wavePath(size: size, t: t, f: f, layer: layer, closed: false)
            gc.stroke(
                path,
                with: QSiriPalette.horizontalShading(at: t, colorOffset: layer.colorOffset, width: size.width),
                style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

extension View {
    func qSiriWave(isActive: Bool, level: Double, transcript: String, onStop: @escaping () -> Void) -> some View {
        overlay {
            GeometryReader { geo in
                if isActive {
                    QSiriWave(level: level, transcript: transcript, onStop: onStop)
                        .frame(width: geo.size.width, height: geo.size.height * 0.46)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.46, dampingFraction: 0.86), value: isActive)
        }
    }
}
