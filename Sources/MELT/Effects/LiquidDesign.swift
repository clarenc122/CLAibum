import SwiftUI
import AppKit

// MARK: - Soft liquid glass

/// A calmer glass: layered translucency, a top light, a thin specular rim and
/// one long shadow. No hard 0.5pt outline, no square corners anywhere.
struct LiquidGlass: ViewModifier {
    var cornerRadius: CGFloat = 26
    var tint: Color = .white
    var padding: CGFloat = 18
    var shadow: Bool = true

    @Environment(\.accessibilityReduceTransparency) private var reduce

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                shape
                    .fill(reduce ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(0.92)) : AnyShapeStyle(.ultraThinMaterial))
                    .overlay {
                        shape.fill(LinearGradient(
                            stops: [
                                .init(color: tint.opacity(0.10), location: 0),
                                .init(color: .white.opacity(0.03), location: 0.32),
                                .init(color: .clear, location: 0.62),
                                .init(color: tint.opacity(0.06), location: 1)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(
                    colors: [.white.opacity(0.42), .white.opacity(0.05), .white.opacity(0.18)],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.9)
            }
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.8)
            }
            .overlay(alignment: .top) {
                shape.strokeBorder(LinearGradient(
                    colors: [.white.opacity(0.35), .clear],
                    startPoint: .top, endPoint: .center),
                    lineWidth: 1)
                    .blur(radius: 0.6)
            }
            .shadow(color: .black.opacity(shadow ? 0.32 : 0), radius: 26, y: shadow ? 14 : 0)
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 26, tint: Color = .white, padding: CGFloat = 18, shadow: Bool = true) -> some View {
        modifier(LiquidGlass(cornerRadius: cornerRadius, tint: tint, padding: padding, shadow: shadow))
    }
}

// MARK: - Buttons

/// A squishy capsule button: translucent fill, a light that runs over the top
/// edge, and a spring on press. `prominent` fills with the tint instead.
struct LiquidButtonStyle: ButtonStyle {
    var tint: Color = .white
    var prominent = false
    var horizontal: CGFloat = 18
    var vertical: CGFloat = 9
    var cornerRadius: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        LiquidButtonBody(configuration: configuration, tint: tint, prominent: prominent, horizontal: horizontal, vertical: vertical, cornerRadius: cornerRadius)
    }

    private struct LiquidButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        let prominent: Bool
        let horizontal: CGFloat
        let vertical: CGFloat
        let cornerRadius: CGFloat

        @State private var hovering = false
        @Environment(\.accessibilityReduceTransparency) private var reduce

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            configuration.label
                .padding(.horizontal, horizontal)
                .padding(.vertical, vertical)
                .background {
                    shape
                        .fill(prominent ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(0.92), tint.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(.ultraThinMaterial))
                        .overlay {
                            if !prominent {
                                shape.fill(LinearGradient(colors: [.white.opacity(hovering ? 0.16 : 0.08), .clear, tint.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                        }
                }
                .overlay {
                    shape.strokeBorder(LinearGradient(
                        colors: prominent
                            ? [.white.opacity(0.55), .white.opacity(0.12), .white.opacity(0.4)]
                            : [.white.opacity(0.38), .white.opacity(0.05), .white.opacity(0.16)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 0.8)
                }
                .overlay(alignment: .top) {
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.9).blur(radius: 0.5)
                }
                .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
                .shadow(color: tint.opacity(hovering ? 0.30 : 0.10), radius: hovering ? 14 : 6, y: 3)
                .scaleEffect(configuration.isPressed ? 0.955 : (hovering ? 1.015 : 1))
                .animation(.spring(response: 0.32, dampingFraction: 0.72), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.18), value: hovering)
                .onHover { hovering = $0 }
                .contentShape(shape)
        }
    }
}

/// A round liquid button for transport controls.
struct LiquidIconButtonStyle: ButtonStyle {
    var tint: Color = .white
    var size: CGFloat = 34
    var prominent = false
    var glyph: Color?

    func makeBody(configuration: Configuration) -> some View {
        LiquidIconBody(configuration: configuration, tint: tint, size: size, prominent: prominent, glyph: glyph)
    }

    private struct LiquidIconBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        let size: CGFloat
        let prominent: Bool
        let glyph: Color?

        @State private var hovering = false

        var body: some View {
            ZStack {
                Circle()
                    .fill(prominent ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.58)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(.ultraThinMaterial))
                    .overlay {
                        if !prominent {
                            Circle().fill(LinearGradient(colors: [.white.opacity(hovering ? 0.18 : 0.08), .clear, tint.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(prominent ? 0.6 : 0.35), .white.opacity(0.06), .white.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                configuration.label
                    .foregroundStyle(prominent ? AnyShapeStyle(glyph ?? Color.white) : AnyShapeStyle(.primary.opacity(hovering ? 1 : 0.78)))
            }
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(hovering || prominent ? 0.32 : 0.10), radius: hovering ? 12 : 5, y: 3)
            .scaleEffect(configuration.isPressed ? 0.93 : (hovering ? 1.04 : 1))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.16), value: hovering)
            .onHover { hovering = $0 }
        }
    }
}

// MARK: - Slider

/// Capsule track, liquid fill, glowing round thumb. Replaces the square native
/// slider everywhere.
struct LiquidSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var tint: Color = .white
    var height: CGFloat = 18

    @State private var dragging = false
    @State private var hovering = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    var body: some View {
        GeometryReader { geo in
            let trackHeight: CGFloat = dragging || hovering ? 7 : 5
            let thumb: CGFloat = dragging ? 17 : 14
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.10))
                    .frame(height: trackHeight)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.5).frame(height: trackHeight).frame(maxHeight: .infinity, alignment: .center))
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0.95)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(trackHeight, geo.size.width * fraction), height: trackHeight)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .shadow(color: tint.opacity(0.5), radius: dragging ? 10 : 5)
                Circle()
                    .fill(LinearGradient(colors: [.white, .white.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: thumb, height: thumb)
                    .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .shadow(color: tint.opacity(0.55), radius: dragging ? 12 : 6)
                    .offset(x: (geo.size.width - thumb) * fraction, y: 0)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        dragging = true
                        let span = range.upperBound - range.lowerBound
                        let raw = Double(min(max(0, gesture.location.x / max(1, geo.size.width)), 1))
                        value = range.lowerBound + raw * span
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: height)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: dragging)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }
}

// MARK: - Segmented control

struct LiquidSegment<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var id: Value { value }
}

/// Capsule segmented control with a sliding glass thumb.
struct LiquidSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    var segments: [LiquidSegment<Value>]
    var tint: Color = .white
    @Namespace private var lens

    var body: some View {
        HStack(spacing: 2) {
            ForEach(segments) { segment in
                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { selection = segment.value }
                } label: {
                    Text(segment.label)
                        .font(.system(size: 11, weight: selection == segment.value ? .semibold : .regular))
                        .foregroundStyle(selection == segment.value ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background {
                            if selection == segment.value {
                                Capsule().fill(.ultraThinMaterial)
                                    .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                                    .shadow(color: tint.opacity(0.25), radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "segment", in: lens)
                            }
                        }
                }.buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

// MARK: - Ambient light

/// Very slow, very soft light behind the content. Replaces the rotating RGB
/// beam: two large tinted pools that drift over ~20 seconds.
struct AmbientLight: View {
    var tint: Color
    var secondary: Color
    var intensity: Double = 0.16

    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduce)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(tint.opacity(intensity))
                        .frame(width: geo.size.width * 0.62, height: geo.size.width * 0.62)
                        .blur(radius: 130)
                        .position(x: geo.size.width * 0.62 + sin(t * 0.07) * 60, y: geo.size.height * 0.18 + cos(t * 0.05) * 26)
                    Circle()
                        .fill(secondary.opacity(intensity * 0.8))
                        .frame(width: geo.size.width * 0.5, height: geo.size.width * 0.5)
                        .blur(radius: 140)
                        .position(x: geo.size.width * 0.24 + cos(t * 0.06) * 50, y: geo.size.height * 0.82 + sin(t * 0.045) * 30)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Rim light

/// A quiet breathing rim instead of a rainbow beam: low-saturation tint, one
/// soft outer glow, no travelling colour wheel.
struct SoftRim: ViewModifier {
    var cornerRadius: CGFloat = 26
    var tint: Color = .white
    var active = false
    var lineWidth: CGFloat = 1.0

    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduce)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let breath = active ? 0.72 + 0.28 * sin(t * 0.9) : 0.42
            content.overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(
                        colors: [tint.opacity(0.55 * breath), .white.opacity(0.18 * breath), tint.opacity(0.38 * breath)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: lineWidth)
                    .allowsHitTesting(false)
            }
            .shadow(color: tint.opacity(active ? 0.30 * breath : 0.08), radius: active ? 22 : 10, y: 2)
        }
    }
}

extension View {
    func softRim(cornerRadius: CGFloat = 26, tint: Color = .white, active: Bool = false, lineWidth: CGFloat = 1.0) -> some View {
        modifier(SoftRim(cornerRadius: cornerRadius, tint: tint, active: active, lineWidth: lineWidth))
    }
}

// MARK: - Helpers

extension Color {
    /// Album palette softened for chrome: pastel enough to read as light, never
    /// as an RGB strip.
    func refined(_ amount: Double = 0.35) -> Color {
        let base = NSColor(self).usingColorSpace(.sRGB) ?? .white
        return Color(red: Double(base.redComponent) * (1 - amount) + 0.92 * amount,
                     green: Double(base.greenComponent) * (1 - amount) + 0.94 * amount,
                     blue: Double(base.blueComponent) * (1 - amount) + 1.0 * amount)
    }
}
