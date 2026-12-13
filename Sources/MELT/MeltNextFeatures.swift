import SwiftUI
import AppKit
import AVFoundation
import Accelerate
import CoreAudio

// MARK: - 1. MELT SPECTRA (Real Accelerate/vDSP Audio Analysis for Local Tracks)

struct MeltAudioTechInfo: Equatable {
    let format: String
    let sampleRateHz: Double
    let channels: Int
    let fileSizeBytes: Int64
    let isLocal: Bool

    var sampleRateText: String {
        guard isLocal, sampleRateHz > 0 else { return tr("未知（网页流媒体）", "Unknown (Web Stream)") }
        return String(format: "%.1f kHz", sampleRateHz / 1000.0)
    }

    var channelText: String {
        guard isLocal, channels > 0 else { return tr("未知", "Unknown") }
        return channels == 2 ? tr("立体声 (2 ch)", "Stereo (2 ch)") : "\(channels) ch"
    }

    var sizeText: String {
        guard isLocal, fileSizeBytes > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}

@MainActor
final class MeltSpectraAnalyzer: ObservableObject {
    static let shared = MeltSpectraAnalyzer()
    @Published private(set) var bands: [Double] = Array(repeating: 0, count: 8)
    @Published private(set) var energy: Double = 0
    @Published private(set) var isAvailable: Bool = false
    @Published private(set) var currentTechInfo: MeltAudioTechInfo?

    private struct EnvelopeCache {
        let frameRate: Double
        let frames: [[Double]] // 8 bands per frame
        let tech: MeltAudioTechInfo
    }

    private var cache: [String: EnvelopeCache] = [:]
    private var order: [String] = []
    private var activeID: String = ""
    private var loadTask: Task<Void, Never>?

    func prepare(localTrack: Track?, isOnline: Bool, enabled: Bool) {
        loadTask?.cancel()
        if isOnline || localTrack == nil {
            activeID = isOnline ? "online" : ""
            isAvailable = false
            bands = Array(repeating: 0, count: 8)
            energy = 0
            currentTechInfo = isOnline ? MeltAudioTechInfo(format: "Web Stream", sampleRateHz: 0, channels: 0, fileSizeBytes: 0, isLocal: false) : nil
            return
        }
        guard let track = localTrack else { return }
        activeID = track.id

        if let cached = cache[track.id] {
            currentTechInfo = cached.tech
            isAvailable = enabled
            return
        }

        let path = track.path
        let id = track.id
        isAvailable = false
        bands = Array(repeating: 0, count: 8)
        energy = 0

        loadTask = Task {
            let decoded = await Task.detached(priority: .utility) {
                Self.analyzeFile(path: path)
            }.value
            guard !Task.isCancelled, self.activeID == id else { return }
            if let decoded {
                if self.cache.count >= 24, let oldest = self.order.first {
                    self.order.removeFirst()
                    self.cache.removeValue(forKey: oldest)
                }
                self.order.append(id)
                self.cache[id] = decoded
                self.currentTechInfo = decoded.tech
                self.isAvailable = enabled
            } else {
                self.currentTechInfo = nil
                self.isAvailable = false
            }
        }
    }

    func sample(at time: Double, playing: Bool, enabled: Bool) {
        guard enabled, playing, isAvailable, let env = cache[activeID], !env.frames.isEmpty else {
            if energy > 0.001 {
                bands = bands.map { $0 * 0.72 }
                energy *= 0.72
            }
            return
        }
        let idx = max(0, min(env.frames.count - 1, Int(time * env.frameRate)))
        let target = env.frames[idx]
        var nextBands = bands
        var sum = 0.0
        for i in 0..<8 {
            let v = target[i]
            // Fast attack, smooth release envelope
            let alpha = v > nextBands[i] ? 0.55 : 0.24
            nextBands[i] = nextBands[i] + (v - nextBands[i]) * alpha
            sum += nextBands[i]
        }
        bands = nextBands
        energy = sum / 8.0
    }

    private nonisolated static func analyzeFile(path: String) -> EnvelopeCache? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let url = URL(fileURLWithPath: path)
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let bytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let sr = file.processingFormat.sampleRate
        let ch = Int(file.processingFormat.channelCount)
        let tech = MeltAudioTechInfo(
            format: url.pathExtension.uppercased(),
            sampleRateHz: sr,
            channels: ch,
            fileSizeBytes: bytes,
            isLocal: true
        )

        let totalFrames = AVAudioFrameCount(min(file.length, AVAudioFramePosition(sr * 600)))
        guard sr > 0, totalFrames > 512 else {
            return EnvelopeCache(frameRate: 20, frames: [], tech: tech)
        }

        let frameRate = 20.0
        let hop = max(256, Int(sr / frameRate))
        let chunkFrames: AVAudioFrameCount = 16384
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunkFrames) else {
            return EnvelopeCache(frameRate: frameRate, frames: [], tech: tech)
        }

        var resultFrames: [[Double]] = []
        resultFrames.reserveCapacity(min(12000, Int(Double(totalFrames) / Double(hop)) + 4))
        let fftLen = 512
        let log2n = vDSP_Length(log2(Double(fftLen)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return EnvelopeCache(frameRate: frameRate, frames: [], tech: tech)
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        var window = [Float](repeating: 0, count: fftLen)
        vDSP_hann_window(&window, vDSP_Length(fftLen), Int32(vDSP_HANN_NORM))

        var real = [Float](repeating: 0, count: fftLen / 2)
        var imag = [Float](repeating: 0, count: fftLen / 2)
        var mags = [Float](repeating: 0, count: fftLen / 2)
        var windowed = [Float](repeating: 0, count: fftLen)

        var framesRead: AVAudioFrameCount = 0
        while framesRead < totalFrames && resultFrames.count < 12000 {
            let toRead = min(chunkFrames, totalFrames - framesRead)
            do {
                try file.read(into: buffer, frameCount: toRead)
            } catch { break }
            let count = Int(buffer.frameLength)
            guard count > 0, let channelPtr = buffer.floatChannelData?[0] else { break }
            framesRead += buffer.frameLength

            var offset = 0
            while offset + fftLen <= count && resultFrames.count < 12000 {
                let slicePtr = channelPtr.advanced(by: offset)
                vDSP_vmul(slicePtr, 1, window, 1, &windowed, 1, vDSP_Length(fftLen))

                real.withUnsafeMutableBufferPointer { rPtr in
                    imag.withUnsafeMutableBufferPointer { iPtr in
                        var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                        windowed.withUnsafeBufferPointer { wPtr in
                            wPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: fftLen / 2) { cPtr in
                                vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(fftLen / 2))
                            }
                        }
                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(fftLen / 2))
                    }
                }

                // Group 256 FFT bins logarithmically into 8 musical bands
                let edges = [1, 3, 6, 12, 24, 48, 96, 168, 255]
                var bands = [Double](repeating: 0, count: 8)
                for b in 0..<8 {
                    let lo = edges[b], hi = max(lo + 1, edges[b + 1])
                    var acc: Float = 0
                    for k in lo..<hi { acc += mags[k] }
                    let avg = Double(acc / Float(hi - lo)) / 22.0
                    bands[b] = min(1.0, max(0.0, pow(avg, 0.58)))
                }
                resultFrames.append(bands)
                offset += hop
            }
        }
        return EnvelopeCache(frameRate: frameRate, frames: resultFrames, tech: tech)
    }
}

struct MeltSpectraBarsView: View {
    @ObservedObject var spectra = MeltSpectraAnalyzer.shared
    var tint: Color
    var barWidth: CGFloat = 2.5
    var maxHeight: CGFloat = 14

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(0..<8, id: \.self) { idx in
                let val = spectra.bands.indices.contains(idx) ? spectra.bands[idx] : 0
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.65 + val * 0.35))
                    .frame(width: barWidth, height: max(3, CGFloat(val) * maxHeight))
            }
        }
        .frame(height: maxHeight)
        .animation(.linear(duration: 0.08), value: spectra.bands)
    }
}

// MARK: - 2. Listening History (Chapter 15 #04)

struct ListeningHistoryEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let trackID: String
    let title: String
    let artist: String
    let album: String
    let source: String
    let playedAt: Date
}

@MainActor
final class MeltHistoryStore: ObservableObject {
    static let shared = MeltHistoryStore()
    @Published private(set) var entries: [ListeningHistoryEntry] = []
    private let key = "melt.history.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([ListeningHistoryEntry].self, from: data) {
            entries = decoded
        }
    }

    func record(trackID: String, title: String, artist: String, album: String, source: String) {
        guard UserDefaults.standard.object(forKey: "historyEnabled") as? Bool ?? true else { return }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let first = entries.first, first.trackID == trackID, Date().timeIntervalSince(first.playedAt) < 12 {
            return
        }
        let item = ListeningHistoryEntry(
            id: UUID(),
            trackID: trackID,
            title: title,
            artist: artist,
            album: album,
            source: source,
            playedAt: Date()
        )
        entries.insert(item, at: 0)
        if entries.count > 300 { entries.removeLast(entries.count - 300) }
        save()
    }

    func clear() {
        entries = []
        UserDefaults.standard.removeObject(forKey: key)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 3. Sleep Timer (Chapter 15 #11)

@MainActor
final class MeltSleepTimer: ObservableObject {
    static let shared = MeltSleepTimer()

    enum Mode: Equatable {
        case off
        case countdown(secondsRemaining: Int)
        case endOfTrack
    }

    var endPolicyChanged: (() -> Void)?
    @Published private(set) var mode: Mode = .off {
        didSet { if (oldValue == .endOfTrack) != (mode == .endOfTrack) { endPolicyChanged?() } }
    }
    private var tickTask: Task<Void, Never>?

    var isActive: Bool { mode != .off }

    var label: String {
        switch mode {
        case .off: return tr("关闭", "Off")
        case .endOfTrack: return tr("当前曲目结束", "After current track")
        case .countdown(let sec):
            return String(format: "%d:%02d", sec / 60, sec % 60)
        }
    }

    func start(minutes: Int, player: Player) {
        cancel()
        var remaining = max(60, minutes * 60)
        mode = .countdown(secondsRemaining: remaining)
        tickTask = Task { [weak self] in
            while !Task.isCancelled && remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                remaining -= 1
                self.mode = .countdown(secondsRemaining: remaining)
            }
            guard !Task.isCancelled, let self else { return }
            self.triggerStop(player: player)
        }
    }

    func startEndOfTrack() {
        cancel()
        mode = .endOfTrack
    }

    func notifyTrackEnded(player: Player) {
        guard case .endOfTrack = mode else { return }
        triggerStop(player: player)
    }

    func cancel() {
        tickTask?.cancel()
        tickTask = nil
        mode = .off
    }

    private func triggerStop(player: Player) {
        player.pause()
        OnlinePlayback.shared.pause()
        cancel()
    }
}

// MARK: - 4. CoreAudio Real Output Device Reader (Chapter 12)

enum MeltAudioDeviceReader {
    static func defaultOutputDeviceName() -> String {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != kAudioObjectUnknown else {
            return tr("系统默认输出", "System Default Output")
        }
        var cfName: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let nameStatus = AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, &cfName)
        if nameStatus == noErr, let name = cfName?.takeRetainedValue() as String? {
            return name
        }
        return tr("默认扬声器", "Built-in Output")
    }

    static func residentMemoryMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / (1024.0 * 1024.0)
    }
}

// MARK: - 5. Now Playing Tech Info Popover (Chapter 15 #15)

struct NowPlayingTechPopover: View {
    let player: Player
    @ObservedObject private var online = OnlinePlayback.shared
    @ObservedObject private var spectra = MeltSpectraAnalyzer.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = meltColors(scheme)
        let isOnline = online.active && online.current != nil
        let sourceText = isOnline
            ? tr("在线平台网页流媒体", "Online Platform Web Stream")
            : tr("本地音频文件", "Local Audio File")
        let deviceName = MeltAudioDeviceReader.defaultOutputDeviceName()

        VStack(alignment: .leading, spacing: 10) {
            Text(tr("音频技术信息", "Audio Technical Info"))
                .font(MeltFont.cardTitle)
                .foregroundStyle(colors.textPrimary)

            Divider().opacity(0.45)

            infoRow(tr("播放来源", "Source"), value: sourceText, colors: colors)
            infoRow(tr("输出设备", "Output"), value: deviceName, colors: colors)
            if let tech = spectra.currentTechInfo, tech.isLocal {
                infoRow(tr("编码格式", "Format"), value: tech.format, colors: colors)
                infoRow(tr("采样率", "Sample Rate"), value: tech.sampleRateText, colors: colors)
                infoRow(tr("声道", "Channels"), value: tech.channelText, colors: colors)
                infoRow(tr("文件大小", "File Size"), value: tech.sizeText, colors: colors)
            } else {
                infoRow(tr("采样率", "Sample Rate"), value: tr("未知（网页流媒体不暴露 PCM）", "Unavailable (Web stream)"), colors: colors)
            }
        }
        .padding(14)
        .frame(width: 280)
        .meltGlass(.floating, radius: MeltRadius.menu)
    }

    private func infoRow(_ label: String, value: String, colors: MeltColors) -> some View {
        HStack {
            Text(label).font(MeltFont.caption).foregroundStyle(colors.textSecondary)
            Spacer(minLength: 8)
            Text(value).font(MeltFont.control).foregroundStyle(colors.textPrimary).lineLimit(1)
        }
    }
}

// MARK: - 6. Album Detail Overlay (TSA-154 & Chapter 15 #08)

enum AlbumFocusTarget: Identifiable {
    case local(albumTrack: Track, tracks: [Track])
    case online(song: AccountSong, account: MusicAccount)

    var id: String {
        switch self {
        case .local(let t, _): return "local-\(t.id)"
        case .online(let s, _): return "online-\(s.id)"
        }
    }
}

struct AlbumDetailOverlay: View {
    let target: AlbumFocusTarget
    let player: Player
    let onClose: () -> Void

    @ObservedObject private var online = OnlinePlayback.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = meltColors(scheme)
        ZStack {
            Color.black.opacity(scheme == .dark ? 0.56 : 0.34)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: MeltSpace.l) {
                switch target {
                case .local(let head, let tracks):
                    let totalDur = tracks.reduce(0) { $0 + max(0, $1.duration) }
                    HStack(spacing: MeltSpace.l) {
                        Artwork(track: head)
                            .frame(width: 156, height: 156)
                        VStack(alignment: .leading, spacing: 6) {
                            MeltStatusBadge(text: tr("本地专辑", "Local Album"), tone: colors.accent)
                            Text(head.album)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(colors.textPrimary)
                                .lineLimit(2)
                            Text(head.artist)
                                .font(MeltFont.body)
                                .foregroundStyle(colors.textSecondary)
                            Text(tr("\(tracks.count) 首曲目 · 总时长 \(time(totalDur))", "\(tracks.count) tracks · \(time(totalDur))"))
                                .font(MeltFont.caption)
                                .foregroundStyle(colors.textTertiary)
                            HStack(spacing: 10) {
                                Button {
                                    if let first = tracks.first { player.play(first, in: tracks) }
                                } label: {
                                    Label(tr("播放专辑", "Play Album"), systemImage: "play.fill")
                                        .font(MeltFont.control)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16).frame(height: 32)
                                        .background(Capsule().fill(colors.accent))
                                }
                                .buttonStyle(MeltBouncyButtonStyle())
                                Button {
                                    for t in tracks { player.enqueue(t) }
                                } label: {
                                    Text(tr("全部加入队列", "Queue All"))
                                        .font(MeltFont.control)
                                        .foregroundStyle(colors.textPrimary)
                                        .padding(.horizontal, 14).frame(height: 32)
                                        .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                                }
                                .buttonStyle(MeltBouncyButtonStyle())
                            }
                            .padding(.top, 6)
                        }
                        Spacer(minLength: 0)
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(colors.textSecondary)
                                .frame(width: 30, height: 30)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }

                    Divider().opacity(0.4)

                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, t in
                                let active = player.current?.id == t.id
                                Button {
                                    player.play(t, in: tracks)
                                } label: {
                                    HStack(spacing: 12) {
                                        Text("\(idx + 1)")
                                            .font(MeltFont.number(12))
                                            .foregroundStyle(active ? colors.accent : colors.textTertiary)
                                            .frame(width: 24)
                                        Text(t.title)
                                            .font(MeltFont.bodyMedium)
                                            .foregroundStyle(active ? colors.accent : colors.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(time(t.duration))
                                            .font(MeltFont.number(11.5))
                                            .foregroundStyle(colors.textTertiary)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 38)
                                    .background(RoundedRectangle(cornerRadius: MeltRadius.row).fill(active ? colors.selected : .clear))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(maxHeight: 240)

                case .online(let song, let account):
                    let albumSongs = account.songs.filter { !$0.album.isEmpty && $0.album == song.album }
                    let shown = albumSongs.isEmpty ? [song] : albumSongs
                    let playable = MusicProviderRegistry.shared.canPlay(account.providerID)
                    HStack(spacing: MeltSpace.l) {
                        OnlineArtwork(song: song).frame(width: 156, height: 156)
                        VStack(alignment: .leading, spacing: 6) {
                            MeltStatusBadge(text: tr("在线专辑", "Online Album"), tone: colors.success)
                            Text(song.album.isEmpty ? song.title : song.album)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(colors.textPrimary)
                                .lineLimit(2)
                            Text(song.artist)
                                .font(MeltFont.body)
                                .foregroundStyle(colors.textSecondary)
                            Text(tr("发行日期：未知 · \(shown.count) 首可用曲目", "Release date: Unknown · \(shown.count) available tracks"))
                                .font(MeltFont.caption)
                                .foregroundStyle(colors.textTertiary)
                            Button {
                                guard playable else { return }
                                online.play(song, account: account, local: player, queue: shown)
                            } label: {
                                Label(playable ? tr("播放", "Play") : tr("仅浏览", "Browse Only"), systemImage: "play.fill")
                                    .font(MeltFont.control)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16).frame(height: 32)
                                    .background(Capsule().fill(colors.accent))
                            }
                            .buttonStyle(MeltBouncyButtonStyle())
                            .disabled(!playable)
                            .padding(.top, 6)
                        }
                        Spacer(minLength: 0)
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(colors.textSecondary)
                                .frame(width: 30, height: 30)
                                .meltGlass(.subtle, radius: MeltRadius.capsule, shadow: false)
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }

                    Divider().opacity(0.4)

                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { idx, item in
                                let active = online.active && online.current?.id == item.id
                                Button {
                                    guard playable else { return }
                                    online.play(item, account: account, local: player, queue: shown)
                                } label: {
                                    HStack(spacing: 12) {
                                        Text("\(idx + 1)")
                                            .font(MeltFont.number(12))
                                            .foregroundStyle(active ? colors.accent : colors.textTertiary)
                                            .frame(width: 24)
                                        Text(item.title)
                                            .font(MeltFont.bodyMedium)
                                            .foregroundStyle(active ? colors.accent : colors.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(item.artist)
                                            .font(MeltFont.caption)
                                            .foregroundStyle(colors.textTertiary)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 38)
                                    .background(RoundedRectangle(cornerRadius: MeltRadius.row).fill(active ? colors.selected : .clear))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(maxHeight: 240)
                }
            }
            .padding(26)
            .frame(width: 640)
            .meltGlass(.floating, radius: MeltRadius.panel)
            .onExitCommand(perform: onClose)
        }
    }
}

// MARK: - 7. Quick Switch Command Palette (⌘K + search.md Budding Layer Droplets)

struct MeltQuickSwitchOverlay: View {
    @Binding var isPresented: Bool
    let tracks: [Track]
    let player: Player
    let onNavigate: (String) -> Void
    let onImmersive: () -> Void
    let onToggleMiniPlayer: () -> Void
    let onDiscoverRandom: () -> Void

    enum LayerFilter: String, CaseIterable, Identifiable {
        case all, songs, navigation, presets, actions
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return tr("全部", "All")
            case .songs: return tr("曲目", "Tracks")
            case .navigation: return tr("空间", "Spaces")
            case .presets: return tr("预设", "Presets")
            case .actions: return tr("控制", "Actions")
            }
        }
    }

    private struct Item: Identifiable {
        let id: String
        let icon: String
        let title: String
        let subtitle: String
        let layer: LayerFilter
        let run: () -> Void
    }

    @State private var query = ""
    @State private var activeLayer: LayerFilter = .all
    @State private var selectedIndex = 0
    @FocusState private var fieldFocused: Bool
    @ObservedObject private var accounts = MusicAccounts.shared
    @Environment(\.colorScheme) private var scheme

    private var items: [Item] {
        var list: [Item] = []

        if activeLayer == .all || activeLayer == .actions {
            list.append(Item(id: "act-discover", icon: "dice", title: tr("随机探索专辑", "Discover Random Album"), subtitle: tr("在展厅中随机聚焦一张专辑", "Spin Cover Flow to a random album"), layer: .actions) {
                onNavigate("主页"); onDiscoverRandom()
            })
            list.append(Item(id: "act-mini", icon: "pip", title: tr("切换迷你播放器 (⌘⇧M)", "Toggle Mini Player (⌘⇧M)"), subtitle: tr("独立晶透悬浮播放窗", "Floating crystal mini player"), layer: .actions) {
                onToggleMiniPlayer()
            })
            list.append(Item(id: "act-imm", icon: "arrow.up.left.and.arrow.down.right", title: tr("进入沉浸展厅 (⌘⇧F)", "Enter Immersive Stage (⌘⇧F)"), subtitle: tr("粒子专辑与同步歌词", "Particle album & synced lyrics"), layer: .actions) {
                onImmersive()
            })
        }

        if activeLayer == .all || activeLayer == .navigation {
            for nav in [("主页", "house.fill", tr("专辑展厅与 Cover Flow", "Album Gallery & Cover Flow")),
                        ("资料库", "music.note.list", tr("全部曲目、智能分类与健康检查", "Library, Smart Collections & Health")),
                        ("黑胶", "opticaldisc.fill", tr("3D 黑胶唱片空间", "3D Vinyl Record Room")),
                        ("音乐服务", "square.grid.2x2.fill", tr("平台连接与账号管理", "Connected Music Services"))] {
                list.append(Item(id: "nav-\(nav.0)", icon: nav.1, title: tr(nav.0), subtitle: nav.2, layer: .navigation) {
                    onNavigate(nav.0)
                })
            }
        }

        if activeLayer == .all || activeLayer == .presets {
            for p in MeltVisualPreset.allCases {
                list.append(Item(id: "preset-\(p.rawValue)", icon: "sparkles", title: tr("预设：\(p.title)", "Preset: \(p.title)"), subtitle: p.detail, layer: .presets) {
                    p.apply()
                })
            }
        }

        if activeLayer == .all || activeLayer == .songs {
            for t in tracks.prefix(120) {
                list.append(Item(id: "loc-\(t.id)", icon: "music.note", title: t.title, subtitle: "\(t.artist) · \(t.album)", layer: .songs) {
                    player.play(t, in: tracks)
                })
            }
            for acc in accounts.accounts where acc.providerID != "local" {
                let canPlay = MusicProviderRegistry.shared.canPlay(acc.providerID)
                for s in acc.songs.prefix(80) where canPlay {
                    list.append(Item(id: "onl-\(s.id)", icon: "globe", title: s.title, subtitle: "\(s.artist) · \(acc.nickname ?? acc.providerID)", layer: .songs) {
                        OnlinePlayback.shared.play(s, account: acc, local: player)
                    })
                }
            }
        }

        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Array(list.prefix(18)) }
        return Array(list.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.subtitle.localizedCaseInsensitiveContains(q)
        }.prefix(24))
    }

    var body: some View {
        let colors = meltColors(scheme)
        ZStack {
            Color.black.opacity(scheme == .dark ? 0.45 : 0.25)
                .ignoresSafeArea()
                .onTapGesture { isPresented = false }

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.accent)
                    TextField(tr("快速切换歌曲、空间、视觉预设或指令…", "Quick Switch tracks, spaces, presets or actions…"), text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .focused($fieldFocused)
                        .onSubmit { executeSelected() }
                    Text("ESC")
                        .font(MeltFont.micro)
                        .foregroundStyle(colors.textTertiary)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Capsule().fill(colors.surfaceSunken))
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)

                // Budding search layer droplets (search.md)
                HStack(spacing: 8) {
                    ForEach(LayerFilter.allCases) { layer in
                        let on = activeLayer == layer
                        Button {
                            withAnimation(MeltMotion.bouncy) {
                                activeLayer = layer
                                selectedIndex = 0
                            }
                        } label: {
                            Text(layer.title)
                                .font(MeltFont.control)
                                .foregroundStyle(on ? colors.textPrimary : colors.textSecondary)
                                .padding(.horizontal, 12).frame(height: 28)
                                .background(Capsule().fill(on ? colors.selected : colors.surfaceSunken))
                                .overlay(Capsule().strokeBorder(colors.separator, lineWidth: 0.6))
                        }
                        .buttonStyle(MeltBouncyButtonStyle())
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)

                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            let selected = idx == selectedIndex
                            Button {
                                item.run()
                                isPresented = false
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(selected ? colors.accent : colors.textSecondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(MeltFont.bodyMedium)
                                            .foregroundStyle(colors.textPrimary)
                                            .lineLimit(1)
                                        Text(item.subtitle)
                                            .font(MeltFont.micro)
                                            .foregroundStyle(colors.textTertiary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: MeltRadius.row).fill(selected ? colors.selected : .clear))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(maxHeight: 320)
            }
            .padding(16)
            .frame(width: 560)
            .meltGlass(.floating, radius: MeltRadius.panel)
            .onAppear { fieldFocused = true; selectedIndex = 0 }
            .onExitCommand { isPresented = false }
            .onKeyPress(.downArrow) {
                selectedIndex = min(max(0, items.count - 1), selectedIndex + 1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                selectedIndex = max(0, selectedIndex - 1)
                return .handled
            }
        }
    }

    private func executeSelected() {
        guard items.indices.contains(selectedIndex) else { return }
        items[selectedIndex].run()
        isPresented = false
    }
}

// MARK: - 8. Floating Mini Player Window (Chapter 15 #05, ⌘⇧M)

@MainActor
final class MeltMiniPlayerController: ObservableObject {
    static let shared = MeltMiniPlayerController()
    @Published private(set) var isOpen = false
    private var panel: NSPanel?

    func toggle(player: Player) {
        if isOpen { close() } else { open(player: player) }
    }

    func open(player: Player) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            isOpen = true
            return
        }
        let content = MeltMiniPlayerView(player: player, onClose: { [weak self] in self?.close() })
        let host = NSHostingController(rootView: content)
        let p = NSPanel(
            contentRect: NSRect(x: 160, y: 160, width: 356, height: 92),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentViewController = host
        p.center()
        p.makeKeyAndOrderFront(nil)
        panel = p
        isOpen = true
    }

    func close() {
        panel?.close()
        panel = nil
        isOpen = false
    }
}

private struct MeltMiniPlayerView: View {
    @Bindable var player: Player
    let onClose: () -> Void
    @ObservedObject private var online = OnlinePlayback.shared
    @Environment(\.colorScheme) private var scheme

    private var isOnline: Bool { online.active && online.current != nil }
    private var isPlaying: Bool { isOnline ? online.playing : player.playing }
    private var title: String { isOnline ? (online.current?.title ?? "QQ Music") : (player.current?.title ?? tr("尚未播放", "Nothing playing")) }
    private var artist: String { isOnline ? (online.current?.artist ?? "") : (player.current?.artist ?? "CRYSTAL") }

    var body: some View {
        let colors = meltColors(scheme)
        HStack(spacing: 12) {
            Group {
                if isOnline, let song = online.current {
                    OnlineArtwork(song: song)
                } else if let track = player.current {
                    Artwork(track: track)
                } else {
                    IdleMark()
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(MeltFont.bodyMedium).foregroundStyle(colors.textPrimary).lineLimit(1)
                Text(artist).font(MeltFont.caption).foregroundStyle(colors.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                Button {
                    if isOnline { online.skip(-1, local: player) } else { player.previous() }
                } label: {
                    Image(systemName: "backward.fill").font(.system(size: 12))
                }.buttonStyle(.quietGhost(size: 28))

                Button {
                    if isOnline { online.toggle() } else { player.toggle() }
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 14, weight: .bold))
                }.buttonStyle(.quietGhost(size: 32))

                Button {
                    if isOnline { online.skip(1, local: player) } else { player.next() }
                } label: {
                    Image(systemName: "forward.fill").font(.system(size: 12))
                }.buttonStyle(.quietGhost(size: 28))

                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                }.buttonStyle(.quietGhost(size: 24))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 356, height: 92)
        .meltGlass(.floating, radius: MeltRadius.panel)
    }
}

// MARK: - 9. MELT IGNITION Startup Reveal (TSA-149)

struct MeltIgnitionOverlay: View {
    let onFinish: () -> Void
    @State private var scale: CGFloat = 1.65
    @State private var opacity: Double = 1.0
    @State private var dismissed = false

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.03, blue: 0.05)
                .opacity(opacity)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                MeltBrandMark(iconSize: 64, showWordmark: false, style: .optical)
                    .scaleEffect(scale)
                Text("CRYSTAL")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .tracking(4.2)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .opacity(opacity)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            withAnimation(.spring(response: 0.62, dampingFraction: 0.84)) {
                scale = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
                finish()
            }
        }
    }

    private func finish() {
        guard !dismissed else { return }
        dismissed = true
        withAnimation(.easeOut(duration: 0.28)) {
            scale = 0.65
            opacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
            onFinish()
        }
    }
}
