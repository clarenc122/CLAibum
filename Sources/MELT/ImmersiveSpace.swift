import SwiftUI
import AppKit
import ImageIO

// MARK: - Immersive Layouts

enum MeltImmersiveLayout: String, CaseIterable, Identifiable {
    case particleLyrics, artwork, atmosphere

    var id: String { rawValue }

    var title: String {
        switch self {
        case .particleLyrics: return tr("粒子歌词", "Particles & Lyrics")
        case .artwork: return tr("封面", "Artwork")
        case .atmosphere: return tr("氛围", "Atmosphere")
        }
    }

    var detail: String {
        switch self {
        case .particleLyrics: return tr("粒子组成的动态专辑封面、同步滚动歌词与波纹下沉进度条", "Album composed of living particles, synced lyrics & sinking ripple progress")
        case .artwork: return tr("大封面、倒影与柔和光场", "Large cover, reflection and soft light")
        case .atmosphere: return tr("封面化作背景光，只留文字与控制", "The cover becomes background light")
        }
    }
}

// MARK: - Synchronized Lyrics Engine (Local .lrc + LRCLIB + Live Web DOM)

struct MeltLyricLine: Identifiable, Equatable {
    let id: Int
    let time: Double?
    let text: String
}

@MainActor
final class MeltLyricsStore: ObservableObject {
    static let shared = MeltLyricsStore()
    @Published private(set) var lines: [MeltLyricLine] = []
    @Published private(set) var loading: Bool = false
    private var cache: [String: [MeltLyricLine]] = [:]
    private var activeKey: String = ""

    func load(songID: String, title: String, artist: String, album: String, localPath: String?, duration: Double) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else {
            lines = []
            return
        }
        let key = "\(songID)|\(cleanTitle)|\(artist)"
        guard key != activeKey else { return }
        activeKey = key

        if let cached = cache[key] {
            lines = cached
            loading = false
            return
        }

        // 1. Check local .lrc sidecar file if playing a local file
        if let localPath {
            let lrcURL = URL(fileURLWithPath: localPath).deletingPathExtension().appendingPathExtension("lrc")
            if let raw = try? String(contentsOf: lrcURL, encoding: .utf8) {
                let parsed = Self.parseLRC(raw)
                if !parsed.isEmpty {
                    cache[key] = parsed
                    lines = parsed
                    loading = false
                    return
                }
            }
        }

        // 2. Fetch synced LRC from LRCLIB asynchronously
        lines = []
        loading = true
        Task {
            let fetched = await Self.fetchLRCLIB(title: cleanTitle, artist: artist, album: album, duration: duration)
            guard self.activeKey == key else { return }
            self.loading = false
            if !fetched.isEmpty {
                self.cache[key] = fetched
                self.lines = fetched
            }
        }
    }

    func activeIndex(at progress: Double, duration: Double, domLyrics: [String], domIndex: Int) -> (lines: [MeltLyricLine], index: Int) {
        if !lines.isEmpty {
            if lines.first?.time != nil {
                var idx = 0
                for (i, line) in lines.enumerated() {
                    if let t = line.time, t <= progress + 0.28 {
                        idx = i
                    }
                }
                return (lines, idx)
            } else {
                let ratio = duration > 1 ? min(0.999, max(0, progress / duration)) : 0
                return (lines, Int(Double(lines.count) * ratio))
            }
        }
        if !domLyrics.isEmpty {
            let mapped = domLyrics.enumerated().map { MeltLyricLine(id: $0.offset, time: nil, text: $0.element) }
            let idx: Int
            if domIndex >= 0 && domIndex < mapped.count {
                idx = domIndex
            } else {
                let ratio = duration > 1 ? min(0.999, max(0, progress / duration)) : 0
                idx = Int(Double(mapped.count) * ratio)
            }
            return (mapped, idx)
        }
        return ([], -1)
    }

    nonisolated static func parseLRC(_ raw: String) -> [MeltLyricLine] {
        var temp: [(Double, String)] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        for rawLine in raw.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { continue }
            let lastEnd = matches.last!.range.location + matches.last!.range.length
            let lyricText = ns.substring(from: lastEnd).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lyricText.isEmpty else { continue }

            for m in matches {
                let mins = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let secs = Double(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let fStr = ns.substring(with: m.range(at: 3))
                    let divisor = pow(10.0, Double(fStr.count))
                    frac = (Double(fStr) ?? 0) / divisor
                }
                temp.append((mins * 60 + secs + frac, lyricText))
            }
        }
        temp.sort { $0.0 < $1.0 }
        return temp.enumerated().map { MeltLyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    private struct LRCLIBItem: Decodable {
        let syncedLyrics: String?
        let plainLyrics: String?
    }

    private nonisolated static func fetchLRCLIB(title: String, artist: String, album: String, duration: Double) async -> [MeltLyricLine] {
        var comps = URLComponents(string: "https://lrclib.net/api/search")
        let query = artist.isEmpty || artist == "CRYSTAL" ? title : "\(title) \(artist)"
        comps?.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps?.url else { return [] }

        var req = URLRequest(url: url)
        req.timeoutInterval = 5.5
        req.setValue("MELT/2.0 (macOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let items = try JSONDecoder().decode([LRCLIBItem].self, from: data)
            if let synced = items.compactMap(\.syncedLyrics).first(where: { !$0.isEmpty }) {
                let parsed = parseLRC(synced)
                if !parsed.isEmpty { return parsed }
            }
            if let plain = items.compactMap(\.plainLyrics).first(where: { !$0.isEmpty }) {
                let rawLines = plain.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                return rawLines.enumerated().map { MeltLyricLine(id: $0.offset, time: nil, text: $0.element) }
            }
        } catch {
            return []
        }
        return []
    }
}

// MARK: - Particle-Composed Album Cover Renderer

struct ParticleAlbumSample: Equatable {
    struct Cell: Equatable {
        let gx: Double   // 0...1
        let gy: Double   // 0...1
        let r: Double
        let g: Double
        let b: Double
        let luma: Double
        let seed: Double
    }
    let key: String
    let grid: Int
    let cells: [Cell]

    static func extract(from image: NSImage?, key: String, grid: Int = 96) -> ParticleAlbumSample {
        guard let image,
              let tiff = image.tiffRepresentation,
              let src = CGImageSourceCreateWithData(tiff as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return fallback(key: key, grid: grid)
        }
        var pixels = [UInt8](repeating: 0, count: grid * grid * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: &pixels, width: grid, height: grid, bitsPerComponent: 8,
                bytesPerRow: grid * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return fallback(key: key, grid: grid)
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: grid, height: grid))

        var result: [Cell] = []
        result.reserveCapacity(grid * grid)
        for y in 0..<grid {
            for x in 0..<grid {
                let u = (Double(x) + 0.5) / Double(grid)
                let v = (Double(y) + 0.5) / Double(grid)
                // Squircle corner clip so the particle cloud forms a rounded album
                let dx = abs(u - 0.5) * 2
                let dy = abs(v - 0.5) * 2
                if pow(dx, 4.4) + pow(dy, 4.4) > 1.03 { continue }

                let idx = (y * grid + x) * 4
                let r = Double(pixels[idx]) / 255.0
                let g = Double(pixels[idx + 1]) / 255.0
                let b = Double(pixels[idx + 2]) / 255.0
                let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                let seed = Double((x &* 73856093 ^ y &* 19349663) & 0xFFFF) / 65535.0
                result.append(Cell(gx: u, gy: v, r: r, g: g, b: b, luma: luma, seed: seed))
            }
        }
        return ParticleAlbumSample(key: key, grid: grid, cells: result)
    }

    static func fallback(key: String, grid: Int = 96) -> ParticleAlbumSample {
        var result: [Cell] = []
        for y in 0..<grid {
            for x in 0..<grid {
                let u = (Double(x) + 0.5) / Double(grid)
                let v = (Double(y) + 0.5) / Double(grid)
                let dx = abs(u - 0.5) * 2, dy = abs(v - 0.5) * 2
                if pow(dx, 4.4) + pow(dy, 4.4) > 1.03 { continue }
                let angle = atan2(v - 0.5, u - 0.5)
                let dist = hypot(u - 0.5, v - 0.5)
                let r = 0.36 + 0.32 * cos(angle + dist * 5)
                let g = 0.48 + 0.28 * sin(angle * 1.5 - dist * 4)
                let b = 0.85 - 0.20 * dist
                let seed = Double((x &* 73856093 ^ y &* 19349663) & 0xFFFF) / 65535.0
                result.append(Cell(gx: u, gy: v, r: r, g: g, b: b, luma: 0.6, seed: seed))
            }
        }
        return ParticleAlbumSample(key: key, grid: grid, cells: result)
    }
}

struct ParticleAlbumView: View {
    let sample: ParticleAlbumSample
    let playing: Bool
    let swapTrigger: String

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hoverPoint: CGPoint?
    @State private var sim = MeltParticleSim(unitHomes: [])
    @State private var lastTick: Double = 0
    @State private var builtKey = ""

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 45.0, paused: reduce)) { ctx in
            let now = ctx.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                rebuildIfNeeded()
                let side = min(size.width, size.height) * 0.86
                let ox = (size.width - side) * 0.5
                let oy = (size.height - side) * 0.5
                let dt = lastTick == 0 ? 1.0 / 45.0 : now - lastTick
                lastTick = now
                sim.step(dt: dt, t: now, sizeX: side, sizeY: side, originX: ox, originY: oy,
                         pointer: hoverPoint, reach: 74, push: 150,
                         driftAmp: playing ? 1.5 : 0.5,
                         stiffness: 30, damping: 9.5)
                draw(&gc, size: size, side: side, ox: ox, oy: oy)
            }
        }
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let pt): hoverPoint = pt
            case .ended: hoverPoint = nil
            }
        }
        .onChange(of: swapTrigger) { _, _ in
            sim.radialImpulse(strength: 120)
        }
        .onAppear { rebuildIfNeeded() }
    }

    private func rebuildIfNeeded() {
        guard builtKey != sample.key || sim.count != sample.cells.count else { return }
        builtKey = sample.key
        sim = MeltParticleSim(unitHomes: sample.cells.map { ($0.gx, $0.gy) })
        lastTick = 0
    }

    private func draw(_ gc: inout GraphicsContext, size: CGSize, side: Double, ox: Double, oy: Double) {
        let pitch = side / Double(sample.grid)
        for (i, c) in sample.cells.enumerated() {
            let o = sim.offset(i)
            let x = ox + c.gx * side + o.0
            let y = oy + c.gy * side + o.1
            // Near-touching discs so the album reads as a clear image, not dots.
            let radius = pitch * (0.52 + c.luma * 0.10)
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            let color = Color(red: c.r, green: c.g, blue: c.b)
            gc.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.96)))
            if c.luma > 0.80 && c.seed > 0.72 {
                let halo = rect.insetBy(dx: -radius * 1.1, dy: -radius * 1.1)
                gc.fill(Path(ellipseIn: halo), with: .color(color.opacity(0.12)))
            }
        }
    }
}

// MARK: - Sinking & Vibrating Wave-Stripe Ripple Progress Bar

struct SinkingWaveProgressBar: View {
    @Binding var value: Double
    let duration: Double
    let accent: Color
    let isPlaying: Bool
    let sunken: Bool
    let onEditingChanged: (Bool) -> Void
    let onHoverWake: () -> Void

    @AppStorage("waveRippleIntensity") private var rippleIntensity = 0.80
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dragging = false
    @State private var hovering = false
    @State private var lastHapticBucket: Int = -1

    private var fraction: Double {
        guard duration > 0 else { return 0 }
        return max(0, min(1, value / duration))
    }

    private var activeBar: Bool { dragging || hovering || !sunken }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = geo.size.height
                let cy = h * 0.5
                let thumbX = w * fraction

                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduce || (!isPlaying && !dragging && !hovering))) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        Canvas { gc, size in
                            drawWaveBar(&gc, size: size, t: t, thumbX: thumbX)
                        }
                    }

                    // Glowing liquid droplet thumb (shrinks softly when sunken)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [.white, accent.opacity(0.92)],
                                center: .center, startRadius: 0, endRadius: dragging ? 11 : 8
                            )
                        )
                        .frame(width: dragging ? 20 : (activeBar ? 14 : 7),
                               height: dragging ? 20 : (activeBar ? 14 : 7))
                        .shadow(color: accent.opacity(dragging ? 0.85 : 0.45), radius: dragging ? 14 : 7)
                        .position(x: thumbX, y: cy)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            onHoverWake()
                            if !dragging {
                                dragging = true
                                onEditingChanged(true)
                                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                            }
                            let raw = max(0, min(1, Double(g.location.x / w)))
                            value = raw * duration
                            let bucket = Int(raw * 50)
                            if bucket != lastHapticBucket {
                                lastHapticBucket = bucket
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            }
                        }
                        .onEnded { _ in
                            dragging = false
                            lastHapticBucket = -1
                            onEditingChanged(false)
                        }
                )
            }
            .frame(height: 36)

            if activeBar {
                HStack {
                    Text(time(value))
                    Spacer()
                    Text(time(duration))
                }
                .font(MeltFont.number(11))
                .foregroundStyle(.white.opacity(0.68))
                .padding(.horizontal, 4)
                .transition(.opacity)
            }
        }
        .offset(y: sunken && !dragging && !hovering ? 18 : 0)
        .scaleEffect(y: sunken && !dragging && !hovering ? 0.88 : 1.0)
        .opacity(sunken && !dragging && !hovering ? 0.58 : 1.0)
        .onHover { inside in
            hovering = inside
            if inside { onHoverWake() }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.62), value: sunken)
        .animation(.spring(response: 0.30, dampingFraction: 0.58), value: dragging)
        .animation(.spring(response: 0.32, dampingFraction: 0.66), value: hovering)
    }

    private func drawWaveBar(_ gc: inout GraphicsContext, size: CGSize, t: Double, thumbX: CGFloat) {
        let cy = size.height * 0.5
        let barH: CGFloat = dragging ? 9 : (activeBar ? 6 : 3)
        let r = barH * 0.5
        let strength = max(0.1, rippleIntensity)

        // Base track
        let trackRect = CGRect(x: 0, y: cy - r, width: size.width, height: barH)
        gc.fill(Path(roundedRect: trackRect, cornerRadius: r), with: .color(.white.opacity(activeBar ? 0.16 : 0.10)))

        // Vibrating harmonic wave centerline + ripple stripes along filled section
        let energy: CGFloat = dragging ? (7.5 * strength) : (hovering ? (3.6 * strength) : (isPlaying ? (1.8 * strength) : 0))
        if thumbX > 2 {
            var wavePath = Path()
            let steps = max(24, Int(thumbX / 4))
            for i in 0...steps {
                let u = CGFloat(i) / CGFloat(steps)
                let x = u * thumbX
                // Stronger vibration near the thumb, tapering smoothly toward ends
                let distToThumb = abs(thumbX - x)
                let envelope = exp(-distToThumb / (dragging ? 150 : 95)) * sin(u * .pi)
                let vib = sin(Double(x) * 0.11 - t * (dragging ? 22 : 9)) * Double(energy * envelope)
                    + cos(Double(x) * 0.23 + t * 15) * Double(energy * 0.4 * envelope)
                let y = cy + CGFloat(vib)
                if i == 0 { wavePath.move(to: CGPoint(x: x, y: y)) }
                else { wavePath.addLine(to: CGPoint(x: x, y: y)) }
            }
            gc.stroke(wavePath, with: .linearGradient(
                Gradient(colors: [accent.opacity(0.65), accent, .white]),
                startPoint: CGPoint(x: 0, y: cy),
                endPoint: CGPoint(x: thumbX, y: cy)
            ), style: StrokeStyle(lineWidth: barH, lineCap: .round, lineJoin: .round))

            // Vibrating diagonal ripple stripes (震动波纹条纹) when playing or dragging
            if energy > 0.4 {
                let stripeSpacing: CGFloat = 14
                let shift = CGFloat((t * (dragging ? 90 : 38)).truncatingRemainder(dividingBy: Double(stripeSpacing)))
                var stripes = Path()
                var sx = -stripeSpacing + shift
                while sx < thumbX {
                    if sx > 2 {
                        let localEnv = exp(-abs(thumbX - sx) / 140)
                        let hSpan = barH * (0.8 + localEnv * (dragging ? 1.8 : 0.7))
                        stripes.move(to: CGPoint(x: sx - 3, y: cy - hSpan))
                        stripes.addLine(to: CGPoint(x: sx + 3, y: cy + hSpan))
                    }
                    sx += stripeSpacing
                }
                gc.stroke(stripes, with: .color(.white.opacity(dragging ? 0.55 : 0.26)), lineWidth: 1.2)
            }
        }

        // Expanding concentric shockwave ripples around thumb while dragging or playing
        if dragging || (hovering && isPlaying) {
            for k in 0..<3 {
                let phase = ((t * (dragging ? 2.4 : 1.2)) + Double(k) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let rx = CGFloat(8 + phase * (dragging ? 44 : 24))
                let ry = CGFloat(6 + phase * (dragging ? 18 : 10))
                let alpha = (1 - phase) * (dragging ? 0.52 : 0.25)
                let rect = CGRect(x: thumbX - rx, y: cy - ry, width: rx * 2, height: ry * 2)
                gc.stroke(Path(ellipseIn: rect), with: .color(accent.opacity(alpha)), lineWidth: 1.2)
            }
        }
    }
}

// MARK: - Fullscreen Immersive Space

struct ImmersiveSpace: View {
    let player: Player
    var onExit: () -> Void

    @ObservedObject private var online = OnlinePlayback.shared
    @StateObject private var lyricsStore = MeltLyricsStore.shared
    @ObservedObject private var wallStore = MeltWallpaperStore.shared

    @AppStorage("immersiveLayout") private var layoutRaw = MeltImmersiveLayout.particleLyrics.rawValue
    @AppStorage("immersiveAutoHide") private var autoHide = true
    @AppStorage("customWallpaperPath") private var wallpaperPath = ""
    @AppStorage("customWallpaperOpacity") private var wallpaperOpacity = 0.55
    @AppStorage("customWallpaperBlur") private var wallpaperBlur = 8.0

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var controlsVisible = true
    @State private var progressSunken = false
    @State private var wakeToken = 0
    @State private var sinkToken = 0
    @State private var scrubbing = false
    @State private var scrub = 0.0
    @State private var particleSample: ParticleAlbumSample = .fallback(key: "init")
    @FocusState private var focused: Bool

    private var layout: MeltImmersiveLayout { MeltImmersiveLayout(rawValue: layoutRaw) ?? .particleLyrics }
    private var isOnline: Bool { online.active && online.current != nil }
    private var ambient: AlbumAmbientColors { AlbumAmbientStore.shared.colors(for: player.current) }
    private var tint: Color { ambient.primary }
    private var playing: Bool { isOnline ? online.playing : player.playing }
    private var duration: Double { max(1, isOnline ? online.duration : player.duration) }
    private var progress: Double { scrubbing ? scrub : min(isOnline ? online.progress : player.progress, duration) }
    private var title: String { isOnline ? (online.current?.title ?? "") : (player.current?.title ?? tr("尚未播放", "Nothing playing")) }
    private var subtitle: String { isOnline ? (online.current?.artist ?? "") : (player.current?.artist ?? "CRYSTAL") }
    private var albumTitle: String { isOnline ? (online.current?.album ?? "") : (player.current?.album ?? "") }
    private var activeSongKey: String { isOnline ? (online.current?.id ?? "online-none") : (player.current?.id ?? "local-none") }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Deep dark immersive cosmos base + custom wallpaper + glowing nebula particles
                Color(red: 0.04, green: 0.04, blue: 0.07)

                if let wall = wallStore.resolve(path: wallpaperPath) {
                    Image(nsImage: wall)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: max(12, wallpaperBlur))
                        .opacity(wallpaperOpacity * 0.65)
                }

                MeltAmbientBackdrop(colors: ambient, scheme: .dark, drifting: playing,
                                    boost: 1.75, minStrength: 0.30)
                ImmersiveStarfield(colors: ambient, playing: playing)
                MeltPointerLight(tint: tint)

                stage
                    .frame(width: geo.size.width, height: geo.size.height)

                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    bottomZone
                }
                .padding(.horizontal, MeltSpace.xl)
                .padding(.vertical, MeltSpace.l)
            }
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if case .active = phase { wake() }
        }
        .onTapGesture { wake() }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onExitCommand { onExit() }
        .onKeyPress(.space) { toggle(); wake(); return .handled }
        .onKeyPress(.leftArrow) { skipTrack(-1); wake(); return .handled }
        .onKeyPress(.rightArrow) { skipTrack(1); wake(); return .handled }
        .onAppear {
            if MeltImmersiveLayout(rawValue: layoutRaw) == nil { layoutRaw = MeltImmersiveLayout.particleLyrics.rawValue }
            focused = true
            wake()
            scheduleProgressSink()
            refreshTrackAssets()
        }
        .onChange(of: activeSongKey) { _, _ in
            refreshTrackAssets()
        }
        .onChange(of: online.artwork[online.current?.id ?? ""]) { _, _ in
            refreshTrackAssets()
        }
        .onDisappear {
            wakeToken += 1
            sinkToken += 1
        }
        .animation(reduce ? nil : MeltMotion.immersive, value: layoutRaw)
        .transition(.opacity)
    }

    // MARK: - Stage Variants

    @ViewBuilder private var stage: some View {
        switch layout {
        case .particleLyrics: particleLyricsStage
        case .artwork: artworkStage
        case .atmosphere: atmosphereStage
        }
    }

    private var particleLyricsStage: some View {
        GeometryReader { geo in
            let albumSide = min(400.0, min(geo.size.width * 0.38, geo.size.height * 0.58))
            HStack(spacing: min(56, geo.size.width * 0.045)) {
                // Left: Album composed of living RGB particles + Track Title & Manual Switch
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [tint.opacity(0.32), .clear],
                                                 center: .center, startRadius: 0, endRadius: albumSide * 0.62))
                            .frame(width: albumSide * 1.18, height: albumSide * 1.18)
                        ParticleAlbumView(
                            sample: particleSample,
                            playing: playing,
                            swapTrigger: activeSongKey
                        )
                        .frame(width: albumSide, height: albumSide)
                    }

                    VStack(spacing: 5) {
                        Text(title)
                            .font(.system(size: 24, weight: .bold))
                            .tracking(-0.4)
                            .foregroundStyle(.white.opacity(0.96))
                            .lineLimit(1)
                            .id(title)
                            .transition(.opacity)
                        Text([subtitle, albumTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(MeltFont.body)
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: albumSide)
                }
                .frame(maxWidth: geo.size.width * 0.44)

                // Right: Synchronized Scrolling Cinematic Lyrics
                lyricsColumn
                    .frame(maxWidth: .infinity, maxHeight: geo.size.height * 0.66)
            }
            .padding(.horizontal, max(36, geo.size.width * 0.06))
            .padding(.top, 56)
            .padding(.bottom, 128)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func centerActiveLine(_ proxy: ScrollViewProxy, lines: [MeltLyricLine], index: Int, animated: Bool) {
        guard index >= 0, index < lines.count else { return }
        let target = lines[index].id
        Task { @MainActor in
            // Wait one layout pass so the LazyVStack has measured the active row before centering.
            try? await Task.sleep(nanoseconds: 120_000_000)
            if animated {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                    proxy.scrollTo(target, anchor: .center)
                }
            } else {
                proxy.scrollTo(target, anchor: .center)
            }
        }
    }

    private var lyricsColumn: some View {
        let resolved = lyricsStore.activeIndex(
            at: progress,
            duration: duration,
            domLyrics: isOnline ? online.domLyrics : [],
            domIndex: isOnline ? online.domLyricIndex : -1
        )
        return Group {
            if !resolved.lines.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            Spacer().frame(height: 90)
                            ForEach(Array(resolved.lines.enumerated()), id: \.element.id) { idx, line in
                                let active = idx == resolved.index
                                let dist = abs(idx - resolved.index)
                                Button {
                                    if let t = line.time {
                                        seekDirect(t)
                                    }
                                } label: {
                                    Text(line.text)
                                        .font(.system(size: active ? 26 : 19, weight: active ? .bold : .semibold))
                                        .tracking(-0.3)
                                        .foregroundStyle(.white.opacity(active ? 0.98 : max(0.22, 0.56 - Double(dist) * 0.08)))
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .scaleEffect(active ? 1.03 : 0.97, anchor: .leading)
                                        .blur(radius: reduce || active ? 0 : min(4.2, Double(dist) * 0.75))
                                        .padding(.vertical, 3)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(line.id)
                                .animation(.spring(response: 0.44, dampingFraction: 0.80), value: resolved.index)
                            }
                            Spacer().frame(height: 140)
                        }
                        .padding(.horizontal, 12)
                    }
                    .scrollIndicators(.never)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.14),
                                .init(color: .black, location: 0.84),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onChange(of: resolved.index) { _, newIdx in
                        guard newIdx >= 0, newIdx < resolved.lines.count else { return }
                        let targetID = resolved.lines[newIdx].id
                        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                            proxy.scrollTo(targetID, anchor: .center)
                        }
                    }
                    .onAppear {
                        centerActiveLine(proxy, lines: resolved.lines, index: resolved.index, animated: false)
                    }
                    .onChange(of: resolved.lines.count) { _, _ in
                        centerActiveLine(proxy, lines: resolved.lines, index: resolved.index, animated: false)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Spacer()
                    if lyricsStore.loading {
                        Text(tr("正在同步歌词…", "Syncing lyrics…"))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    } else {
                        Text(title)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                        Text(tr("纯音乐或暂无匹配歌词 · 尽享粒子声场", "Instrumental or no synced lyrics · Enjoy the particle field"))
                            .font(MeltFont.body)
                            .foregroundStyle(.white.opacity(0.46))
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
            }
        }
    }

    private var artworkStage: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.38, geo.size.height * 0.52)
            VStack(spacing: MeltSpace.l) {
                Spacer(minLength: 0)
                cover
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: MeltRadius.stage, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: MeltRadius.stage, style: .continuous)
                        .strokeBorder(.white.opacity(0.24), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.45), radius: 40, y: 24)
                reflection(side: side)
                VStack(spacing: MeltSpace.xs) {
                    Text(title).font(MeltFont.pageTitle).foregroundStyle(.white.opacity(0.95)).lineLimit(1)
                    Text(subtitle).font(MeltFont.body).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 44)
        .padding(.bottom, 130)
    }

    private func reflection(side: CGFloat) -> some View {
        cover
            .frame(width: side, height: side)
            .rotation3DEffect(.degrees(180), axis: (x: 1, y: 0, z: 0), perspective: 0)
            .frame(width: side, height: side * 0.18, alignment: .top)
            .clipped()
            .blur(radius: 12)
            .opacity(0.22)
            .mask(LinearGradient(stops: [.init(color: .black.opacity(0.85), location: 0),
                                         .init(color: .black.opacity(0.25), location: 0.55),
                                         .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
    }

    private var atmosphereStage: some View {
        GeometryReader { geo in
            ZStack {
                cover
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: 110)
                    .opacity(0.36)
                    .clipped()
                VStack(spacing: MeltSpace.s) {
                    Spacer()
                    Text(title)
                        .font(.system(size: 46, weight: .semibold))
                        .tracking(-1.2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(2)
                    Text(subtitle).font(MeltFont.body).foregroundStyle(.white.opacity(0.65))
                    Spacer()
                }
                .padding(.horizontal, 80)
                .padding(.bottom, 50)
            }
        }
    }

    @ViewBuilder private var cover: some View {
        if isOnline, let song = online.current {
            RemoteArtwork(url: online.artwork[song.id], maxPixel: 1400) {
                RoundedRectangle(cornerRadius: MeltRadius.card, style: .continuous).fill(.white.opacity(0.08))
            }
            .aspectRatio(1, contentMode: .fill)
        } else {
            Artwork(track: player.current)
        }
    }

    // MARK: - Top Bar & Bottom Sinking Ripple Dock

    private var topBar: some View {
        HStack(spacing: MeltSpace.s) {
            MeltBrandMark(iconSize: 22, showWordmark: true)
            Text("·  " + tr("沉浸展厅", "Immersive Stage"))
                .font(MeltFont.caption)
                .foregroundStyle(.white.opacity(0.55))

            Spacer()

            MeltSegmented(
                options: MeltImmersiveLayout.allCases.map { ($0.rawValue, $0.title) },
                selection: Binding(get: { layoutRaw }, set: { value in
                    withAnimation(reduce ? nil : MeltMotion.bouncy) { layoutRaw = value }
                }),
                compact: true
            )
            .focusEffectDisabled()

            Button {
                NSApp.keyWindow?.toggleFullScreen(nil)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(tr("全屏", "Fullscreen"))
                        .font(MeltFont.control)
                }
                .foregroundStyle(.white.opacity(0.90))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
            }
            .buttonStyle(MeltBouncyButtonStyle())

            Button(action: onExit) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: 30, height: 30)
                    .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
            }
            .buttonStyle(MeltBouncyButtonStyle())
            .help(tr("退出沉浸展厅（Esc）", "Leave immersive (Esc)"))
            .accessibilityLabel(tr("退出沉浸模式", "Leave immersive"))
        }
        .padding(.top, 18)
        .opacity(controlsVisible ? 1 : 0)
        .animation(reduce ? nil : MeltMotion.menu, value: controlsVisible)
        .allowsHitTesting(controlsVisible)
    }

    private var bottomZone: some View {
        VStack(spacing: 12) {
            // Transport Controls Pill (fades cleanly when idle, wakes on mouse move)
            HStack(spacing: MeltSpace.l) {
                HStack(spacing: MeltSpace.s) {
                    Button { skipTrack(-1) } label: {
                        Image(systemName: "backward.fill").font(.system(size: 14, weight: .semibold))
                    }
                    .buttonStyle(.quietGhost(size: 36))
                    .accessibilityLabel(tr("上一首", "Previous"))

                    QuietPlayButton(isPlaying: playing, accent: tint, size: 46, action: toggle)

                    Button { skipTrack(1) } label: {
                        Image(systemName: "forward.fill").font(.system(size: 14, weight: .semibold))
                    }
                    .buttonStyle(.quietGhost(size: 36))
                    .accessibilityLabel(tr("下一首", "Next"))
                }

                Divider().frame(height: 22).opacity(0.35)

                HStack(spacing: MeltSpace.xs) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                    QuietSlider(
                        value: Binding(get: { isOnline ? online.volume : player.volume },
                                       set: { isOnline ? online.setVolume($0) : (player.volume = $0) }),
                        range: 0...1,
                        accent: tint
                    )
                    .frame(width: 88)
                }
            }
            .padding(.horizontal, MeltSpace.l)
            .frame(height: 58)
            .meltGlass(.premium, radius: MeltRadius.capsule, tint: tint)
            .opacity(controlsVisible ? 1 : 0)
            .offset(y: controlsVisible ? 0 : 12)
            .animation(reduce ? nil : MeltMotion.bouncy, value: controlsVisible)
            .allowsHitTesting(controlsVisible)

            // Sinking & Vibrating Wave-Stripe Ripple Progress Bar (always reachable!)
            SinkingWaveProgressBar(
                value: Binding(get: { progress }, set: seek),
                duration: duration,
                accent: tint,
                isPlaying: playing,
                sunken: progressSunken,
                onEditingChanged: editing,
                onHoverWake: {
                    wake()
                    wakeProgress()
                }
            )
            .frame(maxWidth: 680)
        }
    }

    // MARK: - Actions & Lifecycle

    private func toggle() {
        if isOnline { online.toggle() } else { player.toggle() }
    }

    private func skipTrack(_ delta: Int) {
        if isOnline {
            online.skip(delta, local: player)
        } else {
            if delta < 0 { player.previous() } else { player.next() }
        }
    }

    private func seek(_ value: Double) {
        scrub = value
        guard !scrubbing else { return }
        seekDirect(value)
    }

    private func seekDirect(_ value: Double) {
        if isOnline { online.seek(value) } else { player.seek(value) }
    }

    private func editing(_ isEditing: Bool) {
        if isEditing {
            scrub = min(isOnline ? online.progress : player.progress, duration)
            scrubbing = true
            progressSunken = false
        } else {
            scrubbing = false
            seekDirect(scrub)
            scheduleProgressSink()
        }
        wake()
    }

    private func wakeProgress() {
        if progressSunken {
            progressSunken = false
        }
        scheduleProgressSink()
    }

    private func scheduleProgressSink() {
        sinkToken += 1
        let token = sinkToken
        guard ProcessInfo.processInfo.environment["MELT_NO_AUTOHIDE"] != "1" else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard token == sinkToken, !scrubbing else { return }
            progressSunken = true
        }
    }

    private func wake() {
        if !controlsVisible {
            withAnimation(reduce ? nil : MeltMotion.bouncy) { controlsVisible = true }
        }
        wakeToken += 1
        let token = wakeToken
        guard autoHide, ProcessInfo.processInfo.environment["MELT_NO_AUTOHIDE"] != "1" else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_600_000_000)
            guard token == wakeToken, !scrubbing, !reduceTransparency else { return }
            withAnimation(reduce ? nil : MeltMotion.menu) { controlsVisible = false }
        }
    }

    private func refreshTrackAssets() {
        lyricsStore.load(
            songID: activeSongKey,
            title: title,
            artist: subtitle,
            album: albumTitle,
            localPath: isOnline ? nil : player.current?.path,
            duration: duration
        )

        if isOnline, let song = online.current {
            let artURL = online.artwork[song.id]
            if let cached = ArtworkStore.shared.cached(artURL) {
                particleSample = ParticleAlbumSample.extract(from: cached, key: song.id)
            } else {
                particleSample = ParticleAlbumSample.fallback(key: song.id)
                Task {
                    if let loaded = await ArtworkStore.shared.image(for: artURL, maxPixel: 320) {
                        guard self.online.current?.id == song.id else { return }
                        self.particleSample = ParticleAlbumSample.extract(from: loaded, key: song.id)
                    }
                }
            }
        } else if let track = player.current, let data = track.artwork, let img = NSImage(data: data) {
            particleSample = ParticleAlbumSample.extract(from: img, key: track.id)
        } else {
            particleSample = ParticleAlbumSample.fallback(key: activeSongKey)
        }
    }
}

/// Deep-space luminous particle backdrop dedicated to Immersive Space.
private struct ImmersiveStarfield: View {
    let colors: AlbumAmbientColors
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var visibility = MeltVisibility.shared

    private struct Star { let x, y, z, phase, hue: Double }
    private static let stars: [Star] = (0..<110).map { i in
        let s1 = Double((i &* 1103515245 &+ 12345) & 0xFFFF) / 65535.0
        let s2 = Double((i &* 214013 &+ 2531011) & 0xFFFF) / 65535.0
        let s3 = Double((i &* 48271) & 0xFFFF) / 65535.0
        return Star(x: s1, y: s2, z: 0.25 + s3 * 0.75, phase: s1 * 6.28, hue: s2)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduce || !visibility.visible)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                let palette = [colors.primary, colors.secondary, colors.accent, .white]
                let speed = playing ? 1.0 : 0.3
                gc.blendMode = .plusLighter
                for s in Self.stars {
                    let tt = t * 0.012 * speed * s.z
                    var px = s.x + sin(tt * 4.2 + s.phase) * 0.04 + tt * 0.8
                    var py = s.y - tt * 0.65 + cos(tt * 3.4 + s.phase) * 0.03
                    px -= floor(px); py -= floor(py)
                    let twinkle = 0.45 + 0.55 * sin(t * 1.6 * speed + s.phase * 3)
                    let r = (0.8 + s.z * 2.1)
                    let x = px * size.width, y = py * size.height
                    let c = palette[Int(s.hue * 4) % 4]
                    let alpha = twinkle * 0.48 * s.z
                    gc.fill(Path(ellipseIn: CGRect(x: x - r * 2.4, y: y - r * 2.4, width: r * 4.8, height: r * 4.8)),
                            with: .color(c.opacity(alpha * 0.22)))
                    gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(Color.white.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Notification.Name {
    static let meltToggleImmersive = Notification.Name("melt.immersive.toggle")
}
