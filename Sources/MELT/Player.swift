import SwiftUI
@preconcurrency import AVFoundation
import MediaPlayer
#if !MELT_PORTABLE
import SwiftData
#endif
import UniformTypeIdentifiers

@MainActor @Observable final class Player {
    var current: Track?
    var playing = false
    var progress = 0.0
    var duration = 0.0
    var volume: Double = 0.8 { didSet { fadeTask?.cancel(); audio.volume = Float(volume) } }
    var outputDeviceUID: String? { didSet { audio.audioOutputDeviceUniqueID = outputDeviceUID } }
    var crossfadeSeconds: Double = UserDefaults.standard.double(forKey: "crossfadeSeconds")
    var playbackRate: Double = 1.0
    var preservePitch: Bool = true
    var configureAudioMix: ((AVPlayerItem) -> Void)?
    var shuffle = false { didSet { if shuffle != oldValue { reorderRemaining() } } }
    private var fadeTask: Task<Void, Never>?
    private var orderedQueue: [Track] = []
    private var wantsPlayback = false
    private var seekLockUntil: Date = .distantPast
    private var seekTarget: Double = 0
    var saveLibrary: (() throws -> Void)?
    var queue: [Track] = []
    var state = QueueState()
    var error: String?
    var importing = false
    var shouldStopOnAutomaticTrackEnd: (() -> Bool)? { didSet { updateEndPolicy() } }
    var canAdvanceDirectly: (() -> Bool)? { didSet { updateEndPolicy() } }
    var stepUnified: ((Int) -> Bool)?
    private var observedItem: AVPlayerItem?
    private var preparedItem: AVPlayerItem?
    private var itemObservation: NSKeyValueObservation?
    private var statusObservation: NSKeyValueObservation?
    private var retryTask: Task<Void, Never>?
    private var hasRetried = false
    private var failedEnd: NSObjectProtocol?
    // Prepare one neighbour, but keep the end decision (including sleep) here.
    private let audio = AVQueuePlayer()
    private var historySave: Task<Void, Never>?
    private var observer: Any?
    private var ending: NSObjectProtocol?
    init() {
        audio.volume = 0.8
        audio.automaticallyWaitsToMinimizeStalling = false
        audio.actionAtItemEnd = .pause
        if let savedDevice = UserDefaults.standard.string(forKey: "audioOutputDeviceUID"), !savedDevice.isEmpty {
            outputDeviceUID = savedDevice
            audio.audioOutputDeviceUniqueID = savedDevice
        }
        itemObservation = audio.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.acceptNativeTransition() }
        }
        failedEnd = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, let item, item === self.observedItem else { return }
                self.recover(item)
            }
        }
        observer = audio.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.10, preferredTimescale: 600), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // A periodic callback queued by the old item may run after a skip.
                guard let self else { return }
                self.acceptNativeTransition()
                guard let item = self.audio.currentItem, item === self.observedItem else { return }
                let seconds = item.currentTime().seconds
                guard seconds.isFinite else { return }
                if abs(seconds - self.progress) > 0.01 {
                    if Date() >= self.seekLockUntil || abs(seconds - self.seekTarget) <= 0.8 {
                        if Date() < self.seekLockUntil { self.seekLockUntil = .distantPast }
                        self.progress = seconds
                    }
                }
                let running = self.wantsPlayback && self.audio.timeControlStatus == .playing
                if running != self.playing { self.playing = running }
                if let d = self.audio.currentItem?.duration.seconds, d.isFinite, abs(d - self.duration) > 0.01 { self.duration = d }
                if item.status == .failed { self.recover(item) }
                self.publish()
            }
        }
        ending = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, let item, item === self.observedItem, self.wantsPlayback else { return }
                if self.audio.actionAtItemEnd == .advance {
                    self.acceptNativeTransition()
                    return
                }
                guard item === self.audio.currentItem else { return }
                let time = item.currentTime().seconds, end = item.duration.seconds
                guard !end.isFinite || !time.isFinite || time >= end - 0.1 else { return }
                self.next(automatic: true)
            }
        }
    }
    func play(_ track: Track, in tracks: [Track]? = nil, position: Int? = nil) {
        guard FileManager.default.fileExists(atPath: track.path) else { error = localized("文件已移动或删除，请重新导入。"); return }
        stepUnified = nil
        if let tracks {
            orderedQueue = tracks
            if shuffle {
                var rest = tracks
                if let match = rest.firstIndex(where: { $0.id == track.id }) { rest.remove(at: match) }
                queue = [track] + rest.shuffled()
            } else { queue = tracks }
        }
        if !queue.contains(where: { $0.id == track.id }) { queue.append(track); orderedQueue.append(track) }
        state.ids = queue.map(\.id)
        if !shuffle, let position, queue.indices.contains(position), queue[position].id == track.id {
            play(at: position)
        } else {
            play(at: queue.firstIndex(where: { $0.id == track.id }) ?? 0)
        }
    }
    func play(at index: Int) {
        guard queue.indices.contains(index) else { return }
        let track = queue[index]
        guard FileManager.default.fileExists(atPath: track.path) else { pause(); error = localized("文件已移动或删除，请重新导入。"); return }
        retryTask?.cancel()
        retryTask = nil
        preparedItem = nil
        audio.actionAtItemEnd = .pause
        let url = URL(fileURLWithPath: track.path)
        if let prepared = audio.items().dropFirst().first,
           (prepared.asset as? AVURLAsset)?.url == url, prepared.status != .failed {
            prepared.audioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
            if prepared.audioMix == nil { configureAudioMix?(prepared) }
            audio.advanceToNextItem()
        } else {
            audio.removeAllItems()
            let item = AVPlayerItem(url: url)
            item.audioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
            configureAudioMix?(item)
            audio.insert(item, after: nil)
        }
        observedItem = audio.currentItem
        markCurrent(track, at: index)
        fadeTask?.cancel()
        if crossfadeSeconds > 0 {
            let steps = 15
            let totalNs = UInt64(min(crossfadeSeconds, 6.0) * 1_000_000_000)
            let stepNs = max(20_000_000, totalNs / UInt64(steps))
            audio.volume = Float(volume) * 0.05
            fadeTask = Task { @MainActor [weak self] in
                for step in 1...steps {
                    try? await Task.sleep(nanoseconds: stepNs)
                    guard !Task.isCancelled, let self else { return }
                    let frac = Float(step) / Float(steps)
                    self.audio.volume = Float(self.volume) * (0.05 + 0.95 * frac)
                }
            }
        } else {
            audio.volume = Float(volume)
        }
        wantsPlayback = true
        playing = true
        audio.playImmediately(atRate: Float(playbackRate))
        prepareNextItem()
    }

    private func markCurrent(_ track: Track, at index: Int) {
        statusObservation = observedItem?.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            if item.status == .failed {
                Task { @MainActor [weak self, weak item] in
                    guard let self, let item, item === self.observedItem else { return }
                    self.recover(item)
                }
            }
        }
        state.index = index
        current = track
        track.lastPlayed = Date()
        progress = 0
        duration = track.duration
        seekLockUntil = .distantPast
        seekTarget = 0
        hasRetried = false
        // Saving the entire library (including artwork) must not delay audio startup.
        historySave?.cancel()
        if saveLibrary != nil {
            historySave = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard let self, !Task.isCancelled else { return }
                do { try self.saveLibrary?() } catch { self.error = error.localizedDescription }
            }
        }
    }
    // AVQueuePlayer schedules the boundary in its audio pipeline. The end notification
    // and KVO can arrive in either order. Only the prepared object can commit it.
    private func acceptNativeTransition() {
        guard let item = preparedItem, audio.currentItem === item, observedItem !== item,
              queue.indices.contains(state.index + 1) else { return }
        observedItem = item
        preparedItem = nil
        let next = state.index + 1
        markCurrent(queue[next], at: next)
        fadeTask?.cancel()
        audio.volume = Float(volume)
        item.audioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
        if item.audioMix == nil { configureAudioMix?(item) }
        playing = wantsPlayback
        if wantsPlayback { audio.rate = Float(playbackRate) }
        prepareNextItem()
        publish(force: true)
    }

    func updateEndPolicy() {
        let allowed = canAdvanceDirectly?() ?? (shouldStopOnAutomaticTrackEnd == nil)
        audio.actionAtItemEnd = allowed && preparedItem != nil ? .advance : .pause
    }

    private func recover(_ item: AVPlayerItem) {
        guard wantsPlayback, retryTask == nil, let track = current else { return }
        guard !hasRetried, FileManager.default.fileExists(atPath: track.path) else {
            pause()
            error = item.error?.localizedDescription ?? tr("无法继续播放此曲。", "This track cannot continue playing.")
            return
        }
        hasRetried = true
        let offset = progress
        retryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled, self.wantsPlayback, self.observedItem === item else { return }
            self.retryTask = nil
            self.play(at: self.state.index)
            self.hasRetried = true
            if offset > 0 { self.seek(offset) }
        }
    }

    private func prepareNextItem() {
        guard let currentItem = audio.currentItem else { return }
        preparedItem = nil
        defer { updateEndPolicy() }
        let next = state.index + 1
        let target = queue.indices.contains(next) ? queue[next].path : nil
        for pending in audio.items().dropFirst() {
            if let target, (pending.asset as? AVURLAsset)?.url.path == target, pending.status != .failed {
                preparedItem = pending
                return
            }
            audio.remove(pending)
        }
        guard let target, FileManager.default.fileExists(atPath: target) else { return }
        let item = AVPlayerItem(url: URL(fileURLWithPath: target))
        item.audioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
        configureAudioMix?(item)
        if audio.canInsert(item, after: currentItem) {
            audio.insert(item, after: currentItem)
            preparedItem = item
        }
    }
    func applyPlaybackSettings(rate: Double, preservePitch: Bool) {
        let clamped = max(0.65, min(1.35, rate.isFinite ? rate : 1.0))
        self.playbackRate = clamped
        self.preservePitch = preservePitch
        let algo: AVAudioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
        audio.currentItem?.audioTimePitchAlgorithm = algo
        preparedItem?.audioTimePitchAlgorithm = algo
        if let currentItem = audio.currentItem, currentItem.audioMix == nil {
            configureAudioMix?(currentItem)
        }
        if wantsPlayback && (playing || audio.timeControlStatus == .playing) {
            audio.rate = Float(clamped)
        }
    }
    func resume() {
        if current == nil { if !queue.isEmpty { play(at: 0) }; return }
        if audio.currentItem?.status == .failed {
            let offset = progress
            play(at: state.index)
            if offset > 0, wantsPlayback { seek(offset) }
            return
        }
        if duration > 0 && progress >= duration { seek(0) }
        wantsPlayback = true
        playing = true
        audio.currentItem?.audioTimePitchAlgorithm = preservePitch ? .timeDomain : .varispeed
        if let item = audio.currentItem, item.audioMix == nil { configureAudioMix?(item) }
        audio.playImmediately(atRate: Float(playbackRate))
        publish()
    }
    func pause() { retryTask?.cancel(); retryTask = nil; wantsPlayback = false; audio.pause(); playing = false; publish() }
    func toggle() { (playing || wantsPlayback) ? pause() : resume() }
    func seek(_ value: Double) {
        guard current != nil, value.isFinite else { return }
        let target = max(0, min(duration, value))
        seekTarget = target
        seekLockUntil = Date().addingTimeInterval(0.5)
        progress = target
        audio.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        publish(force: true)
    }
    func next(automatic: Bool = false) {
        if automatic, shouldStopOnAutomaticTrackEnd?() == true {
            pause()
            return
        }
        // Hard rule: playback always advances to the literal next track and never
        // shuffles, wraps or repeats another song behind the user's back.
        guard !queue.isEmpty else { return }
        let nextIndex = state.index + 1
        guard nextIndex < queue.count else {
            if stepUnified?(1) == true { return }
            if automatic {
                pause()
                progress = duration
            }
            return
        }
        play(at: nextIndex)
    }
    func previous() {
        if let stepUnified { _ = stepUnified(-1); return }
        if progress > 3 { seek(0); return }
        guard !queue.isEmpty else { return }
        let index = state.index > 0 ? state.index - 1 : (state.repeatMode == .all ? queue.count - 1 : 0)
        play(at: index)
    }
    func replaceFollowing(with tracks: [Track]) {
        guard current != nil else { return }
        queue = Array(queue.prefix(state.index + 1)) + tracks
        orderedQueue = queue
        state.ids = queue.map(\.id)
        prepareNextItem()
    }

    func enqueue(_ track: Track) { queue.append(track); orderedQueue.append(track); state.ids = queue.map(\.id); prepareNextItem() }
    func remove(at index: Int) {
        guard queue.indices.contains(index), current == nil || index != state.index else { return }
        let removed = queue.remove(at: index)
        if let original = orderedQueue.firstIndex(where: { $0.id == removed.id }) { orderedQueue.remove(at: original) }
        if index < state.index { state.index -= 1 }; state.ids = queue.map(\.id)
        state.index = min(state.index, max(0, queue.count - 1))
        prepareNextItem()
    }
    private func reorderRemaining() {
        let split = current == nil ? 0 : min(queue.count, state.index + 1)
        let prefix = Array(queue.prefix(split)); var tail = Array(queue.dropFirst(split))
        if shuffle { tail.shuffle() }
        else { tail.sort { left, right in (orderedQueue.firstIndex(where: { $0.id == left.id }) ?? 0) < (orderedQueue.firstIndex(where: { $0.id == right.id }) ?? 0) } }
        queue = prefix + tail; state.ids = queue.map(\.id)
        prepareNextItem()
    }
    private var lastPublished = Date.distantPast
    private var publishedTrack: String?
    private var publishedPlaying: Bool?
    /// The media bridge is an XPC round trip; talking to it four times a second
    /// for a clock nobody reads at that rate is pure overhead. Update it on
    /// state changes, and otherwise about once a second.
    private func publish(force: Bool = false) {
        guard let t = current else { return }
        let changed = t.id != publishedTrack || playing != publishedPlaying
        guard force || changed || Date().timeIntervalSince(lastPublished) > 1.0 else { return }
        lastPublished = Date(); publishedTrack = t.id; publishedPlaying = playing
        #if !MELT_PORTABLE
        CrystalDesktopCenter.shared.notifyPlaybackUpdated()
        #endif
    }
    func importFiles(context: ModelContext) {
        guard !importing else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK else { return }
        let urls = Self.expandAudioURLs(panel.urls)
        Task {
            _ = await importURLs(urls, context: context)
        }
    }

    /// Rescans previously imported local music folders for newly added audio files.
    /// Returns the number of newly added tracks.
    @discardableResult
    func rescanLocalFolders(context: ModelContext) async -> Int {
        guard !importing else { return 0 }
        #if MELT_PORTABLE
        let existing = context.tracks
        #else
        let existing = (try? context.fetch(FetchDescriptor<Track>())) ?? []
        #endif
        var folders = Set<URL>()
        for track in existing {
            let fileURL = URL(fileURLWithPath: track.path)
            if fileURL.path.contains("/Resources/Demo/") { continue }
            let dir = fileURL.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.path) {
                folders.insert(dir)
            }
        }
        guard !folders.isEmpty else { return 0 }
        let candidateURLs = await Task.detached(priority: .userInitiated) {
            Self.expandAudioURLs(Array(folders))
        }.value
        return await importURLs(candidateURLs, context: context)
    }

    private nonisolated static func expandAudioURLs(_ roots: [URL]) -> [URL] {
        let exts: Set<String> = ["flac", "wav", "aiff", "aif", "m4a", "mp3", "alac", "aac", "ogg", "opus", "dsf", "dff"]
        let fm = FileManager.default
        var results: [URL] = []
        for root in roots {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: root.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                results.append(root)
            } else if let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) {
                for case let url as URL in enumerator {
                    if exts.contains(url.pathExtension.lowercased()) {
                        results.append(url)
                    }
                }
            }
        }
        return results
    }

    @discardableResult
    private func importURLs(_ urls: [URL], context: ModelContext) async -> Int {
        guard !importing, !urls.isEmpty else { return 0 }
        importing = true
        defer { importing = false }
        var added = 0
        for url in urls {
            do {
                let path = url.resolvingSymlinksInPath().standardizedFileURL.path
                let identity = path
                #if MELT_PORTABLE
                if context.tracks.contains(where: { $0.id == identity }) { continue }
                #else
                if try !context.fetch(FetchDescriptor<Track>(predicate: #Predicate { $0.id == identity })).isEmpty { continue }
                #endif
                let asset = AVURLAsset(url: url)
                let duration = try await asset.load(.duration).seconds
                guard duration.isFinite, duration > 0 else { continue }
                let metadata = try await asset.load(.commonMetadata)
                var title = url.deletingPathExtension().lastPathComponent
                var artist = tr("未知艺术家")
                var album = tr("未命名专辑")
                var artwork: Data?
                for item in metadata {
                    switch item.commonKey {
                    case .commonKeyTitle: title = try await item.load(.stringValue) ?? title
                    case .commonKeyArtist: artist = try await item.load(.stringValue) ?? artist
                    case .commonKeyAlbumName: album = try await item.load(.stringValue) ?? album
                    case .commonKeyArtwork: artwork = try await item.load(.dataValue)
                    default: break
                    }
                }
                context.insert(Track(path: path, title: title, artist: artist, album: album, duration: duration, artwork: artwork))
                try context.save()
                added += 1
            } catch {
                self.error = tr("导入 \(url.lastPathComponent) 失败：\(error.localizedDescription)", "Couldn't import \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return added
    }
}
