import SwiftUI
import AppKit

/// The original wave reveal, kept — but rebuilt. The old version captured a
/// full-resolution window bitmap, then rebuilt a 220-segment path every frame
/// on top of three blurred layers; that is what stuttered. Now the snapshot is
/// downscaled once, the whole reveal is a single Canvas, and the front is
/// erased with one destination-out fill instead of a stack of masks and blurs.
@MainActor final class SweepController: ObservableObject {
    @Published var snapshot: NSImage?
    @Published var start = Date()
    weak var anchor: NSView?
    private var cleanup: Task<Void, Never>?

    func capture(enabled: Bool) {
        // Navigation must stay instant. The old full-window bitmap snapshot cost
        // one synchronous cacheDisplay pass per button press and made every
        // section switch hitch; the sweep is retired in favour of direct routing.
        cleanup?.cancel()
        snapshot = nil
    }
}

private struct SweepAnchor: NSViewRepresentable {
    let controller: SweepController
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        controller.anchor = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

struct GlassSweep: ViewModifier {
    @ObservedObject var controller: SweepController
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .background(SweepAnchor(controller: controller))
            .overlay {
                if let snapshot = controller.snapshot, !reduce {
                    WaveReveal(image: snapshot, start: controller.start)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Old window drawn over the new one, with a wavy circle being cut out of it.
struct WaveReveal: View {
    let image: NSImage
    let start: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 50.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            let raw = min(1, max(0, elapsed / 0.88))
            let eased = 1 - pow(1 - raw, 3)
            GeometryReader { geo in
                Canvas { context, size in
                    context.draw(Image(nsImage: image), in: CGRect(origin: .zero, size: size))
                    let front = waveFront(in: size, progress: CGFloat(eased))
                    var cut = context
                    cut.blendMode = .destinationOut
                    cut.fill(front, with: .color(.white))
                    guard eased < 0.995 else { return }
                    let rim = Gradient(colors: [
                        Color(red: 0.78, green: 0.74, blue: 1.0).opacity(0.85),
                        Color.white.opacity(0.55),
                        Color(red: 0.55, green: 0.78, blue: 0.95).opacity(0.75)
                    ])
                    context.stroke(front, with: .linearGradient(rim, startPoint: .zero,
                                                                endPoint: CGPoint(x: size.width, y: size.height)),
                                   lineWidth: 1.5)
                    context.stroke(front, with: .color(.white.opacity(0.22)), lineWidth: 4)
                }
            }
        }
    }

    private func waveFront(in size: CGSize, progress: CGFloat) -> Path {
        let origin = CGPoint(x: size.width * 0.5, y: size.height * 0.52)
        let reach = hypot(max(origin.x, size.width - origin.x),
                          max(origin.y, size.height - origin.y)) + 12
        let radius = reach * progress
        let amplitude = min(9, radius * 0.06)
        let steps = 140
        var path = Path()
        for index in 0...steps {
            let angle = CGFloat(index) / CGFloat(steps) * 2 * .pi
            let wobble = sin(angle * 3 + progress * 6) * amplitude
                + sin(angle * 7 + progress * 3.4) * amplitude * 0.3
            let point = CGPoint(x: origin.x + (radius + wobble) * cos(angle),
                                y: origin.y + (radius + wobble) * sin(angle))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
