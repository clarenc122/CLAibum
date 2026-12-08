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
        case .randomSpatial: return tr("随机空间", "Random Spatial")
        case .floatingGallery: return tr("悬浮画廊", "Floating Gallery")
        case .albumWall: return tr("专辑墙", "Album Wall")
        case .immersiveRoom: return tr("沉浸房间", "Immersive Room")
        }
    }

    /// Compact label for the segmented space switcher.
    var shortTitle: String {
        switch self {
        case .carousel: return tr("环形", "Carousel")
        case .randomSpatial: return tr("随机", "Random")
        case .floatingGallery: return tr("画廊", "Gallery")
        case .albumWall: return tr("专辑墙", "Wall")
        case .immersiveRoom: return tr("沉浸", "Room")
        }
    }

    var symbol: String {
        switch self {
        case .carousel: return "arrow.triangle.2.circlepath"
        case .randomSpatial: return "sparkles"
        case .floatingGallery: return "rectangle.stack"
        case .albumWall: return "square.grid.3x3"
        case .immersiveRoom: return "cube"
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
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
            guard abs(dy) > 0.2 else { return }
            onMagnify?(dy / 90)
            return
        }

        // A mostly sideways two-finger swipe still turns the carousel; a mostly
        // vertical two-finger push tips the whole space like a turntable.
        if abs(dx) > abs(dy) * 1.15, abs(dx) > 0.4 {
            wheelAccum += dx
            let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 85 : 24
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

    private var library: [VinylAlbum] = []
    private var albums: [VinylAlbum] = []
    private var windowStart = 0
    private var visibleCount = 11
    private var albumSlots: [String: Int] = [:]
    private var carouselBusy = false
    private var carouselToken = UUID()
    private var albumNodes: [String: SCNNode] = [:]
    private var artworkImages: [String: NSImage] = [:]
    private var sleeveNode: SCNNode?
    private var vinylPivot: SCNNode?
    private var glowNode: SCNNode?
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
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 30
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
            if self.layout == .carousel { self.stepCarousel(direction) }
            else { self.stepSpace(direction) }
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
        guard phase == .discovering else { return }
        self.layout = layout
        if layout != .carousel { windowStart = 0 }
        rebuildDiscovery()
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

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(calibratedWhite: 0.38, alpha: 1)
        ambient.intensity = 450
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        // A soft counter light behind the stage: without it the reverse side of
        // every sleeve falls to pure black as soon as the space is turned.
        let fill = SCNLight()
        fill.type = .directional
        fill.color = NSColor(calibratedRed: 0.86, green: 0.90, blue: 1, alpha: 1)
        fill.intensity = 300
        fill.castsShadow = false
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.eulerAngles = SCNVector3(-0.35, -2.55, 0)
        scene.rootNode.addChildNode(fillNode)

        accentLight.type = .omni
        accentLight.color = NSColor(calibratedRed: 0.55, green: 0.72, blue: 1, alpha: 1)
        accentLight.intensity = 130
        accentLight.attenuationStartDistance = 2
        accentLight.attenuationEndDistance = 16
        let accentNode = SCNNode()
        accentNode.light = accentLight
        accentNode.position = SCNVector3(-4, 3, 5)
        scene.rootNode.addChildNode(accentNode)

        // Two rims from behind the set, cool on one side and warm on the other.
        // They give each sleeve an edge and a sense of volume, which is what
        // replaced the front headlight: no light is aimed into the artwork any
        // more, the shape is read from the edges and from depth.
        let rimLeft = SCNLight()
        rimLeft.type = .omni
        rimLeft.color = NSColor(calibratedRed: 0.70, green: 0.80, blue: 1, alpha: 1)
        rimLeft.intensity = 300
        rimLeft.attenuationStartDistance = 1
        rimLeft.attenuationEndDistance = 26
        let rimLeftNode = SCNNode()
        rimLeftNode.light = rimLeft
        rimLeftNode.position = SCNVector3(-6.5, 2.6, -3.2)
        scene.rootNode.addChildNode(rimLeftNode)

        let rimRight = SCNLight()
        rimRight.type = .omni
        rimRight.color = NSColor(calibratedRed: 1, green: 0.87, blue: 0.76, alpha: 1)
        rimRight.intensity = 220
        rimRight.attenuationStartDistance = 1
        rimRight.attenuationEndDistance = 26
        let rimRightNode = SCNNode()
        rimRightNode.light = rimRight
        rimRightNode.position = SCNVector3(6.5, 3.0, -2.6)
        scene.rootNode.addChildNode(rimRightNode)

        // A whisper of bounce from low in front, just enough that the face of a
        // sleeve never goes flat black.
        let bounce = SCNLight()
        bounce.type = .omni
        bounce.color = NSColor(calibratedRed: 0.62, green: 0.74, blue: 1, alpha: 1)
        bounce.intensity = 60
        bounce.attenuationStartDistance = 2
        bounce.attenuationEndDistance = 22
        let bounceNode = SCNNode()
        bounceNode.light = bounce
        bounceNode.position = SCNVector3(0, -3.4, 6.5)
        scene.rootNode.addChildNode(bounceNode)

        // No floor plane: the room is a void, so turning the space never reveals
        // a bright horizon or a light pool under the sleeves.
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        if let vinylPivot {
            let target: CGFloat = (isPlaying && phase.isPlaybackStage) ? 2.6 : 0
            velocity += (target - velocity) * 0.055
            if abs(velocity) < 0.01 { velocity = 0 }
            if velocity != 0 || dragging {
                angle += velocity / 30.0
                if !dragging { vinylPivot.eulerAngles.z = angle }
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
        sleeveNode = nil
        scene.background.contents = nil
        albumNodes.values.forEach { $0.removeFromParentNode() }
        albumNodes.removeAll()
        albumSlots.removeAll()
        backArtworkCache.removeAll()
        resetOrbit()
        resetDistance()

        if layout == .carousel {
            buildCarouselWindow()
            return
        }

        // A ring or a cloud reads as clutter past ~20 sleeves; the wall can take
        // the full set because it is a grid.
        let limit: Int = (layout == .albumWall || layout == .floatingGallery) ? 28 : 20
        let visible = Array(library.prefix(limit))
        albums = visible
        let positions = layoutPositions(count: visible.count, layout: layout)
        for (index, album) in visible.enumerated() {
            let node = makeSleeveNode(album: album, size: 1.7)
            node.name = "album:\(album.id)"
            node.position = positions[index]
            node.scale = SCNVector3(0.92, 0.92, 0.92)
            node.opacity = 0
            node.eulerAngles = SCNVector3(Float.random(in: -0.10...0.10),
                                          Float.random(in: -0.45...0.45),
                                          Float.random(in: -0.12...0.12))
            pitchRoot.addChildNode(node)
            albumNodes[album.id] = node

            let delay = Double(index) * 0.035
            node.runAction(.sequence([.wait(duration: delay), .fadeIn(duration: 0.45)]))
            let floatDistance = CGFloat.random(in: 0.06...0.13)
            let floatDuration = Double.random(in: 3.0...5.4)
            let float = SCNAction.sequence([
                .moveBy(x: 0, y: floatDistance, z: 0, duration: floatDuration),
                .moveBy(x: 0, y: -floatDistance, z: 0, duration: floatDuration)
            ])
            node.runAction(.repeatForever(float))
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
        // Nothing is allowed to fade below half opacity, so a sleeve that turns
        // to the far side of the ring stays a sleeve instead of a black slab.
        let x = sin(angle) * 4.20
        let z = 3.05 - (1 - cos(angle)) * 3.10
        let y = 0.62 - cos(angle) * 0.62
        let scale = 0.66 + 0.55 * front
        let yaw = sin(angle) * 0.50
        return (SCNVector3(Float(x), Float(y), Float(z)),
                SCNVector3(Float(scale), Float(scale), Float(scale)),
                0.50 + 0.50 * front,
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

    func stepCarousel(_ direction: Int) {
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
                .move(to: pose.position, duration: 0.55),
                .scale(to: CGFloat(pose.scale.x), duration: 0.55),
                .fadeOpacity(to: pose.opacity, duration: 0.55),
                .rotateTo(x: 0, y: pose.yaw, z: 0, duration: 0.55)
            ]
            actions[0].timingMode = .easeInEaseOut
            node.runAction(.group(actions))
        }

        schedule(0.58) {
            guard self.carouselToken == stepToken else { return }
            if direction > 0 {
                if let front = self.nodeAtSlot(0) {
                    self.removeAlbumNode(front.0, node: front.1)
                }
                self.windowStart = (start + 1) % self.library.count
                for (id, slot) in self.albumSlots {
                    self.albumSlots[id] = (slot - 1 + n) % n
                }
                let newAlbum = self.library[(start + n) % self.library.count]
                self.albums = self.currentWindow()
                self.addCarouselNode(newAlbum, slot: n - 1, fadeIn: true)
            } else {
                if let back = self.nodeAtSlot(n - 1) {
                    self.removeAlbumNode(back.0, node: back.1)
                }
                self.windowStart = (start - 1 + self.library.count) % self.library.count
                for (id, slot) in self.albumSlots {
                    self.albumSlots[id] = (slot + 1) % n
                }
                let newAlbum = self.library[self.windowStart]
                self.albums = self.currentWindow()
                self.addCarouselNode(newAlbum, slot: 0, fadeIn: true)
            }
            self.carouselBusy = false
        }
    }

    private func stepSpace(_ direction: Int) {
        guard phase == .discovering, !locked else { return }
        orbitYaw += CGFloat(direction) * 0.62
        spaceRoot.removeAllActions()
        spaceRoot.runAction(.rotateTo(x: 0, y: orbitYaw, z: 0, duration: 0.55))
    }

    private func removeAlbumNode(_ id: String, node: SCNNode) {
        node.removeAllActions()
        node.removeFromParentNode()
        albumNodes[id] = nil
        albumSlots[id] = nil
    }

    private func currentWindow() -> [VinylAlbum] {
        guard !library.isEmpty else { return [] }
        let n = min(11, library.count)
        return (0..<n).map { library[(windowStart + $0) % library.count] }
    }

    private func layoutPositions(count: Int, layout: VinylLayout) -> [SCNVector3] {
        var result: [SCNVector3] = []
        switch layout {
        case .carousel:
            return []
        case .randomSpatial:
            for i in 0..<count {
                let band = CGFloat(i % 5)
                let x = (-5.4 + band * 2.7) + CGFloat.random(in: -0.55...0.55)
                let y = CGFloat.random(in: -2.6...2.9)
                let z = CGFloat(-1.2 - Double(i % 4) * 1.55) + CGFloat.random(in: -0.35...0.35)
                result.append(SCNVector3(x, y, z))
            }
        case .floatingGallery:
            for i in 0..<count {
                let column = CGFloat(i % 6) - 2.5
                let rowIndex = CGFloat(i / 6)
                let row = 1.72 - rowIndex * 1.34
                let z = CGFloat(-1.7 - Double(i / 6) * 0.5)
                result.append(SCNVector3(column * 1.95, row, z))
            }
        case .albumWall:
            for i in 0..<count {
                let column = CGFloat(i % 5) - 2
                let row = CGFloat(i / 5) - 2
                result.append(SCNVector3(column * 2.55, -row * 1.85 + 0.7, -4.6 + row * 0.35))
            }
        case .immersiveRoom:
            for i in 0..<count {
                let angle = Double(i) / Double(max(count, 1)) * Double.pi * 2
                let radius = 5.6
                result.append(SCNVector3(Float(cos(angle) * radius), Float.random(in: -1.6...2.2), Float(sin(angle) * radius - 2.8)))
            }
        }
        return result
    }

    // MARK: Sleeve

    private func makeSleeveNode(album: VinylAlbum, size: CGFloat) -> SCNNode {
        let box = SCNBox(width: size, height: size, length: 0.11, chamferRadius: 0.018)

        let front = SCNMaterial()
        front.lightingModel = .physicallyBased
        front.diffuse.contents = placeholderArtwork(album)
        // Matte print rather than a mirror: a heavy clear coat was throwing a
        // white sheen across every cover and making the artwork read as blown out.
        front.roughness.contents = NSNumber(value: 0.46)
        front.metalness.contents = NSNumber(value: 0.0)
        front.clearCoat.contents = NSNumber(value: 0.12)
        front.clearCoatRoughness.contents = NSNumber(value: 0.36)
        front.fresnelExponent = 0.8

        let edge = SCNMaterial()
        edge.lightingModel = .physicallyBased
        edge.diffuse.contents = NSColor(calibratedWhite: 0.46, alpha: 0.30)
        edge.roughness.contents = NSNumber(value: 0.28)
        edge.transparency = 0.78

        let back = SCNMaterial()
        back.lightingModel = .physicallyBased
        back.diffuse.contents = backCoverArtwork(album)
        back.roughness.contents = NSNumber(value: 0.46)
        back.metalness.contents = NSNumber(value: 0.0)
        back.clearCoat.contents = NSNumber(value: 0.10)
        back.clearCoatRoughness.contents = NSNumber(value: 0.36)
        back.fresnelExponent = 0.8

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

        // A single thin sheet, far lighter than before, only for the faint sheen
        // at the very edge of the card.
        let glass = SCNBox(width: size - 0.02, height: size - 0.02, length: 0.02, chamferRadius: 0.016)
        let glassMaterial = SCNMaterial()
        glassMaterial.lightingModel = .physicallyBased
        glassMaterial.diffuse.contents = NSColor(calibratedWhite: 0.90, alpha: 0.012)
        glassMaterial.roughness.contents = NSNumber(value: 0.45)
        glassMaterial.metalness.contents = NSNumber(value: 0.0)
        glassMaterial.transparency = 0.05
        glassMaterial.blendMode = .alpha
        glassMaterial.writesToDepthBuffer = false
        glass.materials = [glassMaterial]
        let glassNode = SCNNode(geometry: glass)
        glassNode.position = SCNVector3(0, 0, 0.068)
        node.addChildNode(glassNode)

        if let image = artworkImage(album) {
            front.diffuse.contents = image
        } else {
            loadArtwork(for: album, front: front, back: back)
        }
        Self.fitPrint(front)
        Self.fitPrint(back)
        return node
    }

    /// A faint self-lit layer so the printed artwork stays readable on covers
    /// that face away from the key light, without flattening the 3D shading.
    private static func fitPrint(_ material: SCNMaterial) {
        material.emission.contents = material.diffuse.contents
        material.emission.intensity = 0.07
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

        let pivot = makeVinylNode(album: album)
        pivot.position = SCNVector3(-1.4, -0.1, 2.45)
        pivot.scale = SCNVector3(0.86, 0.86, 0.86)
        pivot.opacity = 0
        scene.rootNode.addChildNode(pivot)
        vinylPivot = pivot
        angle = 0
        velocity = 0

        let sleeveMove = SCNAction.group([
            .move(to: SCNVector3(-1.85, -0.05, 2.45), duration: 1.35),
            .scale(to: 0.92, duration: 1.35),
            .rotateTo(x: 0, y: -0.24, z: 0.03, duration: 1.35)
        ])
        sleeveMove.timingMode = .easeInEaseOut
        sleeve.runAction(sleeveMove)

        let rawScale = UserDefaults.standard.object(forKey: "spaceVinylScale") as? Double ?? 1.0
        let vinylScale = CGFloat(min(1.20, max(0.85, rawScale)))
        let emerge = SCNAction.sequence([
            .wait(duration: 0.18),
            .fadeIn(duration: 0.42),
            .group([
                .move(to: SCNVector3(0.58, 0.02, 3.05), duration: 1.25),
                .scale(to: 1.46 * vinylScale, duration: 1.25)
            ])
        ])
        emerge.timingMode = .easeInEaseOut
        pivot.runAction(emerge)

        schedule(1.55) {
            guard self.token == currentToken else { return }
            self.phase = self.isPlaying ? .playing : .vinylExtracted
            self.locked = false
        }
    }

    private func makeVinylNode(album: VinylAlbum) -> SCNNode {
        let pivot = SCNNode()
        pivot.name = "vinyl"

        let record = SCNNode()
        record.eulerAngles.x = .pi / 2

        let disc = SCNCylinder(radius: 1.0, height: 0.052)
        disc.radialSegmentCount = 160
        let groove = SCNMaterial()
        groove.lightingModel = .physicallyBased
        groove.diffuse.contents = grooveTexture()
        groove.normal.contents = grooveNormalTexture()
        groove.normal.intensity = 0.55
        groove.roughness.contents = NSNumber(value: 0.28)
        groove.metalness.contents = NSNumber(value: 0.24)
        groove.specular.contents = NSColor(calibratedWhite: 0.45, alpha: 1)
        groove.clearCoat.contents = NSNumber(value: 0.40)
        let side = SCNMaterial()
        side.lightingModel = .physicallyBased
        side.diffuse.contents = NSColor(calibratedWhite: 0.018, alpha: 1)
        side.roughness.contents = NSNumber(value: 0.30)
        disc.materials = [side, groove, groove]
        let discNode = SCNNode(geometry: disc)
        record.addChildNode(discNode)

        let label = SCNCylinder(radius: 0.315, height: 0.058)
        let labelMaterial = SCNMaterial()
        labelMaterial.lightingModel = .physicallyBased
        labelMaterial.diffuse.contents = labelArtwork(album, side: "A")
        labelMaterial.roughness.contents = NSNumber(value: 0.22)
        labelMaterial.clearCoat.contents = NSNumber(value: 0.35)
        let labelBackMaterial = SCNMaterial()
        labelBackMaterial.lightingModel = .physicallyBased
        labelBackMaterial.diffuse.contents = labelArtwork(album, side: "B")
        labelBackMaterial.roughness.contents = NSNumber(value: 0.22)
        labelBackMaterial.clearCoat.contents = NSNumber(value: 0.35)
        let labelSide = SCNMaterial()
        labelSide.diffuse.contents = NSColor(calibratedWhite: 0.05, alpha: 1)
        label.materials = [labelSide, labelMaterial, labelBackMaterial]
        let labelNode = SCNNode(geometry: label)
        labelNode.position = SCNVector3(0, 0.030, 0)
        record.addChildNode(labelNode)

        let hole = SCNCylinder(radius: 0.045, height: 0.068)
        let holeMaterial = SCNMaterial()
        holeMaterial.diffuse.contents = NSColor(calibratedWhite: 0.005, alpha: 1)
        holeMaterial.lightingModel = .constant
        hole.materials = [holeMaterial]
        let holeNode = SCNNode(geometry: hole)
        holeNode.position = SCNVector3(0, 0.032, 0)
        record.addChildNode(holeNode)

        let rim = SCNTorus(ringRadius: 1.0, pipeRadius: 0.022)
        let rimMaterial = SCNMaterial()
        rimMaterial.lightingModel = .physicallyBased
        rimMaterial.diffuse.contents = NSColor(calibratedWhite: 0.08, alpha: 1)
        rimMaterial.metalness.contents = NSNumber(value: 0.35)
        rim.materials = [rimMaterial]
        let rimNode = SCNNode(geometry: rim)
        record.addChildNode(rimNode)

        pivot.addChildNode(record)
        return pivot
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
        accentLight.intensity = 380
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

    private func schedule(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: action)
    }
}
