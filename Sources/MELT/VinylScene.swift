import AppKit
import SceneKit
import SwiftUI

// MARK: - States

enum VinylPhase: String {
    case discovering
    case albumSelected
    case transitioning
    case sleeveFocused
    case vinylExtracting
    case vinylExtracted
    case playing
    case paused
    case returning

    var isPlaybackStage: Bool {
        switch self {
        case .vinylExtracted, .playing, .paused: return true
        default: return false
        }
    }
}

enum VinylLayout: String, CaseIterable, Identifiable {
    case carousel
    case randomSpatial
    case floatingGallery
    case albumWall
    case immersiveRoom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .carousel: return tr("环形空间", "Carousel Space")
        case .randomSpatial: return tr("星云空间", "Nebula Space")
        case .floatingGallery: return tr("艺术画廊", "Art Gallery")
        case .albumWall: return tr("曲面专辑墙", "Curved Wall")
        case .immersiveRoom: return tr("沉浸环绕", "Immersive Room")
        }
    }

    /// Compact label for the segmented space switcher.
    var shortTitle: String {
        switch self {
        case .carousel: return tr("环形", "Carousel")
        case .randomSpatial: return tr("星云", "Nebula")
        case .floatingGallery: return tr("画廊", "Gallery")
        case .albumWall: return tr("专辑墙", "Wall")
        case .immersiveRoom: return tr("沉浸", "Room")
        }
    }

    var symbol: String {
        switch self {
        case .carousel: return "arrow.triangle.2.circlepath"
        case .randomSpatial: return "sparkles"
        case .floatingGallery: return "photo.on.rectangle.angled"
        case .albumWall: return "square.grid.3x3"
        case .immersiveRoom: return "cube"
        }
    }
}

enum Vinyl3DStyle: String, CaseIterable, Identifiable {
    case arcane
    case cyber
    case sakura
    case solar
    case classic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .arcane: return tr("魔法星阵", "Arcane Seal")
        case .cyber: return tr("赛博棱镜", "Cyber Prism")
        case .sakura: return tr("樱吹星轨", "Sakura Orbit")
        case .solar: return tr("鎏金星环", "Solar Halo")
        case .classic: return tr("曜石黑胶", "Obsidian LP")
        }
    }

    var symbol: String {
        switch self {
        case .arcane: return "sparkles"
        case .cyber: return "hexagon.fill"
        case .sakura: return "camera.macro"
        case .solar: return "sun.max.fill"
        case .classic: return "opticaldisc.fill"
        }
    }

    var palette: (primary: NSColor, secondary: NSColor, accent: NSColor, backdrop: NSColor) {
        switch self {
        case .arcane:
            return (
                NSColor(calibratedRed: 0.34, green: 0.90, blue: 1.0, alpha: 1.0),
                NSColor(calibratedRed: 0.72, green: 0.48, blue: 1.0, alpha: 1.0),
                NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.84, alpha: 1.0),
                NSColor(calibratedRed: 0.025, green: 0.030, blue: 0.075, alpha: 0.46)
            )
        case .cyber:
            return (
                NSColor(calibratedRed: 0.14, green: 0.96, blue: 0.88, alpha: 1.0),
                NSColor(calibratedRed: 0.24, green: 0.56, blue: 1.0, alpha: 1.0),
                NSColor(calibratedRed: 0.96, green: 0.22, blue: 0.76, alpha: 1.0),
                NSColor(calibratedRed: 0.015, green: 0.040, blue: 0.075, alpha: 0.50)
            )
        case .sakura:
            return (
                NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.84, alpha: 1.0),
                NSColor(calibratedRed: 0.86, green: 0.48, blue: 1.0, alpha: 1.0),
                NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.94, alpha: 1.0),
                NSColor(calibratedRed: 0.065, green: 0.025, blue: 0.060, alpha: 0.46)
            )
        case .solar:
            return (
                NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.36, alpha: 1.0),
                NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.26, alpha: 1.0),
                NSColor(calibratedRed: 0.98, green: 0.94, blue: 0.72, alpha: 1.0),
                NSColor(calibratedRed: 0.060, green: 0.035, blue: 0.020, alpha: 0.48)
            )
        case .classic:
            return (
                NSColor(calibratedRed: 0.78, green: 0.84, blue: 0.96, alpha: 1.0),
                NSColor(calibratedRed: 0.56, green: 0.44, blue: 0.92, alpha: 1.0),
                NSColor(calibratedRed: 0.36, green: 0.82, blue: 1.0, alpha: 1.0),
                NSColor(calibratedRed: 0.020, green: 0.022, blue: 0.032, alpha: 0.85)
            )
        }
    }
}

// MARK: - Scene view

final class VinylSCNView: SCNView {
    /// SceneKit swaps in a CAMetalLayer whose `isOpaque` defaults to true, which
    /// silently paints a black rectangle over the shared optical canvas. Force
    /// the backing layer transparent every time it is (re)created.
    override func makeBackingLayer() -> CALayer {
        let layer = super.makeBackingLayer()
        layer.isOpaque = false
        layer.backgroundColor = NSColor.clear.cgColor
        return layer
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    var onPick: ((CGPoint) -> Void)?
    var onPress: ((CGPoint) -> Void)?
    var onOrbit: ((CGFloat, CGFloat) -> Void)?
    var onOrbitEnded: (() -> Void)?
    var onSwipe: ((Int) -> Void)?
    var onMagnify: ((CGFloat) -> Void)?
    var onRotate: ((CGFloat) -> Void)?

    private var dragging = false
    /// A click only counts when its own press was seen, so a stray mouse-up
    /// (window activation, focus change) can never pull a sleeve out by itself.
    private var armed = false
    private var wheelAccum: CGFloat = 0
    private var downPoint = CGPoint.zero
    private var travelled: CGFloat = 0

    /// One hand on the trackpad: press with the thumb, keep holding, and move.
    /// The first couple of points only decide between a click and a drag, so a
    /// plain click still opens a sleeve.
    override func mouseDown(with event: NSEvent) {
        downPoint = convert(event.locationInWindow, from: nil)
        travelled = 0
        dragging = false
        armed = true
        onPress?(downPoint)
    }

    override func mouseDragged(with event: NSEvent) {
        travelled += abs(event.deltaX) + abs(event.deltaY)
        if !dragging {
            guard travelled > 1.5 else { return }
            dragging = true
        }
        onOrbit?(event.deltaX, event.deltaY)
    }

    override func mouseUp(with event: NSEvent) {
        guard armed else { return }
        armed = false
        if dragging {
            onOrbitEnded?()
            dragging = false
        } else {
            onPick?(downPoint)
        }
    }

    override func magnify(with event: NSEvent) {
        onMagnify?(event.magnification)
    }

    override func rotate(with event: NSEvent) {
        onRotate?(CGFloat(event.rotation))
    }

    override func scrollWheel(with event: NSEvent) {
        if event.phase == .ended || event.phase == .cancelled {
            wheelAccum = 0
            return
        }
        // Ignore trackpad momentum tail so one two-finger swipe triggers one clean switch.
        if !event.momentumPhase.isEmpty { return }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
            guard abs(dy) > 0.2 else { return }
            onMagnify?(dy / 90)
            return
        }

        // Horizontal two-finger swipe switches albums/tracks, with a stricter
        // threshold so resting fingers or diagonal scrolls never accidentally jump.
        if abs(dx) > abs(dy) * 1.75, abs(dx) > 0.6 {
            wheelAccum += dx
            let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 115 : 28
            guard abs(wheelAccum) >= threshold else { return }
            onSwipe?(wheelAccum < 0 ? 1 : -1)
            wheelAccum = 0
            return
        }

        guard abs(dy) > 0.4 else { return }
        onOrbit?(dx * 0.4, dy)
    }
}

// MARK: - Controller

@MainActor
final class VinylSceneController: ObservableObject {
    let view: VinylSCNView
    let scene = SCNScene()
    private let spaceRoot = SCNNode()
    private let pitchRoot = SCNNode()
    private var orbitYaw: CGFloat = 0
    private var orbitPitch: CGFloat = 0
    private var yawVelocity: CGFloat = 0
    private var pitchVelocity: CGFloat = 0

    @Published private(set) var phase: VinylPhase = .discovering
    @Published private(set) var selected: VinylAlbum?
    @Published private(set) var trackIndex = 0
    @Published private(set) var layout: VinylLayout = .carousel
    @Published private(set) var albumCount = 0

    private(set) var library: [VinylAlbum] = []
    @Published private(set) var albums: [VinylAlbum] = []
    private var windowStart = 0
    private var visibleCount = 11
    private var albumSlots: [String: Int] = [:]
    private var carouselBusy = false
    private var carouselToken = UUID()
    private var albumNodes: [String: SCNNode] = [:]
    private var galleryDecorNodes: [SCNNode] = []
    private var artworkImages: [String: NSImage] = [:]
    var onTrackSwipe: ((Int) -> Void)?

    private var sleeveNode: SCNNode?
    private var vinylPivot: SCNNode?
    private var glowNode: SCNNode?
    private var visualizerBars: [SCNNode] = []
    private var visualizerRingNode: SCNNode?
    private var magicOuterRing: SCNNode?
    private var magicStarCrest: SCNNode?
    private var orbitalRingOuter: SCNNode?
    private var orbitalRingInner: SCNNode?
    private var glassPulseCore: SCNNode?
    private var manaShards: [(node: SCNNode, angle: CGFloat, radius: CGFloat, baseZ: CGFloat, speed: CGFloat, phase: Double)] = []
    private var visualTime: Double = 0
    private var smoothedBands: [Double] = Array(repeating: 0.12, count: 36)
    private var keyLight = SCNLight()
    private var accentLight = SCNLight()
    private var cameraNode = SCNNode()
    private var timer: Timer?
    private var angle: CGFloat = 0
    private var velocity: CGFloat = 0
    private var token = UUID()
    private var dragging = false
    private var locked = false
    private var isPlaying = false
    private var cameraDistance: CGFloat = 9
    private var targetDistance: CGFloat = 9
    private var grabbingRecord = false
    private var backArtworkCache: [String: NSImage] = [:]

    init() {
        view = VinylSCNView(frame: .zero)
        view.scene = scene
        spaceRoot.name = "discovery_space"
        pitchRoot.name = "pitch_space"
        spaceRoot.addChildNode(pitchRoot)
        scene.rootNode.addChildNode(spaceRoot)
        // Transparent backing: the black comes from the shared spatial canvas
        // below, so the optical field can run underneath the 3D space.
        view.backgroundColor = .clear
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.antialiasingMode = LegacyMacPerf.isSimplifiedActive ? .none : .multisampling2X
        view.preferredFramesPerSecond = LegacyMacPerf.isSimplifiedActive ? 24 : 30
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.rendersContinuously = false
        buildEnvironment()
        view.onPick = { [weak self] point in self?.handlePick(at: point) }
        view.onPress = { [weak self] point in self?.handlePress(at: point) }
        view.onOrbit = { [weak self] dx, dy in self?.handleOrbit(dx: dx, dy: dy) }
        view.onOrbitEnded = { [weak self] in
            guard let self else { return }
            self.dragging = false
            self.grabbingRecord = false
        }
        view.onMagnify = { [weak self] magnification in self?.magnify(by: magnification) }
        view.onRotate = { [weak self] rotation in self?.handleRotateGesture(rotation) }
        view.onSwipe = { [weak self] direction in
            guard let self else { return }
            if self.phase.isPlaybackStage {
                self.onTrackSwipe?(direction)
            } else {
                self.shuffleRandomBatch(direction: direction)
            }
        }
        startTimer()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        view.onPick = nil
        view.onPress = nil
        view.onOrbit = nil
        view.onOrbitEnded = nil
        view.onSwipe = nil
        view.onMagnify = nil
        view.onRotate = nil
        vinylPivot?.removeAllActions()
    }

    func load(_ albums: [VinylAlbum], layout: VinylLayout) {
        self.library = albums
        self.albums = Array(albums.prefix(13))
        self.layout = layout
        self.windowStart = 0
        albumCount = albums.count
        rebuildDiscovery()
    }

    func setLayout(_ layout: VinylLayout) {
        self.layout = layout
        if layout != .carousel { windowStart = 0 }
        if phase == .discovering {
            rebuildDiscovery()
        } else if phase.isPlaybackStage || phase == .sleeveFocused {
            returnToCollection()
        }
    }

    /// Searches currently visible albums first, then the entire loaded library,
    /// so 3D playback sync NEVER freezes on a stale album when tracks advance.
    func findAlbum(containingTrackID id: String, providerID: String, accountID: UUID? = nil) -> (album: VinylAlbum, trackIndex: Int, albumIndex: Int)? {
        func matches(_ album: VinylAlbum) -> Bool {
            if let accountID, album.accountID != accountID { return false }
            if providerID == "local" { return album.providerID == "local" }
            if providerID == "apple" { return album.providerID == "apple" }
            return album.providerID != "local" && album.providerID != "apple"
        }
        for (albumIdx, album) in albums.enumerated() where matches(album) {
            if let trackIdx = album.tracks.firstIndex(where: { $0.id == id }) {
                return (album, trackIdx, albumIdx)
            }
        }
        for (albumIdx, album) in library.enumerated() where matches(album) {
            if let trackIdx = album.tracks.firstIndex(where: { $0.id == id }) {
                return (album, trackIdx, albumIdx)
            }
        }
        return nil
    }

    // MARK: Environment

    private func buildEnvironment() {
        scene.background.contents = nil

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 52
        cameraNode.camera?.zNear = 0.4
        cameraNode.camera?.zFar = 60
        // No HDR, no exposure curve, no bloom: what the lights put on a sleeve
        // is exactly what you see. The space has to read from depth and edges,
        // not from a bright wash over the artwork.
        cameraNode.camera?.wantsHDR = false
        cameraNode.position = SCNVector3(0, 0, cameraDistance)
        cameraNode.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(cameraNode)

        // Balanced, even gallery lighting: no harsh omni hotspots or foggy white
        // specular glare, and no sleeves falling to muddy black.
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(calibratedWhite: 0.56, alpha: 1)
        ambient.intensity = 420
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        keyLight.type = .directional
        keyLight.color = NSColor(calibratedRed: 0.98, green: 0.98, blue: 1.0, alpha: 1)
        keyLight.intensity = 340
        keyLight.castsShadow = false
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.eulerAngles = SCNVector3(-0.30, 0.20, 0)
        scene.rootNode.addChildNode(keyNode)

        // Soft rear directional fill so reverse album covers stay crisp when orbited.
        let fill = SCNLight()
        fill.type = .directional
        fill.color = NSColor(calibratedRed: 0.90, green: 0.93, blue: 1.0, alpha: 1)
        fill.intensity = 260
        fill.castsShadow = false
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.eulerAngles = SCNVector3(-0.28, -2.75, 0)
        scene.rootNode.addChildNode(fillNode)

        accentLight.type = .omni
        accentLight.color = NSColor(calibratedRed: 0.62, green: 0.76, blue: 1.0, alpha: 1)
        accentLight.intensity = 90
        accentLight.attenuationStartDistance = 4
        accentLight.attenuationEndDistance = 26
        let accentNode = SCNNode()
        accentNode.light = accentLight
        accentNode.position = SCNVector3(0, 3.2, 6.5)
        scene.rootNode.addChildNode(accentNode)

        // No floor plane: the room is a void, so turning the space never reveals
        // a bright horizon or a light pool under the sleeves.
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        visualTime += 1.0 / 30.0

        if vinylPivot != nil {
            let activePlayback = isPlaying && phase.isPlaybackStage
            let speedMult = CGFloat(min(2.2, max(0.4, UserDefaults.standard.object(forKey: "vinyl3DSpinSpeed") as? Double ?? 1.0)))
            let target: CGFloat = (activePlayback ? 0.55 : 0.10) * speedMult
            velocity += (target - velocity) * 0.06
            angle += velocity / 30.0

            // Counter-rotating anime arcane magic-circle rings (center album stays upright & razor-sharp)
            if let outerSeal = magicOuterRing {
                outerSeal.eulerAngles.z = -angle * 0.52
            }
            if let starCrest = magicStarCrest {
                starCrest.eulerAngles.z = angle * 0.78
            }
            if let vizRing = visualizerRingNode {
                vizRing.eulerAngles.z = -angle * 0.18
            }

            // 3D gyroscopic holographic orbital halos
            let ringSpeed = activePlayback ? 1.0 : 0.30
            if let outer = orbitalRingOuter {
                outer.eulerAngles.z -= CGFloat(0.010 * ringSpeed)
                let tiltX = Double.pi / 2.0 + 0.36 + sin(visualTime * 0.65) * 0.07
                outer.eulerAngles.x = CGFloat(tiltX)
            }
            if let inner = orbitalRingInner {
                inner.eulerAngles.z += CGFloat(0.014 * ringSpeed)
                inner.eulerAngles.y = CGFloat(-0.24 + cos(visualTime * 0.85) * 0.09)
            }

            // Floating 3D mana crystal shards orbiting with gentle bobbing & twinkle
            if !manaShards.isEmpty {
                let shardRate = activePlayback ? 1.0 : 0.35
                for idx in 0..<manaShards.count {
                    manaShards[idx].angle += manaShards[idx].speed * CGFloat(shardRate) / 30.0
                    let s = manaShards[idx]
                    let bobZ = s.baseZ + CGFloat(sin(visualTime * 2.1 + s.phase) * 0.055)
                    let rPulse = s.radius + CGFloat(cos(visualTime * 1.6 + s.phase) * 0.025)
                    s.node.position = SCNVector3(cos(s.angle) * rPulse, sin(s.angle) * rPulse, bobZ)
                    s.node.eulerAngles = SCNVector3(
                        Float(visualTime * 1.1 + s.phase),
                        Float(visualTime * 1.5 - s.phase),
                        Float(s.angle)
                    )
                    s.node.opacity = CGFloat(0.55 + 0.42 * (0.5 + 0.5 * sin(visualTime * 3.4 + s.phase)))
                }
            }

            // 36-bar 3D circular liquid-glass audio visualizer
            if !visualizerBars.isEmpty {
                let spectra = MeltSpectraAnalyzer.shared
                let useLiveFFT = activePlayback && spectra.isAvailable && spectra.energy > 0.015
                let liveBands = spectra.bands
                var totalAmp = 0.0

                for i in 0..<visualizerBars.count {
                    let t = Double(i) / Double(visualizerBars.count)
                    let targetAmp: Double
                    if useLiveFFT, !liveBands.isEmpty {
                        let mapped = t * Double(liveBands.count)
                        let idx0 = Int(mapped) % liveBands.count
                        let idx1 = (idx0 + 1) % liveBands.count
                        let frac = mapped - floor(mapped)
                        let raw = liveBands[idx0] * (1.0 - frac) + liveBands[idx1] * frac
                        let shimmer = 0.08 * sin(visualTime * 5.4 + t * .pi * 6.0)
                        targetAmp = min(1.0, max(0.14, raw * 1.15 + shimmer))
                    } else if activePlayback {
                        // Smooth multi-harmonic liquid acoustic wave for online/Apple streams
                        let a = sin(visualTime * 3.8 + t * .pi * 4.0) * 0.30
                        let b = cos(visualTime * 6.2 - t * .pi * 8.0) * 0.22
                        let c = sin(visualTime * 9.5 + t * .pi * 12.0) * 0.14
                        let beat = pow(max(0.0, sin(visualTime * 2.6)), 3.0) * 0.26
                        targetAmp = min(1.0, max(0.16, 0.34 + a + b + c + beat))
                    } else {
                        targetAmp = 0.09 + 0.04 * sin(visualTime * 1.5 + t * .pi * 4.0)
                    }

                    if i < smoothedBands.count {
                        smoothedBands[i] += (targetAmp - smoothedBands[i]) * 0.26
                    }
                    let amp = i < smoothedBands.count ? smoothedBands[i] : targetAmp
                    totalAmp += amp

                    let bar = visualizerBars[i]
                    let lengthScale = Float(0.32 + amp * 2.45)
                    bar.scale = SCNVector3(1.0, lengthScale, 1.0)
                    bar.opacity = CGFloat(0.46 + amp * 0.50)
                }

                if let core = glassPulseCore {
                    let avg = totalAmp / Double(max(1, visualizerBars.count))
                    let s = Float(1.0 + avg * (activePlayback ? 0.065 : 0.015))
                    core.scale = SCNVector3(s, s, s)
                }
            }
        }

        // Turntable inertia: the whole space keeps gliding for a moment after
        // the finger lifts, the way a heavy platter would.
        if !dragging && (yawVelocity != 0 || pitchVelocity != 0) {
            orbitYaw += yawVelocity / 30
            orbitPitch = min(Self.pitchLimit, max(-Self.pitchLimit, orbitPitch + pitchVelocity / 30))
            yawVelocity *= 0.93
            pitchVelocity *= 0.90
            if abs(yawVelocity) < 0.0006 { yawVelocity = 0 }
            if abs(pitchVelocity) < 0.0004 { pitchVelocity = 0 }
            applyOrbit()
        }

        if abs(cameraDistance - targetDistance) > 0.001 {
            cameraDistance += (targetDistance - cameraDistance) * 0.22
            cameraNode.position = SCNVector3(0, 0, cameraDistance)
        }
    }

    private static let pitchLimit: CGFloat = 0.62

    private func applyOrbit() {
        spaceRoot.eulerAngles = SCNVector3(0, Float(orbitYaw), 0)
        pitchRoot.eulerAngles = SCNVector3(Float(orbitPitch), 0, 0)
    }

    /// Puts the space at a known angle. Used by keyboard turns and by the
    /// preview hooks that render each layout for review.
    func setOrbit(yaw: CGFloat, pitch: CGFloat = 0) {
        orbitYaw = yaw
        orbitPitch = min(Self.pitchLimit, max(-Self.pitchLimit, pitch))
        yawVelocity = 0
        pitchVelocity = 0
        applyOrbit()
    }

    private func resetOrbit(animated: Bool = false) {
        yawVelocity = 0
        pitchVelocity = 0
        orbitPitch = 0
        if animated {
            spaceRoot.removeAllActions()
            pitchRoot.removeAllActions()
            spaceRoot.runAction(.rotateTo(x: 0, y: 0, z: 0, duration: 0.45))
            pitchRoot.runAction(.rotateTo(x: 0, y: 0, z: 0, duration: 0.45))
            orbitYaw = 0
            return
        }
        orbitYaw = 0
        applyOrbit()
    }

    func setPlaying(_ playing: Bool) {
        guard phase.isPlaybackStage else { return }
        isPlaying = playing
        phase = playing ? .playing : .paused
    }

    func setTrackIndex(_ index: Int) {
        guard let selected, selected.tracks.indices.contains(index) else { return }
        trackIndex = index
    }

    private func magnify(by magnification: CGFloat) {
        // Pinch is one continuous scale, but it is bounded: never so close that
        // a sleeve swallows the window, never so far that it turns into a stamp.
        let range = distanceRange()
        targetDistance = min(range.upperBound, max(range.lowerBound, targetDistance - magnification * 5.2))
    }

    private func distanceRange() -> ClosedRange<CGFloat> {
        switch layout {
        case .carousel: return 6.2...11.6
        case .albumWall: return 7.2...14.0
        case .immersiveRoom: return 6.0...13.2
        case .randomSpatial, .floatingGallery: return 6.4...13.4
        }
    }

    private func defaultDistance() -> CGFloat {
        switch layout {
        case .carousel: return 9.6
        case .randomSpatial: return 11.0
        case .floatingGallery: return 11.6
        case .albumWall: return 12.6
        case .immersiveRoom: return 11.0
        }
    }

    private func resetDistance() {
        cameraDistance = defaultDistance()
        targetDistance = cameraDistance
        cameraNode.position = SCNVector3(0, 0, cameraDistance)
    }

    // MARK: Discovery scene

    private func clearGalleryDecor() {
        galleryDecorNodes.forEach { $0.removeFromParentNode() }
        galleryDecorNodes.removeAll()
    }

    private func pickRandomSubset(limit: Int, excluding currentIDs: Set<String> = []) -> [VinylAlbum] {
        guard !library.isEmpty else { return [] }
        let target = min(limit, library.count)
        let fresh = library.filter { !currentIDs.contains($0.id) }.shuffled()
        if fresh.count >= target {
            return Array(fresh.prefix(target))
        }
        let remainder = library.filter { currentIDs.contains($0.id) }.shuffled()
        return Array((fresh + remainder).prefix(target))
    }

    private func layoutLimit(for layout: VinylLayout) -> Int {
        switch layout {
        case .carousel: return 11
        case .floatingGallery: return 13 // 1 hero centerpiece + 6 left wall + 6 right wall
        case .albumWall: return 20       // crisp 5x4 curved panoramic wall
        case .randomSpatial: return 18
        case .immersiveRoom: return 18
        }
    }

    /// Triggered by both the Shuffle button in every mode and two-finger horizontal swipe.
    func shuffleRandomBatch(direction: Int = 1) {
        guard phase == .discovering, !locked, !library.isEmpty else { return }
        if layout == .carousel {
            stepCarousel(direction, randomize: true)
            return
        }
        guard !carouselBusy else { return }
        carouselBusy = true
        let stepToken = UUID()
        carouselToken = stepToken

        let oldNodes = Array(albumNodes.values)
        let currentIDs = Set(albums.map(\.id))
        let shiftX: CGFloat = direction >= 0 ? -3.2 : 3.2
        for node in oldNodes {
            node.removeAllActions()
            let exit = SCNAction.group([
                .fadeOut(duration: 0.24),
                .moveBy(x: shiftX, y: 0, z: -0.9, duration: 0.24)
            ])
            exit.timingMode = .easeIn
            node.runAction(exit)
        }

        schedule(0.26) { [weak self] in
            guard let self, self.carouselToken == stepToken, self.phase == .discovering else { return }
            let nextBatch = self.pickRandomSubset(limit: self.layoutLimit(for: self.layout), excluding: currentIDs)
            self.populateSpatialLayout(with: nextBatch, slideFrom: -shiftX * 0.65)
            self.carouselBusy = false
        }
    }

    private func rebuildDiscovery() {
        token = UUID()
        locked = false
        isPlaying = false
        selected = nil
        trackIndex = 0
        phase = .discovering
        carouselBusy = false
        vinylPivot?.removeFromParentNode(); vinylPivot = nil
        glowNode?.removeFromParentNode(); glowNode = nil
        visualizerBars.removeAll()
        visualizerRingNode = nil
        magicOuterRing = nil
        magicStarCrest = nil
        orbitalRingOuter = nil
        orbitalRingInner = nil
        glassPulseCore = nil
        manaShards.removeAll()
        sleeveNode = nil
        scene.background.contents = nil
        albumNodes.values.forEach { $0.removeFromParentNode() }
        albumNodes.removeAll()
        albumSlots.removeAll()
        clearGalleryDecor()
        backArtworkCache.removeAll()
        resetOrbit()
        resetDistance()

        if layout == .carousel {
            buildCarouselWindow()
            return
        }

        let visible = pickRandomSubset(limit: layoutLimit(for: layout))
        populateSpatialLayout(with: visible, slideFrom: 0)
    }

    private func populateSpatialLayout(with visible: [VinylAlbum], slideFrom offsetX: CGFloat) {
        albumNodes.values.forEach { $0.removeFromParentNode() }
        albumNodes.removeAll()
        albumSlots.removeAll()
        clearGalleryDecor()

        albums = visible
        if layout == .floatingGallery {
            buildGalleryDecor()
        }

        let poses = layoutPoses(count: visible.count, layout: layout)
        for (index, album) in visible.enumerated() {
            let pose = poses[index]
            let node = makeSleeveNode(album: album, size: pose.size, framed: layout == .floatingGallery)
            node.name = "album:\(album.id)"
            node.position = SCNVector3(pose.position.x + CGFloat(offsetX), pose.position.y, pose.position.z)
            node.scale = SCNVector3(pose.scale, pose.scale, pose.scale)
            node.opacity = 0
            node.eulerAngles = pose.euler
            pitchRoot.addChildNode(node)
            albumNodes[album.id] = node

            let delay = Double(index) * 0.024
            let enterMove = SCNAction.move(to: pose.position, duration: 0.38)
            enterMove.timingMode = .easeOut
            let enter = SCNAction.group([.fadeIn(duration: 0.34), enterMove])
            node.runAction(.sequence([.wait(duration: delay), enter]))

            if layout == .randomSpatial || layout == .immersiveRoom {
                let floatDistance = CGFloat.random(in: 0.05...0.11)
                let floatDuration = Double.random(in: 3.2...5.2)
                let float = SCNAction.sequence([
                    .moveBy(x: 0, y: floatDistance, z: 0, duration: floatDuration),
                    .moveBy(x: 0, y: -floatDistance, z: 0, duration: floatDuration)
                ])
                node.runAction(.repeatForever(float))
            }
        }
    }

    /// Subtle dark gallery corridor floor strips for Art Gallery mode so it reads
    /// immediately as an architectural museum space rather than a flat grid.
    private func buildGalleryDecor() {
        let floor = SCNPlane(width: 10.6, height: 11.5)
        let floorMat = SCNMaterial()
        floorMat.lightingModel = .lambert
        floorMat.diffuse.contents = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.11, alpha: 0.55)
        floorMat.transparency = 0.55
        floor.firstMaterial = floorMat
        let floorNode = SCNNode(geometry: floor)
        floorNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        floorNode.position = SCNVector3(0, -1.62, -1.4)
        pitchRoot.addChildNode(floorNode)
        galleryDecorNodes.append(floorNode)

        // Subtle left & right architectural floor guide rails
        for side in [-1.0, 1.0] {
            let rail = SCNBox(width: 0.035, height: 0.02, length: 10.2, chamferRadius: 0.008)
            let railMat = SCNMaterial()
            railMat.lightingModel = .constant
            railMat.diffuse.contents = NSColor(calibratedWhite: 0.85, alpha: 0.16)
            rail.firstMaterial = railMat
            let railNode = SCNNode(geometry: rail)
            railNode.position = SCNVector3(CGFloat(side) * 3.55, -1.60, -1.4)
            pitchRoot.addChildNode(railNode)
            galleryDecorNodes.append(railNode)
        }
    }

    private func buildCarouselWindow() {
        guard !library.isEmpty else { albums = []; return }
        visibleCount = min(11, library.count)
        albums = (0..<visibleCount).map { library[(windowStart + $0) % library.count] }
        for (slot, album) in albums.enumerated() {
            addCarouselNode(album, slot: slot, fadeIn: true, delay: Double(slot) * 0.02)
        }
    }

    private func carouselPose(slot: Int, count: Int) -> (position: SCNVector3, scale: SCNVector3, opacity: CGFloat, yaw: CGFloat) {
        let n = max(count, 1)
        let angle = CGFloat(slot) / CGFloat(n) * .pi * 2
        let front = (cos(angle) + 1) / 2
        // Slot 0 is the nearest, fully lit sleeve; the rest arc away behind it.
        // Keep opacity high (0.82...1.0) so side sleeves never look ghostly or see-through.
        let x = sin(angle) * 4.20
        let z = 3.05 - (1 - cos(angle)) * 3.10
        let y = 0.56 - cos(angle) * 0.56
        let scale = 0.68 + 0.52 * front
        let yaw = sin(angle) * 0.46
        return (SCNVector3(Float(x), Float(y), Float(z)),
                SCNVector3(Float(scale), Float(scale), Float(scale)),
                0.82 + 0.18 * front,
                yaw)
    }

    private func addCarouselNode(_ album: VinylAlbum, slot: Int, fadeIn: Bool, delay: Double = 0) {
        let node = makeSleeveNode(album: album, size: 1.7)
        node.name = "album:\(album.id)"
        let pose = carouselPose(slot: slot, count: visibleCount)
        node.position = pose.position
        node.scale = pose.scale
        node.opacity = fadeIn ? 0 : pose.opacity
        node.eulerAngles = SCNVector3(0, Float(pose.yaw), 0)
        pitchRoot.addChildNode(node)
        albumNodes[album.id] = node
        albumSlots[album.id] = slot
        if fadeIn {
            node.runAction(.sequence([.wait(duration: delay), .fadeOpacity(to: pose.opacity, duration: 0.32)]))
        } else {
            node.opacity = pose.opacity
        }
    }

    private func nodeAtSlot(_ slot: Int) -> (String, SCNNode)? {
        guard let id = albumSlots.first(where: { $0.value == slot })?.key,
              let node = albumNodes[id] else { return nil }
        return (id, node)
    }

    func stepCarousel(_ direction: Int, randomize: Bool = false) {
        guard layout == .carousel, phase == .discovering, !carouselBusy,
              visibleCount > 3, library.count > visibleCount else { return }
        carouselBusy = true
        let n = visibleCount
        let start = windowStart
        let stepToken = UUID()
        carouselToken = stepToken

        for (id, node) in albumNodes {
            guard let slot = albumSlots[id] else { continue }
            let targetSlot = direction > 0 ? (slot - 1 + n) % n : (slot + 1) % n
            let pose = carouselPose(slot: targetSlot, count: n)
            node.removeAllActions()
            let actions: [SCNAction] = [
                .move(to: pose.position, duration: 0.46),
                .scale(to: CGFloat(pose.scale.x), duration: 0.46),
                .fadeOpacity(to: pose.opacity, duration: 0.46),
                .rotateTo(x: 0, y: pose.yaw, z: 0, duration: 0.46)
            ]
            actions[0].timingMode = .easeInEaseOut
            node.runAction(.group(actions))
        }

        schedule(0.48) {
            guard self.carouselToken == stepToken else { return }
            let activeIDs = Set(self.albumNodes.keys)
            let randomCandidate = self.library.filter { !activeIDs.contains($0.id) }.randomElement()

            if direction > 0 {
                if let front = self.nodeAtSlot(0) {
                    self.removeAlbumNode(front.0, node: front.1)
                }
                self.windowStart = (start + 1) % self.library.count
                for (id, slot) in self.albumSlots {
                    self.albumSlots[id] = (slot - 1 + n) % n
                }
                let newAlbum = (randomize ? randomCandidate : nil) ?? self.library[(start + n) % self.library.count]
                self.addCarouselNode(newAlbum, slot: n - 1, fadeIn: true)
            } else {
                if let back = self.nodeAtSlot(n - 1) {
                    self.removeAlbumNode(back.0, node: back.1)
                }
                self.windowStart = (start - 1 + self.library.count) % self.library.count
                for (id, slot) in self.albumSlots {
                    self.albumSlots[id] = (slot + 1) % n
                }
                let newAlbum = (randomize ? randomCandidate : nil) ?? self.library[self.windowStart]
                self.addCarouselNode(newAlbum, slot: 0, fadeIn: true)
            }
            self.albums = self.albumSlots.sorted(by: { $0.value < $1.value }).compactMap { id, _ in
                self.library.first(where: { $0.id == id })
            }
            self.carouselBusy = false
        }
    }

    private func removeAlbumNode(_ id: String, node: SCNNode) {
        node.removeAllActions()
        node.removeFromParentNode()
        albumNodes[id] = nil
        albumSlots[id] = nil
    }

    private struct LayoutPose {
        let position: SCNVector3
        let euler: SCNVector3
        let scale: CGFloat
        let size: CGFloat
    }

    private func layoutPoses(count: Int, layout: VinylLayout) -> [LayoutPose] {
        var result: [LayoutPose] = []
        switch layout {
        case .carousel:
            return []
        case .randomSpatial:
            for i in 0..<count {
                let col = CGFloat(i % 6) - 2.5
                let row = CGFloat(i / 6) - 1.0
                let x = col * 2.15 + CGFloat.random(in: -0.35...0.35)
                let y = -row * 1.95 + CGFloat.random(in: -0.45...0.45)
                let z = CGFloat(-1.0 - Double((i * 7) % 4) * 1.35) + CGFloat.random(in: -0.25...0.25)
                let euler = SCNVector3(Float.random(in: -0.06...0.06),
                                       Float.random(in: -0.26...0.26),
                                       Float.random(in: -0.05...0.05))
                result.append(LayoutPose(position: SCNVector3(x, y, z), euler: euler, scale: 0.94, size: 1.7))
            }
        case .floatingGallery:
            // Architectural 3D Museum Art Gallery:
            // Index 0 is the large hero masterpiece framed at the end of the gallery;
            // remaining sleeves line the left and right exhibition walls symmetrically.
            for i in 0..<count {
                if i == 0 {
                    result.append(LayoutPose(
                        position: SCNVector3(0, 0.18, -4.8),
                        euler: SCNVector3(0, 0, 0),
                        scale: 1.36,
                        size: 1.85
                    ))
                    continue
                }
                let pairIndex = (i - 1) / 2
                let isLeft = (i - 1) % 2 == 0
                let side: CGFloat = isLeft ? -1.0 : 1.0
                let depth = 2.4 - CGFloat(pairIndex) * 1.38
                let x = side * (3.65 + CGFloat(pairIndex) * 0.22)
                let y: CGFloat = (pairIndex % 2 == 0) ? 0.12 : -0.04
                let yaw: Float = Float(-side * 0.56)
                result.append(LayoutPose(
                    position: SCNVector3(x, y, depth),
                    euler: SCNVector3(0, yaw, 0),
                    scale: 0.98,
                    size: 1.72
                ))
            }
        case .albumWall:
            // Clean, aligned 5x4 gently concave panoramic album wall (zero crooked jitter).
            let cols = 5
            for i in 0..<count {
                let col = CGFloat(i % cols) - 2.0
                let row = CGFloat(i / cols) - 1.5
                let x = col * 2.28
                let y = -row * 2.08 + 0.15
                let curveZ = (col * col) * 0.18 - 3.6
                let yaw = Float(-col * 0.11)
                result.append(LayoutPose(
                    position: SCNVector3(x, y, curveZ),
                    euler: SCNVector3(0, yaw, 0),
                    scale: 0.96,
                    size: 1.75
                ))
            }
        case .immersiveRoom:
            // 360-degree wrap-around listening cylinder facing inward toward the center.
            for i in 0..<count {
                let angle = Double(i) / Double(max(count, 1)) * Double.pi * 2
                let radius = 5.6
                let x = Float(cos(angle) * radius)
                let z = Float(sin(angle) * radius - 2.6)
                let y = Float((i % 3 - 1)) * 1.35 + Float.random(in: -0.25...0.25)
                let yaw = Float(atan2(-Double(x), -(Double(z) + 2.6)))
                result.append(LayoutPose(
                    position: SCNVector3(x, y, z),
                    euler: SCNVector3(0, yaw, 0),
                    scale: 0.96,
                    size: 1.7
                ))
            }
        }
        return result
    }

    // MARK: Sleeve

    private func makeSleeveNode(album: VinylAlbum, size: CGFloat, framed: Bool = false) -> SCNNode {
        let box = SCNBox(width: size, height: size, length: 0.11, chamferRadius: 0.018)

        // Pure matte lambert print: crisp, saturated artwork at every angle with
        // ZERO blown-out white specular glare and ZERO milky white veil.
        let front = SCNMaterial()
        front.lightingModel = .lambert
        front.diffuse.contents = placeholderArtwork(album)

        // Solid dark satin jacket spine (no ghostly semi-transparent edges).
        let edge = SCNMaterial()
        edge.lightingModel = .lambert
        edge.diffuse.contents = NSColor(calibratedWhite: 0.18, alpha: 1.0)

        let back = SCNMaterial()
        back.lightingModel = .lambert
        back.diffuse.contents = backCoverArtwork(album)

        box.materials = [front, edge, back, edge, edge, edge]
        let node = SCNNode(geometry: box)

        // The printed back of the jacket: tracklist, catalogue line and marks,
        // so both faces carry artwork when the sleeve is turned around.
        let backFace = SCNPlane(width: size - 0.012, height: size - 0.012)
        backFace.firstMaterial = back
        let backNode = SCNNode(geometry: backFace)
        backNode.position = SCNVector3(0, 0, -0.057)
        backNode.eulerAngles = SCNVector3(0, Float.pi, 0)
        node.addChildNode(backNode)

        // Museum gallery dark architectural frame around each artwork in Gallery mode.
        if framed {
            let framePad: CGFloat = 0.14
            let backing = SCNBox(width: size + framePad, height: size + framePad, length: 0.06, chamferRadius: 0.024)
            let frameMat = SCNMaterial()
            frameMat.lightingModel = .lambert
            frameMat.diffuse.contents = NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.15, alpha: 1.0)
            frameMat.emission.contents = NSColor(calibratedWhite: 0.20, alpha: 1.0)
            frameMat.emission.intensity = 0.14
            backing.firstMaterial = frameMat
            let frameNode = SCNNode(geometry: backing)
            frameNode.position = SCNVector3(0, 0, -0.045)
            node.addChildNode(frameNode)
        }

        if let image = artworkImage(album) {
            front.diffuse.contents = image
        } else {
            loadArtwork(for: album, front: front, back: back)
        }
        Self.fitPrint(front)
        Self.fitPrint(back)
        return node
    }

    /// Balanced self-lit print floor so every cover keeps true, vivid colors at
    /// all viewing angles without washing out to white or sinking to pitch black.
    private static func fitPrint(_ material: SCNMaterial) {
        material.emission.contents = material.diffuse.contents
        material.emission.intensity = 0.36
    }

    private func artworkImage(_ album: VinylAlbum) -> NSImage? {
        if let cached = artworkImages[album.id] { return cached }
        if let data = album.artworkData, let image = NSImage(data: data) {
            artworkImages[album.id] = image
            return image
        }
        return nil
    }

    private func loadArtwork(for album: VinylAlbum, front: SCNMaterial, back: SCNMaterial) {
        guard let url = album.artworkURL else { return }
        let albumID = album.id
        Task { @MainActor in
            guard let data = try? await URLSession.shared.data(from: url).0,
                  let image = NSImage(data: data) else { return }
            self.artworkImages[albumID] = image
            front.diffuse.contents = image
            self.backArtworkCache[albumID] = nil
            back.diffuse.contents = self.backCoverArtwork(album)
            Self.fitPrint(front)
            Self.fitPrint(back)
        }
    }

    /// A real rear cover: tinted cover print, catalogue line, title, tracklist,
    /// barcode and a small disc mark — the pattern continues on the other face.
    private func backCoverArtwork(_ album: VinylAlbum) -> NSImage {
        if let cached = backArtworkCache[album.id] { return cached }
        let side = 384
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor(calibratedWhite: 0.105, alpha: 1).setFill()
            rect.fill()

            if let art = self.artworkImage(album) {
                art.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.46)
            }

            let scrim = NSGradient(colors: [
                NSColor(calibratedWhite: 0.02, alpha: 0.46),
                NSColor(calibratedWhite: 0.02, alpha: 0.16),
                NSColor(calibratedWhite: 0.02, alpha: 0.54)
            ])
            scrim?.draw(in: rect, angle: -90)

            NSColor(calibratedWhite: 0.9, alpha: 0.10).setStroke()
            let frame = NSBezierPath(roundedRect: rect.insetBy(dx: 28, dy: 28), xRadius: 10, yRadius: 10)
            frame.lineWidth = 1
            frame.stroke()

            let small: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
                .foregroundColor: NSColor(calibratedWhite: 0.90, alpha: 0.76),
                .kern: 2.2
            ]
            let header = "MELT  ·  " + album.sourceName.uppercased()
            (header as NSString).draw(at: NSPoint(x: 56, y: 556), withAttributes: small)
            ("SIDE B" as NSString).draw(at: NSPoint(x: 486, y: 556), withAttributes: [
                .font: NSFont.systemFont(ofSize: 15, weight: .bold),
                .foregroundColor: NSColor(calibratedWhite: 0.94, alpha: 0.70),
                .kern: 1.6
            ])

            let body = NSMutableParagraphStyle()
            body.lineBreakMode = .byTruncatingTail

            (album.title as NSString).draw(with: NSRect(x: 56, y: 470, width: 528, height: 62),
                                           options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                           attributes: [
                                            .font: NSFont.systemFont(ofSize: 38, weight: .bold),
                                            .foregroundColor: NSColor(calibratedWhite: 0.96, alpha: 1),
                                            .paragraphStyle: body
                                           ])
            (album.artist as NSString).draw(with: NSRect(x: 56, y: 438, width: 528, height: 26),
                                            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                            attributes: [
                                                .font: NSFont.systemFont(ofSize: 18, weight: .medium),
                                                .foregroundColor: NSColor(calibratedWhite: 0.86, alpha: 0.86),
                                                .paragraphStyle: body
                                            ])

            let tracks = Array(album.tracks.prefix(7))
            for (index, track) in tracks.enumerated() {
                let y = CGFloat(392 - index * 33)
                (String(format: "%02d", index + 1) as NSString).draw(at: NSPoint(x: 56, y: y), withAttributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium),
                    .foregroundColor: NSColor(calibratedWhite: 0.80, alpha: 0.56)
                ])
                (track.title as NSString).draw(with: NSRect(x: 100, y: y - 1, width: 470, height: 24),
                                               options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                               attributes: [
                                                .font: NSFont.systemFont(ofSize: 17, weight: .regular),
                                                .foregroundColor: NSColor(calibratedWhite: 0.92, alpha: 0.88),
                                                .paragraphStyle: body
                                               ])
            }
            if album.tracks.count > 7 {
                ("+ \(album.tracks.count - 7) more" as NSString).draw(at: NSPoint(x: 56, y: 128), withAttributes: [
                    .font: NSFont.systemFont(ofSize: 13, weight: .medium),
                    .foregroundColor: NSColor(calibratedWhite: 0.78, alpha: 0.54)
                ])
            }

            NSColor(calibratedWhite: 0.96, alpha: 0.72).setFill()
            var barX: CGFloat = 56
            let bars: [CGFloat] = [2, 4, 1.5, 3, 2, 5, 1.5, 2, 4, 1.5, 3, 2, 4, 2, 3, 1.5]
            for (index, width) in bars.enumerated() {
                let height: CGFloat = index % 3 == 0 ? 44 : 34
                NSRect(x: barX, y: 52, width: width, height: height).fill()
                barX += width + 3
            }

            let disc = NSBezierPath(ovalIn: NSRect(x: 512, y: 46, width: 66, height: 66))
            NSColor(calibratedWhite: 0.96, alpha: 0.14).setFill()
            disc.fill()
            NSColor(calibratedWhite: 0.96, alpha: 0.46).setStroke()
            disc.lineWidth = 1.6
            disc.stroke()
            NSBezierPath(ovalIn: NSRect(x: 539, y: 73, width: 12, height: 12)).fill()
            return true
        }
        backArtworkCache[album.id] = image
        return image
    }

    private func placeholderArtwork(_ album: VinylAlbum) -> NSImage {
        let size = NSSize(width: 512, height: 512)
        let image = NSImage(size: size, flipped: false) { rect in
            let gradient = NSGradient(colors: [
                NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
                NSColor(calibratedRed: 0.045, green: 0.05, blue: 0.075, alpha: 1)
            ])
            gradient?.draw(in: rect, angle: -60)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let title = album.title as NSString
            title.draw(in: NSRect(x: 46, y: 238, width: 420, height: 80),
                       withAttributes: [
                        .font: NSFont.systemFont(ofSize: 30, weight: .semibold),
                        .foregroundColor: NSColor(calibratedWhite: 0.9, alpha: 0.9),
                        .paragraphStyle: paragraph
                       ])
            let artist = album.artist as NSString
            artist.draw(in: NSRect(x: 56, y: 204, width: 400, height: 40),
                        withAttributes: [
                            .font: NSFont.systemFont(ofSize: 17, weight: .regular),
                            .foregroundColor: NSColor(calibratedWhite: 0.7, alpha: 0.8),
                            .paragraphStyle: paragraph
                        ])
            return true
        }
        return image
    }

    // MARK: Selection & extraction

    private func handlePick(at point: CGPoint) {
        // During playback the record is scratched by press-and-drag, which is
        // handled on press; a plain click has nothing to do here.
        guard phase == .discovering, !locked, !carouselBusy else { return }
        let results = view.hitTest(point, options: nil)
        for result in results {
            var node: SCNNode? = result.node
            while let current = node {
                if let name = current.name, name.hasPrefix("album:"),
                   let album = albums.first(where: { $0.id == String(name.dropFirst(6)) }) {
                    focus(album)
                    return
                }
                node = current.parent
            }
        }
    }

    func focusAlbum(id: String) {
        guard phase == .discovering, let album = albums.first(where: { $0.id == id }) else { return }
        focus(album)
    }

    /// Seamlessly switches to another album while staying inside the 3D playback stage
    /// (used by Next / Previous dock buttons, two-finger swipe, and Mac media keys).
    func switchPlaybackAlbum(_ album: VinylAlbum, trackIndex newTrackIndex: Int = 0, direction: Int = 1) {
        guard phase.isPlaybackStage else { return }
        token = UUID()
        locked = false
        selected = album
        trackIndex = max(0, min(newTrackIndex, max(0, album.tracks.count - 1)))
        adoptAccentLight(for: album)

        let dir: CGFloat = direction >= 0 ? 1 : -1

        // Fade & slide out previous sleeve and holographic resonator
        if let oldSleeve = sleeveNode {
            oldSleeve.runAction(.sequence([
                .group([
                    .fadeOpacity(to: 0, duration: 0.22),
                    .moveBy(x: -0.45 * dir, y: 0, z: -0.35, duration: 0.22)
                ]),
                .removeFromParentNode()
            ]))
            sleeveNode = nil
        }
        if let oldPivot = vinylPivot {
            oldPivot.runAction(.sequence([
                .group([
                    .fadeOpacity(to: 0, duration: 0.22),
                    .moveBy(x: -0.55 * dir, y: 0, z: -0.35, duration: 0.22)
                ]),
                .removeFromParentNode()
            ]))
            vinylPivot = nil
        }

        // Spawn fresh sleeve node directly in playback stage (lowered slightly so upper particle lyrics stay unobstructed)
        let newSleeve = makeSleeveNode(album: album, size: 1.72, framed: false)
        newSleeve.position = SCNVector3(-1.62 + 0.45 * dir, -0.34, 2.25)
        newSleeve.scale = SCNVector3(0.80, 0.80, 0.80)
        newSleeve.eulerAngles = SCNVector3(0, -0.24, 0.02)
        newSleeve.opacity = 0
        scene.rootNode.addChildNode(newSleeve)
        sleeveNode = newSleeve

        let sleeveIn = SCNAction.group([
            .fadeIn(duration: 0.30),
            .move(to: SCNVector3(-1.62, -0.34, 2.48), duration: 0.34),
            .scale(to: 0.86, duration: 0.34)
        ])
        sleeveIn.timingMode = .easeOut
        newSleeve.runAction(sleeveIn)

        // Spawn refined holographic magic-circle resonator (sleeker scale, centered-lower so it never blocks lyrics)
        let rawScale = UserDefaults.standard.object(forKey: "spaceVinylScale") as? Double ?? 1.0
        let vinylScale = CGFloat(min(1.20, max(0.85, rawScale)))
        let newPivot = makeVinylNode(album: album)
        newPivot.position = SCNVector3(0.42 + 0.55 * dir, -0.30, 2.75)
        newPivot.scale = SCNVector3(0.98 * vinylScale, 0.98 * vinylScale, 0.98 * vinylScale)
        newPivot.opacity = 0
        scene.rootNode.addChildNode(newPivot)
        vinylPivot = newPivot
        angle = 0
        velocity = 0

        let pivotIn = SCNAction.group([
            .fadeIn(duration: 0.32),
            .move(to: SCNVector3(0.42, -0.30, 2.92), duration: 0.38),
            .scale(to: 1.10 * vinylScale, duration: 0.38)
        ])
        pivotIn.timingMode = .easeOut
        newPivot.runAction(pivotIn)

        phase = isPlaying ? .playing : .vinylExtracted
    }

    private func focus(_ album: VinylAlbum) {
        guard !locked else { return }
        locked = true
        resetOrbit()
        // Come back to the framing distance so a zoomed-out room still hands the
        // chosen sleeve to the extraction at a sensible size.
        targetDistance = defaultDistance()
        selected = album
        trackIndex = 0
        phase = .albumSelected
        token = UUID()
        let currentToken = token

        guard let selectedNode = albumNodes[album.id] else { return }
        sleeveNode = selectedNode

        for decor in galleryDecorNodes {
            decor.runAction(.fadeOpacity(to: 0, duration: 0.45))
        }
        for (id, node) in albumNodes where id != album.id {
            node.runAction(.group([
                .fadeOpacity(to: 0, duration: Double.random(in: 0.65...1.05)),
                .moveBy(x: 0, y: 0, z: -2.2, duration: 1.0)
            ]))
        }

        let move = SCNAction.group([
            .move(to: SCNVector3(0, 0.1, 2.75), duration: 1.05),
            .scale(to: 1.38, duration: 1.05),
            .rotateTo(x: 0, y: 0, z: 0, duration: 1.05)
        ])
        move.timingMode = .easeInEaseOut
        selectedNode.removeAllActions()
        selectedNode.runAction(move)

        schedule(0.55) {
            guard self.token == currentToken else { return }
            self.phase = .transitioning
        }
        schedule(1.05) {
            guard self.token == currentToken else { return }
            self.phase = .sleeveFocused
            self.adoptAccentLight(for: album)
        }
        schedule(1.35) {
            guard self.token == currentToken else { return }
            self.extractVinyl(for: album, sleeve: selectedNode)
        }
    }

    private func extractVinyl(for album: VinylAlbum, sleeve: SCNNode) {
        phase = .vinylExtracting
        let currentToken = token

        // Wrap the extracted sleeve in a subtle transparent liquid-glass casing
        if sleeve.childNode(withName: "liquidGlassCase", recursively: false) == nil {
            let glassCase = SCNBox(width: 1.80, height: 1.80, length: 0.145, chamferRadius: 0.055)
            let glassMat = SCNMaterial()
            glassMat.lightingModel = .physicallyBased
            glassMat.diffuse.contents = NSColor(calibratedRed: 0.80, green: 0.88, blue: 1.0, alpha: 0.10)
            glassMat.transparency = 0.16
            glassMat.roughness.contents = NSNumber(value: 0.04)
            glassMat.metalness.contents = NSNumber(value: 0.05)
            glassMat.clearCoat.contents = NSNumber(value: 1.0)
            glassMat.clearCoatRoughness.contents = NSNumber(value: 0.02)
            glassMat.fresnelExponent = 2.6
            glassMat.writesToDepthBuffer = false
            glassCase.firstMaterial = glassMat
            let caseNode = SCNNode(geometry: glassCase)
            caseNode.name = "liquidGlassCase"
            sleeve.addChildNode(caseNode)
        }

        let pivot = makeVinylNode(album: album)
        pivot.position = SCNVector3(-1.35, -0.06, 2.50)
        pivot.scale = SCNVector3(0.84, 0.84, 0.84)
        pivot.opacity = 0
        scene.rootNode.addChildNode(pivot)
        vinylPivot = pivot
        angle = 0
        velocity = 0

        let sleeveMove = SCNAction.group([
            .move(to: SCNVector3(-1.62, -0.34, 2.48), duration: 1.25),
            .scale(to: 0.86, duration: 1.25),
            .rotateTo(x: 0, y: -0.24, z: 0.02, duration: 1.25)
        ])
        sleeveMove.timingMode = .easeInEaseOut
        sleeve.runAction(sleeveMove)

        let rawScale = UserDefaults.standard.object(forKey: "spaceVinylScale") as? Double ?? 1.0
        let vinylScale = CGFloat(min(1.20, max(0.85, rawScale)))
        let emerge = SCNAction.sequence([
            .wait(duration: 0.14),
            .fadeIn(duration: 0.42),
            .group([
                .move(to: SCNVector3(0.42, -0.30, 2.92), duration: 1.20),
                .scale(to: 1.10 * vinylScale, duration: 1.20)
            ])
        ])
        emerge.timingMode = .easeInEaseOut
        pivot.runAction(emerge)

        schedule(1.45) {
            guard self.token == currentToken else { return }
            self.phase = self.isPlaying ? .playing : .vinylExtracted
            self.locked = false
        }
    }

    private static var cachedMagicOuterSeals: [String: NSImage] = [:]
    private static var cachedMagicStarCrests: [String: NSImage] = [:]

    private func currentVinylStyle() -> Vinyl3DStyle {
        let raw = UserDefaults.standard.string(forKey: "vinyl3DStyle") ?? Vinyl3DStyle.arcane.rawValue
        return Vinyl3DStyle(rawValue: raw) ?? .arcane
    }

    /// Rebuilds the active 3D vinyl resonator in place when customization settings change.
    func refreshVinylStyle() {
        guard phase.isPlaybackStage, let album = selected else { return }
        let rawScale = UserDefaults.standard.object(forKey: "spaceVinylScale") as? Double ?? 1.0
        let vinylScale = CGFloat(min(1.25, max(0.85, rawScale)))
        let currentPos = vinylPivot?.position ?? SCNVector3(0.42, -0.30, 2.92)
        vinylPivot?.removeFromParentNode()
        let fresh = makeVinylNode(album: album)
        fresh.position = currentPos
        fresh.scale = SCNVector3(1.10 * vinylScale, 1.10 * vinylScale, 1.10 * vinylScale)
        fresh.opacity = 1.0
        scene.rootNode.addChildNode(fresh)
        vinylPivot = fresh
    }

    /// Customizable 3D Resonator / Vinyl Platter supporting 5 themes:
    /// Arcane Seal, Cyber Prism, Sakura Orbit, Solar Halo, and Obsidian LP.
    private func makeVinylNode(album: VinylAlbum) -> SCNNode {
        visualizerBars.removeAll()
        smoothedBands = Array(repeating: 0.12, count: 36)
        visualizerRingNode = nil
        magicOuterRing = nil
        magicStarCrest = nil
        orbitalRingOuter = nil
        orbitalRingInner = nil
        glassPulseCore = nil
        manaShards.removeAll()

        let style = currentVinylStyle()
        let pal = style.palette
        let simplified = LegacyMacPerf.isSimplifiedActive
        let showRings = !simplified && (UserDefaults.standard.object(forKey: "vinyl3DShowRings") as? Bool ?? true)
        let showParticles = !simplified && (UserDefaults.standard.object(forKey: "vinyl3DParticles") as? Bool ?? true)
        let glow = CGFloat(min(1.5, max(0.4, UserDefaults.standard.object(forKey: "vinyl3DGlow") as? Double ?? 1.0)))

        let pivot = SCNNode()
        pivot.name = "vinyl"

        if style == .classic {
            let lpDisc = SCNCylinder(radius: 1.04, height: 0.018)
            lpDisc.radialSegmentCount = 120
            let grooveMat = SCNMaterial()
            grooveMat.lightingModel = .physicallyBased
            grooveMat.diffuse.contents = grooveTexture()
            grooveMat.normal.contents = grooveNormalTexture()
            grooveMat.roughness.contents = NSNumber(value: 0.24)
            grooveMat.metalness.contents = NSNumber(value: 0.35)
            let edgeMat = SCNMaterial()
            edgeMat.lightingModel = .constant
            edgeMat.diffuse.contents = pal.primary.withAlphaComponent(0.65 * min(1.0, glow))
            lpDisc.materials = [edgeMat, grooveMat, grooveMat]
            let lpNode = SCNNode(geometry: lpDisc)
            lpNode.eulerAngles.x = .pi / 2
            lpNode.position = SCNVector3(0, 0, -0.02)
            pivot.addChildNode(lpNode)
            magicOuterRing = lpNode
        } else {
            let backingDisc = SCNCylinder(radius: 1.06, height: 0.008)
            backingDisc.radialSegmentCount = 120
            let backingMat = SCNMaterial()
            backingMat.lightingModel = .constant
            backingMat.diffuse.contents = pal.backdrop
            backingMat.isDoubleSided = true
            backingMat.writesToDepthBuffer = false
            backingDisc.materials = [backingMat, backingMat, backingMat]
            let backingNode = SCNNode(geometry: backingDisc)
            backingNode.eulerAngles.x = .pi / 2
            backingNode.position = SCNVector3(0, 0, -0.045)
            pivot.addChildNode(backingNode)

            let outerPlane = SCNPlane(width: 2.08, height: 2.08)
            let outerMat = SCNMaterial()
            outerMat.lightingModel = .constant
            outerMat.diffuse.contents = magicOuterSealTexture(for: style)
            outerMat.blendMode = .add
            outerMat.isDoubleSided = true
            outerMat.writesToDepthBuffer = false
            outerPlane.firstMaterial = outerMat
            let outerSealNode = SCNNode(geometry: outerPlane)
            outerSealNode.position = SCNVector3(0, 0, -0.022)
            outerSealNode.opacity = min(1.0, 0.82 * glow)
            pivot.addChildNode(outerSealNode)
            magicOuterRing = outerSealNode

            let crestPlane = SCNPlane(width: 1.88, height: 1.88)
            let crestMat = SCNMaterial()
            crestMat.lightingModel = .constant
            crestMat.diffuse.contents = magicStarCrestTexture(for: style)
            crestMat.blendMode = .add
            crestMat.isDoubleSided = true
            crestMat.writesToDepthBuffer = false
            crestPlane.firstMaterial = crestMat
            let crestNode = SCNNode(geometry: crestPlane)
            crestNode.position = SCNVector3(0, 0, 0.004)
            crestNode.opacity = min(1.0, 0.84 * glow)
            pivot.addChildNode(crestNode)
            magicStarCrest = crestNode
        }

        // 3. 36-bar 3D Holographic Prism Spectrum Ring
        let visualizerRing = SCNNode()
        let barCount = 36
        let baseRadius: CGFloat = 0.56
        let p1 = pal.primary.usingColorSpace(.deviceRGB) ?? pal.primary
        let p2 = pal.secondary.usingColorSpace(.deviceRGB) ?? pal.secondary
        let p3 = pal.accent.usingColorSpace(.deviceRGB) ?? pal.accent
        for i in 0..<barCount {
            let fraction = CGFloat(i) / CGFloat(barCount)
            let theta = fraction * .pi * 2.0

            let capsule = SCNCapsule(capRadius: 0.0085, height: 0.11)
            capsule.radialSegmentCount = 10
            let barMat = SCNMaterial()
            barMat.lightingModel = .constant
            let wave = CGFloat(0.5 + 0.5 * sin(Double(theta) * 2.0))
            let tri = CGFloat(0.5 + 0.5 * cos(Double(theta) * 3.0))
            let r = p1.redComponent * (1.0 - wave) + (p2.redComponent * (1.0 - tri * 0.45) + p3.redComponent * tri * 0.45) * wave
            let g = p1.greenComponent * (1.0 - wave) + (p2.greenComponent * (1.0 - tri * 0.45) + p3.greenComponent * tri * 0.45) * wave
            let b = p1.blueComponent * (1.0 - wave) + (p2.blueComponent * (1.0 - tri * 0.45) + p3.blueComponent * tri * 0.45) * wave
            barMat.diffuse.contents = NSColor(calibratedRed: r, green: g, blue: b, alpha: min(1.0, 0.86 * glow))
            barMat.blendMode = .add
            barMat.writesToDepthBuffer = false
            capsule.firstMaterial = barMat

            let barNode = SCNNode(geometry: capsule)
            barNode.position = SCNVector3(cos(theta) * baseRadius, sin(theta) * baseRadius, 0.026)
            barNode.eulerAngles = SCNVector3(0, 0, Float(theta - .pi / 2.0))
            visualizerRing.addChildNode(barNode)
            visualizerBars.append(barNode)
        }
        pivot.addChildNode(visualizerRing)
        visualizerRingNode = visualizerRing

        // 4. Upright Razor-Sharp Crystal Album Core Medallion
        let coreGroup = SCNNode()
        coreGroup.position = SCNVector3(0, 0, 0.046)
        let artPlane = SCNPlane(width: 0.78, height: 0.78)
        let artMat = SCNMaterial()
        artMat.lightingModel = .constant
        artMat.diffuse.contents = circularAlbumArtTexture(for: album)
        artMat.isDoubleSided = true
        artPlane.firstMaterial = artMat
        coreGroup.addChildNode(SCNNode(geometry: artPlane))

        let coreBezel = SCNTorus(ringRadius: 0.394, pipeRadius: 0.0085)
        coreBezel.ringSegmentCount = 110
        let bezelMat = SCNMaterial()
        bezelMat.lightingModel = .constant
        bezelMat.diffuse.contents = pal.primary.withAlphaComponent(min(1.0, 0.90 * glow))
        bezelMat.blendMode = .add
        coreBezel.firstMaterial = bezelMat
        let bezelNode = SCNNode(geometry: coreBezel)
        bezelNode.eulerAngles.x = .pi / 2
        coreGroup.addChildNode(bezelNode)

        pivot.addChildNode(coreGroup)
        glassPulseCore = coreGroup

        // 5. Twin Laser-Thin 3D Gyroscopic Orbital Halos
        if showRings {
            let outerOrbit = SCNTorus(ringRadius: 1.24, pipeRadius: 0.0045)
            outerOrbit.ringSegmentCount = 140
            let orbitMat1 = SCNMaterial()
            orbitMat1.lightingModel = .constant
            orbitMat1.diffuse.contents = pal.primary.withAlphaComponent(min(1.0, 0.72 * glow))
            orbitMat1.blendMode = .add
            orbitMat1.writesToDepthBuffer = false
            outerOrbit.firstMaterial = orbitMat1
            let outerOrbitNode = SCNNode(geometry: outerOrbit)
            outerOrbitNode.eulerAngles = SCNVector3(Float.pi / 2 + 0.36, 0.22, 0)
            pivot.addChildNode(outerOrbitNode)
            orbitalRingOuter = outerOrbitNode

            let innerOrbit = SCNTorus(ringRadius: 1.13, pipeRadius: 0.0038)
            innerOrbit.ringSegmentCount = 120
            let orbitMat2 = SCNMaterial()
            orbitMat2.lightingModel = .constant
            orbitMat2.diffuse.contents = pal.accent.withAlphaComponent(min(1.0, 0.68 * glow))
            orbitMat2.blendMode = .add
            orbitMat2.writesToDepthBuffer = false
            innerOrbit.firstMaterial = orbitMat2
            let innerOrbitNode = SCNNode(geometry: innerOrbit)
            innerOrbitNode.eulerAngles = SCNVector3(Float.pi / 2 - 0.30, -0.24, 0.16)
            pivot.addChildNode(innerOrbitNode)
            orbitalRingInner = innerOrbitNode
        }

        // 6. Floating 3D Octahedral Mana Crystal Shards
        if showParticles {
            let shardColors: [NSColor] = [
                pal.primary.withAlphaComponent(min(1.0, 0.92 * glow)),
                pal.secondary.withAlphaComponent(min(1.0, 0.92 * glow)),
                pal.accent.withAlphaComponent(min(1.0, 0.92 * glow)),
            ]
            let shardCount = 12
            for i in 0..<shardCount {
                let shard = SCNNode()
                let size: CGFloat = (i % 2 == 0) ? 0.036 : 0.026
                let h: CGFloat = size * 1.45
                let mat = SCNMaterial()
                mat.lightingModel = .constant
                mat.diffuse.contents = shardColors[i % shardColors.count]
                mat.blendMode = .add
                mat.writesToDepthBuffer = false

                let topPyr = SCNPyramid(width: size, height: h, length: size)
                topPyr.firstMaterial = mat
                let topNode = SCNNode(geometry: topPyr)
                shard.addChildNode(topNode)

                let botPyr = SCNPyramid(width: size, height: h, length: size)
                botPyr.firstMaterial = mat
                let botNode = SCNNode(geometry: botPyr)
                botNode.eulerAngles.x = .pi
                shard.addChildNode(botNode)

                let startAngle = CGFloat(i) / CGFloat(shardCount) * .pi * 2.0
                let radius: CGFloat = 1.02 + CGFloat((i * 37) % 10) * 0.034
                let baseZ: CGFloat = CGFloat(((i % 5) - 2)) * 0.09
                let speed: CGFloat = (i % 2 == 0 ? 1.0 : -0.82) * (0.28 + CGFloat(i % 3) * 0.09)
                let phase = Double(i) * 0.73
                shard.position = SCNVector3(cos(startAngle) * radius, sin(startAngle) * radius, baseZ)
                pivot.addChildNode(shard)
                manaShards.append((node: shard, angle: startAngle, radius: radius, baseZ: baseZ, speed: speed, phase: phase))
            }
        }

        return pivot
    }

    /// High-resolution 1024×1024 transparent outer arcane rune & star-orbit seal texture.
    private func magicOuterSealTexture(for style: Vinyl3DStyle) -> NSImage {
        if let cached = Self.cachedMagicOuterSeals[style.rawValue] { return cached }
        let size = 1024
        let s = CGFloat(size)
        let cx = s * 0.5
        let cy = s * 0.5
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let pal = style.palette
        let cyan = pal.primary
        let violet = pal.secondary
        let sakura = pal.accent

        func strokeCircle(_ radius: CGFloat, width: CGFloat, color: NSColor, glow: CGFloat = 6) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: glow, color: color.withAlphaComponent(0.75).cgColor)
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(width)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        func drawFourPointStar(at p: CGPoint, outer: CGFloat, inner: CGFloat, color: NSColor) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 8, color: color.withAlphaComponent(0.85).cgColor)
            ctx.setFillColor(color.cgColor)
            ctx.beginPath()
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4.0
                let r = (i % 2 == 0) ? outer : inner
                let pt = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
                if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
            ctx.closePath()
            ctx.fillPath()
            ctx.restoreGState()
        }

        // Outer razor-crisp concentric arcane boundaries
        strokeCircle(s * 0.478, width: 3.0, color: cyan.withAlphaComponent(0.92), glow: 10)
        strokeCircle(s * 0.462, width: 1.4, color: violet.withAlphaComponent(0.70), glow: 5)
        strokeCircle(s * 0.398, width: 2.2, color: violet.withAlphaComponent(0.88), glow: 8)
        strokeCircle(s * 0.386, width: 1.2, color: cyan.withAlphaComponent(0.55), glow: 4)

        // 72 precision sci-fi degree ticks around the outer perimeter
        for i in 0..<72 {
            let a = CGFloat(i) * (.pi * 2.0 / 72.0)
            let major = (i % 6 == 0)
            let r0 = s * (major ? 0.448 : 0.464)
            let r1 = s * 0.477
            ctx.saveGState()
            ctx.setStrokeColor((major ? cyan : violet.withAlphaComponent(0.65)).cgColor)
            ctx.setLineWidth(major ? 2.4 : 1.2)
            ctx.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
            ctx.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 12 Anime Magical-Girl Cyber-Arcane Sigils along the rune track
        let trackR = s * 0.430
        for i in 0..<12 {
            let a = CGFloat(i) * (.pi * 2.0 / 12.0) + .pi / 12.0
            let px = cx + cos(a) * trackR
            let py = cy + sin(a) * trackR
            ctx.saveGState()
            ctx.translateBy(x: px, y: py)
            ctx.rotate(by: a + .pi / 2.0)
            let kind = i % 3
            if kind == 0 {
                // Glowing 4-point anime sparkle
                drawFourPointStar(at: .zero, outer: 15, inner: 4.5, color: cyan)
            } else if kind == 1 {
                // Delicate crescent moon sigil
                ctx.setShadow(offset: .zero, blur: 7, color: sakura.withAlphaComponent(0.8).cgColor)
                ctx.setStrokeColor(sakura.withAlphaComponent(0.95).cgColor)
                ctx.setLineWidth(2.4)
                ctx.addArc(center: .zero, radius: 11, startAngle: 0.45, endAngle: .pi * 2 - 0.45, clockwise: false)
                ctx.strokePath()
                ctx.setFillColor(sakura.withAlphaComponent(0.95).cgColor)
                ctx.fillEllipse(in: CGRect(x: 4, y: -2.5, width: 5, height: 5))
            } else {
                // Futuristic arcane diamond-rune glyph
                ctx.setShadow(offset: .zero, blur: 7, color: violet.withAlphaComponent(0.8).cgColor)
                ctx.setStrokeColor(violet.withAlphaComponent(0.95).cgColor)
                ctx.setLineWidth(2.0)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 0, y: 13))
                ctx.addLine(to: CGPoint(x: 9, y: 0))
                ctx.addLine(to: CGPoint(x: 0, y: -13))
                ctx.addLine(to: CGPoint(x: -9, y: 0))
                ctx.closePath()
                ctx.strokePath()
                ctx.move(to: CGPoint(x: -13, y: 0))
                ctx.addLine(to: CGPoint(x: 13, y: 0))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        // 4 Cardinal Star Medallions (0°, 90°, 180°, 270°)
        for i in 0..<4 {
            let a = CGFloat(i) * (.pi / 2.0)
            let p = CGPoint(x: cx + cos(a) * s * 0.430, y: cy + sin(a) * s * 0.430)
            ctx.saveGState()
            ctx.setStrokeColor(cyan.withAlphaComponent(0.92).cgColor)
            ctx.setLineWidth(2.0)
            ctx.addArc(center: p, radius: 19, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
            drawFourPointStar(at: p, outer: 14, inner: 4, color: sakura)
        }

        let img = ctx.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: size, height: size)) }
            ?? NSImage(size: NSSize(width: size, height: size))
        Self.cachedMagicOuterSeals[style.rawValue] = img
        return img
    }

    /// High-resolution 1024×1024 transparent counter-rotating octagram/hexagram magic crest texture.
    private func magicStarCrestTexture(for style: Vinyl3DStyle) -> NSImage {
        if let cached = Self.cachedMagicStarCrests[style.rawValue] { return cached }
        let size = 1024
        let s = CGFloat(size)
        let cx = s * 0.5
        let cy = s * 0.5
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let pal = style.palette
        let cyan = pal.primary
        let violet = pal.secondary
        let sakura = pal.accent

        // Sacred Octagram (two interlocking rotated squares) — signature magical-girl casting silhouette
        let starR = s * 0.425
        for offset in [0.0, CGFloat.pi / 4.0] {
            ctx.saveGState()
            let col = offset == 0 ? violet : cyan
            ctx.setShadow(offset: .zero, blur: 10, color: col.withAlphaComponent(0.8).cgColor)
            ctx.setStrokeColor(col.withAlphaComponent(0.88).cgColor)
            ctx.setLineWidth(2.6)
            ctx.beginPath()
            for i in 0..<4 {
                let a = offset + CGFloat(i) * (.pi / 2.0)
                let pt = CGPoint(x: cx + cos(a) * starR, y: cy + sin(a) * starR)
                if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
            ctx.closePath()
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Inscribed 6-point hexagram in delicate sakura-violet
        let hexR = s * 0.365
        for offset in [0.0, CGFloat.pi / 3.0] {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 8, color: sakura.withAlphaComponent(0.7).cgColor)
            ctx.setStrokeColor(sakura.withAlphaComponent(0.72).cgColor)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            for i in 0..<3 {
                let a = offset + CGFloat(i) * (.pi * 2.0 / 3.0)
                let pt = CGPoint(x: cx + cos(a) * hexR, y: cy + sin(a) * hexR)
                if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
            ctx.closePath()
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 8 Glowing Vertex Nodes & Mini Arcane Rings at the octagram tips
        for i in 0..<8 {
            let a = CGFloat(i) * (.pi / 4.0)
            let p = CGPoint(x: cx + cos(a) * starR, y: cy + sin(a) * starR)
            let col = (i % 2 == 0) ? sakura : cyan
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 9, color: col.cgColor)
            ctx.setStrokeColor(col.withAlphaComponent(0.92).cgColor)
            ctx.setLineWidth(2.0)
            ctx.addArc(center: p, radius: 13, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            ctx.restoreGState()
        }

        // Inner futuristic HUD segmented phase arcs framing the core medallion
        let hudR = s * 0.255
        for i in 0..<6 {
            let start = CGFloat(i) * (.pi / 3.0) + 0.14
            let end = start + (.pi / 3.0) - 0.28
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 6, color: cyan.withAlphaComponent(0.75).cgColor)
            ctx.setStrokeColor((i % 2 == 0 ? cyan : violet).withAlphaComponent(0.85).cgColor)
            ctx.setLineWidth(3.0)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: hudR, startAngle: start, endAngle: end, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        let img = ctx.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: size, height: size)) }
            ?? NSImage(size: NSSize(width: size, height: size))
        Self.cachedMagicStarCrests[style.rawValue] = img
        return img
    }

    /// Crisp upright circular-masked album artwork texture for the crystal core medallion.
    private func circularAlbumArtTexture(for album: VinylAlbum) -> NSImage {
        let size = 512
        let s = CGFloat(size)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return artworkImage(album) ?? placeholderArtwork(album)
        }
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let circleRect = CGRect(x: 8, y: 8, width: s - 16, height: s - 16)
        ctx.saveGState()
        ctx.addEllipse(in: circleRect)
        ctx.clip()

        let src = artworkImage(album) ?? placeholderArtwork(album)
        var rect = NSRect(origin: .zero, size: src.size)
        if let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
            // Aspect-fill centered upright draw
            let iw = CGFloat(cg.width)
            let ih = CGFloat(cg.height)
            let scale = max(circleRect.width / max(1, iw), circleRect.height / max(1, ih))
            let dw = iw * scale
            let dh = ih * scale
            let drawRect = CGRect(x: (s - dw) * 0.5, y: (s - dh) * 0.5, width: dw, height: dh)
            ctx.draw(cg, in: drawRect)
        }
        ctx.restoreGState()

        // Crisp dark inner rim for clear contrast against the luminous bezel
        ctx.setStrokeColor(NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.12, alpha: 0.85).cgColor)
        ctx.setLineWidth(6)
        ctx.strokeEllipse(in: circleRect.insetBy(dx: 3, dy: 3))

        guard let out = ctx.makeImage() else { return src }
        return NSImage(cgImage: out, size: NSSize(width: size, height: size))
    }

    private static var cachedGrooveDiffuse: NSImage?
    private static var cachedGrooveNormal: NSImage?

    private func grooveTexture() -> NSImage {
        if let cached = Self.cachedGrooveDiffuse { return cached }
        let size = 1024
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            NSColor(calibratedWhite: 0.036, alpha: 1).setFill()
            rect.fill()
            for radius in stride(from: 322.0, through: 500.0, by: 2.4) {
                let alpha = 0.045 + 0.028 * sin(radius * 0.9)
                NSColor(calibratedWhite: 0.72, alpha: alpha).setStroke()
                let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                       width: radius * 2, height: radius * 2))
                path.lineWidth = 0.9
                path.stroke()
            }
            for radius in stride(from: 318.0, through: 505.0, by: 9.0) {
                NSColor(calibratedWhite: 1, alpha: 0.025).setStroke()
                let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                       width: radius * 2, height: radius * 2))
                path.lineWidth = 1.3
                path.stroke()
            }
            return true
        }
        Self.cachedGrooveDiffuse = image
        return image
    }

    /// Procedural tangent-space concentric groove normal map for realistic
    /// anisotropic specular highlights that track dynamic SceneKit lights.
    private func grooveNormalTexture() -> NSImage {
        if let cached = Self.cachedGrooveNormal { return cached }
        let dim = 512
        var pixels = [UInt8](repeating: 0, count: dim * dim * 4)
        let half = Double(dim) * 0.5
        for y in 0..<dim {
            let dy = (Double(y) - half) / half
            for x in 0..<dim {
                let dx = (Double(x) - half) / half
                let r = hypot(dx, dy)
                let idx = (y * dim + x) * 4
                guard r > 0.31 && r < 0.99 else {
                    pixels[idx] = 128
                    pixels[idx + 1] = 128
                    pixels[idx + 2] = 255
                    pixels[idx + 3] = 255
                    continue
                }
                let nx = dx / r
                let ny = dy / r
                let grooveWave = sin(r * 260.0) * 0.24 + sin(r * 520.0) * 0.10
                let bx = max(-1.0, min(1.0, nx * grooveWave))
                let by = max(-1.0, min(1.0, ny * grooveWave))
                pixels[idx] = UInt8(max(0, min(255, Int((bx * 0.5 + 0.5) * 255.0))))
                pixels[idx + 1] = UInt8(max(0, min(255, Int((by * 0.5 + 0.5) * 255.0))))
                pixels[idx + 2] = 245
                pixels[idx + 3] = 255
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &pixels, width: dim, height: dim, bitsPerComponent: 8,
                                  bytesPerRow: dim * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cgImage = ctx.makeImage() else {
            return grooveTexture()
        }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: dim, height: dim))
        Self.cachedGrooveNormal = image
        return image
    }

    private func labelArtwork(_ album: VinylAlbum, side: String = "A") -> NSImage {
        let size = 512
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSColor(calibratedRed: 0.035, green: 0.038, blue: 0.05, alpha: 1).setFill()
            rect.fill()
            if let art = self.artworkImages[album.id] {
                art.draw(in: rect)
            }
            NSColor(calibratedWhite: 0, alpha: 0.16).setFill()
            rect.fill(using: .sourceAtop)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            (album.title as NSString).draw(in: NSRect(x: 36, y: 232, width: 440, height: 60),
                                           withAttributes: [
                                            .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
                                            .foregroundColor: NSColor.white,
                                            .paragraphStyle: paragraph
                                           ])
            ("\(album.artist)   ·   SIDE \(side)" as NSString).draw(in: NSRect(x: 36, y: 206, width: 440, height: 24),
                                                                     withAttributes: [
                                                                        .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                                                                        .foregroundColor: NSColor(calibratedWhite: 0.85, alpha: 0.7),
                                                                        .paragraphStyle: paragraph,
                                                                        .kern: 1.2
                                                                     ])
            return true
        }
    }

    private func makeGlowNode(color: NSColor) -> SCNNode {
        let plane = SCNPlane(width: 4.6, height: 2.8)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = radialGlow(color: color)
        material.blendMode = .add
        material.transparency = 1
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -0.35
        node.opacity = 0.55
        return node
    }

    private func radialGlow(color: NSColor) -> NSImage {
        let size = 512
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
        let colors = [color.withAlphaComponent(0.34).cgColor,
                      color.withAlphaComponent(0.10).cgColor,
                      color.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 1]) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        let center = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: CGFloat(size) / 2,
                               options: [.drawsAfterEndLocation])
        guard let image = ctx.makeImage() else { return NSImage(size: NSSize(width: size, height: size)) }
        return NSImage(cgImage: image, size: NSSize(width: size, height: size))
    }

    private func adoptAccentLight(for album: VinylAlbum) {
        let color = accentColor(for: album)
        accentLight.color = color
        accentLight.intensity = 140
        scene.background.contents = nil
    }

    private func atmosphere(for color: NSColor) -> NSImage {
        let size = 1024
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.012, green: 0.014, blue: 0.020, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        let colors = [color.withAlphaComponent(0.18).cgColor,
                      color.withAlphaComponent(0.055).cgColor,
                      NSColor.clear.cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.42, 1]) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        let center = CGPoint(x: size / 2, y: size / 2 + 120)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: CGFloat(size) * 0.66,
                               options: [.drawsAfterEndLocation])
        guard let image = ctx.makeImage() else { return NSImage(size: NSSize(width: size, height: size)) }
        return NSImage(cgImage: image, size: NSSize(width: size, height: size))
    }

    private func accentColor(for album: VinylAlbum) -> NSColor {
        let base: NSColor
        if let image = artworkImages[album.id] {
            base = averageColor(image)
        } else if let data = album.artworkData, let image = NSImage(data: data) {
            base = averageColor(image)
        } else {
            base = NSColor(calibratedRed: 0.55, green: 0.72, blue: 1, alpha: 1)
        }
        // A dark cover averages to a near-black colour, which then lights the
        // stage with nothing. Keep the hue but give the light a usable value.
        let rgb = base.usingColorSpace(.deviceRGB) ?? base
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 1
        rgb.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return NSColor(calibratedHue: hue,
                       saturation: min(saturation, 0.50),
                       brightness: max(brightness, 0.68),
                       alpha: 1)
    }

    private func averageColor(_ image: NSImage) -> NSColor {
        let fallback = NSColor(calibratedRed: 0.55, green: 0.72, blue: 1, alpha: 1)
        // Downsample into a 12×12 buffer instead of round-tripping the whole
        // image through TIFF and then sampling it pixel by pixel.
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return fallback }
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(data: &pixels, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return fallback }
        context.interpolationQuality = .low
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        var r = 0.0, g = 0.0, b = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            r += Double(pixels[index]) / 255
            g += Double(pixels[index + 1]) / 255
            b += Double(pixels[index + 2]) / 255
        }
        let count = Double(side * side)
        return NSColor(calibratedRed: r / count, green: g / count, blue: b / count, alpha: 1)
    }

    // MARK: Drag / return

    /// On press, remember whether the gesture started on the record itself, so
    /// holding it down scratches the platter instead of turning the room.
    private func handlePress(at point: CGPoint) {
        guard phase.isPlaybackStage else {
            grabbingRecord = false
            return
        }
        let results = view.hitTest(point, options: nil)
        grabbingRecord = results.contains { result in
            var node: SCNNode? = result.node
            while let current = node {
                if current === vinylPivot { return true }
                node = current.parent
            }
            return false
        }
    }

    private func handleOrbit(dx: CGFloat, dy: CGFloat) {
        if phase.isPlaybackStage {
            guard grabbingRecord, !isPlaying else { return }
            dragging = true
            angle += dx * 0.012
            vinylPivot?.eulerAngles.z = angle
            return
        }
        guard phase == .discovering else { return }
        dragging = true
        // One finger, one hand: horizontal turns the space, vertical tips it.
        let sensitivity: CGFloat = layout == .carousel ? 0.0062 : 0.0084
        orbitYaw += dx * sensitivity
        orbitPitch = min(Self.pitchLimit, max(-Self.pitchLimit, orbitPitch + dy * 0.0034))
        yawVelocity = dx * sensitivity * 5.0
        pitchVelocity = dy * 0.0034 * 5.0
        applyOrbit()
    }

    private func handleRotateGesture(_ rotation: CGFloat) {
        let radians = rotation * .pi / 180
        if phase.isPlaybackStage, !isPlaying {
            angle += radians
            vinylPivot?.eulerAngles.z = angle
            return
        }
        guard phase == .discovering else { return }
        orbitYaw += radians * 1.6
        applyOrbit()
    }

    func setPlayingAfterDrag() {
        velocity = 0
        dragging = false
    }

    func returnToCollection() {
        guard phase.isPlaybackStage || phase == .sleeveFocused else { return }
        phase = .returning
        token = UUID()
        isPlaying = false
        vinylPivot?.runAction(.fadeOut(duration: 0.35))
        sleeveNode?.runAction(.fadeOut(duration: 0.35))
        glowNode?.runAction(.fadeOut(duration: 0.35))
        schedule(0.55) { [weak self] in
            guard let self else { return }
            self.rebuildDiscovery()
        }
    }

    func replayExtraction() {
        guard let selected else { return }
        let id = selected.id
        phase = .returning
        token = UUID()
        vinylPivot?.removeFromParentNode(); vinylPivot = nil
        glowNode?.removeFromParentNode(); glowNode = nil
        sleeveNode = nil
        scene.background.contents = nil
        let current = id
        schedule(0.35) { [weak self] in
            guard let self else { return }
            self.rebuildDiscovery()
        }
        schedule(0.75) { [weak self] in
            guard let self else { return }
            self.focusAlbum(id: current)
        }
    }

    private func schedule(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            action()
        }
    }
}
