import AVFoundation
import CoreMedia
import Foundation
import os

struct AudioFXConfig: Codable, Equatable, Sendable {
    var atmospherePreset: String = "off"
    var surroundMode: String = "off"
    var infinityStrength: Double = 0.92
    var infinityPulse: Double = 0.88
    var infinityPeriod: Double = 7.2
    var infinityReturnMode: String = "off"
    var orbitSpeed: Double = 0.90           // 0.2 ... 2.5
    var orbitRadius: Double = 0.90          // 0.0 ... 1.0
    var elevationDepth: Double = 0.85       // 0.0 ... 1.0 (for 9D dome)
    var manualAngleDeg: Double = 0.0        // 0 ... 360
    var manualElevation: Double = 0.0       // -1.0 ... 1.0
    var playbackRate: Double = 1.0          // 0.65 ... 1.35
    var preservePitch: Bool = true
    var reverbMix: Double = 0.0             // 0.0 ... 1.0
    var reverbRoom: String = "hall"         // "hall" | "bathroom" | "vinyl" | "cosmos"
    var vinylCrackle: Double = 0.0          // 0.0 ... 0.6
    var bassPunch: Double = 0.0             // 0.0 ... 1.0 (tactile sub-bass vibration & Harman low-end)
    var stereoWidth: Double = 0.0           // 0.0 ... 1.0 (Harman Logic-7 mid-side stage expansion)
    var harmanTone: Bool = false            // Harman Kardon signature clarity + air contour
    var autoLoudness: Bool = true
    var eqBands: [Double] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    // ULTRA Spatial Studio 3D Room Acoustics
    var spatialDistance: Double = 0.42      // 0.12 ... 1.0 (0.6m ... 12.0m)
    var roomSize: Double = 0.55             // 0.15 ... 1.0
    var wallReflection: Double = 0.50       // 0.0 ... 1.0 (0 = absorptive velvet, 1 = bright marble/glass)
    var earlyReflection: Double = 0.35      // 0.0 ... 1.0 (multi-tap asymmetric early room reflections)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        atmospherePreset = (try? c.decode(String.self, forKey: .atmospherePreset)) ?? "off"
        surroundMode = (try? c.decode(String.self, forKey: .surroundMode)) ?? "off"
        infinityStrength = (try? c.decode(Double.self, forKey: .infinityStrength)) ?? 0.92
        infinityPulse = (try? c.decode(Double.self, forKey: .infinityPulse)) ?? 0.88
        infinityPeriod = (try? c.decode(Double.self, forKey: .infinityPeriod)) ?? 7.2
        infinityReturnMode = (try? c.decode(String.self, forKey: .infinityReturnMode)) ?? "off"
        orbitSpeed = (try? c.decode(Double.self, forKey: .orbitSpeed)) ?? 0.90
        orbitRadius = (try? c.decode(Double.self, forKey: .orbitRadius)) ?? 0.90
        elevationDepth = (try? c.decode(Double.self, forKey: .elevationDepth)) ?? 0.85
        manualAngleDeg = (try? c.decode(Double.self, forKey: .manualAngleDeg)) ?? 0.0
        manualElevation = (try? c.decode(Double.self, forKey: .manualElevation)) ?? 0.0
        playbackRate = (try? c.decode(Double.self, forKey: .playbackRate)) ?? 1.0
        preservePitch = (try? c.decode(Bool.self, forKey: .preservePitch)) ?? true
        reverbMix = (try? c.decode(Double.self, forKey: .reverbMix)) ?? 0.0
        reverbRoom = (try? c.decode(String.self, forKey: .reverbRoom)) ?? "hall"
        vinylCrackle = (try? c.decode(Double.self, forKey: .vinylCrackle)) ?? 0.0
        bassPunch = (try? c.decode(Double.self, forKey: .bassPunch)) ?? 0.0
        stereoWidth = (try? c.decode(Double.self, forKey: .stereoWidth)) ?? 0.0
        harmanTone = (try? c.decode(Bool.self, forKey: .harmanTone)) ?? false
        autoLoudness = (try? c.decode(Bool.self, forKey: .autoLoudness)) ?? true
        eqBands = (try? c.decode([Double].self, forKey: .eqBands)) ?? [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        spatialDistance = (try? c.decode(Double.self, forKey: .spatialDistance)) ?? 0.42
        roomSize = (try? c.decode(Double.self, forKey: .roomSize)) ?? 0.55
        wallReflection = (try? c.decode(Double.self, forKey: .wallReflection)) ?? 0.50
        earlyReflection = (try? c.decode(Double.self, forKey: .earlyReflection)) ?? 0.35
    }

    mutating func clamp() {
        orbitSpeed = max(0.2, min(2.5, orbitSpeed.isFinite ? orbitSpeed : 0.9))
        orbitRadius = max(0.0, min(1.0, orbitRadius.isFinite ? orbitRadius : 0.9))
        elevationDepth = max(0.0, min(1.0, elevationDepth.isFinite ? elevationDepth : 0.85))
        manualAngleDeg = manualAngleDeg.isFinite ? (manualAngleDeg.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) : 0
        manualElevation = max(-1.0, min(1.0, manualElevation.isFinite ? manualElevation : 0.0))
        playbackRate = max(0.65, min(1.35, playbackRate.isFinite ? playbackRate : 1.0))
        reverbMix = max(0.0, min(1.0, reverbMix.isFinite ? reverbMix : 0.0))
        vinylCrackle = max(0.0, min(0.6, vinylCrackle.isFinite ? vinylCrackle : 0.0))
        bassPunch = max(0.0, min(1.0, bassPunch.isFinite ? bassPunch : 0.0))
        stereoWidth = max(0.0, min(1.0, stereoWidth.isFinite ? stereoWidth : 0.0))
        spatialDistance = max(0.12, min(1.0, spatialDistance.isFinite ? spatialDistance : 0.42))
        roomSize = max(0.15, min(1.0, roomSize.isFinite ? roomSize : 0.55))
        wallReflection = max(0.0, min(1.0, wallReflection.isFinite ? wallReflection : 0.50))
        earlyReflection = max(0.0, min(1.0, earlyReflection.isFinite ? earlyReflection : 0.35))
        let basicModes = ["off", "8d", "9d", "360", "manual"]
        if !basicModes.contains(infinityReturnMode) { infinityReturnMode = "off" }
        if surroundMode != "infinity" && !basicModes.contains(surroundMode) { surroundMode = "off" }
        infinityStrength = min(1, max(0, infinityStrength.isFinite ? infinityStrength : 0.92))
        infinityPulse = min(1, max(0, infinityPulse.isFinite ? infinityPulse : 0.88))
        infinityPeriod = min(16, max(4, infinityPeriod.isFinite ? infinityPeriod : 7.2))
        if !["hall", "bathroom", "vinyl", "cosmos", "studio", "smallRoom", "opera", "stadium", "cinema", "underground", "plaza"].contains(reverbRoom) {
            reverbRoom = "hall"
        }
        if eqBands.count != 10 {
            eqBands = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        } else {
            eqBands = eqBands.map { max(-12.0, min(12.0, $0.isFinite ? $0 : 0.0)) }
        }
    }

    var isDSPActive: Bool {
        if autoLoudness { return true }
        if needsOnlineNativeDSP { return true }
        return false
    }

    /// True whenever the user enabled any audible sound shaping effect that requires PCM DSP.
    var needsOnlineNativeDSP: Bool {
        if surroundMode != "off" { return true }
        if reverbMix > 0.01 { return true }
        if vinylCrackle > 0.01 { return true }
        if bassPunch > 0.01 { return true }
        if stereoWidth > 0.01 { return true }
        if harmanTone { return true }
        if eqBands.contains(where: { abs($0) > 0.05 }) { return true }
        return false
    }

    func toDictionary() -> [String: Any] {
        [
            "atmospherePreset": atmospherePreset,
            "surroundMode": surroundMode,
            "infinityStrength": infinityStrength,
            "infinityPulse": infinityPulse,
            "infinityPeriod": infinityPeriod,
            "infinityReturnMode": infinityReturnMode,
            "orbitSpeed": orbitSpeed,
            "orbitRadius": orbitRadius,
            "elevationDepth": elevationDepth,
            "manualAngleDeg": manualAngleDeg,
            "manualElevation": manualElevation,
            "playbackRate": playbackRate,
            "preservePitch": preservePitch,
            "reverbMix": reverbMix,
            "reverbRoom": reverbRoom,
            "vinylCrackle": vinylCrackle,
            "bassPunch": bassPunch,
            "stereoWidth": stereoWidth,
            "harmanTone": harmanTone,
            "autoLoudness": autoLoudness,
            "eqBands": eqBands,
            "spatialDistance": spatialDistance,
            "roomSize": roomSize,
            "wallReflection": wallReflection,
            "earlyReflection": earlyReflection,
        ]
    }

    static func atmospherePresetConfig(_ id: String, base: AudioFXConfig) -> AudioFXConfig {
        var next = base
        next.atmospherePreset = id
        switch id {
        case "off":
            next.surroundMode = "off"
            next.playbackRate = 1.0
            next.preservePitch = true
            next.reverbMix = 0.0
            next.reverbRoom = "hall"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.0
            next.stereoWidth = 0.0
            next.harmanTone = false
        case "harman", "harman9d":
            next.surroundMode = id == "harman9d" ? "9d" : "off"
            if id == "harman9d" {
                next.orbitSpeed = 0.85
                next.orbitRadius = 0.90
                next.elevationDepth = (50.0 * Double.pi / 180.0) / 1.05
            }
            next.playbackRate = 1.0
            next.preservePitch = true
            next.reverbMix = 0.16
            next.reverbRoom = "hall"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.65
            next.stereoWidth = 0.65
            next.harmanTone = true
        case "slowedReverb":
            next.surroundMode = "off"
            next.playbackRate = 0.86
            next.preservePitch = false
            next.reverbMix = 0.44
            next.reverbRoom = "cosmos"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.35
            next.stereoWidth = 0.40
            next.harmanTone = false
        case "bathroom":
            next.surroundMode = "off"
            next.playbackRate = 0.96
            next.preservePitch = true
            next.reverbMix = 0.52
            next.reverbRoom = "bathroom"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.18
            next.stereoWidth = 0.25
            next.harmanTone = false
        case "gramophone":
            next.surroundMode = "off"
            next.playbackRate = 0.94
            next.preservePitch = false
            next.reverbMix = 0.28
            next.reverbRoom = "vinyl"
            next.vinylCrackle = 0.22
            next.bassPunch = 0.15
            next.stereoWidth = 0.12
            next.harmanTone = false
        case "surround8d":
            next.surroundMode = "8d"
            next.orbitSpeed = 0.72
            next.orbitRadius = 0.78
            next.elevationDepth = 0.0
            next.playbackRate = 1.0
            next.preservePitch = true
            next.reverbMix = 0.24
            next.reverbRoom = "hall"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.48
            next.stereoWidth = 0.45
            next.harmanTone = true
        case "surround9d":
            next.surroundMode = "9d"
            next.orbitSpeed = 0.68
            next.orbitRadius = 0.80
            next.elevationDepth = 0.75
            next.playbackRate = 1.0
            next.preservePitch = true
            next.reverbMix = 0.34
            next.reverbRoom = "cosmos"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.58
            next.stereoWidth = 0.65
            next.harmanTone = true
        case "sovereign360":
            next.surroundMode = "360"
            next.orbitSpeed = 0.65
            next.orbitRadius = 0.76
            next.elevationDepth = 0.80
            next.playbackRate = 1.0
            next.preservePitch = true
            next.reverbMix = 0.36
            next.reverbRoom = "cosmos"
            next.vinylCrackle = 0.0
            next.bassPunch = 0.72
            next.stereoWidth = 0.75
            next.harmanTone = true
        default:
            break
        }
        next.clamp()
        return next
    }
}

// MARK: - Lock-Free Real-Time Stereo DSP (Zero Allocations in Audio Callback)

private struct BiquadFilter {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0
    var a1: Float = 0, a2: Float = 0
    var z1L: Float = 0, z2L: Float = 0
    var z1R: Float = 0, z2R: Float = 0

    mutating func setIdentity() {
        b0 = 1; b1 = 0; b2 = 0; a1 = 0; a2 = 0
    }

    mutating func configurePeaking(freq: Double, gainDB: Double, q: Double, sampleRate: Double) {
        if abs(gainDB) < 0.05 || freq >= sampleRate * 0.48 {
            setIdentity(); return
        }
        let a = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * q)
        let nb0 = 1.0 + alpha * a
        let nb1 = -2.0 * cosW0
        let nb2 = 1.0 - alpha * a
        let na0 = 1.0 + alpha / a
        let na1 = -2.0 * cosW0
        let na2 = 1.0 - alpha / a
        b0 = Float(nb0 / na0); b1 = Float(nb1 / na0); b2 = Float(nb2 / na0)
        a1 = Float(na1 / na0); a2 = Float(na2 / na0)
    }

    mutating func configureLowShelf(freq: Double, gainDB: Double, slope: Double, sampleRate: Double) {
        if abs(gainDB) < 0.05 || freq >= sampleRate * 0.45 {
            setIdentity(); return
        }
        let a = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)
        let alpha = sinW0 / 2.0 * sqrt((a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0)
        let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha
        let nb0 = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha)
        let nb1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0)
        let nb2 = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha)
        let na0 = (a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha
        let na1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0)
        let na2 = (a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha
        b0 = Float(nb0 / na0); b1 = Float(nb1 / na0); b2 = Float(nb2 / na0)
        a1 = Float(na1 / na0); a2 = Float(na2 / na0)
    }

    mutating func configureHighShelf(freq: Double, gainDB: Double, slope: Double, sampleRate: Double) {
        if abs(gainDB) < 0.05 || freq >= sampleRate * 0.48 {
            setIdentity(); return
        }
        let a = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)
        let alpha = sinW0 / 2.0 * sqrt((a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0)
        let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha
        let nb0 = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha)
        let nb1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0)
        let nb2 = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha)
        let na0 = (a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha
        let na1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0)
        let na2 = (a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha
        b0 = Float(nb0 / na0); b1 = Float(nb1 / na0); b2 = Float(nb2 / na0)
        a1 = Float(na1 / na0); a2 = Float(na2 / na0)
    }

    @inline(__always)
    mutating func processStereo(_ l: Float, _ r: Float) -> (Float, Float) {
        let outL = b0 * l + z1L
        z1L = b1 * l - a1 * outL + z2L
        z2L = b2 * l - a2 * outL

        let outR = b0 * r + z1R
        z1R = b1 * r - a1 * outR + z2R
        z2R = b2 * r - a2 * outR
        return (outL, outR)
    }
}

private final class CombLine {
    private var buffer: [Float]
    private var idx: Int = 0
    private var filterStore: Float = 0

    init(size: Int) {
        self.buffer = [Float](repeating: 0, count: max(16, size))
    }

    @inline(__always)
    func process(_ input: Float, feedback: Float, damp: Float) -> Float {
        let out = buffer[idx]
        filterStore = out * (1.0 - damp) + filterStore * damp
        buffer[idx] = input + filterStore * feedback
        idx += 1
        if idx >= buffer.count { idx = 0 }
        return out
    }
}

private final class AllpassLine {
    private var buffer: [Float]
    private var idx: Int = 0

    init(size: Int) {
        self.buffer = [Float](repeating: 0, count: max(16, size))
    }

    @inline(__always)
    func process(_ input: Float) -> Float {
        let bufOut = buffer[idx]
        let out = -input + bufOut
        buffer[idx] = input + bufOut * 0.5
        idx += 1
        if idx >= buffer.count { idx = 0 }
        return out
    }
}

final class TapDSPProcessor {
    var sampleRate: Double = 44100.0
    var channels: Int = 2
    var isNonInterleaved: Bool = true
    var isFloat32: Bool = true

    private var eqFilters: [BiquadFilter] = Array(repeating: BiquadFilter(), count: 10)
    private var lastEqBands: [Double] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    private var lastSampleRate: Double = 0

    // Harman Kardon & Tactile Sub-Bass Biquads
    private var subShelf = BiquadFilter()
    private var punchPeak = BiquadFilter()
    private var mudCut = BiquadFilter()
    private var vocalPresence = BiquadFilter()
    private var crystalAir = BiquadFilter()
    private var pinnaNotch = BiquadFilter()
    private var torsoBounce = BiquadFilter()
    private var elevShelf = BiquadFilter()
    private var lastBassPunch: Double = -1
    private var lastHarmanTone: Bool = false
    private var lastPinnaUpdateCounter: Int = 0

    // ITD + 3D Early-Reflection delay lines (512 samples > 10ms, 4096 samples > 85ms at 48kHz)
    private var itdL = [Float](repeating: 0, count: 512)
    private var itdR = [Float](repeating: 0, count: 512)
    private var haasL = [Float](repeating: 0, count: 512)
    private var haasR = [Float](repeating: 0, count: 512)
    private var itdWrite: Int = 0
    private var erBufL = [Float](repeating: 0, count: 4096)
    private var erBufR = [Float](repeating: 0, count: 4096)
    private var erWrite: Int = 0
    private var erLpL: Float = 0
    private var erLpR: Float = 0
    private var airDistLpL: Float = 0
    private var airDistLpR: Float = 0

    // Spatial phase, 3-band 9D crossover & smoothers
    private var infinityPhase = 0.0
    private var infinityMix: Float = 0
    private var pulseMix: Float = 0
    private var orbitPhase: Double = 0.0
    private var smoothedAngle: Double = 0.0
    private var smoothedElev: Double = 0.0
    private var smoothedDist: Double = 0.42
    private var subLpL: Float = 0
    private var subLpR: Float = 0
    private var hiLpL: Float = 0
    private var hiLpR: Float = 0
    private var shadowLpL: Float = 0
    private var shadowLpR: Float = 0
    private var rearLpL: Float = 0
    private var rearLpR: Float = 0
    private var airHpL: Float = 0
    private var airHpR: Float = 0
    private var prevAirL: Float = 0
    private var prevAirR: Float = 0
    private var msSubLpL: Float = 0
    private var msSubLpR: Float = 0

    // Reverb bank (4 parallel combs + 2 allpass per channel)
    private var combsL: [CombLine] = []
    private var combsR: [CombLine] = []
    private var allpassL: [AllpassLine] = []
    private var allpassR: [AllpassLine] = []
    private var roomWarmLpL: Float = 0
    private var roomWarmLpR: Float = 0
    private var bathResStateL: Float = 0
    private var bathResStateR: Float = 0

    // Vinyl crackle generator
    private var prng: UInt32 = 0x9E37_79B9
    private var pinkState: Float = 0
    private var popEnvL: Float = 0
    private var popEnvR: Float = 0
    private var vinylLpL: Float = 0
    private var vinylLpR: Float = 0

    // RMS Loudness auto-leveler
    private var rmsSq: Float = 0.04
    private var currentGain: Float = 1.0

    // Zero-allocation 32-band Goertzel real-time FFT analyzer
    private var specRing = [Float](repeating: 0, count: 256)
    private var hannWindow = [Float](repeating: 0, count: 256)
    private var goertzelCoeff = [Float](repeating: 0, count: 32)
    private var specSmooth = [Float](repeating: 0, count: 32)
    private var specOut = [Float](repeating: 0, count: 32)
    private var specWrite: Int = 0
    private var specDecim: Int = 0

    init() {
        for n in 0..<256 {
            hannWindow[n] = 0.5 * (1.0 - cos(2.0 * Float.pi * Float(n) / 255.0))
        }
        rebuildReverb(sampleRate: 44100.0)
        configureSpectrumBands(sampleRate: 44100.0)
    }

    private func configureSpectrumBands(sampleRate sr: Double) {
        let effSR = max(4000.0, sr * 0.5) // 2:1 decimation
        let fMin = 42.0
        let fMax = min(effSR * 0.46, 10500.0)
        for b in 0..<32 {
            let t = Double(b) / 31.0
            let freq = fMin * pow(fMax / fMin, t)
            let k = freq * 256.0 / effSR
            let omega = (2.0 * Double.pi * k) / 256.0
            goertzelCoeff[b] = Float(2.0 * cos(omega))
        }
    }

    func prepare(format: AudioStreamBasicDescription) {
        sampleRate = max(8000.0, format.mSampleRate)
        channels = Int(max(1, format.mChannelsPerFrame))
        isFloat32 = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0 && format.mBitsPerChannel == 32
        isNonInterleaved = (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        rebuildReverb(sampleRate: sampleRate)
        configureSpectrumBands(sampleRate: sampleRate)
        for i in 0..<itdL.count { itdL[i] = 0; itdR[i] = 0; haasL[i] = 0; haasR[i] = 0 }
        for i in 0..<erBufL.count { erBufL[i] = 0; erBufR[i] = 0 }
        for i in 0..<256 { specRing[i] = 0 }
        for i in 0..<32 { specSmooth[i] = 0; specOut[i] = 0 }
        itdWrite = 0
        erWrite = 0
        erLpL = 0; erLpR = 0; airDistLpL = 0; airDistLpR = 0
        infinityPhase = 0
        infinityMix = 0
        pulseMix = 0
        smoothedDist = 0.42
        specWrite = 0
        specDecim = 0
        subLpL = 0; subLpR = 0; hiLpL = 0; hiLpR = 0; msSubLpL = 0; msSubLpR = 0
        lastSampleRate = 0
        lastBassPunch = -1
        rmsSq = 0.04
        currentGain = 1.0
    }

    private func rebuildReverb(sampleRate: Double) {
        let scale = sampleRate / 44100.0
        let combLens = [1116, 1277, 1422, 1617]
        let spread = 29
        combsL = combLens.map { CombLine(size: Int(Double($0) * scale)) }
        combsR = combLens.map { CombLine(size: Int(Double($0 + spread) * scale)) }
        allpassL = [556, 341].map { AllpassLine(size: Int(Double($0) * scale)) }
        allpassR = [556 + spread, 341 + spread].map { AllpassLine(size: Int(Double($0) * scale)) }
    }

    @inline(__always)
    private func nextRandom() -> Float {
        var x = prng
        x ^= x << 13
        x ^= x >> 17
        x ^= x << 5
        prng = x
        return Float(x & 0x00FF_FFFF) / Float(0x0100_0000) * 2.0 - 1.0
    }

    // The Pulse Infinity stage uses the same limiter threshold with a continuous
    // soft knee so a strong bass crest never steps down at the threshold.
    @inline(__always)
    private func limitPulse(_ x: Float) -> Float {
        let excess = abs(x) - 0.94
        guard excess > 0 else { return x }
        let limited: Float = 0.94 + 0.055 * tanh(excess / 0.055)
        return x < 0 ? -limited : limited
    }

    @inline(__always)
    private func readFrac(_ buf: [Float], writePos: Int, delaySamples: Float) -> Float {
        let size = buf.count
        let d = max(0.0, min(Float(size - 2), delaySamples))
        let readPos = Float(writePos) - d
        let wrapped = readPos < 0 ? readPos + Float(size) : readPos
        let i0 = Int(wrapped) & (size - 1)
        let i1 = (i0 + 1) & (size - 1)
        let frac = wrapped - floor(wrapped)
        return buf[i0] + (buf[i1] - buf[i0]) * frac
    }

    func processFrames(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>?,
        stride: Int,
        frameCount: Int,
        config: AudioFXConfig
    ) {
        guard frameCount > 0, config.isDSPActive else { return }

        // Refresh 10-band EQ coefficients only on change
        let freqs: [Double] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
        let eqActive = config.eqBands.contains(where: { abs($0) > 0.05 })
        if sampleRate != lastSampleRate || config.eqBands != lastEqBands {
            for i in 0..<10 {
                let db = i < config.eqBands.count ? config.eqBands[i] : 0.0
                eqFilters[i].configurePeaking(freq: freqs[i], gainDB: db, q: 1.41, sampleRate: sampleRate)
            }
            lastEqBands = config.eqBands
        }

        // Refresh Harman / Burmester Reference Contour (silky, tight, zero ear fatigue!)
        let bassPunch = config.bassPunch
        let harmanOn = config.harmanTone
        if sampleRate != lastSampleRate || bassPunch != lastBassPunch || harmanOn != lastHarmanTone {
            subShelf.configureLowShelf(freq: 58.0, gainDB: bassPunch * 6.0, slope: 0.72, sampleRate: sampleRate)
            punchPeak.configurePeaking(freq: 92.0, gainDB: bassPunch * 2.8, q: 0.95, sampleRate: sampleRate)
            mudCut.configurePeaking(freq: 260.0, gainDB: -(bassPunch * 2.0 + (harmanOn ? 1.2 : 0.0)), q: 1.0, sampleRate: sampleRate)
            vocalPresence.configurePeaking(freq: 2800.0, gainDB: harmanOn ? 1.4 : 0.0, q: 0.9, sampleRate: sampleRate)
            crystalAir.configureHighShelf(freq: 11000.0, gainDB: harmanOn ? 2.6 : 0.0, slope: 0.72, sampleRate: sampleRate)
            lastBassPunch = bassPunch
            lastHarmanTone = harmanOn
            lastSampleRate = sampleRate
        }

        let toneActive = bassPunch > 0.01 || harmanOn
        let widthAmt = Float(config.stereoWidth)
        let surroundMode = config.surroundMode
        let isSurround = surroundMode != "off"
        let is360 = surroundMode == "360"
        let infinity = surroundMode == "infinity"
        let infinityStep = 2 * Double.pi / (sampleRate * config.infinityPeriod)
        let strength = Float(config.infinityStrength)
        let pulse = Float(config.infinityPulse)
        let slew = Float(1 - exp(-1 / (0.018 * sampleRate)))
        let echoL = Float(0.013 * sampleRate)
        let echoR = Float(0.021 * sampleRate)
        if !infinity { infinityMix = 0; pulseMix = 0 }
        let isDome = surroundMode == "9d" || is360
        let isManual = surroundMode == "manual"
        // Graceful, hypnotic slow-breathing orbit (~10.5s/rev — zero dizziness!)
        let orbitOmega = (2.0 * Double.pi * 0.095 * config.orbitSpeed) / sampleRate
        let radius = Float(config.orbitRadius)
        let elevDepth = config.elevationDepth
        let manualRad = config.manualAngleDeg * Double.pi / 180.0
        let manualElev = config.manualElevation * 1.15
        let targetDist = config.spatialDistance
        let roomSize = Float(config.roomSize)
        let wallRefl = Float(config.wallReflection)
        let earlyRefl = Float(config.earlyReflection)

        // Headroom trim prevents mud/clipping even when EQ + Harman + Bass Punch stack
        let maxEqBoost = config.eqBands.max() ?? 0.0
        let headroomTrim = Float(max(0.56, min(0.95, pow(10.0, -(max(0.0, maxEqBoost) * 0.45 + bassPunch * 4.8 + (harmanOn ? 1.5 : 0.0)) / 28.0))))

        // Gentle acoustic shadowing coefficients (warm & natural, never harsh/hollow)
        let subAlpha = Float(1.0 - exp(-2.0 * Double.pi * 145.0 / sampleRate))
        let shadowAlpha = Float(1.0 - exp(-2.0 * Double.pi * 2400.0 / sampleRate))
        let rearAlpha = Float(1.0 - exp(-2.0 * Double.pi * 3800.0 / sampleRate))
        let erWallAlpha = Float(1.0 - exp(-2.0 * Double.pi * (1800.0 + Double(wallRefl) * 9200.0) / sampleRate))

        // Silky velvet hall & Spatial Studio room reverb parameters
        let revMix = Float(config.reverbMix)
        let elevationWetScale: Float = surroundMode == "9d" ? min(1, revMix / 0.28) : 1
        let revActive = revMix > 0.005 || isDome || (isManual && (earlyRefl > 0.01 || revMix > 0.005))
        var revFeedback: Float
        var revDamp: Float
        var revWetBoost: Float
        let isBathroom = config.reverbRoom == "bathroom"
        let isVinylRoom = config.reverbRoom == "vinyl"
        switch config.reverbRoom {
        case "studio":
            revFeedback = 0.56; revDamp = 0.62; revWetBoost = 0.24
        case "smallRoom":
            revFeedback = 0.66; revDamp = 0.46; revWetBoost = 0.29
        case "bathroom":
            revFeedback = 0.76; revDamp = 0.18; revWetBoost = 0.36
        case "vinyl":
            revFeedback = 0.62; revDamp = 0.58; revWetBoost = 0.30
        case "opera":
            revFeedback = 0.85; revDamp = 0.32; revWetBoost = 0.36
        case "stadium":
            revFeedback = 0.90; revDamp = 0.26; revWetBoost = 0.40
        case "cinema":
            revFeedback = 0.74; revDamp = 0.48; revWetBoost = 0.32
        case "underground":
            revFeedback = 0.84; revDamp = 0.16; revWetBoost = 0.39
        case "plaza":
            revFeedback = 0.78; revDamp = 0.22; revWetBoost = 0.30
        case "cosmos":
            revFeedback = 0.86; revDamp = 0.34; revWetBoost = 0.38
        default: // "hall"
            revFeedback = 0.82; revDamp = 0.38; revWetBoost = 0.34
        }
        if isManual {
            // Let Spatial Studio roomSize & wallReflection actively sculpt real comb decay & HF wall damping
            revFeedback = max(0.42, min(0.92, revFeedback * 0.45 + (0.48 + roomSize * 0.43) * 0.55))
            revDamp = max(0.08, min(0.76, (1.0 - wallRefl) * 0.62 + 0.10))
        }

        let crackleAmt = Float(config.vinylCrackle)
        let crackleActive = crackleAmt > 0.005
        let autoLoudness = config.autoLoudness
        let rmsAttack = Float(1.0 - exp(-1.0 / (0.045 * sampleRate)))
        let rmsRelease = Float(1.0 - exp(-1.0 / (0.650 * sampleRate)))
        let gainSlew = Float(1.0 - exp(-1.0 / (0.180 * sampleRate)))
        let targetRMS: Float = 0.19 // lush, effortless, zero-fatigue reference level
        let maxITDSamples = Float((infinity ? 0.00066 : isManual ? 0.00062 : 0.00048) * sampleRate) // 0.62ms natural HRTF binaural ITD in Studio mode

        for i in 0..<frameCount {
            let offset = i * stride
            var l = left[offset] * headroomTrim
            var r = (right != nil ? right![offset] : left[offset]) * headroomTrim

            // 1. 10-Band Peaking EQ
            if eqActive {
                for b in 0..<10 {
                    if abs(lastEqBands[b]) > 0.05 {
                        (l, r) = eqFilters[b].processStereo(l, r)
                    }
                }
            }

            // 2. Silky Harman / Burmester Reference Contour (pure linear, zero distortion!)
            if toneActive {
                if bassPunch > 0.01 {
                    (l, r) = subShelf.processStereo(l, r)
                    (l, r) = punchPeak.processStereo(l, r)
                }
                (l, r) = mudCut.processStereo(l, r)
                if harmanOn {
                    (l, r) = vocalPresence.processStereo(l, r)
                    (l, r) = crystalAir.processStereo(l, r)
                }
            }

            // 3. Logic-7 Mid-Side Panoramic Stage Expansion (keeps <145Hz bass rock-solid in center!)
            if widthAmt > 0.01 {
                msSubLpL += subAlpha * (l - msSubLpL)
                msSubLpR += subAlpha * (r - msSubLpR)
                let hiL = l - msSubLpL
                let hiR = r - msSubLpR
                let mid = (hiL + hiR) * 0.5
                let side = (hiL - hiR) * 0.5
                let sideGain: Float = 1.0 + widthAmt * 0.52
                l = msSubLpL + mid + side * sideGain
                r = msSubLpR + mid - side * sideGain
            }

            // 4. Phase-Coherent Luxury 8D / 9D / 360° & Manual 3D Spatial Studio HRTF Engine
            var elevFloat: Float = 0
            var manualDistFloat: Float = 0.42
            var manualSinT: Float = 0
            if isSurround {
                let theta: Double
                let phi: Double
                if infinity {
                    // One revolution, two height sweeps. Slow briefly on each lateral pass.
                    infinityPhase += infinityStep
                    if infinityPhase >= 2 * Double.pi { infinityPhase -= 2 * Double.pi }
                    infinityMix += (strength - infinityMix) * slew
                    pulseMix += (pulse - pulseMix) * slew
                    let sweep = sin(2 * infinityPhase)
                    theta = infinityPhase + 0.18 * sweep
                    phi = 1.03 * sweep
                } else if isManual {
                    var diff = manualRad - smoothedAngle
                    while diff > Double.pi { diff -= 2.0 * Double.pi }
                    while diff < -Double.pi { diff += 2.0 * Double.pi }
                    smoothedAngle += diff * 0.0024
                    smoothedElev += (manualElev - smoothedElev) * 0.0024
                    smoothedDist += (targetDist - smoothedDist) * 0.0024
                    theta = smoothedAngle
                    phi = smoothedElev
                    manualDistFloat = Float(smoothedDist)
                } else {
                    orbitPhase += orbitOmega
                    if orbitPhase > 2.0 * Double.pi * 1000.0 {
                        orbitPhase -= 2.0 * Double.pi * 1000.0
                    }
                    theta = orbitPhase
                    phi = isDome ? sin(orbitPhase * 1.25) * elevDepth * 1.05 : 0.0
                }
                elevFloat = infinity ? 0 : Float(phi)
                let upAmt = max(-1.0, min(1.0, phi))

                if isDome || isManual || infinity {
                    if lastPinnaUpdateCounter <= 0 {
                        lastPinnaUpdateCounter = 128
                        if isManual || infinity {
                            // Pinna + Torso elevation cue: overhead adds crisp 8.5kHz zenith air; below warms & softens
                            let shelfDB = upAmt >= 0 ? upAmt * 3.2 : upAmt * 2.4
                            elevShelf.configureHighShelf(freq: 8500.0, gainDB: shelfDB, slope: 0.72, sampleRate: sampleRate)
                            let torsoDB = upAmt >= 0 ? -upAmt * 1.4 : abs(upAmt) * 1.8
                            torsoBounce.configurePeaking(freq: 1450.0, gainDB: torsoDB, q: 1.1, sampleRate: sampleRate)
                        } else {
                            elevShelf.configureHighShelf(freq: 9500.0, gainDB: max(0.0, upAmt) * 2.2, slope: 0.72, sampleRate: sampleRate)
                        }
                    } else {
                        lastPinnaUpdateCounter -= 1
                    }
                }

                let sinT = Float(sin(theta))
                let cosT = Float(cos(theta))
                let cosP = Float(cos(phi * 0.55))
                manualSinT = sinT
                let effRadius: Float = isManual ? (0.48 + (1.0 - manualDistFloat * 0.35) * 0.52) : radius
                let pan = max(-1.0, min(1.0, sinT * cosP * (infinity ? 1 : effRadius)))

                // Keep solid direct foundation blended so both ears ALWAYS stay comfortable & lush
                // In Spatial Studio manual mode, dragging further left/right/behind/up gives crisp, unmistakable positioning
                let directAnchor: Float = is360 ? 0.65 : (isDome ? 0.45 : (isManual ? 0.18 : 0.30))
                let orbitBlend: Float = 1.0 - directAnchor

                if infinity {
                    // Separate the bass before the interaural delays. Feed some of each
                    // channel into its opposite so hard-panned instruments travel too.
                    subLpL += subAlpha * (l - subLpL)
                    subLpR += subAlpha * (r - subLpR)
                    let highL = l - subLpL
                    let highR = r - subLpR
                    itdL[itdWrite] = 0.78 * highL + 0.22 * highR
                    itdR[itdWrite] = 0.78 * highR + 0.22 * highL
                } else {
                    itdL[itdWrite] = l
                    itdR[itdWrite] = r
                }

                let delayL = max(0.0, pan) * maxITDSamples
                let delayR = max(0.0, -pan) * maxITDSamples
                var spL = readFrac(itdL, writePos: itdWrite, delaySamples: delayL)
                var spR = readFrac(itdR, writePos: itdWrite, delaySamples: delayR)
                itdWrite = (itdWrite + 1) & 511

                // Gentle, natural head-shadow (stronger in Spatial Studio for unmistakable lateral localization)
                shadowLpL += shadowAlpha * (spL - shadowLpL)
                shadowLpR += shadowAlpha * (spR - shadowLpR)
                let shadowMax: Float = infinity ? 0.58 : isManual ? 0.52 : 0.36
                let shadowAmtL = max(0.0, pan) * shadowMax
                let shadowAmtR = max(0.0, -pan) * shadowMax
                spL = spL * (1.0 - shadowAmtL) + shadowLpL * shadowAmtL
                spR = spR * (1.0 - shadowAmtR) + shadowLpR * shadowAmtR

                // Smooth equal-power pan
                let panDepth: Float = infinity ? 0.96 : isManual ? 0.84 : 0.72
                let angleNorm = (pan * panDepth + 1.0) * 0.25 * Float.pi
                spL *= cos(angleNorm) * 1.40
                spR *= sin(angleNorm) * 1.40

                // Rear-hemisphere pinna shadowing (moving source behind your head sounds genuinely behind you)
                let rearFactor = max(0.0, -cosT) * (infinity ? 0.65 : isManual ? 0.55 : radius * 0.35)
                rearLpL += rearAlpha * (spL - rearLpL)
                rearLpR += rearAlpha * (spR - rearLpR)
                spL = spL * (1.0 - rearFactor) + rearLpL * rearFactor
                spR = spR * (1.0 - rearFactor) + rearLpR * rearFactor

                if isManual {
                    (spL, spR) = elevShelf.processStereo(spL, spR)
                    (spL, spR) = torsoBounce.processStereo(spL, spR)
                    // Real inverse-distance attenuation + subtle air-absorption high-frequency damping when far away
                    let distAtten: Float = 1.0 / (0.76 + manualDistFloat * 0.62)
                    let airAlpha = Float(1.0 - exp(-2.0 * Double.pi * Double(16000.0 - manualDistFloat * 10500.0) / sampleRate))
                    airDistLpL += airAlpha * (spL - airDistLpL)
                    airDistLpR += airAlpha * (spR - airDistLpR)
                    let airBlend = max(0.0, (manualDistFloat - 0.28) * 0.55)
                    spL = (spL * (1.0 - airBlend) + airDistLpL * airBlend) * distAtten
                    spR = (spR * (1.0 - airBlend) + airDistLpR * airBlend) * distAtten
                } else if isDome {
                    (spL, spR) = elevShelf.processStereo(spL, spR)
                }

                if infinity {
                    (spL, spR) = elevShelf.processStereo(spL, spR)
                    (spL, spR) = torsoBounce.processStereo(spL, spR)
                    // Two approaching wavefronts per revolution. The narrow crest
                    // modulates only existing low frequencies, never a generated tone.
                    let near = sinT * sinT
                    let crest = near * near * near
                    let impact = crest * crest * crest
                    let bass = (subLpL + subLpR) * 0.5 * (1 + pulseMix * (impact * 0.74 - 0.20))
                    let distanceGain = 0.66 + 0.39 * near
                    // Opposite-wall return, strongest as the source recedes.
                    erBufL[erWrite] = spL
                    erBufR[erWrite] = spR
                    let returnL = readFrac(erBufR, writePos: erWrite, delaySamples: echoL)
                    let returnR = readFrac(erBufL, writePos: erWrite, delaySamples: echoR)
                    erWrite = (erWrite + 1) & 4095
                    let reflection = 0.16 - 0.09 * near
                    let wet = 0.9 * infinityMix
                    l += wet * (spL * distanceGain + bass + returnL * reflection - l)
                    r += wet * (spR * distanceGain + bass + returnR * reflection - r)
                } else {
                    l = l * directAnchor + spL * orbitBlend
                    r = r * directAnchor + spR * orbitBlend
                }

                // 4b. Spatial Studio Multi-Tap Asymmetric Early Wall Reflections (physical room boundaries!)
                if isManual && earlyRefl > 0.01 {
                    erBufL[erWrite] = l
                    erBufR[erWrite] = r
                    let msToSamples = Float(sampleRate * 0.001)
                    let baseMs: Float = 7.0 + roomSize * 26.0
                    let sideBias = manualSinT * 4.5
                    let d1L = max(32.0, (baseMs * 0.72 + sideBias) * msToSamples)
                    let d1R = max(32.0, (baseMs * 0.84 - sideBias) * msToSamples)
                    let d2L = max(48.0, (baseMs * 1.48 - sideBias * 0.6) * msToSamples)
                    let d2R = max(48.0, (baseMs * 1.66 + sideBias * 0.6) * msToSamples)
                    let tapL = readFrac(erBufL, writePos: erWrite, delaySamples: d1L) * 0.55 + readFrac(erBufR, writePos: erWrite, delaySamples: d2L) * 0.35
                    let tapR = readFrac(erBufR, writePos: erWrite, delaySamples: d1R) * 0.55 + readFrac(erBufL, writePos: erWrite, delaySamples: d2R) * 0.35
                    erWrite = (erWrite + 1) & 4095
                    erLpL += erWallAlpha * (tapL - erLpL)
                    erLpR += erWallAlpha * (tapR - erLpR)
                    let erAmt = earlyRefl * (0.20 + wallRefl * 0.24) * (0.65 + manualDistFloat * 0.55)
                    l += erLpL * erAmt
                    r += erLpR * erAmt
                }
            }

            // 5. Stereo Room / Cathedral / Bathroom Reverb
            if revActive && (revMix > 0.005 || isDome) {
                let inMono = (l + r) * 0.27
                var wetL: Float = 0
                var wetR: Float = 0
                for c in 0..<combsL.count {
                    wetL += combsL[c].process(inMono, feedback: revFeedback, damp: revDamp)
                    wetR += combsR[c].process(inMono, feedback: revFeedback, damp: revDamp)
                }
                for a in 0..<allpassL.count {
                    wetL = allpassL[a].process(wetL)
                    wetR = allpassR[a].process(wetR)
                }
                if isBathroom {
                    bathResStateL += 0.09 * (wetL - bathResStateL)
                    bathResStateR += 0.09 * (wetR - bathResStateR)
                    wetL = wetL * 0.84 + (wetL - bathResStateL) * 0.52
                    wetR = wetR * 0.84 + (wetR - bathResStateR) * 0.52
                } else if isVinylRoom {
                    roomWarmLpL += 0.24 * (wetL - roomWarmLpL)
                    roomWarmLpR += 0.24 * (wetR - roomWarmLpR)
                    wetL = roomWarmLpL
                    wetR = roomWarmLpR
                }
                // A 9D orbit can be layered over a dry EQ or Harman profile.
                let baseMix = is360 ? max(revMix, 0.28) : revMix
                let distWetBoost: Float = isManual ? manualDistFloat * 0.24 : max(0.0, elevFloat) * 0.22
                let dynMix = min(0.95, baseMix + distWetBoost * elevationWetScale)
                let dryGain = cos(dynMix * Float.pi * 0.38)
                let wetGain = sin(dynMix * Float.pi * 0.50) * revWetBoost * (isManual ? (0.75 + wallRefl * 0.45) : 1.0)
                l = l * dryGain + wetL * wetGain
                r = r * dryGain + wetR * wetGain
            }

            // 6. Organic Vinyl Crackle & Gramophone Warmth
            if crackleActive {
                let lpCoeff = max(0.18, 0.55 - crackleAmt * 0.5)
                vinylLpL += lpCoeff * (l - vinylLpL)
                vinylLpR += lpCoeff * (r - vinylLpR)
                let warmthMix = min(0.65, crackleAmt * 1.1)
                l = l * (1.0 - warmthMix) + vinylLpL * warmthMix
                r = r * (1.0 - warmthMix) + vinylLpR * warmthMix

                let rnd = nextRandom()
                pinkState = pinkState * 0.92 + rnd * 0.08
                let hiss = pinkState * 0.012 * crackleAmt

                let popTrigger = abs(rnd)
                if popTrigger > (0.99975 - crackleAmt * 0.00055) {
                    let sign: Float = rnd >= 0 ? 1.0 : -1.0
                    let amp = (0.04 + 0.14 * crackleAmt) * sign
                    if (prng & 1) == 0 {
                        popEnvL += amp
                        popEnvR += amp * 0.35
                    } else {
                        popEnvR += amp
                        popEnvL += amp * 0.35
                    }
                }
                popEnvL *= 0.82
                popEnvR *= 0.82
                l += hiss + popEnvL
                r += hiss + popEnvR
            }

            // 7. Cross-Platform RMS Loudness Auto-Leveler + Soft-Knee Limiter
            if autoLoudness {
                let energy = 0.5 * (l * l + r * r)
                let coeff = energy > rmsSq ? rmsAttack : rmsRelease
                rmsSq += coeff * (energy - rmsSq)
                let rms = sqrt(max(1e-7, rmsSq))
                var desiredGain: Float = 1.0
                if rms > 0.004 {
                    desiredGain = max(0.38, min(2.25, targetRMS / rms))
                }
                currentGain += gainSlew * (desiredGain - currentGain)
                l *= currentGain
                r *= currentGain
            }

            if infinity {
                l = limitPulse(l)
                r = limitPulse(r)
            } else {
                if abs(l) > 0.94 { l = 0.94 * tanh(l / 0.94) }
                if abs(r) > 0.94 { r = 0.94 * tanh(r / 0.94) }
            }

            left[offset] = l
            if let right {
                right[offset] = r
            }
        }
    }

    func analyzeSpectrum(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>?,
        stride: Int,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }
        for i in 0..<frameCount {
            specDecim &+= 1
            if (specDecim & 1) != 0 { continue }
            let offset = i * stride
            let l = left[offset]
            let r = right != nil ? right![offset] : l
            specRing[specWrite] = (l + r) * 0.5
            specWrite += 1
            if specWrite >= 256 {
                specWrite = 0
                for b in 0..<32 {
                    let coeff = goertzelCoeff[b]
                    var s1: Float = 0
                    var s2: Float = 0
                    for n in 0..<256 {
                        let x = specRing[n] * hannWindow[n]
                        let s0 = x + coeff * s1 - s2
                        s2 = s1
                        s1 = s0
                    }
                    let power = max(0.0, s1 * s1 + s2 * s2 - coeff * s1 * s2)
                    let mag = sqrt(power) / 128.0
                    let db = 20.0 * log10(max(mag, 1e-6))
                    let tilt = Float(b) * 0.18
                    let norm = max(0.0, min(1.0, (db + tilt + 62.0) / 50.0))
                    let alpha: Float = norm > specSmooth[b] ? 0.55 : 0.22
                    specSmooth[b] += alpha * (norm - specSmooth[b])
                    specOut[b] = specSmooth[b]
                }
                specOut.withUnsafeBufferPointer { buf in
                    SoundLabDSP.shared.updateSpectrum(buf)
                }
            }
        }
    }
}

// MARK: - Shared Thread-Safe Coordinator + MTAudioProcessingTap Builder

final class SoundLabDSP: @unchecked Sendable {
    static let shared = SoundLabDSP()

    private var lock = os_unfair_lock()
    private var config = AudioFXConfig()
    private var processedBlocks: UInt64 = 0
    private var liveSpectrum = [Float](repeating: 0, count: 32)
    private var lastSpectrumTime: CFAbsoluteTime = 0

    private init() {}

    func updateConfig(_ newConfig: AudioFXConfig) {
        var clamped = newConfig
        clamped.clamp()
        os_unfair_lock_lock(&lock)
        config = clamped
        os_unfair_lock_unlock(&lock)
    }

    func snapshotConfig() -> AudioFXConfig {
        os_unfair_lock_lock(&lock)
        let snap = config
        os_unfair_lock_unlock(&lock)
        return snap
    }

    func recordProcessedBlock() {
        os_unfair_lock_lock(&lock)
        processedBlocks &+= 1
        os_unfair_lock_unlock(&lock)
    }

    var totalProcessedBlocks: UInt64 {
        os_unfair_lock_lock(&lock)
        let v = processedBlocks
        os_unfair_lock_unlock(&lock)
        return v
    }

    func updateSpectrum(_ bands: UnsafeBufferPointer<Float>) {
        let count = min(32, bands.count)
        let now = CFAbsoluteTimeGetCurrent()
        os_unfair_lock_lock(&lock)
        for i in 0..<count {
            liveSpectrum[i] = bands[i]
        }
        lastSpectrumTime = now
        os_unfair_lock_unlock(&lock)
    }

    func snapshotSpectrum() -> [Float] {
        let now = CFAbsoluteTimeGetCurrent()
        os_unfair_lock_lock(&lock)
        let active = (now - lastSpectrumTime) < 0.25
        let snap = active ? liveSpectrum : [Float](repeating: 0, count: 32)
        os_unfair_lock_unlock(&lock)
        return snap
    }

    /// Asynchronously attaches a real-time MTAudioProcessingTap to an AVPlayerItem.
    @MainActor
    func attach(to item: AVPlayerItem) {
        let asset = item.asset
        Task { @MainActor [weak item] in
            guard let tracks = try? await asset.loadTracks(withMediaType: .audio),
                  let audioTrack = tracks.first,
                  let item, item.status != .failed else { return }
            item.audioMix = Self.makeAudioMix(for: audioTrack)
        }
    }

    /// Awaits audio tracks and attaches the MTAudioProcessingTap BEFORE playback starts
    /// (critical for streaming HTTP AVURLAssets so CoreAudio mounts the tap from frame 0!).
    @MainActor
    func attachAndWait(to item: AVPlayerItem) async -> Bool {
        let asset = item.asset
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio),
              let audioTrack = tracks.first,
              item.status != .failed,
              let mix = Self.makeAudioMix(for: audioTrack) else {
            return false
        }
        item.audioMix = mix
        return true
    }

    private static func makeAudioMix(for track: AVAssetTrack) -> AVAudioMix? {
        let processor = TapDSPProcessor()
        let clientInfo = Unmanaged.passRetained(processor).toOpaque()

        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: clientInfo,
            init: { _, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<TapDSPProcessor>.fromOpaque(storage).release()
            },
            prepare: { tap, _, processingFormat in
                let storage = MTAudioProcessingTapGetStorage(tap)
                let proc = Unmanaged<TapDSPProcessor>.fromOpaque(storage).takeUnretainedValue()
                proc.prepare(format: processingFormat.pointee)
            },
            unprepare: { _ in },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                let status = MTAudioProcessingTapGetSourceAudio(
                    tap,
                    numberFrames,
                    bufferListInOut,
                    flagsOut,
                    nil,
                    numberFramesOut
                )
                guard status == noErr, numberFramesOut.pointee > 0 else { return }

                let storage = MTAudioProcessingTapGetStorage(tap)
                let proc = Unmanaged<TapDSPProcessor>.fromOpaque(storage).takeUnretainedValue()
                guard proc.isFloat32 else { return }

                let cfg = SoundLabDSP.shared.snapshotConfig()
                let frames = Int(numberFramesOut.pointee)
                let abl = UnsafeMutableAudioBufferListPointer(bufferListInOut)
                if proc.isNonInterleaved {
                    guard !abl.isEmpty, let ptr0 = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return }
                    let ptr1: UnsafeMutablePointer<Float>? = abl.count >= 2
                        ? abl[1].mData?.assumingMemoryBound(to: Float.self)
                        : nil
                    if cfg.isDSPActive {
                        proc.processFrames(left: ptr0, right: ptr1, stride: 1, frameCount: frames, config: cfg)
                        SoundLabDSP.shared.recordProcessedBlock()
                    }
                    proc.analyzeSpectrum(left: ptr0, right: ptr1, stride: 1, frameCount: frames)
                } else {
                    guard !abl.isEmpty, let ptr0 = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return }
                    let ch = Int(abl[0].mNumberChannels)
                    if ch >= 2 {
                        if cfg.isDSPActive {
                            proc.processFrames(left: ptr0, right: ptr0.advanced(by: 1), stride: ch, frameCount: frames, config: cfg)
                            SoundLabDSP.shared.recordProcessedBlock()
                        }
                        proc.analyzeSpectrum(left: ptr0, right: ptr0.advanced(by: 1), stride: ch, frameCount: frames)
                    } else if ch == 1 {
                        if cfg.isDSPActive {
                            proc.processFrames(left: ptr0, right: nil, stride: 1, frameCount: frames, config: cfg)
                            SoundLabDSP.shared.recordProcessedBlock()
                        }
                        proc.analyzeSpectrum(left: ptr0, right: nil, stride: 1, frameCount: frames)
                    }
                }
            }
        )

        var tapOut: MTAudioProcessingTap?
        let err = MTAudioProcessingTapCreate(
            kCFAllocatorDefault,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects,
            &tapOut
        )
        guard err == noErr, let tap = tapOut else {
            Unmanaged<TapDSPProcessor>.fromOpaque(clientInfo).release()
            return nil
        }

        let params = AVMutableAudioMixInputParameters(track: track)
        params.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        return mix
    }
}
