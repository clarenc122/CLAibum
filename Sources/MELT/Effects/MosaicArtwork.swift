import SwiftUI
import AppKit

/// An image that settles out of a pixel mosaic — Libraries.dev's image loader,
/// used here when a cover first appears. Each tile resolves in its own order,
/// so the artwork dissolves into focus instead of popping in.
struct MosaicReveal: View {
    let image: NSImage
    let cacheKey: String

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date()
    @State private var cgImage: CGImage?
    @State private var appeared = false

    var body: some View {
        let cg = cgImage
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduce)) { timeline in
            let raw = reduce ? 1 : min(1, max(0, timeline.date.timeIntervalSince(start) / 0.55))
            if raw >= 1 || cg == nil {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Canvas { context, size in
                    guard let cg else { return }
                    let columns = 11
                    let rows = 11
                    let cellW = size.width / CGFloat(columns)
                    let cellH = size.height / CGFloat(rows)
                    let pixelsW = CGFloat(cg.width)
                    let pixelsH = CGFloat(cg.height)
                    for row in 0..<rows {
                        for column in 0..<columns {
                            let seed = Double((row * 31 + column * 17) % 97) / 97
                            let local = min(1, max(0, (raw - seed * 0.55) / 0.45))
                            guard local > 0.01 else { continue }
                            let crop = CGRect(x: pixelsW * CGFloat(column) / CGFloat(columns),
                                              y: pixelsH * CGFloat(row) / CGFloat(rows),
                                              width: pixelsW / CGFloat(columns),
                                              height: pixelsH / CGFloat(rows))
                            guard let piece = cg.cropping(to: crop) else { continue }
                            let full = CGRect(x: CGFloat(column) * cellW, y: CGFloat(row) * cellH, width: cellW, height: cellH)
                            let grow = 0.55 + 0.45 * local
                            let rect = CGRect(x: full.midX - full.width * grow / 2, y: full.midY - full.height * grow / 2, width: full.width * grow, height: full.height * grow)
                            context.opacity = local
                            context.draw(Image(decorative: piece, scale: 1), in: rect)
                        }
                    }
                    context.opacity = 1
                }
                .scaleEffect(0.985 + 0.015 * raw)
            }
        }
        .onAppear {
            guard !appeared else { return }
            appeared = true
            start = Date()
            cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
    }
}

/// Keeps the mosaic reveal out of every re-render of the library list: only the
/// first appearance of a cover animates.
@MainActor enum CoverReveal {
    static func shouldAnimate(_ key: String) -> Bool {
        if revealed.contains(key) { return false }
        revealed.insert(key)
        return true
    }
    private static var revealed: Set<String> = []
}
