import Foundation
#if !MELT_PORTABLE
import SwiftData
#endif
@MainActor enum DemoLibrary {
    static func install(context: ModelContext) throws {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Demo") else { return }
        let items = [("Glass Tides", "cover.jpg"), ("Rose Current", "cover-pink.jpg"), ("Violet Hours", "cover-purple.jpg"), ("Blue Drift", "cover-blue.jpg")]
        for (title, image) in items {
            let url = root.appendingPathComponent(title + ".wav")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            #if MELT_PORTABLE
            if context.tracks.contains(where: { $0.path == url.path }) { continue }
            #else
            let path = url.path
            if try !context.fetch(FetchDescriptor<Track>(predicate: #Predicate { $0.path == path })).isEmpty { continue }
            #endif
            context.insert(Track(path: url.path, title: title, artist: "MELT Studio · 合成演示", album: title, duration: 24, artwork: try Data(contentsOf: root.appendingPathComponent(image))))
        }
        try context.save()
    }
}
