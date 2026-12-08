import Foundation

/// Runtime language helpers. Static interface text is resolved through
/// `Localizable.strings`; values that are built at runtime (counts, status
/// lines, error messages) come through here so they never fall back to Chinese
/// while the app is in English mode.
enum MeltLocale {
    static var isEnglish: Bool { UserDefaults.standard.string(forKey: "language") == "en" }
}

func tr(_ key: String) -> String { localized(key) }

func tr(_ chinese: String, _ english: String) -> String {
    MeltLocale.isEnglish ? english : chinese
}

func songsLabel(_ count: Int) -> String {
    MeltLocale.isEnglish ? "\(count) song\(count == 1 ? "" : "s")" : "\(count) 首"
}

/// Well-known platform playlist names stay recognizable in English mode;
/// everything else is user data and keeps its original language.
func libraryTitle(_ raw: String) -> String {
    guard MeltLocale.isEnglish else { return raw }
    switch raw {
    case "我喜欢": return "Liked Songs"
    case "最近播放": return "Recently Played"
    case "默认收藏": return "Favorites"
    default: return raw
    }
}

func playlistsLabel(_ count: Int) -> String {
    MeltLocale.isEnglish ? "\(count) playlist\(count == 1 ? "" : "s")" : "\(count) 个歌单"
}
