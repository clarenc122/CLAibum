import SwiftUI
import AppKit

/// Headless verification board for MELT CORE 4.0 Panoramic Liquid Glass Dock.
/// Run with `MELT --effects-preview /tmp/melt-shots/melt-core-4-preview.png`.
struct EffectsShowcase: View {
    @State private var demoPlayer: Player = {
        let p = Player()
        let demo = Track(path: "/tmp/demo.wav", title: "Glass Tides", artist: "MELT Studio", album: "Generation II", duration: 214, artwork: nil)
        p.current = demo
        p.progress = 84
        p.duration = 214
        return p
    }()
    @State private var demoSegment = 1
    @State private var demoSwitch = true
    @State private var demoSlider = 0.68

    var body: some View {
        VStack(spacing: 20) {
            // 1. Canonical Wave Brand Mark & Control Lab
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("MELT NEXT · GENERATION II BRAND IDENTITY")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(.white.opacity(0.56))
                    HStack(spacing: 22) {
                        MeltBrandMark(iconSize: 32, showWordmark: true, style: .optical)
                        MeltBrandMark(iconSize: 32, showWordmark: false, style: .primary)
                        MeltBrandMark(iconSize: 28, showWordmark: true, style: .monochrome)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(red: 0.05, green: 0.06, blue: 0.09))
                        .overlay(
                            RadialGradient(colors: [Color(red: 0.34, green: 0.68, blue: 0.98).opacity(0.28), .clear],
                                           center: .topLeading, startRadius: 0, endRadius: 240)
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .environment(\.colorScheme, .dark)

                VStack(alignment: .leading, spacing: 12) {
                    Text("LIQUID GLASS CONTROL PHYSICS")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(.white.opacity(0.56))
                    HStack(spacing: 14) {
                        MeltSegmented(
                            options: [(0, "All"), (1, "Crystal"), (2, "Aura")],
                            selection: $demoSegment,
                            compact: true
                        )
                        MeltLiquidSwitch(isOn: $demoSwitch)
                        MeltGlassButtonGroup(height: 32) {
                            Image(systemName: "dice").font(.system(size: 12, weight: .medium))
                            Image(systemName: "command").font(.system(size: 11, weight: .medium))
                        }
                    }
                    QuietSlider(value: $demoSlider, range: 0...1, accent: Color(red: 0.36, green: 0.68, blue: 0.98))
                        .frame(width: 280, height: 22)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(red: 0.05, green: 0.07, blue: 0.11))
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .environment(\.colorScheme, .dark)
            }

            // 2. STATE 01 (MELT CORE Idle) — High-Contrast Luminous Bars Behind Clear Panoramic Glass
            ZStack(alignment: .bottom) {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.03, green: 0.06, blue: 0.14), Color(red: 0.01, green: 0.02, blue: 0.05)],
                        startPoint: .top, endPoint: .bottom
                    )
                    HStack(spacing: 8) {
                        ForEach(0..<15, id: \.self) { i in
                            let h: CGFloat = [28, 52, 86, 64, 110, 96, 124, 108, 120, 88, 104, 70, 56, 36, 22][i]
                            Capsule()
                                .fill(LinearGradient(colors: [.white, Color(red: 0.62, green: 0.86, blue: 1.0)], startPoint: .top, endPoint: .bottom))
                                .frame(width: 10, height: h)
                                .shadow(color: .cyan.opacity(0.65), radius: 8)
                        }
                    }
                    .offset(y: 16)
                }
                .frame(height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                PanoramicDock(player: demoPlayer, onImmersive: {}, onLyrics: {}, previewState: .idle)
                    .frame(width: 1120, height: 58)
                    .padding(.bottom, 16)
            }
            .environment(\.colorScheme, .dark)

            // 3. STATE 04 (Now Playing Morph) — Warm Album Ambient Field
            ZStack(alignment: .bottom) {
                ZStack {
                    Color(red: 0.07, green: 0.06, blue: 0.08)
                    RadialGradient(colors: [Color(red: 0.92, green: 0.46, blue: 0.28).opacity(0.65), .clear],
                                   center: .init(x: 0.42, y: 0.75), startRadius: 0, endRadius: 300)
                    RadialGradient(colors: [Color(red: 0.26, green: 0.64, blue: 0.88).opacity(0.55), .clear],
                                   center: .init(x: 0.65, y: 0.70), startRadius: 0, endRadius: 280)
                }
                .frame(height: 146)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                PanoramicDock(player: demoPlayer, onImmersive: {}, onLyrics: {}, previewState: .nowPlaying)
                    .frame(width: 1120, height: 58)
                    .padding(.bottom, 16)
            }
            .environment(\.colorScheme, .dark)

            // 4. Light Mode Brand & Panoramic Dock Optical Clarity
            ZStack(alignment: .bottom) {
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [Color(white: 0.96), Color(white: 0.90)], startPoint: .top, endPoint: .bottom)
                    RadialGradient(colors: [Color(red: 0.36, green: 0.68, blue: 0.96).opacity(0.35), .clear],
                                   center: .center, startRadius: 0, endRadius: 300)
                    MeltBrandMark(iconSize: 24, showWordmark: true, style: .optical)
                        .padding(18)
                }
                .frame(height: 146)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                PanoramicDock(player: demoPlayer, onImmersive: {}, onLyrics: {}, previewState: .seeking)
                    .frame(width: 1120, height: 58)
                    .padding(.bottom, 16)
            }
            .environment(\.colorScheme, .light)
        }
        .padding(28)
        .frame(width: 1240, height: 760)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10))
    }
}

@MainActor enum EffectsPreview {
    static func run(path: String) -> Bool {
        let size = NSSize(width: 1240, height: 760)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let host = NSHostingView(rootView: EffectsShowcase())
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.displayIfNeeded()
        // Let SwiftUI GeometryReader complete its layout pass inside the window
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: URL(fileURLWithPath: path))) != nil
    }
}
