import SwiftUI
import CoreImage

struct Glass: ViewModifier {
    func body(content: Content) -> some View {
        content.liquidGlass(cornerRadius: 28, padding: 18)
    }
}
extension View { func glass() -> some View { modifier(Glass()) } }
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
struct CoverFlow: View {
    @AppStorage("swipePlayback") private var swipePlayback = false
    @AppStorage("spaceCoverScale") private var spaceScale = 1.0
    @AppStorage("spaceCoverSpacing") private var spaceSpacing = 0.64
    @AppStorage("spaceCoverAngle") private var spaceAngle = 55.0
    @AppStorage("spaceReflection") private var spaceReflection = 0.18
    @AppStorage("spaceInertia") private var spaceInertia = 1.0

    let tracks: [Track]
    let player: Player
    let libraryTracks: [Track]
    var onInspectAlbum: (Track) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var selection = 0
    @State private var drag = 0.0

    var body: some View {
        GeometryReader { geometry in
            let baseSide = min(335.0, min(geometry.size.width * 0.36, geometry.size.height * 0.54))
            let size = baseSide * min(1.25, max(0.80, spaceScale))
            let spacing = max(1, size * min(0.82, max(0.50, spaceSpacing)))
            let visibleRadius: Double = geometry.size.width < 920 ? 2.1 : 3.2

            VStack(spacing: 16) {
                Spacer(minLength: 0)
                ZStack {
                    ForEach(Array(tracks.enumerated()).filter { abs(Double($0.offset - selection) + drag / spacing) <= visibleRadius }, id: \.element.id) { index, track in
                        let distance = Double(index - selection) + drag / spacing
                        CoverItem(
                            track: track,
                            size: size,
                            distance: distance,
                            spacing: spacing,
                            maxAngle: spaceAngle,
                            reflectionOpacity: spaceReflection,
                            reduce: reduce
                        )
                        .onTapGesture(count: 2) {
                            select(index)
                            onInspectAlbum(track)
                        }
                        .onTapGesture(count: 1) {
                            if index == selection {
                                if player.current?.id == track.id { player.toggle() }
                                else {
                                    player.play(track, in: libraryTracks.filter { $0.artist == track.artist && $0.album == track.album && (track.album != "未命名专辑" || $0.id == track.id) })
                                }
                            } else {
                                select(index)
                            }
                        }
                        .accessibilityLabel("\(track.album)，\(track.artist)")
                    }
                }
                .frame(height: size * 1.24)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .background(CoverFlowScrollInput(changed: { delta in
                    drag = bounded(drag + delta, spacing: spacing)
                }, ended: { settle(translation: drag, spacing: spacing) }))
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            drag = bounded(value.translation.width, spacing: spacing)
                        }
                        .onEnded { value in
                            let projected = value.translation.width + (value.predictedEndTranslation.width - value.translation.width) * min(1.5, max(0.6, spaceInertia))
                            settle(translation: projected, spacing: spacing)
                        }
                )

                if tracks.indices.contains(selection) {
                    let track = tracks[selection]
                    let tint = Palette.color(track).refined(0.28)
                    let isPlayingThis = player.current?.id == track.id && player.playing
                    VStack(spacing: 10) {
                        VStack(spacing: 3) {
                            Text(track.album).font(.system(size: 24, weight: .semibold)).tracking(-0.45).lineLimit(1)
                            Text(track.artist).font(MeltFont.body).foregroundStyle(.secondary).lineLimit(1)
                        }
                        HStack(spacing: 10) {
                            Button {
                                if player.current?.id == track.id { player.toggle() }
                                else {
                                    player.play(track, in: libraryTracks.filter { $0.artist == track.artist && $0.album == track.album && (track.album != "未命名专辑" || $0.id == track.id) })
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: isPlayingThis ? "pause.fill" : "play.fill").font(.system(size: 11, weight: .semibold))
                                    Text(isPlayingThis ? tr("正在播放", "Playing") : tr("播放专辑", "Play Album")).font(MeltFont.control).fixedSize()
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 16).frame(height: 32)
                                .meltGlass(.floating, radius: MeltRadius.capsule, tint: tint, shadow: false)
                            }
                            .buttonStyle(MeltBouncyButtonStyle())

                            Button {
                                onInspectAlbum(track)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "info.circle").font(.system(size: 11, weight: .medium))
                                    Text(tr("详情", "Details")).font(MeltFont.caption)
                                }
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12).frame(height: 32)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                            }
                            .buttonStyle(MeltBouncyButtonStyle())

                            Text("\(tracks.isEmpty ? 0 : selection + 1) / \(tracks.count)")
                                .font(MeltFont.number(11)).foregroundStyle(.tertiary).padding(.leading, 4)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusable().focusEffectDisabled()
            .onKeyPress(.leftArrow) { select(selection - 1); return .handled }
            .onKeyPress(.rightArrow) { select(selection + 1); return .handled }
            .onReceive(NotificationCenter.default.publisher(for: .meltDiscoverRandomAlbum)) { _ in
                guard tracks.count > 1 else { return }
                let target = Int.random(in: 0..<tracks.count)
                withAnimation(reduce ? nil : .spring(response: 0.68, dampingFraction: 0.80)) {
                    selection = target
                    drag = 0
                }
                if tracks.indices.contains(target) {
                    MeltAuraCoordinator.shared.update(forLocal: tracks[target])
                }
            }
            .onChange(of: selection) { _, idx in
                if tracks.indices.contains(idx) {
                    MeltAuraCoordinator.shared.update(forLocal: tracks[idx])
                }
            }
            .onChange(of: player.current?.id) { _, _ in
                if let current = player.current, let index = tracks.firstIndex(where: { $0.album == current.album && $0.artist == current.artist }) {
                    withAnimation(reduce ? nil : .spring(duration: 0.45)) { selection = index; drag = 0 }
                }
            }
            .onChange(of: tracks.count) { _, _ in selection = min(selection, max(0, tracks.count - 1)); drag = 0 }
            .onAppear {
                if tracks.indices.contains(selection) {
                    MeltAuraCoordinator.shared.update(forLocal: tracks[selection])
                }
            }
        }
    }
    private func bounded(_ translation: Double, spacing: Double) -> Double {
        min(Double(selection) * spacing, max(-Double(max(0, tracks.count - 1 - selection)) * spacing, translation))
    }
    private func settle(translation: Double, spacing: Double) {
        select(selection - Int((bounded(translation, spacing: spacing) / spacing).rounded()))
    }
    func select(_ index: Int) {
        let target = max(0, min(tracks.count - 1, index))
        let changed = selection != target
        withAnimation(reduce ? nil : .spring(duration: 0.45)) { selection = target; drag = 0 }
        if swipePlayback, changed, tracks.indices.contains(target), player.current != nil {
            let track = tracks[target]
            player.play(track, in: libraryTracks)
        }
    }
}

struct CoverItem: View {
    let track: Track
    let size: Double
    let distance: Double
    var spacing: Double = 0
    var maxAngle: Double = 55.0
    var reflectionOpacity: Double = 0.18
    let reduce: Bool
    var body: some View {
        let absDist = abs(distance)
        let focus = max(0, 1 - absDist * 0.42)
        let effectiveSpacing = spacing > 0 ? spacing : (size * 0.65)
        VStack(spacing: 8) {
            Artwork(track: track)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.22 + focus * 0.16), radius: 14 + focus * 14, y: 10 + focus * 8)
            // TSA-152 optical reflection with distance attenuation & progressive mask.
            if reflectionOpacity > 0.01 {
                Artwork(track: track)
                    .frame(width: size, height: size)
                    .scaleEffect(y: -1)
                    .frame(height: size * 0.22, alignment: .top)
                    .clipped()
                    .blur(radius: 6 + absDist * 2.5)
                    .opacity(reflectionOpacity * focus + 0.02)
                    .mask(LinearGradient(stops: [
                        .init(color: .black.opacity(0.85), location: 0),
                        .init(color: .black.opacity(0.22), location: 0.55),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom))
            }
        }
        // TSA-085 atmospheric perspective: distant covers recede in saturation & clarity.
        .saturation(0.76 + focus * 0.24)
        .scaleEffect(max(0.6, 1 - absDist * 0.16))
        .rotation3DEffect(.degrees(reduce ? 0 : max(-maxAngle, min(maxAngle, -distance * maxAngle))), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
        .offset(x: distance * effectiveSpacing)
        .zIndex(10 - absDist)
        .opacity(absDist > 2.5 ? 0.3 : (0.72 + focus * 0.28))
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
