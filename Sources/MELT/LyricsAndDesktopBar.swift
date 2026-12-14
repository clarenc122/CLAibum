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

private final class DesktopLyricsHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum DesktopLyricsScale: String, CaseIterable {
    case compact
    case medium
    case large

    var defaultWidth: CGFloat {
        switch self {
        case .compact: return 360
        case .medium: return 500
        case .large: return 640
        }
    }

    var contentHeight: CGFloat {
        switch self {
        case .compact: return 46
        case .medium: return 64
        case .large: return 74
        }
    }

    var primaryFontSize: CGFloat {
        switch self {
        case .compact: return 14
        case .medium: return 17
        case .large: return 19
        }
    }

    var next: DesktopLyricsScale {
        switch self {
        case .compact: return .medium
        case .medium: return .large
        case .large: return .compact
        }
    }
}

@MainActor
final class DesktopLyricsController: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = DesktopLyricsController()

    @Published private(set) var isVisible: Bool = false
    @Published private(set) var scale: DesktopLyricsScale = .medium

    var onTogglePlay: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?

    private var panel: DesktopLyricsPanel?
    private let shadowPad: CGFloat = 14
    private let minWidth: CGFloat = 260
    private let maxWidth: CGFloat = 760
    private var contentWidth: CGFloat = 500

    private let visibleKey = "crystal.desktopLyricsVisible"
    private let scaleKey = "crystal.desktopLyricsScale.v1"
    private let widthKey = "crystal.desktopLyricsWidth.v1"
    private let originXKey = "crystal.desktopLyricsOriginX.v1"
    private let originYKey = "crystal.desktopLyricsOriginY.v1"

    private override init() {
        super.init()
        if let raw = UserDefaults.standard.string(forKey: scaleKey),
           let restored = DesktopLyricsScale(rawValue: raw) {
            scale = restored
        }
        let savedWidth = UserDefaults.standard.double(forKey: widthKey)
        if savedWidth >= Double(minWidth), savedWidth <= Double(maxWidth) {
            contentWidth = CGFloat(savedWidth)
        } else {
            contentWidth = scale.defaultWidth
        }

        let saved = UserDefaults.standard.bool(forKey: visibleKey)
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
        UserDefaults.standard.set(visible, forKey: visibleKey)
        isVisible = visible
        if visible {
            ensurePanel()
            panel?.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
    }

    func cycleScale() {
        scale = scale.next
        contentWidth = scale.defaultWidth
        UserDefaults.standard.set(scale.rawValue, forKey: scaleKey)
        UserDefaults.standard.set(Double(contentWidth), forKey: widthKey)
        applySizeKeepingCenter(animate: true)
    }

    private var resizeStartMouseX: CGFloat?
    private var resizeStartFrame: NSRect?

    func beginResize() {
        resizeStartMouseX = NSEvent.mouseLocation.x
        resizeStartFrame = panel?.frame
    }

    func updateResize(fromLeadingEdge: Bool) {
        guard let panel, let startX = resizeStartMouseX, let startFrame = resizeStartFrame else { return }
        let dx = NSEvent.mouseLocation.x - startX
        let startContentW = startFrame.width - shadowPad * 2
        let proposedW = fromLeadingEdge ? (startContentW - dx) : (startContentW + dx)
        let clampedW = min(maxWidth, max(minWidth, proposedW))
        contentWidth = clampedW

        var next = startFrame
        next.size.width = clampedW + shadowPad * 2
        if fromLeadingEdge {
            next.origin.x = startFrame.maxX - next.size.width
        }
        panel.setFrame(next, display: true)
        saveGeometry(next)
    }

    func endResize() {
        resizeStartMouseX = nil
        resizeStartFrame = nil
    }

    private func applySizeKeepingCenter(animate: Bool) {
        guard let panel else { return }
        let newW = contentWidth + shadowPad * 2
        let newH = scale.contentHeight + shadowPad * 2
        let old = panel.frame
        let nextFrame = NSRect(
            x: (old.midX - newW / 2).rounded(),
            y: (old.midY - newH / 2).rounded(),
            width: newW,
            height: newH
        )
        panel.setFrame(nextFrame, display: true, animate: animate)
        saveGeometry(nextFrame)
    }

    private func saveGeometry(_ frame: NSRect) {
        UserDefaults.standard.set(Double(contentWidth), forKey: widthKey)
        UserDefaults.standard.set(Double(frame.origin.x), forKey: originXKey)
        UserDefaults.standard.set(Double(frame.origin.y), forKey: originYKey)
    }

    func windowDidMove(_ notification: Notification) {
        guard let frame = panel?.frame else { return }
        saveGeometry(frame)
    }

    private func ensurePanel() {
        if panel != nil { return }
        let panelW = contentWidth + shadowPad * 2
        let panelH = scale.contentHeight + shadowPad * 2
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var origin = NSPoint(
            x: (screenFrame.midX - panelW / 2).rounded(),
            y: (screenFrame.minY + 38).rounded()
        )
        if UserDefaults.standard.object(forKey: originXKey) != nil,
           UserDefaults.standard.object(forKey: originYKey) != nil {
            let savedOrigin = NSPoint(
                x: UserDefaults.standard.double(forKey: originXKey),
                y: UserDefaults.standard.double(forKey: originYKey)
            )
            let savedRect = NSRect(origin: savedOrigin, size: NSSize(width: panelW, height: panelH))
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(savedRect) }) {
                origin = savedOrigin
            }
        }

        let p = DesktopLyricsPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: panelW, height: panelH)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        // Disable AppKit's rectangular window shadow so there is NEVER a dark square box
        // around the rounded capsule; SwiftUI renders the clean contoured shadow instead.
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.delegate = self

        let hosting = DesktopLyricsHostingView(rootView: DesktopLyricsOverlayView(
            lyrics: LyricsEngine.shared,
            controller: self,
            shadowPad: shadowPad
        ))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentView = hosting
        panel = p
    }
}

private struct DesktopLyricsOverlayView: View {
    @ObservedObject var lyrics: LyricsEngine
    @ObservedObject var controller: DesktopLyricsController
    let shadowPad: CGFloat
    @State private var hovering = false
    @State private var resizing = false

    var body: some View {
        let isCompact = controller.scale == .compact
        let corner: CGFloat = isCompact ? 18 : 22

        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color.black.opacity(hovering ? 0.42 : 0.28))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.36), Color.white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.85
                        )
                )
                .shadow(color: Color.black.opacity(0.28), radius: 10, y: 4)

            HStack(spacing: isCompact ? 8 : 12) {
                VStack(alignment: .center, spacing: isCompact ? 0 : 2) {
                    Text(lyrics.currentLineText)
                        .font(.system(size: controller.scale.primaryFontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: Color.black.opacity(0.45), radius: 3, y: 1)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .animation(.easeInOut(duration: 0.2), value: lyrics.currentLineText)

                    if !isCompact, !lyrics.nextLineText.isEmpty {
                        Text(lyrics.nextLineText)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.62))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity)

                if hovering || resizing {
                    HStack(spacing: 4) {
                        iconBtn("backward.fill", help: tr("上一首", "Previous")) { controller.onPrevious?() }
                        iconBtn(lyrics.isPlaying ? "pause.fill" : "play.fill", help: lyrics.isPlaying ? tr("暂停", "Pause") : tr("播放", "Play")) {
                            controller.onTogglePlay?()
                        }
                        iconBtn("forward.fill", help: tr("下一首", "Next")) { controller.onNext?() }
                        iconBtn(
                            isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
                            help: tr("切换大 / 中 / 小尺寸", "Cycle Compact / Medium / Large")
                        ) {
                            controller.cycleScale()
                        }
                        iconBtn("xmark", help: tr("关闭桌面歌词", "Hide Lyrics")) { controller.setVisible(false) }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .padding(.horizontal, isCompact ? 14 : 18)
            .padding(.vertical, isCompact ? 6 : 9)

            // Subtle right-edge horizontal resize drag handle (appears softly on hover)
            HStack {
                Color.clear
                    .frame(width: 10)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { _ in
                                if !resizing {
                                    resizing = true
                                    controller.beginResize()
                                }
                                controller.updateResize(fromLeadingEdge: true)
                            }
                            .onEnded { _ in
                                resizing = false
                                controller.endResize()
                            }
                    )
                    .onHover { inside in
                        if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                    }
                Spacer(minLength: 0)
                ZStack {
                    Color.clear.frame(width: 12)
                    if hovering || resizing {
                        Capsule()
                            .fill(Color.white.opacity(0.45))
                            .frame(width: 3, height: isCompact ? 16 : 22)
                            .padding(.trailing, 3)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { _ in
                            if !resizing {
                                resizing = true
                                controller.beginResize()
                            }
                            controller.updateResize(fromLeadingEdge: false)
                        }
                        .onEnded { _ in
                            resizing = false
                            controller.endResize()
                        }
                )
                .onHover { inside in
                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
            }
        }
        .padding(shadowPad)
        .onHover { inside in
            withAnimation(.easeInOut(duration: 0.16)) {
                hovering = inside
            }
        }
    }

    private func iconBtn(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.92))
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
