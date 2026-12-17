import Foundation

// MARK: - MELT IGNITION · shared timeline
//
// One clock, one set of numbers. The visual renderer and the procedural score
// both read this timeline, so a spotlight hit and its THOOM can never drift
// apart: the audio cues are expressed in the very same seconds the renderer
// samples. Nothing here depends on SwiftUI, so `verify.sh` can prove the
// ordering, the skipping behaviour and the mode/speed math without a window.

enum MeltIgnitionMode: String, CaseIterable, Identifiable {
    case odyssey, full, lite, logoOnly, direct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .odyssey: return tr("史诗长片", "Grand Odyssey")
        case .full: return tr("完整品牌动画", "Full cinematic")
        case .lite: return tr("精简品牌动画", "Lite")
        case .logoOnly: return tr("仅显示 Logo", "Logo only")
        case .direct: return tr("直接进入主页", "Straight in")
        }
    }

    var detail: String {
        switch self {
        case .odyssey: return tr("约 18 秒五幕简悦光影长卷", "18s minimalist luxury opening film")
        case .full: return tr("虚空起，交接止", "Void to handoff")
        case .lite: return tr("压缩空镜与停留", "Trims the empty beats")
        case .logoOnly: return tr("只点亮品牌徽标", "Lights the CLAibum emblem only")
        case .direct: return tr("直接进入可用主页", "Straight to the library")
        }
    }
}

enum MeltIgnitionStyle: String, CaseIterable, Identifiable {
    case grandOdyssey
    case orbital
    case liquidGlass
    case acousticWave
    case eclipseHalo

    var id: String { rawValue }

    /// Base runtime (seconds) when playing in `full` mode; `odyssey` mode extends every style into a long film.
    func duration(for mode: MeltIgnitionMode, speed: MeltIgnitionSpeed) -> Double {
        if mode == .direct { return 0 }
        let base: Double
        switch mode {
        case .odyssey:
            base = (self == .grandOdyssey) ? 19.5 : 15.0
        case .full:
            base = (self == .grandOdyssey) ? 16.5 : 7.4
        case .lite:
            base = (self == .grandOdyssey) ? 10.5 : 4.8
        case .logoOnly:
            base = 3.0
        case .direct:
            base = 0.0
        }
        return base * speed.scale
    }
}

enum MeltIgnitionSpeed: String, CaseIterable, Identifiable {
    case fast, standard, cinematic

    var id: String { rawValue }

    /// Multiplier applied to every stage duration.
    var scale: Double {
        switch self {
        case .fast: return 0.46
        case .standard: return 1.0
        case .cinematic: return 1.28
        }
    }

    var title: String {
        switch self {
        case .fast: return tr("快速", "Fast")
        case .standard: return tr("标准", "Standard")
        case .cinematic: return tr("电影级", "Cinematic")
        }
    }
}

enum MeltIgnitionStage: String, CaseIterable {
    case void, welcome, anticipation, ignition, assembly, signature, dissolution, handoff
}

struct MeltIgnitionTimeline {
    struct Span {
        let stage: MeltIgnitionStage
        let start: Double
        let duration: Double
        var end: Double { start + duration }
    }

    let spans: [Span]
    let mode: MeltIgnitionMode
    let speed: MeltIgnitionSpeed

    var total: Double { spans.last?.end ?? 0 }

    func span(_ stage: MeltIgnitionStage) -> Span? {
        spans.first { $0.stage == stage && $0.duration > 0 }
    }

    func contains(_ stage: MeltIgnitionStage) -> Bool { span(stage) != nil }

    /// Normalised 0…1 position inside one stage; 0 when the stage is absent.
    func progress(_ stage: MeltIgnitionStage, at time: Double) -> Double {
        guard let span = span(stage) else { return 0 }
        let raw = (time - span.start) / span.duration
        return min(1, max(0, raw))
    }

    func stage(at time: Double) -> MeltIgnitionStage {
        guard let first = spans.first else { return .void }
        if time < first.start { return first.stage }
        for span in spans where time < span.end { return span.stage }
        return spans.last?.stage ?? .handoff
    }

    /// True once every stage has run out — the overlay can safely tear down.
    func isFinished(at time: Double) -> Bool { time >= total }

    static func make(mode: MeltIgnitionMode, speed: MeltIgnitionSpeed = .standard) -> MeltIgnitionTimeline {
        let base: [(MeltIgnitionStage, Double)]
        switch mode {
        case .odyssey:
            base = [(.void, 1.20), (.welcome, 3.20), (.anticipation, 1.60), (.ignition, 2.20),
                    (.assembly, 3.60), (.signature, 3.80), (.dissolution, 2.40), (.handoff, 1.50)]
        case .full:
            base = [(.void, 0.40), (.welcome, 0.90), (.anticipation, 0.30), (.ignition, 0.30),
                    (.assembly, 0.60), (.signature, 0.70), (.dissolution, 0.60), (.handoff, 0.40)]
        case .lite:
            base = [(.void, 0.15), (.welcome, 0.38), (.anticipation, 0.18), (.ignition, 0.26),
                    (.assembly, 0.46), (.signature, 0.42), (.dissolution, 0.40), (.handoff, 0.30)]
        case .logoOnly:
            base = [(.void, 0.18), (.welcome, 0.0), (.anticipation, 0.10), (.ignition, 0.28),
                    (.assembly, 0.0), (.signature, 0.42), (.dissolution, 0.36), (.handoff, 0.26)]
        case .direct:
            base = [(.void, 0.0), (.welcome, 0.0), (.anticipation, 0.0), (.ignition, 0.0),
                    (.assembly, 0.0), (.signature, 0.0), (.dissolution, 0.0), (.handoff, 0.0)]
        }
        var cursor = 0.0
        var spans: [Span] = []
        for (stage, duration) in base {
            let scaled = duration * speed.scale
            spans.append(Span(stage: stage, start: cursor, duration: scaled))
            cursor += scaled
        }
        return MeltIgnitionTimeline(spans: spans, mode: mode, speed: speed)
    }
}

// MARK: - Cues

/// Audio events expressed on the visual timeline (seconds), never on their own
/// timer. The score is rendered into one buffer using exactly these offsets.
struct MeltIgnitionCues {
    var thoom: Double
    var assemblyTicks: [Double]
    var chime: Double
    var dissolve: Double
    var tail: Double { dissolve + 1.4 }

    init(timeline: MeltIgnitionTimeline) {
        thoom = timeline.span(.ignition)?.start ?? 0
        if let assembly = timeline.span(.assembly) {
            // M·E·L·T settle at 10%, 16%, 23%, 30% of the assembly window.
            assemblyTicks = [0.10, 0.16, 0.23].map { assembly.start + assembly.duration * $0 }
        } else {
            assemblyTicks = []
        }
        chime = (timeline.span(.signature)?.start ?? thoom) + 0.04
        dissolve = timeline.span(.dissolution)?.start ?? timeline.total
    }
}

// MARK: - Easing shared by renderer and tests

enum MeltIgnitionEase {
    static func clamp(_ value: Double, _ low: Double = 0, _ high: Double = 1) -> Double {
        min(high, max(low, value))
    }

    static func smootherstep(_ t: Double) -> Double {
        let x = clamp(t)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    static func easeOutCubic(_ t: Double) -> Double {
        let x = clamp(t)
        return 1 - pow(1 - x, 3)
    }

    static func easeInOutSine(_ t: Double) -> Double {
        let x = clamp(t)
        return -(cos(.pi * x) - 1) / 2
    }

    /// Normalised progress of `t` across the window a…b, eased.
    static func window(_ t: Double, _ a: Double, _ b: Double) -> Double {
        guard b > a else { return t >= b ? 1 : 0 }
        return smootherstep((t - a) / (b - a))
    }

    /// Rises over a…b, falls over c…d — the shape of every fade in the film.
    static func pulse(_ t: Double, in a: Double, full b: Double, down c: Double, out d: Double) -> Double {
        window(t, a, b) * (1 - window(t, c, d))
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * clamp(t)
    }
}
