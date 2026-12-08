#if MELT_PORTABLE
import SwiftUI
// Command Line Tools lack SwiftData compiler plugins. This explicit fallback
// uses an atomic JSON store; full Xcode builds use the SwiftData model instead.
struct StoredTrack: Codable {
    var path: String; var title: String; var artist: String; var album: String
    var duration: Double; var artwork: Data?; var favorite: Bool; var added: Date; var lastPlayed: Date?
    init(_ t: Track) { path = t.path; title = t.title; artist = t.artist; album = t.album; duration = t.duration; artwork = t.artwork; favorite = t.favorite; added = t.added; lastPlayed = t.lastPlayed }
    func track() -> Track { let t = Track(path: path, title: title, artist: artist, album: album, duration: duration, artwork: artwork); t.favorite = favorite; t.added = added; t.lastPlayed = lastPlayed; return t }
}
@MainActor final class ModelContext {
    static let fallback = ModelContext(empty: ())
    private init(empty: Void) { url = URL(fileURLWithPath: "/dev/null") }
    var tracks: [Track] = []
    var recoveryMessage: String?
    let url: URL
    init(directory customDirectory: URL? = nil) throws {
        // `MELT_DATA_DIR` points the store at another folder: useful for testing
        // a first launch without disturbing the library you actually listen to.
        let override = ProcessInfo.processInfo.environment["MELT_DATA_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        let directory = try customDirectory ?? override ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("MELT")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("library-preview.json")
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                let stored = try JSONDecoder().decode([StoredTrack].self, from: Data(contentsOf: url))
                var seen = Set<String>()
                tracks = stored.map { $0.track() }.filter { $0.duration.isFinite && $0.duration > 0 && seen.insert($0.id).inserted }
            } catch {
                let backup = directory.appendingPathComponent("library-damaged-" + UUID().uuidString + ".json")
                try FileManager.default.copyItem(at: url, to: backup)
                recoveryMessage = localized("资料库文件损坏，原文件已备份。请重新导入音乐。") + "\n" + backup.path
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { try? self?.save() } }
    }
    func insert(_ track: Track) { tracks.insert(track, at: 0) }
    func save() throws { try JSONEncoder().encode(tracks.map(StoredTrack.init)).write(to: url, options: .atomic) }
}
@MainActor final class ModelContainer {
    let mainContext: ModelContext
    init(for type: Track.Type) throws { mainContext = try ModelContext() }
}
private struct ContextKey: EnvironmentKey {
    static let defaultValue: ModelContext? = nil
}
extension EnvironmentValues {
    var modelContext: ModelContext { get { self[ContextKey.self] ?? MainActor.assumeIsolated { ModelContext.fallback } } set { self[ContextKey.self] = newValue } }
}
extension Scene {
    func modelContainer(_ container: ModelContainer) -> some Scene { environment(\.modelContext, container.mainContext) }
}
#endif
