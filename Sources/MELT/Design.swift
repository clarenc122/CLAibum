import SwiftUI
import CoreImage

struct Artwork: View {
    let track: Track?
    private func shape(_ width: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: max(11, min(22, width * 0.065)), style: .continuous)
    }
    @State private var revealMosaic = false
    var body: some View {
        GeometryReader { geometry in
            Group {
                if let data = track?.artwork, let image = NSImage(data: data) {
                    if revealMosaic {
                        MosaicReveal(image: image, cacheKey: track?.id ?? "")
                    } else {
                        Image(nsImage: image).resizable().scaledToFill()
                    }
                } else {
                    ZStack {
                        LinearGradient(colors: [.indigo.opacity(0.65), .teal.opacity(0.35), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: "opticaldisc").font(.system(size: min(60, geometry.size.width * 0.4), weight: .ultraLight)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(shape(geometry.size.width))
            .overlay(shape(geometry.size.width).strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
            .shadow(color: .black.opacity(geometry.size.width > 120 ? 0.30 : 0.18),
                    radius: geometry.size.width > 120 ? 22 : 7,
                    y: geometry.size.width > 120 ? 14 : 3)
        }.aspectRatio(1, contentMode: .fit)
            .onAppear {
                guard let id = track?.id else { return }
                revealMosaic = CoverReveal.shouldAnimate(id)
            }
    }
}

@MainActor enum Palette {
    static let context = CIContext()
    static var cache: [String: Color] = [:]
    static func color(_ track: Track?) -> Color {
        guard let track else { return .indigo }
        if let color = cache[track.id] { return color }
        guard let data = track.artwork, let input = CIImage(data: data), let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: input, kCIInputExtentKey: CIVector(cgRect: input.extent)]), let output = filter.outputImage else { return .indigo }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        let color = Color(red: Double(pixel[0])/255, green: Double(pixel[1])/255, blue: Double(pixel[2])/255)
        if cache.count > 100 { cache.removeAll() }; cache[track.id] = color
        return color
    }
}

struct Ripple: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var point = CGPoint.zero
    @State private var expanded = false
    @State private var active = false
    func body(content: Content) -> some View {
        content.overlay {
            if active && !reduce {
                Circle().stroke(.white.opacity(expanded ? 0 : 0.5), lineWidth: expanded ? 1 : 3)
                    .frame(width: expanded ? 650 : 1, height: expanded ? 650 : 1).position(point).allowsHitTesting(false)
            }
        }.clipped().simultaneousGesture(SpatialTapGesture().onEnded { event in
            point = event.location; expanded = false; active = true
            withAnimation(.easeOut(duration: 0.9)) { expanded = true }
        })
    }
}

/// A restrained typographic sleeve for an idle player; no synthetic artwork.
struct IdleMark: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.16, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.14)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                MeltBrandMark(iconSize: max(18, geometry.size.width * 0.56), showWordmark: false)
            }
        }.aspectRatio(1, contentMode: .fit).accessibilityLabel("CRYSTAL")
    }
}
