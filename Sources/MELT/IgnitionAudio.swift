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
        startStyled(duration: duration, style: .orbital, logoStartU: 0.665, logoOnly: logoOnly, volume: volume, atHostTime: hostTime)
    }

    func startStyled(
        duration: Double,
        style: MeltIgnitionStyle,
        logoStartU: Double,
        logoOnly: Bool,
        volume: Double,
        atHostTime hostTime: UInt64? = nil
    ) {
        guard duration > 0.05 else { return }
        stop(fade: 0, immediately: true)

        guard let buffer = renderStyled(duration: duration, style: style, logoStartU: logoStartU, logoOnly: logoOnly) else { return }
        if !wired {
            engine.attach(player)
            engine.attach(reverb)
            engine.connect(player, to: reverb, format: buffer.format)
            engine.connect(reverb, to: engine.mainMixerNode, format: buffer.format)
            reverb.loadFactoryPreset(.cathedral)
            reverb.wetDryMix = style == .grandOdyssey ? 28 : 22
            wired = true
        } else {
            reverb.wetDryMix = style == .grandOdyssey ? 28 : 22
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

    private func renderStyled(duration: Double, style: MeltIgnitionStyle, logoStartU: Double, logoOnly: Bool) -> AVAudioPCMBuffer? {
        let sr = 48_000.0
        let frames = Int((duration + 1.8) * sr)
        guard frames > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else { return nil }

        var left = [Double](repeating: 0, count: frames)
        var right = [Double](repeating: 0, count: frames)
        var rng = LCG(seed: 0xC415_7A11)

        if !logoOnly {
            let preLogoEnd = duration * max(0.2, logoStartU - 0.025)
            let spaceFilter = OnePole(cutoff: 220, sr: sr)

            switch style {
            case .grandOdyssey:
                // 1. Exclusive 「人未到，寒芒先到」 Opening Cold-Blade Unsheathing Shimmer + Counter-Slash
                addColdBladeGleamVoice(&left, &right, sr: sr, start: max(0.03, duration * 0.012), duration: 0.92, gainScale: 1.0, seed: 0xB1AD_E001)
                addColdBladeGleamVoice(&left, &right, sr: sr, start: duration * 0.082, duration: 0.75, gainScale: 0.68, seed: 0xB1AD_E002)

                // Deep obsidian harmonic bed + Act III architectural glass pad
                addVoice(&left, &right, sr: sr, start: 0, duration: preLogoEnd) { t, channel in
                    let detune = channel == 0 ? 1.0 : 1.0028
                    let u = t / max(0.1, duration)
                    let env = MeltIgnitionEase.window(u, 0.0, 0.14) * (1 - MeltIgnitionEase.window(u, logoStartU - 0.07, logoStartU - 0.025))
                    let sub = 0.52 * sin(2 * .pi * 49.0 * detune * t)
                        + 0.28 * sin(2 * .pi * 73.42 * detune * t + 0.5)
                        + 0.14 * sin(2 * .pi * 98.0 * t + 1.1)
                    let padEnv = MeltIgnitionEase.pulse(u, in: 0.36, full: 0.46, down: 0.60, out: 0.70)
                    let pad = (0.34 * sin(2 * .pi * 196.0 * detune * t)
                        + 0.28 * sin(2 * .pi * 246.94 * detune * t + 0.3)
                        + 0.24 * sin(2 * .pi * 293.66 * t + 0.8)
                        + 0.18 * sin(2 * .pi * 369.99 * detune * t + 1.4)) * padEnv
                    let air = spaceFilter.process(rng.next()) * 0.08
                    return (sub + pad + air) * env * 0.060
                }

                // Act II horology crystalline pings
                let droplets: [(Double, Double)] = [
                    (0.19, 587.33), (0.24, 739.99), (0.29, 880.00), (0.34, 1174.66)
                ]
                for (uMark, freq) in droplets {
                    addVoice(&left, &right, sr: sr, start: duration * uMark, duration: 2.2) { t, channel in
                        let detune = channel == 0 ? 1.0 : 1.0014
                        let tone = sin(2 * .pi * freq * detune * t) * exp(-t * 1.65)
                            + 0.35 * sin(2 * .pi * freq * 2.0 * t) * exp(-t * 2.8)
                        return tone * min(1.0, t / 0.016) * 0.032
                    }
                }

                // Act IV convergence rise into vacuum silence
                let convStart = duration * 0.57
                let convDur = max(0.5, duration * 0.17)
                addVoice(&left, &right, sr: sr, start: convStart, duration: convDur) { t, channel in
                    let p = MeltIgnitionEase.clamp(t / convDur)
                    let freq = 220.0 + 330.0 * MeltIgnitionEase.smootherstep(p)
                    let detune = channel == 0 ? 1.0 : 1.0022
                    return sin(2 * .pi * freq * detune * t) * sin(p * .pi) * 0.028
                }

                // Exclusive cold-slit glint right before CLAibum logo
                addColdBladeGleamVoice(&left, &right, sr: sr, start: max(0, duration * (logoStartU - 0.045)), duration: 0.72, gainScale: 0.78, seed: 0xB1AD_E099)

            case .orbital:
                // 2. Pure IMAX Deep-Space Planetary Horizon Swell (zero blade sound)
                addVoice(&left, &right, sr: sr, start: 0, duration: preLogoEnd) { t, channel in
                    let detune = channel == 0 ? 1.0 : 1.0030
                    let u = t / max(0.1, duration)
                    let env = MeltIgnitionEase.window(u, 0.0, 0.22) * (1 - MeltIgnitionEase.window(u, logoStartU - 0.14, logoStartU - 0.02))
                    let sub = 0.56 * sin(2 * .pi * 55.0 * detune * t)
                        + 0.30 * sin(2 * .pi * 82.41 * detune * t + 0.5)
                        + 0.16 * sin(2 * .pi * 110.0 * t + 1.1)
                    let dawnBloom = MeltIgnitionEase.pulse(u, in: 0.18, full: 0.42, down: 0.50, out: logoStartU - 0.04)
                    let strings = (0.36 * sin(2 * .pi * 220.0 * detune * t)
                        + 0.24 * sin(2 * .pi * 329.63 * detune * t + 0.4)
                        + 0.16 * sin(2 * .pi * 440.0 * t + 0.9)) * dawnBloom
                    let air = spaceFilter.process(rng.next()) * 0.10
                    return (sub + strings + air) * env * 0.064
                }

            case .liquidGlass:
                // 3. 「无限流 · 维度回廊」 Hypnotic Infinite Recursive Pulse & Shepard-Like Ascending Fifths
                addVoice(&left, &right, sr: sr, start: 0, duration: preLogoEnd) { t, channel in
                    let detune = channel == 0 ? 1.0 : 1.0024
                    let u = t / max(0.1, duration)
                    let env = MeltIgnitionEase.window(u, 0.0, 0.14) * (1 - MeltIgnitionEase.window(u, logoStartU - 0.10, logoStartU - 0.015))
                    // Continuous octave-blended Shepard glide creating an endless forward dive illusion
                    let cycle = fmod(t * 0.22, 1.0)
                    let fA = 110.0 * pow(2.0, cycle)
                    let fB = 220.0 * pow(2.0, cycle)
                    let wA = sin(cycle * .pi)
                    let wB = sin(fmod(cycle + 0.5, 1.0) * .pi)
                    let shepard = (sin(2 * .pi * fA * detune * t) * wA + sin(2 * .pi * fB * detune * t) * wB) * 0.38
                    let sub = 0.48 * sin(2 * .pi * 65.41 * detune * t) + 0.22 * sin(2 * .pi * 98.0 * t + 0.6)
                    return (sub + shepard) * env * 0.058
                }
                // Accelerating crystalline portal-passing chimes
                let portalMarks: [(Double, Double)] = [
                    (0.06, 523.25), (0.16, 659.25), (0.25, 783.99), (0.33, 1046.50),
                    (0.40, 1318.51), (0.46, 1567.98), (0.52, 2093.00)
                ]
                for (idx, (uMark, freq)) in portalMarks.enumerated() {
                    let panL = idx % 2 == 0 ? 1.0 : 0.72
                    let panR = idx % 2 == 0 ? 0.72 : 1.0
                    addVoice(&left, &right, sr: sr, start: duration * uMark, duration: 1.4) { t, channel in
                        let env = min(1.0, t / 0.012) * exp(-t * 2.4)
                        let tone = sin(2 * .pi * freq * t) + 0.28 * sin(2 * .pi * freq * 1.5 * t)
                        return tone * env * (channel == 0 ? panL : panR) * 0.028
                    }
                }

            case .acousticWave:
                // 4. 「声雕 · 克拉尼音场」 Pure Anechoic Crystal Singing-Bowl Harmonic Overtones
                addVoice(&left, &right, sr: sr, start: 0, duration: preLogoEnd) { t, channel in
                    let u = t / max(0.1, duration)
                    let env = MeltIgnitionEase.window(u, 0.0, 0.16) * (1 - MeltIgnitionEase.window(u, logoStartU - 0.12, logoStartU - 0.02))
                    let detune = channel == 0 ? 1.0 : 1.0018
                    // Pure crystal bowl harmonics subtly shifting weight as Chladni symmetry evolves
                    let morph = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp(u / 0.62))
                    let base = 146.83 // D3
                    let h1 = sin(2 * .pi * base * detune * t) * 0.50
                    let h2 = sin(2 * .pi * base * 2.0 * detune * t + 0.3) * (0.35 + 0.15 * sin(t * 1.8))
                    let h3 = sin(2 * .pi * base * 3.0 * detune * t + 0.7) * (0.18 + 0.22 * morph)
                    let h5 = sin(2 * .pi * base * 5.0 * detune * t + 1.1) * (0.06 + 0.18 * morph)
                    let sub = sin(2 * .pi * 73.42 * t) * 0.30
                    return (sub + h1 + h2 + h3 + h5) * env * 0.056
                }

            case .eclipseHalo:
                // 5. 「黑曜 · 蚀日钻戒」 Solemn Low Monochrome Organ Fifth + Single Diamond-Ring Bell Ping
                addVoice(&left, &right, sr: sr, start: 0, duration: preLogoEnd) { t, channel in
                    let u = t / max(0.1, duration)
                    let env = MeltIgnitionEase.window(u, 0.0, 0.22) * (1 - MeltIgnitionEase.window(u, logoStartU - 0.12, logoStartU - 0.02))
                    let detune = channel == 0 ? 1.0 : 1.0022
                    let solemn = 0.58 * sin(2 * .pi * 49.0 * detune * t)
                        + 0.32 * sin(2 * .pi * 73.42 * detune * t + 0.4)
                        + 0.14 * sin(2 * .pi * 146.83 * t + 0.9) * MeltIgnitionEase.window(u, 0.18, 0.42)
                    let air = spaceFilter.process(rng.next()) * 0.06
                    return (solemn + air) * env * 0.064
                }
                // One single pure champagne-diamond high bell ping right at totality (u = 0.36)
                addVoice(&left, &right, sr: sr, start: duration * 0.35, duration: 2.6) { t, channel in
                    let detune = channel == 0 ? 1.0 : 1.0012
                    let ping = sin(2 * .pi * 1760.0 * detune * t) * exp(-t * 1.45) * 0.55
                        + sin(2 * .pi * 2637.02 * detune * t + 0.5) * exp(-t * 2.1) * 0.28
                        + sin(2 * .pi * 3520.0 * t + 1.1) * exp(-t * 3.0) * 0.14
                    return ping * min(1.0, t / 0.010) * 0.045
                }
            }
        }

        // Pure crystalline CLAibum signature chord + clean velvet sub-breath as official logo locks
        let chimeStart = logoOnly ? duration * 0.10 : duration * logoStartU
        addVoice(&left, &right, sr: sr, start: chimeStart, duration: min(3.2, duration - chimeStart + 1.4)) { t, channel in
            let glide = min(t, 0.42)
            let k = (32.0 - 54.0) / 0.42
            let subPhase = 2 * .pi * (54.0 * glide + 0.5 * k * glide * glide) + 2 * .pi * 32.0 * max(0, t - 0.42)
            let velvetSub = sin(subPhase) * exp(-t * 2.6) * min(1.0, t / 0.018) * (style == .grandOdyssey ? 0.34 : 0.22)

            let partials: [(Double, Double, Double)] = [
                (293.66, 0.45, 0.95),
                (587.33, 0.85, 1.25),
                (880.00, 0.94, 1.45),
                (1174.66, 0.54, 1.10),
                (1760.00, 0.32, 0.82),
                (2637.02, 0.16, 0.52)
            ]
            var sum = 0.0
            for (freq, gain, decay) in partials {
                let detune = channel == 0 ? 1.0 : 1.0016
                sum += sin(2 * .pi * freq * detune * t) * gain * exp(-t * decay)
            }
            let attack = min(1.0, t / 0.038)
            return (sum * attack * 0.056) + (velvetSub * 0.11)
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

    /// Synthesizes a razor-crisp cold-blade unsheathing harmonic shimmer ("寒芒出鞘"):
    /// high-Q crystalline steel overtones + brief air-slice whisper, panned slightly left -> right.
    private func addColdBladeGleamVoice(
        _ left: inout [Double],
        _ right: inout [Double],
        sr: Double,
        start: Double,
        duration: Double,
        gainScale: Double,
        seed: UInt64
    ) {
        var rng = LCG(seed: seed)
        let airSweep = BandSweep(sr: sr)
        addVoice(&left, &right, sr: sr, start: start, duration: duration) { t, channel in
            let p = MeltIgnitionEase.clamp(t / max(0.05, duration))
            let attack = min(1.0, t / 0.009)
            // Swept cold-steel draw glide (2150 Hz -> 5950 Hz over first 180ms)
            let drawT = min(t, 0.18)
            let drawSlope = (5950.0 - 2150.0) / 0.18
            let drawPhase = 2 * .pi * (2150.0 * drawT + 0.5 * drawSlope * drawT * drawT)
            let drawTone = sin(drawPhase) * exp(-t * 9.5) * 0.24

            // Pure glass-steel harmonic resonance partials (chilly high-Q ring)
            let detune = channel == 0 ? 1.0 : 1.0024
            let ring = (
                sin(2 * .pi * 2349.32 * detune * t) * 0.36 * exp(-t * 3.8) +
                sin(2 * .pi * 3520.00 * detune * t + 0.6) * 0.26 * exp(-t * 4.4) +
                sin(2 * .pi * 4978.03 * t + 1.3) * 0.15 * exp(-t * 5.6) +
                sin(2 * .pi * 6644.88 * detune * t + 2.1) * 0.08 * exp(-t * 7.2)
            )

            // Whisper-thin high-frequency air slice
            let cutoff = 1800.0 + 4800.0 * sin(.pi * min(1.0, p * 2.2))
            let airCut = airSweep.process(rng.next(), cutoff: cutoff) * exp(-t * 14.0) * 0.32

            // Subtle stereo sweep from left -> right matching the blade's motion
            let pan = channel == 0 ? (1.0 - 0.32 * p) : (0.68 + 0.32 * p)
            return (drawTone + ring + airCut) * attack * pan * 0.068 * gainScale
        }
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
