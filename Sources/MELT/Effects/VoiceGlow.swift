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
