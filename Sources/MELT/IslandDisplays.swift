import AppKit
import CryptoKit

struct IslandDisplay: Equatable {
    let key: String
    let name: String
    let builtIn: Bool
    let systemIsland: Bool
    let frame: NSRect
    let visible: NSRect
    let cameraWidth: CGFloat
    let cameraHeight: CGFloat

    // PROLED XDR panels already have a system island. A top safe area by itself
    // doesn't distinguish them from a camera notch on a Liquid Retina screen.
    static func hasSystemIsland(builtIn: Bool, model: String, name: String) -> Bool {
        builtIn && (["Mac17,10", "Mac17,11", "Mac17,12", "Mac17,13"].contains(model)
                    || name.localizedCaseInsensitiveContains("PROLED"))
    }

    private static let model: String = {
        var length = 0
        guard sysctlbyname("hw.model", nil, &length, nil, 0) == 0, length > 1 else { return "" }
        var bytes = [UInt8](repeating: 0, count: length)
        guard sysctlbyname("hw.model", &bytes, &length, nil, 0) == 0 else { return "" }
        return String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
    }()

    @MainActor static func connected() -> [IslandDisplay] {
        var keys = Set<String>()
        return NSScreen.screens.compactMap { screen in
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { return nil }
            let builtin = CGDisplayIsBuiltin(id) != 0
            let name = screen.localizedName
            var key = "internal"
            if !builtin {
                // The numeric screen number may change on reconnect. Do not expose
                // hardware UUIDs to WebKit or use the non-unique display name as a key.
                if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
                    let raw = CFUUIDCreateString(nil, uuid) as String
                    key = SHA256.hash(data: Data(raw.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
                } else {
                    key = "display-\(id)"
                }
            }
            if !keys.insert(key).inserted { key += "-\(id)" }
            let height = screen.safeAreaInsets.top
            let width: CGFloat
            if height > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                width = max(0, screen.frame.width - left.width - right.width)
            } else {
                width = height > 0 ? 180 : 0
            }
            return IslandDisplay(key: key, name: name, builtIn: builtin,
                systemIsland: hasSystemIsland(builtIn: builtin, model: model, name: name),
                frame: screen.frame, visible: screen.visibleFrame, cameraWidth: width, cameraHeight: height)
        }
    }
}

struct IslandGlass: Codable, Equatable {
    var enabled = true
    var height = 30

    // Even at the highest setting, leave the cutout and most of the
    // player opaque. Only the bottom fraction can sample the desktop.
    var fraction: CGFloat { CGFloat(min(45, max(15, height))) / 100 }
}

struct IslandPreferences: Codable, Equatable {
    enum Mode: String, Codable { case auto, primary, all, custom }
    enum Style: String, Codable { case notch, pill }
    var mode: Mode = .auto
    var styles: [String: Style] = [:]
    var custom: Set<String>?
    // Optional in storage so existing display selections decode unchanged.
    private var storedGlass: IslandGlass?
    var glass: IslandGlass {
        get { storedGlass ?? IslandGlass() }
        set { storedGlass = newValue }
    }

    // NSScreen.screens[0] is the system primary, unlike NSScreen.main which
    // follows the key window. Never silently move a pinned overlay on unplug.
    func selected(in displays: [IslandDisplay]) -> Set<String> {
        switch mode {
        case .auto:
            let chosen = displays.first(where: { $0.builtIn && ($0.cameraHeight > 0 || $0.systemIsland) }) ?? displays.first
            return Set([chosen?.key].compactMap { $0 })
        case .primary: return Set(displays.prefix(1).map(\.key))
        case .all: return Set(displays.map(\.key))
        case .custom: return (custom ?? []).intersection(displays.map(\.key))
        }
    }

    mutating func choose(_ next: Mode, displays: [IslandDisplay]) {
        if next == .custom, custom == nil {
            custom = selected(in: displays).subtracting(displays.filter(\.systemIsland).map(\.key))
        }
        mode = next
    }

    mutating func toggle(_ key: String, visible: Bool, displays: [IslandDisplay]) {
        guard displays.contains(where: { $0.key == key && !$0.systemIsland }) else { return }
        if mode != .custom {
            custom = selected(in: displays).subtracting(displays.filter(\.systemIsland).map(\.key))
            mode = .custom
        }
        if visible { custom?.insert(key) } else { custom?.remove(key) }
    }

    func targets(_ displays: [IslandDisplay]) -> [IslandDisplay] {
        let selected = selected(in: displays)
        return displays.filter { !$0.systemIsland && selected.contains($0.key) }
    }
}

struct IslandGeometry: Equatable {
    let compact: NSRect
    let expanded: NSRect
    let notch: Bool
    let cameraInset: CGFloat

    init(screen: IslandDisplay, style: IslandPreferences.Style) {
        let attached = style == .notch
        let gap = attached ? screen.cameraHeight : 0
        let top = attached ? screen.frame.maxY :
            min(screen.visible.maxY, screen.frame.maxY - screen.cameraHeight) - 6
        let width = attached ? max(186, screen.cameraWidth + 100) : 162
        func rect(_ w: CGFloat, _ h: CGFloat) -> NSRect {
            let actual = min(w, screen.frame.width)
            return NSRect(x: (screen.frame.midX - actual / 2).rounded(), y: top - h, width: actual, height: h)
        }
        compact = rect(width, attached ? max(30, gap + 2) : 32)
        expanded = rect(max(attached ? 448 : 376, width + 28), (attached ? 166 : 151) + gap)
        notch = attached
        cameraInset = gap
    }
}

@MainActor final class PlaybackIsland: NSObject {
    static let shared = PlaybackIsland()
    weak var playlist: UnifiedPlaylist?
    private let defaults: UserDefaults
    private let key = "crystal.island.displays.v1"
    private let enabledKey = "crystal.showIsland"
    private(set) var preferences: IslandPreferences
    private(set) var displays: [IslandDisplay] = []
    private var panels: [String: IslandSurface] = [:]
    private var hasTrack = false
    private var previewKey: String?
    private var previewTask: Task<Void, Never>?
    var enabled: Bool { defaults.object(forKey: enabledKey) as? Bool ?? true }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(IslandPreferences.self, from: $0) } ?? IslandPreferences()
        super.init()
        displays = IslandDisplay.connected()
        NotificationCenter.default.addObserver(self, selector: #selector(reloadScreens),
             name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func reloadScreens() {
        displays = IslandDisplay.connected()
        if !displays.contains(where: { $0.key == previewKey }) { cancelPreview() }
        render()
    }

    func setEnabled(_ value: Bool) {
        defaults.set(value, forKey: enabledKey)
        cancelPreview()
        render()
    }

    func reset() {
        preferences = IslandPreferences()
        defaults.removeObject(forKey: key)
        setEnabled(true)
    }

    func configure(_ body: [String: Any]) {
        let previous = preferences
        if let value = body["glassEnabled"] as? Bool {
            preferences.glass.enabled = value
        } else if let value = body["glassHeight"] as? Int {
            preferences.glass.height = min(45, max(15, value))
        } else if let raw = body["mode"] as? String, let mode = IslandPreferences.Mode(rawValue: raw) {
            preferences.choose(mode, displays: displays)
        } else if let id = body["display"] as? String, displays.contains(where: { $0.key == id && !$0.systemIsland }) {
            if let raw = body["style"] as? String, let style = IslandPreferences.Style(rawValue: raw) {
                preferences.styles[id] = style
            } else if let visible = body["visible"] as? Bool {
                preferences.toggle(id, visible: visible, displays: displays)
            } else if body["preview"] as? Bool == true {
                preview(id)
                return
            } else { return }
        } else { return }
        guard preferences != previous else { return }
        if let data = try? JSONEncoder().encode(preferences) { defaults.set(data, forKey: key) }
        if preferences.glass != previous.glass, let id = previewKey {
            // Keep the current preview open while the height slider moves.
            preview(id)
        } else {
            cancelPreview()
            render()
        }
    }

    var settings: [String: Any] {
        let selected = preferences.selected(in: displays)
        let screens: [[String: Any]] = displays.enumerated().map { index, screen in
            ["id": screen.key, "name": screen.name, "primary": index == 0,
             "builtin": screen.builtIn, "native": screen.systemIsland, "notched": screen.cameraHeight > 0,
             "style": (preferences.styles[screen.key] ?? .notch).rawValue,
             "selected": selected.contains(screen.key), "width": Int(screen.frame.width), "height": Int(screen.frame.height)]
        }
        let offline = preferences.custom?.subtracting(displays.map(\.key)).count ?? 0
        return ["mode": preferences.mode.rawValue, "screens": screens, "offline": offline,
                "glassEnabled": preferences.glass.enabled, "glassHeight": preferences.glass.height]
    }

    func update(hasTrack: Bool) {
        if self.hasTrack != hasTrack { cancelPreview() }
        self.hasTrack = hasTrack
        render()
    }

    private func cancelPreview() {
        previewTask?.cancel()
        previewTask = nil
        previewKey = nil
    }

    private func preview(_ key: String) {
        cancelPreview()
        previewKey = key
        render()
        panels[key]?.expand(forPreview: true)
        previewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(7))
            guard let self, !Task.isCancelled else { return }
            self.previewKey = nil
            self.render()
        }
    }

    private func render() {
        var targets = hasTrack && enabled ? preferences.targets(displays) : []
        if let key = previewKey, !targets.contains(where: { $0.key == key }),
           let extra = displays.first(where: { $0.key == key && !$0.systemIsland }) { targets.append(extra) }
        let ids = Set(targets.map(\.key))
        for id in Array(panels.keys) where !ids.contains(id) { panels.removeValue(forKey: id)?.hide() }
        for screen in targets {
            let layout = IslandGeometry(screen: screen, style: preferences.styles[screen.key] ?? .notch)
            let surface = panels[screen.key] ?? IslandSurface(geometry: layout)
            panels[screen.key] = surface
            surface.playlist = playlist
            surface.present(layout, preview: !hasTrack, glass: preferences.glass)
        }
    }
}
