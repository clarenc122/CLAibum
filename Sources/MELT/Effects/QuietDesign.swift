import SwiftUI
import AppKit

// Adapted from the QuietControls / QuietTransport reference: the useful parts
// only — ghost buttons, a single liquid play button, ink-adaptive capsule
// sliders, a flowing segmented control, a 1px breathing rim. Nothing copied
// one-to-one, no design-system file required.

enum QRadius {
    static let panel: CGFloat = 28
    static let card: CGFloat = 20
    static let control: CGFloat = 16
    static func artwork(_ size: CGFloat) -> CGFloat { max(10, min(22, size * 0.075)) }
}

enum QSpace {
    static let xs: CGFloat = 6
    static let s: CGFloat = 10
    static let m: CGFloat = 14
    static let l: CGFloat = 18
    static let xl: CGFloat = 24
}

enum QFont {
    static let body: Font = .system(size: 13, weight: .regular)
    static let bodyMedium: Font = .system(size: 13, weight: .medium)
    static let caption: Font = .system(size: 11, weight: .regular)
    static let micro: Font = .system(size: 10, weight: .medium)
}

private func ink(for scheme: ColorScheme) -> Color { scheme == .light ? .black : .white }

// MARK: - Ghost button

/// Resting icon at 78 % ink, an 8 % disc on hover, 0.94 on press. Used for
/// previous / next / favourite / collapse.
struct QuietGhostButtonStyle: ButtonStyle {
    var size: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        QuietGhostBody(configuration: configuration, size: size)
    }

    private struct QuietGhostBody: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        @State private var hovering = false
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            let ink = ink(for: scheme)
            configuration.label
                .foregroundStyle(ink.opacity(configuration.isPressed ? 0.95 : 0.78))
                .frame(width: size, height: size)
                .background(Circle().fill(ink.opacity(configuration.isPressed ? 0.12 : (hovering ? 0.08 : 0))))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.16), value: hovering)
                .animation(.spring(response: 0.3, dampingFraction: 0.72), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == QuietGhostButtonStyle {
    static var quietGhost: QuietGhostButtonStyle { .init() }
    static func quietGhost(size: CGFloat) -> QuietGhostButtonStyle { .init(size: size) }
}

// MARK: - Liquid play button

/// The one solid element in the chrome. Light: white → accent, black glyph.
/// Dark: glass + 28 % accent, white glyph.
struct QuietPlayButton: View {
    var isPlaying: Bool
    var accent: Color
    var size: CGFloat = 46
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false
    @State private var pointer: CGPoint?

    /// TSA-041: ≤2 pt of magnetic pull on the glyph only. The hit box, the
    /// circle and the shadow never move, so aiming stays exact.
    private var magnet: CGSize {
        guard let pointer, !reduce else { return .zero }
        let dx = max(-2, min(2, (pointer.x - size / 2) * 0.05))
        let dy = max(-2, min(2, (pointer.y - size / 2) * 0.05))
        return CGSize(width: dx, height: dy)
    }

    var body: some View {
        let light = scheme == .light
        Button(action: action) {
            ZStack {
                Circle().fill(
                    light
                    ? AnyShapeStyle(LinearGradient(colors: [.white, accent.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.20), accent.opacity(0.28)], startPoint: .top, endPoint: .bottom))
                )
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(light ? 0.9 : 0.35), .clear], startPoint: .top, endPoint: .center))
                    .padding(1.5).blur(radius: 0.5)
                Circle().strokeBorder(light ? Color.black.opacity(0.10) : Color.white.opacity(0.32), lineWidth: 0.8)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(light ? Color.black.opacity(0.88) : Color.white)
                    .offset(x: (isPlaying ? 0 : size * 0.02) + magnet.width,
                            y: magnet.height)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: size, height: size)
            .shadow(color: accent.opacity(hovering ? 0.28 : 0), radius: 12)
            .shadow(color: .black.opacity(light ? 0.14 : 0.30), radius: 8, y: 4)
            .scaleEffect(hovering ? 1.04 : 1)
        }
        .buttonStyle(QuietPressStyle())
        .onHover { hovering = $0 }
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point): pointer = point
            case .ended: pointer = nil
            }
        }
        .animation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.8), value: magnet)
        .animation(.easeOut(duration: 0.16), value: hovering)
        .accessibilityLabel(isPlaying ? "暂停" : "播放")
    }
}

struct QuietPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduce ? 1.0 : (configuration.isPressed ? 0.96 : 1.0))
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

// MARK: - Slider

/// Capsule track with a Liquid Glass lens thumb (slider.md):
/// small solid white pill at rest; swells into a wide clear optical lens that
/// stretches with drag velocity while held.
struct QuietSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var accent: Color = .white
    var onEditingChanged: ((Bool) -> Void)?

    @State private var dragging = false
    @State private var hovering = false
    @State private var velocityStretch: CGFloat = 0
    @State private var lastDragX: CGFloat?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    var body: some View {
        GeometryReader { geo in
            let ink = ink(for: scheme)
            let solid = scheme == .light ? accent.deepen() : accent.lift(0.35)
            let height: CGFloat = dragging ? 9 : (hovering ? 8 : 6.5)
            let thumbW: CGFloat = dragging ? 30 : (hovering ? 20 : 17)
            let thumbH: CGFloat = dragging ? 20 : (hovering ? 14 : 12.5)
            let stretch = reduce ? 0 : min(0.18, velocityStretch)
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(scheme == .light ? 0.16 : 0.14))
                    .frame(height: height).frame(maxHeight: .infinity, alignment: .center)
                Capsule()
                    .fill(LinearGradient(colors: [solid.opacity(0.75), solid.opacity(1.0)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * fraction), height: height)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .shadow(color: solid.opacity(0.28), radius: dragging ? 8 : 3)

                Group {
                    if dragging, !reduce, #available(macOS 26.0, *) {
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.22))
                            .glassEffect(.clear.interactive(), in: Capsule(style: .continuous))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.20)],
                                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.85)
                            )
                    } else {
                        Capsule(style: .continuous)
                            .fill(LinearGradient(colors: [.white, .white.opacity(0.88)], startPoint: .top, endPoint: .bottom))
                            .overlay(Capsule(style: .continuous).strokeBorder(ink.opacity(0.12), lineWidth: 0.6))
                            .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
                    }
                }
                .frame(width: thumbW, height: thumbH)
                .scaleEffect(x: 1 + stretch, y: 1 - stretch * 0.42)
                .offset(x: max(0, min(geo.size.width - thumbW, (geo.size.width - thumbW) * fraction)))
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !dragging { dragging = true; onEditingChanged?(true) }
                        if let prev = lastDragX {
                            velocityStretch = min(0.18, abs(gesture.location.x - prev) * 0.012)
                        }
                        lastDragX = gesture.location.x
                        let span = range.upperBound - range.lowerBound
                        let raw = Double(min(max(0, gesture.location.x / max(1, geo.size.width)), 1))
                        value = range.lowerBound + raw * span
                    }
                    .onEnded { _ in
                        dragging = false
                        lastDragX = nil
                        velocityStretch = 0
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: 22)
        .animation(.spring(response: 0.28, dampingFraction: 0.74), value: dragging)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }
}

// MARK: - Segmented

/// Capsule segmented control; the thumb flows between options.
struct QuietSegmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    @Namespace private var lens
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ink(for: scheme)
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let on = option.0 == selection
                Text(option.1)
                    .font(.system(size: 11, weight: on ? .semibold : .regular))
                    .foregroundStyle(ink.opacity(on ? 0.92 : 0.58))
                    .padding(.horizontal, 13)
                    .frame(height: 28)
                    .background {
                        if on {
                            Capsule()
                                .fill(ink.opacity(0.10))
                                .overlay(Capsule().strokeBorder(ink.opacity(0.10), lineWidth: 0.8))
                                .matchedGeometryEffect(id: "segment", in: lens)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { selection = option.0 }
                    }
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background(Capsule().fill(ink.opacity(0.06)))
        .overlay(Capsule().strokeBorder(ink.opacity(0.06), lineWidth: 0.8))
    }
}

// MARK: - Rim

/// One 1 px accent rim that breathes between 0.35 and 0.50 over 3.2 s.
/// Replaces the travelling rainbow beam.
struct QuietRim: ViewModifier {
    var radius: CGFloat = QRadius.panel
    var accent: Color
    var active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .overlay {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !active || reduceMotion)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let breathe = (sin(t / 3.2 * 2 * .pi) + 1) / 2
                    let opacity = active ? (reduceMotion ? 0.42 : 0.35 + 0.15 * breathe) : 0.0
                    shape.strokeBorder(accent.opacity(opacity), lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
            .shadow(color: accent.opacity(active ? 0.16 : 0), radius: 18, y: 2)
    }
}

extension View {
    func quietRim(radius: CGFloat = QRadius.panel, accent: Color, active: Bool) -> some View {
        modifier(QuietRim(radius: radius, accent: accent, active: active))
    }
}

// MARK: - Spotlight

/// A very faint pointer-following light inside a panel. 6 % peak, 140 pt falloff.
struct QuietSpotlight: ViewModifier {
    var radius: CGFloat = QRadius.panel
    var size: CGFloat = 240

    @State private var pointer: CGPoint?

    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { geo in
                if let pointer {
                    RadialGradient(colors: [.white.opacity(0.06), .clear], center: .center, startRadius: 0, endRadius: size)
                        .frame(width: size * 2, height: size * 2)
                        .position(pointer)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .background(PointerTracking { point in
                withAnimation(.easeOut(duration: 0.12)) { pointer = point }
            })
        }
    }
}

extension Color {
    /// Pulls a dark artwork accent up so the track stays legible on glass.
    func lift(_ amount: CGFloat = 0.35) -> Color {
        guard let srgb = NSColor(self).usingColorSpace(.sRGB) else { return self }
        return Color(red: srgb.redComponent + (1 - srgb.redComponent) * amount,
                     green: srgb.greenComponent + (1 - srgb.greenComponent) * amount,
                     blue: srgb.blueComponent + (1 - srgb.blueComponent) * amount)
    }

    /// Keeps pastel artwork accents readable on light glass.
    func deepen(_ amount: CGFloat = 0.42) -> Color {
        guard let srgb = NSColor(self).usingColorSpace(.sRGB) else { return self }
        let f = 1 - amount
        return Color(red: srgb.redComponent * f, green: srgb.greenComponent * f, blue: srgb.blueComponent * f)
    }
}

extension View {
    func quietSpotlight(radius: CGFloat = QRadius.panel, size: CGFloat = 240) -> some View {
        modifier(QuietSpotlight(radius: radius, size: size))
    }

    /// Subtle cross-fade when track metadata swaps, respecting Reduce Motion.
    func qSwap<ID: Hashable>(id: ID) -> some View {
        modifier(QuietSwapModifier(id: id))
    }
}

private struct QuietSwapModifier<ID: Hashable>: ViewModifier {
    let id: ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .id(id)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: id)
    }
}

// MARK: - Artwork & Progress

/// Size-aware rounded artwork with delicate rim and shadow (adapted from QuietControls).
struct QuietArtwork: View {
    var image: NSImage?
    var size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let radius = QRadius.artwork(size)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                shape.fill(Color.primary.opacity(0.08))
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.32, weight: .light))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(scheme == .light ? 0.50 : 0.18), lineWidth: 0.6))
        .shadow(color: .black.opacity(size > 200 ? 0.35 : 0.22), radius: size > 200 ? 26 : 8, y: size > 200 ? 18 : 4)
    }
}

/// Capsule progress bar with monospaced elapsed/total timestamps underneath.
struct QuietProgress: View {
    @Binding var value: Double
    var duration: Double
    var accent: Color = .white
    var disabled: Bool = false
    var onEditingChanged: ((Bool) -> Void)?

    var body: some View {
        VStack(spacing: 3) {
            QuietSlider(
                value: $value,
                range: 0...max(1, duration),
                accent: accent,
                onEditingChanged: onEditingChanged
            )
            .disabled(disabled)
            .opacity(disabled ? 0.7 : 1)
            HStack {
                Text(time(value))
                Spacer()
                Text(time(duration))
            }
            .font(QFont.micro)
            .monospacedDigit()
            .foregroundStyle(.secondary.opacity(0.75))
        }
    }
}
