import SwiftUI
import AVFoundation
import Speech

// MARK: - Audio tap

/// Reads the microphone the way the web `AnalyserNode` does: a short window,
/// RMS in dB, normalised and smoothed. Kept off the main actor so the audio
/// thread never waits on a view update.
final class VoiceAudioEngine: @unchecked Sendable {
    var onLevel: (@Sendable (Double) -> Void)?
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?

    private let engine = AVAudioEngine()
    private var running = false
    private var smoothed = 0.0

    func start() throws {
        guard !running else { return }
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "MELT.Voice", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("没有可用的麦克风输入。")])
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.onBuffer?(buffer)
            guard let data = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            var sum = 0.0
            for index in 0..<count {
                let value = Double(data[index]); sum += value * value
            }
            let rms = sqrt(sum / Double(max(1, count)))
            let db = 20 * log10(max(rms, 1e-7))
            let normalised = max(0, min(1, (db + 56) / 44))
            // Fast attack, slow release — a voice that stops leaves a tail.
            self.smoothed = normalised > self.smoothed ? normalised : self.smoothed * 0.90 + normalised * 0.10
            self.onLevel?(self.smoothed)
        }
        engine.prepare()
        try engine.start()
        running = true
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
        smoothed = 0
        onLevel?(0)
    }
}

// MARK: - Voice input

@MainActor @Observable final class VoiceInput {
    enum Phase { case idle, listening, unavailable }

    var phase: Phase = .idle
    var transcript = ""
    var message: String?
    var level = 0.0

    private let engine = VoiceAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onCommit: ((String) -> Void)?
    private var wantsStop = false
    private var lastSpeechAt = Date()
    private var silenceTimer: Timer?

    var listening: Bool { phase == .listening }

    func toggle(commit: @escaping (String) -> Void) {
        if phase == .listening { stop() } else { start(commit: commit) }
    }

    private func start(commit: @escaping (String) -> Void) {
        guard !listening else { return }
        onCommit = commit
        message = nil
        transcript = ""
        phase = .listening
        engine.onLevel = { [weak self] value in
            Task { @MainActor in
                guard let self else { return }
                self.level = value
                if value > 0.10 { self.lastSpeechAt = Date() }
            }
        }
        Task {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                await MainActor.run {
                    self.message = tr("麦克风权限未开启，请在系统设置中允许 CRYSTAL 使用麦克风。", "Microphone access is off. Allow CRYSTAL to use the microphone in System Settings.")
                    self.phase = .idle
                }
                return
            }
            let allowed = await Self.authorizeSpeech()
            guard allowed else {
                await MainActor.run {
                    self.message = tr("语音识别权限未开启，请在系统设置中允许 CRYSTAL 使用语音识别。", "Speech recognition access is off. Allow CRYSTAL to use speech recognition in System Settings.")
                    self.phase = .idle
                }
                return
            }
            await MainActor.run { self.beginRecognition() }
        }
    }

    private static func authorizeSpeech() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    // The callback arrives on an arbitrary queue; resuming a checked
                    // continuation from there is safe and avoids an executor assertion.
                    continuation.resume(returning: status == .authorized)
                }
            }
        default: return false
        }
    }

    private func beginRecognition() {
        let language = UserDefaults.standard.string(forKey: "language") ?? "zh-Hans"
        let identifier = language == "en" ? "en-US" : "zh-CN"
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier))
        guard let recognizer, recognizer.isAvailable else {
            message = tr("当前语音识别不可用，请稍后再试。", "Speech recognition is unavailable right now. Try again in a moment.")
            phase = .idle
            return
        }
        self.recognizer = recognizer
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        self.request = request
        let box = RequestBox(request)
        engine.onBuffer = { buffer in box.request.append(buffer) }

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            let ended = (error != nil) || (result?.isFinal ?? false)
            Task { @MainActor in
                guard let self else { return }
                if !text.isEmpty {
                    self.transcript = text
                    self.lastSpeechAt = Date()
                }
                if error != nil && self.transcript.isEmpty && self.phase == .listening {
                    self.message = tr("没有听清，请再说一次。", "I didn't catch that. Please say it again.")
                }
                if ended && self.phase == .listening {
                    self.stop()
                }
            }
        }

        do {
            try engine.start()
            beginSilenceWatch()
        } catch {
            message = tr("无法开始录音：\(error.localizedDescription)", "Couldn't start recording: \(error.localizedDescription)")
            phase = .idle
            cleanup()
        }
    }

    /// Ends the session after three seconds without speech or level.
    private func beginSilenceWatch() {
        lastSpeechAt = Date()
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.phase == .listening else { return }
                if Date().timeIntervalSince(self.lastSpeechAt) >= 3 {
                    self.stop()
                }
            }
        }
    }

    func stop() {
        guard listening || phase == .unavailable else { return }
        silenceTimer?.invalidate()
        silenceTimer = nil
        wantsStop = true
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { onCommit?(text) }
        phase = .idle
        cleanup()
    }

    func cancel() {
        silenceTimer?.invalidate()
        silenceTimer = nil
        wantsStop = true
        phase = .idle
        cleanup()
    }

    private func cleanup(keepPhase: Bool = false) {
        engine.onBuffer = nil
        engine.stop()
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        level = 0
        if !keepPhase { wantsStop = false }
    }
}

/// Hands the recognition request to the audio thread without pretending the
/// Speech request itself is `Sendable`.
private final class RequestBox: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }
}

// MARK: - Glow

enum VoicePalette: String, CaseIterable, Identifiable, Sendable {
    case siri, aurora, ember, ocean, rose

    var id: String { rawValue }
    var title: String {
        switch self {
        case .aurora: return tr("极光")
        case .ember: return tr("暖烬")
        case .ocean: return tr("深海")
        case .rose: return tr("玫瑰")
        case .siri: return "Siri AI"
        }
    }
    var colors: [Color] {
        switch self {
        case .aurora: return [Color(red: 0.36, green: 0.92, blue: 0.82), Color(red: 0.50, green: 0.62, blue: 1.0), Color(red: 0.96, green: 0.52, blue: 0.92), Color(red: 0.62, green: 1.0, blue: 0.76)]
        case .ember: return [Color(red: 1.0, green: 0.62, blue: 0.28), Color(red: 1.0, green: 0.38, blue: 0.32), Color(red: 1.0, green: 0.80, blue: 0.42), Color(red: 0.94, green: 0.28, blue: 0.52)]
        case .ocean: return [Color(red: 0.24, green: 0.66, blue: 1.0), Color(red: 0.16, green: 0.90, blue: 0.88), Color(red: 0.42, green: 0.46, blue: 1.0), Color(red: 0.60, green: 0.94, blue: 1.0)]
        case .rose: return [Color(red: 1.0, green: 0.52, blue: 0.72), Color(red: 0.86, green: 0.42, blue: 1.0), Color(red: 1.0, green: 0.74, blue: 0.86), Color(red: 0.98, green: 0.40, blue: 0.60)]
        // Siri AI (announced September 2026): deep blue, violet, pink, amber.
        case .siri: return [Color(red: 96/255, green: 128/255, blue: 245/255), Color(red: 170/255, green: 120/255, blue: 245/255), Color(red: 247/255, green: 150/255, blue: 205/255), Color(red: 255/255, green: 166/255, blue: 100/255)]
        }
    }
    var gradient: [Color] { colors }
}

/// A glow along the bottom edge that rises and blooms with a voice.
struct VoiceGlow: View {
    var level: Double
    var palette: VoicePalette = .aurora
    var intensity = 1.0

    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: level < 0.02 || reduce)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let amount = reduce ? 0.45 : max(0.06, level)
                for index in 0..<5 {
                    let phase = time * (0.7 + Double(index) * 0.09) + Double(index) * 1.1
                    let width = size.width * (0.22 + 0.15 * Double(index % 3))
                    let height = size.height * (0.25 + 0.72 * amount) * (0.82 + 0.24 * sin(phase))
                    let centre = size.width * (0.16 + 0.17 * Double(index)) + sin(phase * 1.4) * (6 + 12 * amount)
                    let rect = CGRect(x: centre - width / 2, y: size.height - height, width: width, height: height * 1.55)
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: 16 * intensity))
                        let colour = palette.colors[index % palette.colors.count]
                        layer.fill(Path(ellipseIn: rect), with: .color(colour.opacity((0.22 + 0.55 * amount) * intensity)))
                    }
                }
                // A bright hairline where the glow meets the edge.
                let line = CGRect(x: size.width * 0.08, y: size.height - 1.2, width: size.width * 0.84, height: 1.2)
                context.fill(Path(roundedRect: line, cornerRadius: 0.6), with: .linearGradient(
                    Gradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: palette.colors[0].opacity(0.55 * amount), location: 0.28),
                        .init(color: .white.opacity(0.8 * amount), location: 0.5),
                        .init(color: palette.colors[2].opacity(0.55 * amount), location: 0.72),
                        .init(color: .clear, location: 1)
                    ]),
                    startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: 0)))
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Light that bends with a voice: a distorted ring drawn as three offset curves.
struct VoiceRing: View {
    var level: Double
    var palette: VoicePalette = .aurora
    var lineWidth: CGFloat = 2.0

    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: level < 0.02 || reduce)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let amount = reduce ? 0.3 : max(0.05, level)
                let base = min(size.width, size.height) / 2 - lineWidth
                for ring in 0..<3 {
                    let radius = base * (1 - Double(ring) * 0.13)
                    var path = Path()
                    let steps = 140
                    for step in 0...steps {
                        let angle = Double(step) / Double(steps) * .pi * 2
                        let wobble = sin(angle * 4 + time * 3.4 + Double(ring) * 1.6) * radius * (0.015 + 0.055 * amount)
                            + sin(angle * 7 - time * 2.1) * radius * (0.008 + 0.022 * amount)
                        let r = radius + wobble
                        let point = CGPoint(x: size.width / 2 + cos(angle) * r, y: size.height / 2 + sin(angle) * r)
                        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    context.stroke(path, with: .conicGradient(
                        Gradient(colors: palette.colors.map { $0.opacity(0.35 + 0.55 * amount) } + [palette.colors[0].opacity(0.35 + 0.55 * amount)]),
                        center: CGPoint(x: size.width / 2, y: size.height / 2),
                        angle: .degrees(time * 42 + Double(ring) * 30)),
                        lineWidth: lineWidth)
                }
                // A soft halo so the ring reads as light, not a stroked shape.
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 6))
                    let halo = CGRect(x: size.width / 2 - base, y: size.height / 2 - base, width: base * 2, height: base * 2)
                    layer.stroke(Path(ellipseIn: halo), with: .color(palette.colors[1].opacity(0.25 + 0.4 * amount)), lineWidth: lineWidth * 2)
                }
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// A soft gooey backdrop: blurred blobs that melt into one another while
// listening, so the mic button reads as part of the field rather than beside it.
struct GooeyBackdrop: View {
    var expanded: Bool
    var palette: VoicePalette = .aurora

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !expanded)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 12))
                    let pill = CGRect(x: 2, y: 6, width: size.width - 4, height: size.height - 12)
                    layer.fill(Path(roundedRect: pill, cornerRadius: (size.height - 12) / 2), with: .color(palette.colors[0].opacity(0.62)))
                    if expanded {
                        let round = size.height - 6
                        let circle = CGRect(x: size.width - round - 2, y: 3, width: round, height: round)
                        layer.fill(Path(ellipseIn: circle), with: .color(palette.colors[2].opacity(0.7)))
                        let neck = 10.0 + 3.0 * sin(time * 2.6)
                        let bridge = CGRect(x: size.width - round - neck, y: size.height / 2 - 6, width: neck * 1.8, height: 12)
                        layer.fill(Path(roundedRect: bridge, cornerRadius: 6), with: .color(palette.colors[0].opacity(0.6)))
                    }
                }
                if expanded {
                    let pulse = 0.5 + 0.5 * sin(time * 2.2)
                    context.fill(Path(ellipseIn: CGRect(x: size.width - size.height, y: 0, width: size.height, height: size.height)),
                                 with: .radialGradient(Gradient(colors: [palette.colors[3].opacity(0.35 * pulse), .clear]),
                                                       center: CGPoint(x: size.width - size.height / 2, y: size.height / 2),
                                                       startRadius: 0, endRadius: size.height * 0.55))
                }
            }
        }
        .opacity(expanded ? 0.6 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
