import Foundation
import AVFoundation

@main struct RegressionVerify {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ name: String) {
            precondition(condition(), name); checks += 1; print("PASS: \(name)")
        }
        let legacy = try JSONDecoder().decode(AudioFXConfig.self, from: Data(#"{"surroundMode":"9d"}"#.utf8))
        check(legacy.surroundMode == "9d" && legacy.infinityPeriod == 7.2, "legacy mixes retain their mode")
        var pulse = legacy
        pulse.surroundMode = "infinity"
        pulse.infinityReturnMode = "9d"
        pulse.infinityPeriod = 4
        pulse.autoLoudness = false
        pulse.clamp()
        let reloaded = try JSONDecoder().decode(AudioFXConfig.self, from: JSONEncoder().encode(pulse))
        check(reloaded == pulse && reloaded.needsOnlineNativeDSP, "Infinity settings and previous mode persist")
        let orbit = renderPulse(pulse, frequency: 1200)
        check(orbit.right > orbit.left * 6, "Infinity first pass favors the right ear")
        check(orbit.returnLeft > orbit.returnRight * 6, "Infinity second pass favors the left ear")
        let bass = renderPulse(pulse, frequency: 55)
        pulse.infinityPulse = 0
        let flatBass = renderPulse(pulse, frequency: 55)
        check(bass.contrast > flatBass.contrast * 1.6, "Infinity pulse adds measurable bass contrast")
        pulse.infinityPeriod = -1
        pulse.infinityReturnMode = "infinity"
        pulse.infinityStrength = .nan
        pulse.infinityPulse = 5
        pulse.clamp()
        check(pulse.infinityPeriod == 4 && pulse.infinityPulse == 1 && pulse.infinityStrength.isFinite
            && pulse.infinityReturnMode == "off", "invalid Infinity parameters are bounded")

        var q = QueueState(ids: ["a", "a", "b"])
        check(q.advance() == "a" && q.index == 1, "duplicate queue occurrence advances")
        check(q.advance() == "b" && q.index == 2, "duplicate queue does not loop")
        check(q.advance() == nil, "queue stops at end")
        q.repeatMode = .all; check(q.advance() == "a", "repeat all wraps")
        q.repeatMode = .one; check(q.advance() == "a" && q.index == 0, "automatic repeat one")
        check(q.advance(automatic: false) == "a" && q.index == 1, "manual next ignores repeat one")
        q.index = 999; check(q.advance() == "b", "stale queue index is normalized")
        check(MotionMath.clamp(CGPoint(x: -30, y: 200), width: 260, height: 150) == CGPoint(x: 0, y: 150), "pointer remains inside panel")
        check(MotionMath.particle(index: 1, age: 0.1).opacity > 0.8, "particles visible after click")
        check(MotionMath.particle(index: 1, age: 1.3).opacity == 0, "particles finish without persistent redraw")
        let early = MotionMath.particle(index: 1, age: 0.1)
        let later = MotionMath.particle(index: 1, age: 0.7)
        check(abs(later.x) > abs(early.x), "particles travel outward")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MELT-regression-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
        let second = root.appendingPathComponent("second.wav")
        try FileManager.default.copyItem(at: fixture, to: second)
        let a = Track(path: fixture.path, title: "A", artist: "Test", album: "Test", duration: 24, artwork: nil)
        let b = Track(path: second.path, title: "B", artist: "Test", album: "Test", duration: 24, artwork: nil)
        let player = Player(); player.volume = 0
        player.play(a, in: [a, a, b]); player.next(); check(player.state.index == 1, "Player retains duplicate occurrence index")
        player.next(); check(player.state.index == 2 && player.current?.id == b.id, "Player reaches next distinct track")
        player.state.repeatMode = .one; player.play(at: 0); player.next(); check(player.state.index == 1, "manual next during repeat one works")
        player.next(automatic: true); check(player.state.index == 2 && player.current?.id == b.id, "natural track end ignores repeat one and advances")
        player.seek(-50); check(player.progress == 0, "negative seek clamped")
        player.seek(.nan); check(player.progress == 0, "nonfinite seek ignored")
        player.seek(999); check(player.progress == 24, "seek past duration clamped")
        player.play(a, in: [a, a, b]); player.next()
        player.seek(0); player.shuffle = true; check(player.state.index == 1 && player.queue[1].id == a.id, "shuffle preserves active occurrence")
        player.shuffle = false; player.remove(at: 0); check(player.state.index == 0 && player.queue.count == 2, "removing earlier entry preserves current index")
        player.play(b, in: [a, b]); player.state.repeatMode = .off; player.next(); check(player.current?.id == b.id && player.state.index == 1, "manual next at queue end does not reset")
        player.pause()
        let context = try ModelContext(directory: root.appendingPathComponent("library"))
        a.favorite = true; context.insert(a); try context.save()
        let restored = try ModelContext(directory: root.appendingPathComponent("library"))
        check(restored.tracks.count == 1 && restored.tracks[0].favorite, "favorites persist across reload")
        try Data("broken-json".utf8).write(to: context.url)
        let recovered = try ModelContext(directory: root.appendingPathComponent("library"))
        check(recovered.tracks.isEmpty && recovered.recoveryMessage != nil, "corrupt library recovers without crash")
        let backups = try FileManager.default.contentsOfDirectory(at: context.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        check(backups.contains { $0.lastPathComponent.hasPrefix("library-damaged-") }, "corrupt data retained in backup")

        // MELT CORE 4.0 state machine priority & cancellation checks
        let core = MeltCoreController()
        check(core.resolved == .idle, "MELT CORE starts in idle state")
        core.isHovered = true
        check(core.resolved == .hovered, "MELT CORE enters hovered state")
        core.toggleNowPlaying()
        check(core.resolved == .nowPlaying, "MELT CORE pinned nowPlaying overrides hover")
        core.reportVolume(0.64)
        check(core.resolved == .volumeChanging(64), "MELT CORE transient volume feedback overrides nowPlaying")
        core.isActivelyDraggingSeek = true
        check(core.resolved == .seeking, "MELT CORE active user seeking holds highest priority")
        core.reportTrack(id: "song-1", hasRealTrack: true)
        core.reportTrack(id: "song-2", hasRealTrack: true)
        check(core.resolved == .seeking, "MELT CORE track change never interrupts active seek drag")
        core.finishSeekingDrag()
        core.isSeeking = false
        core.pinnedNowPlaying = false
        core.isHovered = false
        core.syncExternal(loading: nil, status: nil)

        // MARK: MELT IGNITION — one timeline drives picture and sound.

        let ignition = MeltIgnitionTimeline.make(mode: .full, speed: .standard)
        check(abs(ignition.total - 4.20) < 0.0001, "ignition full cut lands on 4.2 s")
        check(ignition.stage(at: 0) == .void, "ignition starts in the void")
        check(ignition.stage(at: 1.61) == .ignition, "ignition stage follows the welcome")
        check(ignition.stage(at: 4.20) == .handoff && ignition.isFinished(at: 4.20), "ignition finishes on handoff")
        check(zip(ignition.spans, ignition.spans.dropFirst()).allSatisfy { $0.end <= $1.start + 0.0001 }, "ignition stages never overlap")
        check(ignition.progress(.welcome, at: -1) == 0 && ignition.progress(.welcome, at: 99) == 1, "ignition progress is clamped")

        let lite = MeltIgnitionTimeline.make(mode: .lite)
        let logo = MeltIgnitionTimeline.make(mode: .logoOnly)
        let direct = MeltIgnitionTimeline.make(mode: .direct)
        check(lite.total < ignition.total && lite.total > 1.5, "lite cut keeps the beats but shortens them")
        check(!logo.contains(.assembly) && logo.contains(.ignition), "logo-only cut drops the assembly")
        check(direct.total == 0 && !direct.contains(.ignition), "direct mode has no film at all")
        check(MeltIgnitionTimeline.make(mode: .full, speed: .fast).total < ignition.total,
              "fast preset is shorter than standard")
        check(MeltIgnitionTimeline.make(mode: .full, speed: .cinematic).total > ignition.total,
              "cinematic preset is longer than standard")

        let cues = MeltIgnitionCues(timeline: ignition)
        check(abs(cues.thoom - ignition.span(.ignition)!.start) < 0.0001, "THOOM sits on the ignition frame")
        check(cues.assemblyTicks.count == 3, "three assembly latches for E, L, T")
        if let assembly = ignition.span(.assembly) {
            check(cues.assemblyTicks.allSatisfy { $0 > assembly.start && $0 < assembly.end },
                  "assembly latches stay inside the assembly window")
            check(zip(cues.assemblyTicks, cues.assemblyTicks.dropFirst()).allSatisfy { $0 < $1 },
                  "assembly latches are strictly ordered")
        }
        check(cues.chime > cues.thoom && cues.dissolve > cues.chime, "chime precedes the dissolve")
        check(MeltIgnitionEase.pulse(0, in: 0.1, full: 0.3, down: 0.7, out: 0.9) == 0, "fade envelope starts dark")
        check(abs(MeltIgnitionEase.pulse(0.9, in: 0.1, full: 0.3, down: 0.7, out: 0.9)) < 0.0001, "fade envelope ends dark")
        check(MeltIgnitionEase.smootherstep(-1) == 0 && MeltIgnitionEase.smootherstep(2) == 1, "easing is clamped")

        // MELT NEXT Generation II: Presets, Config JSON, Aura race cancellation, Library Health, Sleep End-of-Track
        check(MeltVisualPreset.allCases.count == 10, "10 Chapter 14 visual presets present")
        check(MeltVisualPreset.resolve("halo") == .aura, "legacy preset 'halo' migrates to aura")
        check(MeltVisualPreset.resolve("aether") == .signature, "legacy preset 'aether' migrates to signature")
        check(MeltVisualPreset.resolve("performance") == .eco, "legacy preset 'performance' migrates to eco")

        let dirtyConfig = MeltVisualConfiguration(
            version: 99,
            appearance: "broken",
            materialMode: "unknown",
            glowLevel: "unknown",
            visualQuality: "unknown",
            particleMode: "unknown",
            pointerMode: "unknown",
            auraEnabled: true,
            appBrightness: 9.0,
            auraDiffusion: -2.0,
            auraSaturation: 5.0,
            crystalTransmittance: 9.0,
            crystalHaze: -1.0,
            crystalSpecular: 8.0,
            crystalElasticity: 3.0,
            spaceCoverScale: 4.0,
            spaceReflection: 2.0
        )
        let clamped = dirtyConfig.validated()
        check(clamped.appearance == "dark" && clamped.crystalTransmittance == 1.0 && clamped.crystalHaze == 0.0,
              "visual configuration validation clamps out-of-range fields")
        let encoded = try JSONEncoder().encode(clamped)
        let jsonText = String(data: encoded, encoding: .utf8) ?? ""
        check(!jsonText.localizedCaseInsensitiveContains("cookie") && !jsonText.localizedCaseInsensitiveContains("musicAccounts"),
              "visual config export contains zero sensitive account data")
        let roundTrip = try JSONDecoder().decode(MeltVisualConfiguration.self, from: encoded)
        check(roundTrip == clamped, "visual configuration JSON round-trips cleanly")

        let coord = MeltAuraCoordinator()
        let t1 = coord.beginAsyncGeneration()
        let t2 = coord.beginAsyncGeneration()
        check(!coord.commitIfCurrent(t1, colors: .fallback), "stale aura generation token is rejected")
        check(coord.commitIfCurrent(t2, colors: .fallback), "latest aura generation token commits")

        let ghostTrack = Track(path: "/nonexistent/melt-missing-\(UUID().uuidString).wav", title: "Dup", artist: "Artist", album: "Alb", duration: -5, artwork: nil)
        let dupTrack = Track(path: fixture.path, title: "dup", artist: "artist", album: "Alb", duration: 12, artwork: nil)
        let health = LibraryHealthReport.scan([ghostTrack, dupTrack])
        check(health.totalTracks == 2 && health.missingFileIDs == [ghostTrack.id] && health.missingArtworkCount == 2 && health.duplicateCount == 1 && health.invalidDurationCount == 1,
              "non-destructive LibraryHealthReport accurately flags missing files, missing art, duplicates, and invalid durations")

        player.play(a, in: [a, b])
        var stoppedBySleep = false
        player.shouldStopOnAutomaticTrackEnd = { stoppedBySleep = true; return true }
        player.next(automatic: true)
        check(stoppedBySleep && !player.playing, "shouldStopOnAutomaticTrackEnd stops automatic track advance cleanly")
        player.shouldStopOnAutomaticTrackEnd = nil

        // AURA 4.0 — directional diffusion, exposure compensation, light memory.
        check(abs(auraEllipticalFalloff(dx: 0, dy: 0, rx: 1, ry: 1) - 1) < 1e-9,
              "elliptical falloff peaks at the light centre")
        let along = auraEllipticalFalloff(dx: 0.5, dy: 0, rx: 1, ry: 0.4)
        let across = auraEllipticalFalloff(dx: 0, dy: 0.5, rx: 1, ry: 0.4)
        check(along > across * 3, "elliptical falloff is directional, not a circular blob")
        check(auraEllipticalFalloff(dx: 2, dy: 2, rx: 1, ry: 1) < 0.01,
              "elliptical falloff decays to nothing far from the source")
        let rotated = auraEllipticalFalloff(dx: 0, dy: 0.5, rx: 1, ry: 0.4, angle: .pi / 2)
        check(abs(rotated - along) < 1e-6, "rotating the ellipse swaps its axes")
        check(auraExposureCompensation(luminance: 0.95) < auraExposureCompensation(luminance: 0.70),
              "bright artwork compresses ambient exposure monotonically")
        check(auraExposureCompensation(luminance: 0.70) < 1, "bright artwork never passes full exposure")
        check(auraExposureCompensation(luminance: 0.02) < auraExposureCompensation(luminance: 0.10),
              "dark artwork stays restrained instead of forcing a halo")
        check(auraExposureCompensation(luminance: 0.4) == 1, "mid-range artwork passes exposure untouched")
        check(auraExposureCompensation(luminance: 0) >= 0.35 && auraExposureCompensation(luminance: 1) >= 0.55,
              "exposure compensation stays inside safe bounds")
        var spring = AuraSpring(value: 0)
        for _ in 0..<600 { spring.step(target: 1, dt: 1.0 / 60, omega: 6) }
        check(spring.settled(target: 1), "critically damped aura spring settles on target")
        var moving = AuraSpring(value: 0)
        for _ in 0..<10 { moving.step(target: 1, dt: 1.0 / 60, omega: 6) }
        let vBefore = moving.velocity
        moving.step(target: 0.2, dt: 1.0 / 60, omega: 6)
        check(moving.velocity > 0 && moving.velocity < vBefore,
              "mid-flight retarget preserves velocity instead of restarting")
        var mem = AuraEnvironmentMemory(r: 0.1, g: 0.2, b: 0.3)
        for _ in 0..<600 { mem.step(target: (0.8, 0.4, 0.2), dt: 1.0 / 60, omega: 6) }
        check(mem.settled(target: (0.8, 0.4, 0.2)), "environment memory converges to the new artwork")

        // CRYSTAL 5.0 — thickness, bevel AA, Fresnel, curvature, rim bounds.
        check(crystalThicknessProfile(distanceToEdge: 0, edgeWidth: 2) == 1,
              "optical thickness peaks at the glass edge")
        check(crystalThicknessProfile(distanceToEdge: 2, edgeWidth: 2) == 0,
              "optical thickness vanishes at the clear centre")
        check(crystalThicknessProfile(distanceToEdge: 0.5, edgeWidth: 2)
              > crystalThicknessProfile(distanceToEdge: 1.2, edgeWidth: 2),
              "optical thickness decays monotonically inward")
        check(crystalBevelCoverage(distanceField: -0.5, pixelWidth: 0.5) == 0
              && crystalBevelCoverage(distanceField: 0.5, pixelWidth: 0.5) == 1
              && abs(crystalBevelCoverage(distanceField: 0, pixelWidth: 0.5) - 0.5) < 1e-9,
              "subpixel bevel coverage spans 0...1 across one pixel")
        check(abs(crystalFresnel(cosTheta: 1, f0: 0.04) - 0.04) < 1e-9
              && abs(crystalFresnel(cosTheta: 0, f0: 0.04) - 1) < 1e-9,
              "Schlick Fresnel hits f0 head-on and 1 at grazing")
        let cornerBoost = crystalCurvatureBoost(u: 0.05, v: 0.05, cornerFraction: 0.22)
        let edgeBoost = crystalCurvatureBoost(u: 0.5, v: 0.02, cornerFraction: 0.22)
        check(cornerBoost > edgeBoost && edgeBoost == 1,
              "curvature concentrates reflection at corners, not straight edges")
        check(crystalMix((0, 0, 0), (1, 1, 1), t: 0) == (0, 0, 0)
              && crystalMix((0, 0, 0), (1, 1, 1), t: 1) == (1, 1, 1),
              "environment rim mix endpoints are exact")
        let rimCorner = crystalRimAlpha(edgeReflection: 1, curvature: cornerBoost, fresnel: 0.15)
        let rimEdge = crystalRimAlpha(edgeReflection: 1, curvature: edgeBoost, fresnel: 0.15)
        check(rimCorner > rimEdge, "rim alpha is curvature-aware")
        check(crystalRimAlpha(edgeReflection: 1, curvature: cornerBoost, fresnel: 1) <= 0.60,
              "rim highlight is capped and can never become a white outline")
        check(crystalRimAlpha(edgeReflection: 0, curvature: cornerBoost, fresnel: 0.15) == 0,
              "edge reflection slider at zero removes the rim")

        // FIELD 2.0 — continuous flow, gentle pointer push, spring-back memory.
        let f0 = meltFlowField(x: 0.3, y: 0.7, t: 10)
        let f1 = meltFlowField(x: 0.3, y: 0.7, t: 10.016)
        check(abs(f0.0) < 1.5 && abs(f0.1) < 1.5, "curl flow stays bounded")
        check(abs(f0.0 - f1.0) < 0.2 && abs(f0.1 - f1.1) < 0.2, "flow is temporally coherent across a frame")
        check(meltPointerPush(dx: 100, dy: 0, reach: 74) == (0, 0), "pointer push is exactly zero beyond reach")
        let near = meltPointerPush(dx: 10, dy: 0, reach: 74)
        let far = meltPointerPush(dx: 60, dy: 0, reach: 74)
        check(near.0 > far.0 && far.0 > 0, "pointer push decays smoothly with distance")
        let psim = MeltParticleSim(unitHomes: [(0.5, 0.5), (0.2, 0.8), (0.8, 0.3)])
        check(psim.count == 3, "particle sim pool matches its homes")
        for _ in 0..<60 {
            psim.step(dt: 1.0 / 45, t: 1, sizeX: 400, sizeY: 400, originX: 0, originY: 0,
                      pointer: CGPoint(x: 200, y: 200), reach: 90, push: 150,
                      driftAmp: 2, stiffness: 30, damping: 9.5)
        }
        let pushed = psim.offset(0)
        check(abs(pushed.0) + abs(pushed.1) > 1, "pointer gently displaces nearby particles")
        for _ in 0..<300 {
            psim.step(dt: 1.0 / 45, t: 1, sizeX: 400, sizeY: 400, originX: 0, originY: 0,
                      pointer: nil, reach: 90, push: 150,
                      driftAmp: 2, stiffness: 30, damping: 9.5)
        }
        let back = psim.offset(0)
        check(abs(back.0) + abs(back.1) < 3, "particles spring back home once the pointer leaves")

        print("\(checks) regression checks passed")
    }

    // Send identical tones to both ears in small blocks. Compare equal-duration
    // windows at each lateral pass and the rear of the orbit.
    private static func renderPulse(_ fx: AudioFXConfig, frequency: Double)
        -> (left: Double, right: Double, returnLeft: Double, returnRight: Double, contrast: Double) {
        let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 2)!
        let n = Int(fx.infinityPeriod * format.sampleRate)
        let dsp = TapDSPProcessor()
        dsp.prepare(format: format.streamDescription.pointee)
        let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n))!
        pcm.frameLength = pcm.frameCapacity
        let channels = pcm.floatChannelData!
        for i in 0..<n {
            let tone = 0.08 * Float(sin(2 * Double.pi * frequency * Double(i) / format.sampleRate))
            channels[0][i] = tone
            channels[1][i] = tone
        }
        for i in stride(from: 0, to: n, by: 512) {
            dsp.processFrames(left: channels[0] + i, right: channels[1] + i, stride: 1,
                              frameCount: min(512, n - i), config: fx)
        }
        func energy(_ channel: Int, _ center: Int) -> Double {
            var sum = 0.0
            for i in (center - 1200)..<(center + 1200) {
                let x = Double(channels[channel][i])
                sum += x * x
            }
            return sum
        }
        let left = energy(0, n / 4)
        let right = energy(1, n / 4)
        let rear = energy(0, n / 2) + energy(1, n / 2)
        return (left, right, energy(0, n * 3 / 4), energy(1, n * 3 / 4), (left + right) / rear)
    }
}
