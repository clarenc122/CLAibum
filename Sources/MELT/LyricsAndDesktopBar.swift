import AppKit
import SwiftUI

struct TimedLyricLine: Equatable {
    struct Segment: Equatable {
        let time: Double
        let text: String
    }
    let time: Double
    let text: String
    var words: [Segment] = []
}

@MainActor
final class LyricsEngine: ObservableObject {
    static let shared = LyricsEngine()

    @Published private(set) var lines: [String] = []
    @Published private(set) var activeIndex: Int = -1
    @Published private(set) var currentTrackTitle: String = ""
    @Published private(set) var currentTrackArtist: String = ""
    @Published private(set) var isPlaying: Bool = false

    private(set) var timedLines: [TimedLyricLine] = []
    private(set) var trackID: String = ""
    private(set) var revision = 0
    private var latestTime = 0.0
    private var fromPage = false

    func cues(for id: String) -> [[String: Any]] {
        guard trackID == id, !id.isEmpty else { return [] }
        if timedLines.isEmpty { return lines.map { ["text": $0] } }
        return timedLines.map { line in
            var cue: [String: Any] = ["text": line.text, "time": line.time]
            if !line.words.isEmpty {
                cue["words"] = line.words.map { ["time": $0.time, "text": $0.text] as [String: Any] }
            }
            return cue
        }
    }
    private var currentKey: String = ""
    private var fetchTask: Task<Void, Never>?
    private var memoryCache: [String: [TimedLyricLine]] = [:]

    private init() {}

    var currentLineText: String {
        guard lines.indices.contains(activeIndex) else {
            if !currentTrackTitle.isEmpty {
                return currentTrackArtist.isEmpty ? currentTrackTitle : "\(currentTrackTitle) — \(currentTrackArtist)"
            }
            return tr("CLAibum · 准备聆听", "CLAibum · Ready to play")
        }
        return lines[activeIndex]
    }

    var nextLineText: String {
        let next = activeIndex + 1
        guard lines.indices.contains(next) else { return "" }
        return lines[next]
    }

    func updatePlayback(
        trackID: String,
        title: String,
        artist: String,
        album: String,
        filePath: String?,
        time: Double,
        duration: Double,
        playing: Bool,
        domLyrics: [String],
        domIndex: Int
    ) {
        latestTime = time
        if currentTrackTitle != title { currentTrackTitle = title }
        if currentTrackArtist != artist { currentTrackArtist = artist }
        if isPlaying != playing { isPlaying = playing }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = "\(trackID)|\(cleanTitle)|\(cleanArtist)|\(album)"
        if currentKey != key {
            fetchTask?.cancel()
            currentKey = key
            self.trackID = trackID
            fromPage = false
            timedLines = []
            lines = []
            activeIndex = -1
            revision &+= 1
            guard !trackID.isEmpty, !cleanTitle.isEmpty else { return }
            if domLyrics.isEmpty {
                fetchLyrics(title: cleanTitle, artist: cleanArtist, album: album, duration: duration, filePath: filePath, key: key)
            }
        }
        if !domLyrics.isEmpty && timedLines.isEmpty {
            if lines != domLyrics { lines = domLyrics; revision &+= 1 }
            if activeIndex != domIndex { activeIndex = domIndex }
            fromPage = true
            return
        }
        if fromPage && domLyrics.isEmpty {
            fromPage = false
            lines = []
            activeIndex = -1
            revision &+= 1
            fetchLyrics(title: cleanTitle, artist: cleanArtist, album: album, duration: duration, filePath: filePath, key: key)
        }

        if !timedLines.isEmpty {
            let idx = Self.activeLineIndex(in: timedLines, at: time)
            if idx != activeIndex {
                activeIndex = idx
            }
        }
    }

    private func fetchLyrics(title: String, artist: String, album: String, duration: Double, filePath: String?, key: String) {
        fetchTask?.cancel()

        if let cached = memoryCache[key] {
            applyTimedLines(cached)
            return
        }

        if let filePath, !filePath.isEmpty {
            let url = URL(fileURLWithPath: filePath).deletingPathExtension().appendingPathExtension("lrc")
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                let parsed = Self.parseLRC(content)
                if !parsed.isEmpty {
                    memoryCache[key] = parsed
                    applyTimedLines(parsed)
                    return
                }
            }
        }

        fetchTask = Task { [weak self] in
            guard let lrcText = await Self.fetchFromLRCLib(title: title, artist: artist, album: album, duration: duration) else { return }
            guard !Task.isCancelled else { return }
            let parsed = Self.parseLRC(lrcText)
            guard !parsed.isEmpty else { return }
            await MainActor.run {
                guard let self, self.currentKey == key else { return }
                self.memoryCache[key] = parsed
                self.applyTimedLines(parsed)
            }
        }
    }

    private func applyTimedLines(_ parsed: [TimedLyricLine]) {
        timedLines = parsed
        fromPage = false
        revision &+= 1
        lines = parsed.map(\.text)
        activeIndex = Self.activeLineIndex(in: parsed, at: latestTime)
    }

    private static func activeLineIndex(in lines: [TimedLyricLine], at time: Double) -> Int {
        guard !lines.isEmpty else { return -1 }
        var lo = 0
        var hi = lines.count - 1
        var best = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= time {
                best = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return best
    }

    static func parseLRC(_ raw: String) -> [TimedLyricLine] {
        let stamp = #"(\d{1,3}):([0-5]\d)(?:[\.:](\d{1,3}))?"#
        guard let lineTags = try? NSRegularExpression(pattern: #"\["# + stamp + #"\]"#),
              let wordTags = try? NSRegularExpression(pattern: "<" + stamp + ">") else { return [] }
        let offset = raw.firstMatch(of: /\[offset:([+-]?\d+)\]/).flatMap { Double($0.1) }.map { $0 / 1000 } ?? 0
        func seconds(_ m: NSTextCheckingResult, _ str: NSString) -> Double {
            let min = Double(str.substring(with: m.range(at: 1))) ?? 0
            let sec = Double(str.substring(with: m.range(at: 2))) ?? 0
            let frac = m.range(at: 3).location == NSNotFound ? 0 : Double("0." + str.substring(with: m.range(at: 3))) ?? 0
            return max(0, min * 60 + sec + frac - offset)
        }
        var result: [TimedLyricLine] = []
        for line in raw.components(separatedBy: .newlines) {
            let full = NSRange(line.startIndex..., in: line)
            let tags = lineTags.matches(in: line, range: full)
            guard let first = tags.first else { continue }
            let base = seconds(first, line as NSString)
            let body = lineTags.stringByReplacingMatches(in: line, range: full, withTemplate: "")
                .trimmingCharacters(in: .whitespaces)
            let ns = body as NSString
            let markers = wordTags.matches(in: body, range: NSRange(location: 0, length: ns.length))
            var segments: [TimedLyricLine.Segment] = []
            if let marker = markers.first, marker.range.location > 0 {
                segments.append(.init(time: base, text: ns.substring(to: marker.range.location)))
            }
            for (index, marker) in markers.enumerated() {
                let lower = NSMaxRange(marker.range)
                let upper = index + 1 < markers.count ? markers[index + 1].range.location : ns.length
                let start = max(segments.last?.time ?? base, seconds(marker, ns))
                segments.append(.init(time: start, text: ns.substring(with: NSRange(location: lower, length: upper - lower))))
            }
            let text = segments.isEmpty ? body : segments.map(\.text).joined()
            guard !text.isEmpty else { continue }
            for tag in tags {
                let time = seconds(tag, line as NSString)
                let words = segments.map { TimedLyricLine.Segment(time: time + $0.time - base, text: $0.text) }
                result.append(.init(time: time, text: text, words: words))
            }
        }
        return result.sorted { $0.time < $1.time }
    }

    private static func fetchFromLRCLib(title: String, artist: String, album: String, duration: Double) async -> String? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty && artist != "未知艺术家" && artist != "Unknown Artist" {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        if !album.isEmpty && album != "未命名专辑" {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if duration > 10 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        comps?.queryItems = items

        if let url = comps?.url, let synced = await queryLRCLibEndpoint(url) {
            return synced
        }

        var searchComps = URLComponents(string: "https://lrclib.net/api/search")
        searchComps?.queryItems = [URLQueryItem(name: "q", value: "\(title) \(artist)".trimmingCharacters(in: .whitespaces))]
        if let url = searchComps?.url, let synced = await queryLRCLibSearch(url) {
            return synced
        }
        return nil
    }

    private static func queryLRCLibEndpoint(_ url: URL) async -> String? {
        var req = URLRequest(url: url, timeoutInterval: 6)
        req.setValue("CLAibum/1.9", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let synced = obj["syncedLyrics"] as? String, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return synced
        }
        return nil
    }

    private static func queryLRCLibSearch(_ url: URL) async -> String? {
        var req = URLRequest(url: url, timeoutInterval: 6)
        req.setValue("CLAibum/1.9", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        for item in arr {
            if let synced = item["syncedLyrics"] as? String, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return synced
            }
        }
        return nil
    }
}

private final class DesktopLyricsPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopLyricsController: ObservableObject {
    static let shared = DesktopLyricsController()

    @Published private(set) var isVisible: Bool = false

    var onTogglePlay: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?

    private var panel: DesktopLyricsPanel?

    private init() {
        let saved = UserDefaults.standard.bool(forKey: "crystal.desktopLyricsVisible")
        if saved {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                self.setVisible(true)
            }
        }
    }

    func toggle() {
        setVisible(!isVisible)
    }

    func setVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: "crystal.desktopLyricsVisible")
        isVisible = visible
        if visible {
            ensurePanel()
            panel?.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
    }

    private func ensurePanel() {
        if panel != nil { return }
        let width: CGFloat = 680
        let height: CGFloat = 88
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = screenFrame.midX - width / 2
        let y = screenFrame.minY + 44

        let p = DesktopLyricsPanel(
            contentRect: NSRect(x: x, y: y, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true

        let hosting = NSHostingView(rootView: DesktopLyricsOverlayView(
            lyrics: LyricsEngine.shared,
            controller: self
        ))
        p.contentView = hosting
        panel = p
    }
}

private struct DesktopLyricsOverlayView: View {
    @ObservedObject var lyrics: LyricsEngine
    @ObservedObject var controller: DesktopLyricsController
    @State private var hovering = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(hovering ? 0.92 : 0.72)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.32), radius: 18, y: 8)

            HStack(spacing: 14) {
                VStack(alignment: .center, spacing: 3) {
                    Text(lyrics.currentLineText)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.white, Color.white.opacity(0.86)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: Color.black.opacity(0.45), radius: 4, y: 1)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .animation(.easeInOut(duration: 0.22), value: lyrics.currentLineText)

                    if !lyrics.nextLineText.isEmpty {
                        Text(lyrics.nextLineText)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity)

                if hovering {
                    HStack(spacing: 6) {
                        iconBtn("backward.fill") { controller.onPrevious?() }
                        iconBtn(lyrics.isPlaying ? "pause.fill" : "play.fill") { controller.onTogglePlay?() }
                        iconBtn("forward.fill") { controller.onNext?() }
                        iconBtn("xmark") { controller.setVisible(false) }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .padding(6)
        .onHover { inside in
            withAnimation(.easeInOut(duration: 0.18)) {
                hovering = inside
            }
        }
    }

    private func iconBtn(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
