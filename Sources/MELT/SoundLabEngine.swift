import AppKit
import Foundation

@MainActor
final class SoundLabEngine: ObservableObject {
    static let shared = SoundLabEngine()

    static let frequencies: [Int] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let presets: [String: [Double]] = [
        "flat":       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        "vinyl":      [2.5, 3.0, 2.0, 1.0, 0.5, 0.0, -0.5, -1.5, -2.5, -3.5],
        "midnight":   [5.5, 4.5, 3.0, 1.0, -0.5, -1.0, 0.0, 1.0, 1.5, 1.0],
        "vocal":      [-2.0, -1.5, -0.5, 1.5, 3.5, 4.0, 3.0, 1.5, 0.5, 0.0],
        "hall":       [3.0, 2.0, 1.0, 0.0, -0.5, 0.5, 2.0, 3.0, 3.5, 2.5],
        "electronic": [4.5, 4.0, 2.0, 0.0, -1.5, 0.5, 2.5, 3.5, 4.5, 4.0],
    ]

    @Published var eqPreset: String {
        didSet { UserDefaults.standard.set(eqPreset, forKey: "crystal.eqPreset") }
    }
    @Published var eqBands: [Double] {
        didSet {
            UserDefaults.standard.set(eqBands, forKey: "crystal.eqBands")
            if fxConfig.eqBands != eqBands {
                fxConfig.eqBands = eqBands
            }
        }
    }
    @Published var fxConfig: AudioFXConfig {
        didSet {
            persistFXConfig()
            SoundLabDSP.shared.updateConfig(fxConfig)
            onFXChanged?(fxConfig)
        }
    }
    @Published private(set) var sleepRemainingSec: Int = 0

    var onSleepPause: (() -> Void)?
    var onSetVolume: ((Double) -> Void)?
    var onGetVolume: (() -> Double)?
    var onTickNotify: (() -> Void)?
    var onFXChanged: ((AudioFXConfig) -> Void)?

    private var sleepTimerTask: Task<Void, Never>?

    private init() {
        let savedPreset = UserDefaults.standard.string(forKey: "crystal.eqPreset") ?? "flat"
        self.eqPreset = savedPreset
        let loadedBands: [Double]
        if let saved = UserDefaults.standard.array(forKey: "crystal.eqBands") as? [Double], saved.count == 10 {
            loadedBands = saved
        } else {
            loadedBands = Self.presets[savedPreset] ?? Self.presets["flat"]!
        }
        self.eqBands = loadedBands

        var loadedFX = AudioFXConfig()
        if let data = UserDefaults.standard.data(forKey: "crystal.soundLabFX"),
           let decoded = try? JSONDecoder().decode(AudioFXConfig.self, from: data) {
            loadedFX = decoded
        }
        loadedFX.eqBands = loadedBands
        loadedFX.clamp()
        self.fxConfig = loadedFX
        SoundLabDSP.shared.updateConfig(loadedFX)
    }

    private func persistFXConfig() {
        if let data = try? JSONEncoder().encode(fxConfig) {
            UserDefaults.standard.set(data, forKey: "crystal.soundLabFX")
        }
    }

    func applyPreset(_ id: String) {
        guard let target = Self.presets[id] else { return }
        eqPreset = id
        eqBands = target
    }

    func setBands(_ bands: [Double]) {
        guard bands.count == 10 else { return }
        eqBands = bands.map { max(-12, min(12, $0)) }
        eqPreset = "custom"
    }

    func applyAtmospherePreset(_ id: String) {
        var next = AudioFXConfig.atmospherePresetConfig(id, base: fxConfig)
        next.eqBands = eqBands
        fxConfig = next
    }

    func updateFX(from dict: [String: Any]) {
        var next = fxConfig
        func num(_ key: String) -> Double? { (dict[key] as? NSNumber)?.doubleValue }
        if let v = dict["atmospherePreset"] as? String { next.atmospherePreset = v }
        if let v = dict["surroundMode"] as? String { next.surroundMode = v }
        if let v = num("infinityStrength") { next.infinityStrength = v }
        if let v = num("infinityPulse") { next.infinityPulse = v }
        if let v = num("infinityPeriod") { next.infinityPeriod = v }
        if let v = dict["infinityReturnMode"] as? String { next.infinityReturnMode = v }
        if let v = num("orbitSpeed") { next.orbitSpeed = v }
        if let v = num("orbitRadius") { next.orbitRadius = v }
        if let v = num("elevationDepth") { next.elevationDepth = v }
        if let v = num("manualAngleDeg") { next.manualAngleDeg = v }
        if let v = num("manualElevation") { next.manualElevation = v }
        if let v = num("playbackRate") { next.playbackRate = v }
        if let v = dict["preservePitch"] as? Bool { next.preservePitch = v }
        if let v = num("reverbMix") { next.reverbMix = v }
        if let v = dict["reverbRoom"] as? String { next.reverbRoom = v }
        if let v = num("vinylCrackle") { next.vinylCrackle = v }
        if let v = num("bassPunch") { next.bassPunch = v }
        if let v = num("stereoWidth") { next.stereoWidth = v }
        if let v = dict["harmanTone"] as? Bool { next.harmanTone = v }
        if let v = dict["autoLoudness"] as? Bool { next.autoLoudness = v }
        if let v = num("spatialDistance") { next.spatialDistance = v }
        if let v = num("roomSize") { next.roomSize = v }
        if let v = num("wallReflection") { next.wallReflection = v }
        if let v = num("earlyReflection") { next.earlyReflection = v }
        next.eqBands = eqBands
        next.clamp()
        fxConfig = next
    }

    var fxDictionary: [String: Any] {
        fxConfig.toDictionary()
    }

    func setSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        guard minutes > 0 else {
            sleepRemainingSec = 0
            onTickNotify?()
            return
        }

        let totalSec = minutes * 60
        sleepRemainingSec = totalSec
        onTickNotify?()

        sleepTimerTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let originalVolume = self.onGetVolume?() ?? 0.75
            while !Task.isCancelled && self.sleepRemainingSec > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self.sleepRemainingSec -= 1
                if self.sleepRemainingSec <= 5 && self.sleepRemainingSec > 0 {
                    let frac = Double(self.sleepRemainingSec) / 5.0
                    self.onSetVolume?(max(0.02, originalVolume * frac))
                }
                self.onTickNotify?()
            }
            guard !Task.isCancelled else { return }
            self.onSleepPause?()
            try? await Task.sleep(for: .milliseconds(350))
            self.onSetVolume?(originalVolume)
            self.sleepRemainingSec = 0
            self.onTickNotify?()
        }
    }

    func savePosterPNG(base64: String, suggestedName: String, completion: @escaping (Bool, String?) -> Void) {
        let cleaned = base64.replacingOccurrences(of: "data:image/png;base64,", with: "")
        guard let data = Data(base64Encoded: cleaned) else {
            completion(false, nil)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = suggestedName.isEmpty ? "CLAibum-Vinyl-Poster.png" : suggestedName
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else {
                completion(false, nil)
                return
            }
            do {
                try data.write(to: url, options: .atomic)
                completion(true, url.lastPathComponent)
            } catch {
                completion(false, nil)
            }
        }
    }
}
