import AVFoundation
import Foundation

// MARK: - MELT IGNITION · procedural score
//
// Everything is synthesised at runtime into one stereo buffer and scheduled on
// a single `AVAudioPlayerNode`. No sample files, no third-party stingers, no
// per-event `Timer`. The buffer is written with the exact offsets that come out
// of `MeltIgnitionCues`, so the THOOM lands on the same frame the spotlight
// strikes, and skipping the film drops the whole buffer at once.

@MainActor
final class MeltIgnitionAudio {
    static let shared = MeltIgnitionAudio()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let reverb = AVAudioUnitReverb()
    private var wired = false
    private var running = false
    private var fadeToken = 0

    private init() {}

    var isRunning: Bool { running }

    // MARK: Public

    func start(timeline: MeltIgnitionTimeline, volume: Double, atHostTime hostTime: UInt64? = nil) {
        guard timeline.total > 0.05 else { return }
        stop(fade: 0, immediately: true)

        guard let buffer = render(timeline: timeline) else { return }
        if !wired {
            engine.attach(player)
            engine.attach(reverb)
            engine.connect(player, to: reverb, format: buffer.format)
            engine.connect(reverb, to: engine.mainMixerNode, format: buffer.format)
            reverb.loadFactoryPreset(.cathedral)
            reverb.wetDryMix = 16
            wired = true
        }
        engine.prepare()
        do { try engine.start() } catch {
            running = false
            return
        }
        player.volume = Float(MeltIgnitionEase.clamp(volume))
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if let hostTime {
            player.play(at: AVAudioTime(hostTime: hostTime))
        } else {
            player.play()
        }
        running = true
    }

    func startOrbital(duration: Double, logoOnly: Bool, volume: Double, atHostTime hostTime: UInt64? = nil) {
        guard duration > 0.05 else { return }
        stop(fade: 0, immediately: true)

        guard let buffer = renderOrbital(duration: duration, logoOnly: logoOnly) else { return }
        if !wired {
            engine.attach(player)
            engine.attach(reverb)
            engine.connect(player, to: reverb, format: buffer.format)
            engine.connect(reverb, to: engine.mainMixerNode, format: buffer.format)
            reverb.loadFactoryPreset(.cathedral)
            reverb.wetDryMix = 22
            wired = true
        }
        engine.prepare()
        do { try engine.start() } catch {
            running = false
            return
        }
        player.volume = Float(MeltIgnitionEase.clamp(volume))
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if let hostTime {
            player.play(at: AVAudioTime(hostTime: hostTime))
        } else {
            player.play()
        }
        running = true
    }

    /// Called on skip, on finish, when the window closes, or when the setting is
    /// switched off mid-fade. A short ramp avoids the click of a hard stop.
    func stop(fade: Double = 0.12, immediately: Bool = false) {
        guard running || wired else { return }
        fadeToken += 1
        let token = fadeToken
        guard !immediately else {
            player.stop()
            engine.stop()
            running = false
            return
        }
        let startVolume = player.volume
        let steps = 8
        for step in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + fade * Double(step) / Double(steps)) { [weak self] in
                guard let self, self.fadeToken == token else { return }
                self.player.volume = startVolume * Float(1 - Double(step) / Double(steps))
                if step == steps {
                    self.player.stop()
                    self.engine.stop()
                    self.running = false
                }
            }
        }
    }

    // MARK: Render

    private func render(timeline: MeltIgnitionTimeline) -> AVAudioPCMBuffer? {
        let sr = 48_000.0
        let frames = Int((timeline.total + 1.7) * sr)
        guard frames > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else { return nil }

        var left = [Double](repeating: 0, count: frames)
        var right = [Double](repeating: 0, count: frames)
        let cues = MeltIgnitionCues(timeline: timeline)
        var rng = LCG(seed: 0x51ED_1A7B)

        // 01 · Sub-bass atmosphere — the unlit room.
        let droneEnd = max(0.85, cues.thoom + 0.30)
        let air = OnePole(cutoff: 240, sr: sr)
        addVoice(&left, &right, sr: sr, start: 0, duration: droneEnd) { t, channel in
            let detune = channel == 0 ? 1.0 : 1.0035
            let body = 0.58 * sin(2 * .pi * 42 * detune * t)
                + 0.26 * sin(2 * .pi * 63 * detune * t + 0.7)
                + 0.11 * sin(2 * .pi * 84 * t + 1.9)
            let env = min(1, t / 0.55) * (1 - MeltIgnitionEase.window(t, droneEnd - 0.42, droneEnd))
            let hiss = air.process(rng.next()) * 0.18
            return (body + hiss) * env * 0.062
        }

        // 02 · Pre-ignition duck — everything leans back 250 ms before the hit.
        let silence = OnePole(cutoff: 180, sr: sr)
        addVoice(&left, &right, sr: sr, start: max(0, cues.thoom - 0.26), duration: 0.30) { t, channel in
            let env = sin(.pi * MeltIgnitionEase.clamp(t / 0.30))
            let noise = silence.process(rng.next()) * (channel == 0 ? 1 : -1)
            return noise * env * 0.012
        }

        // 03 · Spotlight THOOM — relay, low impact, air, metallic ring.
        addVoice(&left, &right, sr: sr, start: cues.thoom, duration: 1.25) { t, channel in
            let glide: Double = 0.45
            let f0 = 68.0, f1 = 33.0
            let k = (f1 - f0) / glide
            let swept = min(t, glide)
            let phase = 2 * .pi * (f0 * swept + 0.5 * k * swept * swept)
            let tailPhase = 2 * .pi * f1 * max(0, t - glide)
            let body = sin(phase + tailPhase) * exp(-t * 2.9) * 0.62
            let sub = sin(2 * .pi * 30 * t) * exp(-t * 4.2) * 0.22
            let strike = rng.next() * exp(-t * 26) * 0.10
            let ring = (sin(2 * .pi * 187 * t) * 0.5
                + sin(2 * .pi * 279 * t + 0.4) * 0.3
                + sin(2 * .pi * 411 * t + 1.1) * 0.2) * exp(-t * 2.1) * 0.09
            let attack = min(1, t / 0.008)
            return (body + sub + strike + ring) * attack * (channel == 0 ? 1 : 0.92)
        }

        // 04 · Brand assembly — three precision latches, one per letter.
        for (index, time) in cues.assemblyTicks.enumerated() {
            let base = [1320.0, 1660.0, 1980.0][min(index, 2)]
            let latch = OnePole(cutoff: 5200, sr: sr)
            addVoice(&left, &right, sr: sr, start: time, duration: 0.14) { t, channel in
                let env = exp(-t * 42)
                let tone = sin(2 * .pi * base * (1 + 0.05 * min(t, 0.05) / 0.05) * t) * 0.55
                let metallic = sin(2 * .pi * base * 2.51 * t) * 0.18
                let tick = latch.process(rng.next()) * exp(-t * 90) * 0.5
                return (tone + metallic + tick) * env * 0.085 * (channel == 0 ? 1 : 0.85)
            }
        }

        // 05 · Crystal resonance — the lockup settles.
        addVoice(&left, &right, sr: sr, start: cues.chime, duration: 1.9) { t, channel in
            let partials: [(Double, Double, Double)] = [
                (880, 1.0, 1.7), (1320, 0.5, 1.25), (1760, 0.36, 0.95),
                (2640, 0.20, 0.60), (3520, 0.12, 0.45)
            ]
            var sum = 0.0
            for (frequency, gain, decay) in partials {
                let detune = channel == 0 ? 1.0 : 1.0018
                sum += sin(2 * .pi * frequency * detune * t) * gain * exp(-t * decay)
            }
            let attack = min(1, t / 0.03)
            return sum * attack * 0.052
        }

        // 06 · Liquid dissolve — air leaving the room as the mark evaporates.
        let band = BandSweep(sr: sr)
        addVoice(&left, &right, sr: sr, start: cues.dissolve, duration: 0.95) { t, channel in
            let p = MeltIgnitionEase.clamp(t / 0.95)
            let cutoff = 320 + 2100 * sin(.pi * p)
            let shape = min(1, t / 0.30) * (1 - MeltIgnitionEase.window(t, 0.55, 0.95))
            let airy = band.process(rng.next(), cutoff: cutoff)
            let glow = sin(2 * .pi * 220 * t) * exp(-t * 1.6) * 0.10
            return (airy * 0.55 + glow) * shape * (channel == 0 ? 1 : -0.9)
        }

        // 07 · Handoff — one low breath that belongs to the library, not the film.
        addVoice(&left, &right, sr: sr, start: cues.dissolve + 0.25,
                 duration: max(0.2, timeline.total - cues.dissolve)) { t, _ in
            let env = MeltIgnitionEase.window(t, 0.05, 0.5) * (1 - MeltIgnitionEase.window(t, 0.75, 1.0))
            return sin(2 * .pi * 55 * t) * env * 0.035
        }

        // Normalise so the setting slider, not the mix, decides loudness.
        var peak = 0.0
        for index in 0..<frames {
            peak = max(peak, abs(left[index]), abs(right[index]))
        }
        let gain = peak > 0.001 ? min(1.0, 0.86 / peak) : 1.0

        guard let channels = buffer.floatChannelData else { return nil }
        for index in 0..<frames {
            channels[0][index] = Float(left[index] * gain)
            channels[1][index] = Float(right[index] * gain)
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        if ProcessInfo.processInfo.environment["MELT_IGNITION_AUDIO_DEBUG"] == "1" {
            FileHandle.standardError.write(
                "IGNITION audio frames=\(frames) seconds=\(String(format: "%.2f", Double(frames) / sr)) peak=\(String(format: "%.3f", peak)) gain=\(String(format: "%.3f", gain))\n"
                    .data(using: .utf8)!)
        }
        return buffer
    }

    private func renderOrbital(duration: Double, logoOnly: Bool) -> AVAudioPCMBuffer? {
        let sr = 48_000.0
        let frames = Int((duration + 1.6) * sr)
        guard frames > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else { return nil }

        var left = [Double](repeating: 0, count: frames)
        var right = [Double](repeating: 0, count: frames)
        var rng = LCG(seed: 0xC415_7A11)

        if !logoOnly {
            // 01 · Cosmic deep-space pad while Earth & sunrise unfold (fades out completely by 0.64 * duration)
            let cosmosDur = duration * 0.645
            let spaceFilter = OnePole(cutoff: 220, sr: sr)
            addVoice(&left, &right, sr: sr, start: 0, duration: cosmosDur) { t, channel in
                let detune = channel == 0 ? 1.0 : 1.0032
                let u = t / max(0.1, duration)
                let riseEnv = MeltIgnitionEase.window(u, 0.0, 0.22) * (1 - MeltIgnitionEase.window(u, 0.50, 0.64))
                let fundamental = 0.54 * sin(2 * .pi * 55.0 * detune * t)
                    + 0.28 * sin(2 * .pi * 82.5 * detune * t + 0.6)
                    + 0.14 * sin(2 * .pi * 110.0 * t + 1.2)
                let shimmerGain = MeltIgnitionEase.window(u, 0.18, 0.42) * (1 - MeltIgnitionEase.window(u, 0.48, 0.62))
                let shimmer = (0.38 * sin(2 * .pi * 220.0 * detune * t) + 0.22 * sin(2 * .pi * 330.0 * t + 0.5)) * shimmerGain
                let air = spaceFilter.process(rng.next()) * 0.12
                return (fundamental + shimmer + air) * riseEnv * 0.068
            }
        }

        // 02 · Pure crystalline glass chord chime strictly as the CRYSTAL logo emerges
        let chimeStart = logoOnly ? duration * 0.12 : duration * 0.67
        addVoice(&left, &right, sr: sr, start: chimeStart, duration: min(2.4, duration - chimeStart + 1.2)) { t, channel in
            let partials: [(Double, Double, Double)] = [
                (587.33, 0.85, 1.35),
                (880.00, 0.92, 1.55),
                (1174.66, 0.52, 1.15),
                (1760.00, 0.30, 0.85),
                (2637.02, 0.14, 0.55)
            ]
            var sum = 0.0
            for (freq, gain, decay) in partials {
                let detune = channel == 0 ? 1.0 : 1.0016
                sum += sin(2 * .pi * freq * detune * t) * gain * exp(-t * decay)
            }
            let attack = min(1.0, t / 0.045)
            return sum * attack * 0.055
        }

        var peak = 0.0
        for index in 0..<frames {
            peak = max(peak, abs(left[index]), abs(right[index]))
        }
        let gain = peak > 0.001 ? min(1.0, 0.82 / peak) : 1.0

        guard let channels = buffer.floatChannelData else { return nil }
        for index in 0..<frames {
            channels[0][index] = Float(left[index] * gain)
            channels[1][index] = Float(right[index] * gain)
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        return buffer
    }

    private func addVoice(_ left: inout [Double], _ right: inout [Double], sr: Double,
                          start: Double, duration: Double,
                          _ sample: (Double, Int) -> Double) {
        let first = max(0, Int(start * sr))
        let last = min(left.count - 1, Int((start + duration) * sr))
        guard last > first else { return }
        for index in first...last {
            let t = Double(index) / sr - start
            let value = sample(t, 0)
            left[index] += value
            right[index] += sample(t, 1)
        }
    }
}

// MARK: - Tiny DSP helpers

private struct LCG {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let value = Double((state >> 11) & 0xFFFF_FFFF) / Double(0xFFFF_FFFF)
        return value * 2 - 1
    }
}

private final class OnePole {
    private let alpha: Double
    private var value = 0.0
    init(cutoff: Double, sr: Double) {
        alpha = 1 - exp(-2 * .pi * cutoff / sr)
    }
    func process(_ input: Double) -> Double {
        value += alpha * (input - value)
        return value
    }
}

/// One-pole low-pass whose cutoff can move per sample; subtracting a second,
/// slower pole turns the pair into a crude band-pass for the dissolve air.
private final class BandSweep {
    private let sr: Double
    private var low = 0.0
    private var slower = 0.0
    init(sr: Double) { self.sr = sr }
    func process(_ input: Double, cutoff: Double) -> Double {
        let alpha = 1 - exp(-2 * .pi * min(cutoff, sr * 0.45) / sr)
        low += alpha * (input - low)
        slower += (alpha * 0.28) * (low - slower)
        return low - slower
    }
}
