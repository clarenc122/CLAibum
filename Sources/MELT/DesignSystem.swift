import SwiftUI
import AppKit
import ImageIO
import QuartzCore

// MARK: - Design tokens
//
// One place for every radius, gap, duration, type size and semantic colour.
// Views must read these instead of inventing their own numbers.

enum MeltRadius {
    static let tiny: CGFloat = 6
    static let small: CGFloat = 8
    static let button: CGFloat = 12
    static let field: CGFloat = 13
    static let row: CGFloat = 11
    static let card: CGFloat = 16
    static let cardLarge: CGFloat = 20
    static let menu: CGFloat = 20
    static let panel: CGFloat = 24
    static let stage: CGFloat = 30
    static let capsule: CGFloat = 999

    /// TSA-064: an inner surface keeps its geometry tied to the outer one.
    static func concentric(_ outer: CGFloat, inset: CGFloat) -> CGFloat {
        max(tiny, outer - inset)
    }
}

enum MeltSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let section: CGFloat = 40
    static let page: CGFloat = 48
}

enum MeltMotion {
    static let micro: Animation = .easeOut(duration: 0.13)
    static let button: Animation = .easeOut(duration: 0.16)
    static let menu: Animation = .easeOut(duration: 0.21)
    static let popover: Animation = .easeOut(duration: 0.23)
    static let page: Animation = .easeInOut(duration: 0.30)
    static let immersive: Animation = .easeInOut(duration: 0.42)
    static let theme: Animation = .easeInOut(duration: 0.32)
    static let ambient: Animation = .easeInOut(duration: 1.05)
    static let bouncy: Animation = .spring(response: 0.34, dampingFraction: 0.82)
    static let morph: Animation = .spring(response: 0.38, dampingFraction: 0.84)
    /// Motion collapses to a plain fade when the system asks for less movement.
    static func soft(_ reduce: Bool) -> Animation { reduce ? .linear(duration: 0.12) : morph }
}

enum MeltFont {
    static let pageTitle = Font.system(size: 30, weight: .semibold)
    static let sectionTitle = Font.system(size: 22, weight: .semibold)
    static let cardTitle = Font.system(size: 16, weight: .semibold)
    static let body = Font.system(size: 13.5, weight: .regular)
    static let bodyMedium = Font.system(size: 13.5, weight: .medium)
    static let control = Font.system(size: 12.5, weight: .medium)
    static let caption = Font.system(size: 12, weight: .regular)
    static let micro = Font.system(size: 10.5, weight: .medium)
    static let badge = Font.system(size: 10, weight: .medium)
    static func number(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .medium).monospacedDigit() }
}

// MARK: - Semantic colour

struct MeltColors {
    let scheme: ColorScheme

    var isDark: Bool { scheme == .dark }

    var textPrimary: Color { isDark ? .white.opacity(0.94) : .black.opacity(0.88) }
    var textSecondary: Color { isDark ? .white.opacity(0.62) : .black.opacity(0.57) }
    var textTertiary: Color { isDark ? .white.opacity(0.40) : .black.opacity(0.37) }
    var textDisabled: Color { isDark ? .white.opacity(0.26) : .black.opacity(0.24) }

    var surface: Color { isDark ? Color(white: 0.12).opacity(0.32) : .white.opacity(0.36) }
    var surfaceElevated: Color { isDark ? Color(white: 0.18).opacity(0.38) : .white.opacity(0.44) }
    var surfaceSunken: Color { isDark ? .white.opacity(0.05) : .white.opacity(0.28) }

    var separator: Color { isDark ? .white.opacity(0.16) : .white.opacity(0.52) }
    var hover: Color { isDark ? .white.opacity(0.11) : .white.opacity(0.38) }
    var selected: Color { isDark ? .white.opacity(0.18) : .white.opacity(0.56) }

    var accent: Color {
        if UserDefaults.standard.bool(forKey: "customAccentEnabled") {
            let r = UserDefaults.standard.object(forKey: "customAccentR") as? Double ?? 0.42
            let g = UserDefaults.standard.object(forKey: "customAccentG") as? Double ?? 0.68
            let b = UserDefaults.standard.object(forKey: "customAccentB") as? Double ?? 0.98
            return Color(red: r, green: g, blue: b)
        }
        return isDark ? Color(red: 0.56, green: 0.72, blue: 0.99) : Color(red: 0.24, green: 0.50, blue: 0.92)
    }
    var success: Color { Color(red: 0.32, green: 0.78, blue: 0.56) }
    var warning: Color { Color(red: 0.92, green: 0.68, blue: 0.30) }
    var error: Color { Color(red: 0.92, green: 0.40, blue: 0.42) }

    /// Ultra-translucent crystal underlay for clear Liquid Glass.
    var glassUnderlay: Color {
        isDark ? Color.white.opacity(0.05) : .white.opacity(0.22)
    }
    var glassRimTop: Color { isDark ? .white.opacity(0.38) : .white.opacity(0.82) }
    var glassRimMid: Color { isDark ? .white.opacity(0.10) : .white.opacity(0.28) }
    var glassRimBottom: Color { isDark ? .white.opacity(0.20) : .white.opacity(0.48) }
    var glassShadow: Color { .black.opacity(isDark ? 0.28 : 0.10) }
}

func meltColors(_ scheme: ColorScheme) -> MeltColors { MeltColors(scheme: scheme) }

// MARK: - Material mode & glass levels

enum MeltMaterial: String, CaseIterable, Identifiable {
    case adaptive, liquid, frosted, solid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .adaptive: return tr("自适应", "Adaptive")
        case .liquid: return tr("液态玻璃", "Liquid Glass")
        case .frosted: return tr("磨砂玻璃", "Frosted")
        case .solid: return tr("不透明", "Solid")
        }
    }

    var detail: String {
        switch self {
        case .adaptive: return tr("按浮层层级自动选择材质", "Picks a material per layer")
        case .liquid: return tr("系统原生玻璃折射", "System glass refraction")
        case .frosted: return tr("柔和磨砂模糊", "Soft frosted blur")
        case .solid: return tr("最高清晰度，无透明度", "Maximum clarity, no translucency")
        }
    }
}

enum MeltGlassLevel {
    case solid, subtle, floating, premium
}

enum MeltQuality: String, CaseIterable, Identifiable {
    case high, balanced, performance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .high: return tr("高画质", "High")
        case .balanced: return tr("平衡", "Balanced")
        case .performance: return tr("性能优先", "Performance")
        }
    }

    var detail: String {
        switch self {
        case .high: return tr("原生玻璃、完整三层环境光", "Native glass, all three lights")
        case .balanced: return tr("玻璃降一级、光晕略收", "One glass level down, softer glow")
        case .performance: return tr("不透明材质、关闭环境光", "Solid surfaces, ambient light off")
        }
    }
}

extension MeltQuality {
    var resolvedLevel: MeltGlassLevel {
        switch self {
        case .high: return .premium
        case .balanced: return .floating
        case .performance: return .solid
        }
    }

    var ambientScale: Double {
        switch self {
        case .high: return 1
        case .balanced: return 0.75
        case .performance: return 0
        }
    }
}

enum MeltCrystalTier: String, CaseIterable, Identifiable {
    case clear, soft, optical, obsidian, solid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clear: return tr("晶透清澈", "Crystal Clear")
        case .soft: return tr("柔和透光", "Crystal Soft")
        case .optical: return tr("光学晶棱", "Crystal Optical")
        case .obsidian: return tr("曜黑晶透", "Crystal Obsidian")
        case .solid: return tr("实体高对比", "Crystal Solid")
        }
    }
}

/// Unified Material Resolver: centralizes macOS version, color scheme,
/// tint luminance, accessibility, and MELT CRYSTAL 3.0 optical controls.
struct MeltMaterialResolution {
    let isSolid: Bool
    let wantsNativeGlass: Bool
    let wantsClearStyle: Bool
    let specularTop: Double
    let lensShadow: Double
    let underlayBoost: Double
    let transmittance: Double
    let haze: Double
    let edgeReflection: Double
    let shadowRadius: CGFloat
    let shadowY: CGFloat

    static func resolve(
        level: MeltGlassLevel,
        material: MeltMaterial,
        quality: MeltQuality,
        scheme: ColorScheme,
        reduceTransparency: Bool,
        tint: Color?,
        crystalEnabled: Bool = true,
        transmittanceSlider: Double = 0.85,
        hazeSlider: Double = 0.14,
        specularSlider: Double = 1.0,
        edgeReflectionSlider: Double = 1.0
    ) -> MeltMaterialResolution {
        let forceLiquid = (material == .liquid && crystalEnabled && !reduceTransparency && quality != .performance)
        let isSolid = !crystalEnabled || reduceTransparency || material == .solid || quality == .performance || (level == .solid && !forceLiquid)
        let wantsNative: Bool
        if isSolid {
            wantsNative = false
        } else {
            switch material {
            case .liquid: wantsNative = true
            case .frosted, .solid: wantsNative = false
            case .adaptive: wantsNative = true
            }
        }
        let wantsClearStyle = (material == .liquid)
        let tClamped = min(1.0, max(0.10, transmittanceSlider))
        let hClamped = min(0.60, max(0.0, hazeSlider))
        let sScale = min(1.5, max(0.0, specularSlider))
        let eScale = min(1.5, max(0.0, edgeReflectionSlider))

        let specularTop: Double
        if isSolid {
            specularTop = 0
        } else {
            let base: Double
            switch (level, scheme == .dark) {
            case (.solid, true), (.subtle, true): base = 0.16
            case (.solid, false), (.subtle, false): base = 0.32
            case (.floating, true): base = 0.24
            case (.floating, false): base = 0.44
            case (.premium, true): base = 0.32
            case (.premium, false): base = 0.56
            }
            specularTop = base * sScale
        }

        let lensShadow: Double
        switch level {
        case .solid: lensShadow = forceLiquid ? 0.025 : 0
        case .subtle: lensShadow = 0.03
        case .floating: lensShadow = 0.045
        case .premium: lensShadow = 0.065
        }

        let underlayBoost: Double
        if !isSolid, let tint {
            let ns = NSColor(tint).usingColorSpace(.sRGB) ?? .white
            let luma = 0.2126 * ns.redComponent + 0.7152 * ns.greenComponent + 0.0722 * ns.blueComponent
            underlayBoost = luma > 0.76 ? 0.08 : 0
        } else {
            underlayBoost = 0
        }

        let shadowRadius: CGFloat
        let shadowY: CGFloat
        switch level {
        case .solid: shadowRadius = forceLiquid ? 8 : 0; shadowY = forceLiquid ? 3 : 0
        case .subtle: shadowRadius = 12; shadowY = 5
        case .floating: shadowRadius = 20; shadowY = 9
        case .premium: shadowRadius = 28; shadowY = 13
        }

        return MeltMaterialResolution(
            isSolid: isSolid,
            wantsNativeGlass: wantsNative,
            wantsClearStyle: wantsClearStyle,
            specularTop: specularTop,
            lensShadow: lensShadow,
            underlayBoost: underlayBoost,
            transmittance: tClamped,
            haze: hClamped,
            edgeReflection: eScale,
            shadowRadius: shadowRadius,
            shadowY: shadowY
        )
    }
}

/// The one glass surface used by every panel, popover, card and transport bar.
struct MeltGlassSurface: ViewModifier {
    var level: MeltGlassLevel = .subtle
    var radius: CGFloat = MeltRadius.card
    var tint: Color? = nil
    var shadow: Bool = true

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue
    @AppStorage("crystalEnabled") private var crystalEnabled = true
    @AppStorage("crystalTransmittance") private var crystalTransmittance = 0.85
    @AppStorage("crystalHaze") private var crystalHaze = 0.14
    @AppStorage("crystalSpecular") private var crystalSpecular = 1.0
    @AppStorage("crystalEdgeReflection") private var crystalEdgeReflection = 1.0
    @ObservedObject private var aura = MeltAuraCoordinator.shared

    private var material: MeltMaterial { MeltMaterial(rawValue: materialRaw) ?? .liquid }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }

    private var resolved: MeltMaterialResolution {
        MeltMaterialResolution.resolve(
            level: level,
            material: material,
            quality: quality,
            scheme: scheme,
            reduceTransparency: reduceTransparency,
            tint: tint,
            crystalEnabled: crystalEnabled,
            transmittanceSlider: crystalTransmittance,
            hazeSlider: crystalHaze,
            specularSlider: crystalSpecular,
            edgeReflectionSlider: crystalEdgeReflection
        )
    }

    func body(content: Content) -> some View {
        let colors = meltColors(scheme)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let res = resolved
        Group {
            if res.isSolid {
                content
                    .background(shape.fill(colors.surfaceElevated))
                    .overlay(shape.strokeBorder(colors.separator, lineWidth: 0.7))
            } else if res.wantsNativeGlass, #available(macOS 26.0, *) {
                let glassBase: SwiftUI.Glass = res.wantsClearStyle ? .clear : .regular
                let tintAlpha = (level == .premium ? 0.08 : 0.05) + res.haze * 0.14
                let styledGlass: SwiftUI.Glass = tint.map { glassBase.tint($0.opacity(tintAlpha)) } ?? glassBase
                content
                    .background {
                        // TSA-073: only the background carries density — text,
                        // icons and controls stay fully opaque. Clearer core
                        // (TSA-070), density concentrated near the rim.
                        shape.fill((scheme == .dark ? Color.black : Color.white)
                            .opacity(res.haze * 0.22 + (1 - res.transmittance) * 0.30))
                    }
                    .overlay {
                        if res.edgeReflection > 0.05 {
                            shape.strokeBorder(
                                meltCrystalRim(scheme: scheme,
                                               edgeReflection: res.edgeReflection,
                                               environment: aura.displayed.primary),
                                lineWidth: 0.75
                            )
                            .allowsHitTesting(false)
                        }
                    }
                    .glassEffect(styledGlass, in: shape)
            } else {
                content
                    .background {
                        ZStack {
                            shape.fill(colors.glassUnderlay.opacity(1.2 - res.transmittance * 0.45 + res.haze * 0.4))
                            shape.fill(AnyShapeStyle(.ultraThinMaterial))
                            if let tint {
                                shape.fill(tint.opacity(0.05))
                            }
                        }
                        .clipShape(shape)
                    }
                    .overlay {
                        shape.strokeBorder(
                            meltCrystalRim(scheme: scheme,
                                           edgeReflection: res.edgeReflection,
                                           environment: aura.displayed.primary),
                            lineWidth: 0.75
                        )
                    }
                    .shadow(color: shadow ? colors.glassShadow : .clear, radius: shadow ? res.shadowRadius : 0, y: shadow ? res.shadowY : 0)
            }
        }
        .animation(reduceMotion ? nil : MeltMotion.theme, value: materialRaw)
    }
}

/// Dedicated Panoramic Liquid Glass optical surface for MELT CORE 4.0 Dock.
/// Combines macOS 26 `Glass.clear.interactive()` transmission/refraction with
/// curved-end meniscus thickness, adaptive Fresnel reflection, and micro-dispersion.
struct PanoramicLiquidGlass: ViewModifier {
    var tint: Color?
    var pointerX: Double? // 0...1 normalized across dock, nil when pointer outside

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue

    private var isSolid: Bool {
        let m = MeltMaterial(rawValue: materialRaw) ?? .liquid
        let q = MeltQuality(rawValue: qualityRaw) ?? .high
        return reduceTransparency || m == .solid || q == .performance
    }

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let colors = meltColors(scheme)
        let capsule = Capsule(style: .continuous)
        let focusX = pointerX ?? 0.5

        Group {
            if isSolid {
                content
                    .background(capsule.fill(colors.surfaceElevated))
                    .overlay(capsule.strokeBorder(colors.separator, lineWidth: 0.8))
            } else {
                content
                    .background {
                        ZStack {
                            if #available(macOS 26.0, *) {
                                // Native macOS 26 NSGlassEffectView (.clear) in background so
                                // SwiftUI content & bitmap caching always render cleanly above it.
                                NativeGlass(cornerRadius: 999, tint: tint, clearStyle: true)
                            } else {
                                capsule.fill(.ultraThinMaterial)
                            }

                            // Optical body density: slightly thicker cool-glass wings on left/right,
                            // ultra-clear center transmission window (matches reference optics).
                            LinearGradient(
                                stops: [
                                    .init(color: (dark ? Color(red: 0.72, green: 0.76, blue: 0.84) : Color(red: 0.56, green: 0.60, blue: 0.68)).opacity(dark ? 0.24 : 0.18), location: 0.0),
                                    .init(color: (dark ? Color(red: 0.68, green: 0.74, blue: 0.84) : .white).opacity(dark ? 0.12 : 0.26), location: 0.26),
                                    .init(color: (tint ?? .white).opacity(dark ? 0.07 : 0.18), location: 0.50),
                                    .init(color: (dark ? Color(red: 0.68, green: 0.74, blue: 0.84) : .white).opacity(dark ? 0.12 : 0.26), location: 0.74),
                                    .init(color: (dark ? Color(red: 0.72, green: 0.76, blue: 0.84) : Color(red: 0.56, green: 0.60, blue: 0.68)).opacity(dark ? 0.24 : 0.18), location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )

                            // Top-to-bottom cylindrical lens curvature sheen
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(dark ? 0.18 : 0.42), location: 0.0),
                                    .init(color: .white.opacity(dark ? 0.03 : 0.08), location: 0.24),
                                    .init(color: .clear, location: 0.68),
                                    .init(color: .black.opacity(dark ? 0.16 : 0.06), location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                        .clipShape(capsule)
                    }
                    .overlay {
                        // Subtle edge lensing + micro chromatic dispersion + pointer-responsive Fresnel rim
                        ZStack {
                            // Inner curved-end meniscus shadow (gives 3D glass thickness, not plastic film)
                            capsule
                                .inset(by: 1.0)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [.white.opacity(dark ? 0.22 : 0.55), .clear, .black.opacity(dark ? 0.22 : 0.10)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1.2
                                )
                                .blur(radius: 0.6)

                            // Micro chromatic dispersion along top/bottom lens boundary + Fresnel highlight
                            capsule
                                .strokeBorder(
                                    LinearGradient(
                                        stops: [
                                            .init(color: Color(red: 0.58, green: 0.86, blue: 1.0).opacity(dark ? 0.34 : 0.38), location: 0.0),
                                            .init(color: .white.opacity((dark ? 0.42 : 0.72) * (pointerX != nil ? 1.15 : 0.92)), location: max(0.10, min(0.90, focusX))),
                                            .init(color: Color(red: 1.0, green: 0.78, blue: 0.62).opacity(dark ? 0.24 : 0.28), location: 1.0)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.85
                                )
                        }
                        .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(dark ? 0.28 : 0.10), radius: 18, y: 8)
            }
        }
    }
}

extension View {
    func panoramicLiquidGlass(tint: Color? = nil, pointerX: Double? = nil) -> some View {
        modifier(PanoramicLiquidGlass(tint: tint, pointerX: pointerX))
    }
}

extension View {
    /// TSA-088 — MELT CORE DOCK 5.0 surface.
    ///
    /// The transport bar used to be `.meltGlass(.floating)`, which stacks a
    /// level-scaled white density over the native glass: on a dark room that
    /// resolves to a flat grey capsule. This surface keeps the core almost fully
    /// transmissive so the album light passes through, and puts all the visual
    /// weight where glass actually has weight — a bright outer rim, a dark inner
    /// meniscus one point inside it, and a sheen that lives only in the top
    /// eighth of the bar instead of a wash over the whole body.
    func crystalDock(radius: CGFloat = MeltRadius.cardLarge, tint: Color? = nil) -> some View {
        modifier(MeltCrystalDock(radius: radius, tint: tint))
    }
}

struct MeltCrystalDock: ViewModifier {
    var radius: CGFloat = MeltRadius.cardLarge
    var tint: Color?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("crystalEnabled") private var crystalEnabled = true
    @AppStorage("crystalTransmittance") private var transmittance = 0.85
    @AppStorage("crystalHaze") private var haze = 0.14
    @AppStorage("crystalEdgeReflection") private var edgeReflection = 1.0
    @ObservedObject private var aura = MeltAuraCoordinator.shared

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let colors = meltColors(scheme)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let solid = reduceTransparency || MeltMaterial(rawValue: materialRaw) == .solid
        let clear = crystalEnabled ? min(1, max(0, transmittance)) : 0.45
        // Only a whisper of density in the body: 0.02…0.07, all of it cool.
        let bodyDensity = 0.02 + (1 - clear) * 0.10 + haze * 0.06
        let environment = aura.displayed.primary

        Group {
            if solid {
                content
                    .background(shape.fill(colors.surfaceElevated))
                    .overlay(shape.strokeBorder(colors.separator, lineWidth: 0.8))
            } else {
                content
                    .background {
                        ZStack {
                            if #available(macOS 26.0, *) {
                                NativeGlass(cornerRadius: 999, tint: tint, clearStyle: true)
                            } else {
                                shape.fill(.ultraThinMaterial)
                            }
                            // Environment-dependent density (TSA-075): the bar
                            // takes the album's own hue, never a neutral grey.
                            shape.fill(environment.opacity(dark ? bodyDensity * 0.9 : bodyDensity * 0.35))
                            shape.fill((dark ? Color.black : Color.white).opacity(bodyDensity * 0.35))
                        }
                        .clipShape(shape)
                    }
                    .overlay {
                        ZStack {
                            // Outer crystal rim: the light the glass catches.
                            shape.strokeBorder(
                                meltCrystalRim(scheme: scheme,
                                               edgeReflection: min(0.72, 0.30 + 0.42 * edgeReflection),
                                               environment: environment),
                                lineWidth: 0.9)
                            // Inner meniscus: one point of dark under the rim is
                            // what reads as thickness instead of a sticker.
                            shape.inset(by: 1.15)
                                .strokeBorder(
                                    LinearGradient(colors: [.white.opacity(dark ? 0.10 : 0.34),
                                                            .clear,
                                                            .black.opacity(dark ? 0.26 : 0.08)],
                                                   startPoint: .top, endPoint: .bottom),
                                    lineWidth: 1.0)
                                .blur(radius: 0.5)
                            // Sheen lives in the top eighth only.
                            VStack {
                                LinearGradient(colors: [.white.opacity(dark ? 0.11 : 0.42), .clear],
                                               startPoint: .top, endPoint: .bottom)
                                    .frame(height: 12)
                                    .blur(radius: 3)
                                Spacer(minLength: 0)
                            }
                            .clipShape(shape)
                            .allowsHitTesting(false)
                        }
                        .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(dark ? 0.34 : 0.12), radius: 20, y: 9)
            }
        }
    }
}

extension View {
    func meltGlass(_ level: MeltGlassLevel = .subtle,
                   radius: CGFloat = MeltRadius.card,
                   tint: Color? = nil,
                   shadow: Bool = true) -> some View {
        modifier(MeltGlassSurface(level: level, radius: radius, tint: tint, shadow: shadow))
    }
}

// MARK: - Native Liquid Glass bridge (macOS 26+)

/// Real `NSGlassEffectView`; MELT only draws its tint and rim on top.
/// On older systems the caller falls back to system materials.
@available(macOS 26.0, *)
private struct NativeGlass: NSViewRepresentable {
    var cornerRadius: CGFloat
    var tint: Color?
    var clearStyle: Bool = true

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = clearStyle ? .clear : .regular
        view.cornerRadius = cornerRadius
        view.tintColor = tint.map { NSColor($0).withAlphaComponent(0.16) }
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        view.style = clearStyle ? .clear : .regular
        view.cornerRadius = cornerRadius
        view.tintColor = tint.map { NSColor($0).withAlphaComponent(0.16) }
    }
}

// MARK: - Q-Bounce Liquid Elastic Physics & Custom MELT Brand Logo

struct MeltBouncyButtonStyle: ButtonStyle {
    @AppStorage("crystalElasticity") private var elasticity = 0.75
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        MeltBouncyBody(configuration: configuration, reduce: reduce, elasticity: elasticity)
    }

    private struct MeltBouncyBody: View {
        let configuration: ButtonStyleConfiguration
        let reduce: Bool
        let elasticity: Double
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            let e = min(1.0, max(0.0, elasticity))
            let scale: CGFloat = reduce ? 1.0 : (pressed ? (1.0 - 0.05 * e) : (hovering ? (1.0 + 0.03 * e) : 1.0))
            configuration.label
                .scaleEffect(scale)
                .onHover { hovering = $0 }
                .animation(.spring(response: 0.26, dampingFraction: max(0.55, 0.85 - e * 0.22)), value: pressed)
                .animation(.easeOut(duration: 0.16), value: hovering)
        }
    }
}

/// Preserved backup of the previous twin-peak monogram geometry (Chapter 06).
struct MeltLegacyMonogramShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.04, y: h * 0.88))
        p.addCurve(to: CGPoint(x: w * 0.27, y: h * 0.10), control1: CGPoint(x: w * 0.06, y: h * 0.36), control2: CGPoint(x: w * 0.16, y: h * 0.10))
        p.addCurve(to: CGPoint(x: w * 0.50, y: h * 0.56), control1: CGPoint(x: w * 0.37, y: h * 0.10), control2: CGPoint(x: w * 0.43, y: h * 0.56))
        p.addCurve(to: CGPoint(x: w * 0.73, y: h * 0.10), control1: CGPoint(x: w * 0.57, y: h * 0.56), control2: CGPoint(x: w * 0.63, y: h * 0.10))
        p.addCurve(to: CGPoint(x: w * 0.96, y: h * 0.88), control1: CGPoint(x: w * 0.84, y: h * 0.10), control2: CGPoint(x: w * 0.94, y: h * 0.36))
        p.addQuadCurve(to: CGPoint(x: w * 0.80, y: h * 0.88), control: CGPoint(x: w * 0.88, y: h * 0.95))
        p.addCurve(to: CGPoint(x: w * 0.71, y: h * 0.38), control1: CGPoint(x: w * 0.78, y: h * 0.58), control2: CGPoint(x: w * 0.75, y: h * 0.38))
        p.addCurve(to: CGPoint(x: w * 0.50, y: h * 0.78), control1: CGPoint(x: w * 0.65, y: h * 0.38), control2: CGPoint(x: w * 0.58, y: h * 0.78))
        p.addCurve(to: CGPoint(x: w * 0.29, y: h * 0.38), control1: CGPoint(x: w * 0.42, y: h * 0.78), control2: CGPoint(x: w * 0.35, y: h * 0.38))
        p.addCurve(to: CGPoint(x: w * 0.20, y: h * 0.88), control1: CGPoint(x: w * 0.25, y: h * 0.38), control2: CGPoint(x: w * 0.22, y: h * 0.58))
        p.addQuadCurve(to: CGPoint(x: w * 0.04, y: h * 0.88), control: CGPoint(x: w * 0.12, y: h * 0.95))
        p.closeSubpath()
        return p
    }
}

/// Canonical MELT NEXT Generation II brand vector: one continuous acoustic liquid
/// twin-peak wave forming a sculpted M with crisp silhouette even at 14pt.
struct MeltWaveMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        // Outer flowing acoustic crest
        p.move(to: CGPoint(x: w * 0.03, y: h * 0.86))
        p.addCurve(
            to: CGPoint(x: w * 0.28, y: h * 0.08),
            control1: CGPoint(x: w * 0.05, y: h * 0.44),
            control2: CGPoint(x: w * 0.15, y: h * 0.08)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.52),
            control1: CGPoint(x: w * 0.38, y: h * 0.08),
            control2: CGPoint(x: w * 0.43, y: h * 0.52)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.72, y: h * 0.08),
            control1: CGPoint(x: w * 0.57, y: h * 0.52),
            control2: CGPoint(x: w * 0.62, y: h * 0.08)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.97, y: h * 0.86),
            control1: CGPoint(x: w * 0.85, y: h * 0.08),
            control2: CGPoint(x: w * 0.95, y: h * 0.44)
        )
        // Tapered harmonic return forming optical prism thickness
        p.addCurve(
            to: CGPoint(x: w * 0.82, y: h * 0.90),
            control1: CGPoint(x: w * 0.96, y: h * 0.94),
            control2: CGPoint(x: w * 0.85, y: h * 0.94)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.70, y: h * 0.33),
            control1: CGPoint(x: w * 0.79, y: h * 0.56),
            control2: CGPoint(x: w * 0.75, y: h * 0.33)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.74),
            control1: CGPoint(x: w * 0.63, y: h * 0.33),
            control2: CGPoint(x: w * 0.58, y: h * 0.74)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.30, y: h * 0.33),
            control1: CGPoint(x: w * 0.42, y: h * 0.74),
            control2: CGPoint(x: w * 0.37, y: h * 0.33)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.18, y: h * 0.90),
            control1: CGPoint(x: w * 0.25, y: h * 0.33),
            control2: CGPoint(x: w * 0.21, y: h * 0.56)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.03, y: h * 0.86),
            control1: CGPoint(x: w * 0.15, y: h * 0.94),
            control2: CGPoint(x: w * 0.04, y: h * 0.94)
        )
        p.closeSubpath()
        return p
    }
}

/// CRYSTAL brand mark: a glass C made of one arc band, closed by two rounded
/// ends, with a slider knob on each end — the mixer gesture from the app icon.
struct CrystalMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = side * 0.5
        let inner = side * 0.30
        let thickness = outer - inner
        let start = Angle(degrees: 38)
        let end = Angle(degrees: 322)
        var p = Path()
        p.addArc(center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        p.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        p.closeSubpath()
        for angle in [start, end] {
            let r = thickness / 2
            let c = CGPoint(x: center.x + cos(angle.radians) * (inner + r),
                            y: center.y + sin(angle.radians) * (inner + r))
            p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
        return p
    }
}

enum MeltBrandMarkStyle {
    case optical, monochrome, primary
}

/// Unified MELT brand identity using `MeltWaveMarkShape` across sidebar,
/// control center, splash ignition, and menu bar icon.
struct MeltBrandMark: View {
    var iconSize: CGFloat = 24
    var showWordmark: Bool = true
    var style: MeltBrandMarkStyle = .optical
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = meltColors(scheme)
        let dark = scheme == .dark
        HStack(spacing: 9) {
            ZStack {
                if style == .primary {
                    RoundedRectangle(cornerRadius: iconSize * 0.28, style: .continuous)
                        .fill(LinearGradient(
                            colors: [dark ? Color(white: 0.20) : Color(white: 0.94), dark ? Color(white: 0.10) : Color(white: 0.84)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                        .overlay(RoundedRectangle(cornerRadius: iconSize * 0.28, style: .continuous)
                            .strokeBorder(.white.opacity(dark ? 0.24 : 0.72), lineWidth: 0.75))
                }
                CrystalMarkShape()
                    .fill(
                        LinearGradient(
                            colors: style == .monochrome
                                ? [colors.textPrimary, colors.textPrimary.opacity(0.82)]
                                : (dark
                                   ? [Color.white.opacity(0.95), Color(red: 0.82, green: 0.88, blue: 0.96).opacity(0.76)]
                                   : [Color.black.opacity(0.86), Color(red: 0.22, green: 0.28, blue: 0.38).opacity(0.74)]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .padding(style == .primary ? iconSize * 0.20 : 0)
                if style != .monochrome {
                    CrystalMarkShape()
                        .stroke(
                            LinearGradient(colors: [.white.opacity(dark ? 0.65 : 0.85), .clear],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: max(0.55, iconSize * 0.025)
                        )
                        .padding(style == .primary ? iconSize * 0.20 : 0)
                }
            }
            .frame(width: iconSize * (style == .primary ? 1.0 : 1.15), height: iconSize * (style == .primary ? 1.0 : 0.88))

            if showWordmark {
                Text("CRYSTAL")
                    .font(.system(size: max(10.5, iconSize * 0.44), weight: .bold, design: .rounded))
                    .tracking(1.7)
                    .foregroundStyle(colors.textPrimary)
            }
        }
    }

    /// Generates crisp template NSImage for macOS MenuBarExtra.
    static func menuBarIcon(size: CGFloat = 17) -> NSImage {
        let imgSize = NSSize(width: size * 1.18, height: size)
        let img = NSImage(size: imgSize, flipped: true) { rect in
            let inset = rect.insetBy(dx: 1.5, dy: 2.0)
            let cgPath = CrystalMarkShape().path(in: inset).cgPath
            NSColor.black.setFill()
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.addPath(cgPath)
                ctx.fillPath()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}

/// Pure sculpted optical `MELT` emblem for MELT CORE: no background card,
/// sitting directly inside the continuous Panoramic Liquid Glass.
struct MeltCoreEmblem: View {
    var size: CGFloat = 24
    var activeGlow: Double = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let ink = dark ? Color.white : Color.black
        ZStack {
            CrystalMarkShape()
                .fill(
                    LinearGradient(
                        colors: [
                            ink.opacity(dark ? 0.90 : 0.78),
                            ink.opacity(dark ? 0.62 : 0.50)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            CrystalMarkShape()
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(dark ? 0.60 : 0.80), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.65
                )
        }
        .frame(width: size * 1.14, height: size * 0.86)
        .shadow(color: .white.opacity(dark ? activeGlow * 0.25 : 0), radius: 6)
    }
}

// MARK: - MELT CORE 4.0 Adaptive Dynamic Center State Machine

enum MeltCoreState: Equatable {
    case idle
    case hovered
    case nowPlaying
    case trackChanged
    case volumeChanging(Int)
    case seeking
    case immersiveTransition
    case loading(String)
    case statusMessage(String)
}

@MainActor
final class MeltCoreController: ObservableObject {
    @Published private(set) var resolved: MeltCoreState = .idle
    @Published var isHovered: Bool = false { didSet { recompute() } }
    @Published var pinnedNowPlaying: Bool = false { didSet { recompute() } }
    @Published var isSeeking: Bool = false { didSet { recompute() } }
    @Published var isActivelyDraggingSeek: Bool = false { didSet { recompute() } }
    @Published private(set) var transient: MeltCoreState? = nil { didSet { recompute() } }

    private var externalLoading: String?
    private var externalStatus: String?
    private var lastTrackID: String?
    private var restoreTask: Task<Void, Never>?

    func toggleNowPlaying() {
        cancelTransient()
        if isSeeking {
            isSeeking = false
            pinnedNowPlaying = false
            return
        }
        pinnedNowPlaying.toggle()
    }

    func enterSeeking(autoCollapseAfter seconds: Double? = nil) {
        cancelTransient()
        isSeeking = true
        if let seconds {
            scheduleRestore(after: seconds) { [weak self] in
                guard let self, !self.isActivelyDraggingSeek else { return }
                self.isSeeking = false
            }
        }
    }

    func finishSeekingDrag() {
        isActivelyDraggingSeek = false
        scheduleRestore(after: 2.6) { [weak self] in
            guard let self, !self.isActivelyDraggingSeek, !self.isHovered else { return }
            self.isSeeking = false
        }
    }

    func reportVolume(_ volume: Double) {
        guard !isActivelyDraggingSeek else { return }
        let pct = Int((min(1, max(0, volume)) * 100).rounded())
        transient = .volumeChanging(pct)
        scheduleRestore(after: 1.5) { [weak self] in
            self?.transient = nil
        }
    }

    func reportTrack(id: String, hasRealTrack: Bool) {
        defer { lastTrackID = id }
        guard let prev = lastTrackID, prev != id, hasRealTrack else { return }
        guard !isActivelyDraggingSeek, !isSeeking, !pinnedNowPlaying else { return }
        transient = .trackChanged
        scheduleRestore(after: 3.0) { [weak self] in
            self?.transient = nil
        }
    }

    func reportImmersiveTransition() {
        transient = .immersiveTransition
        scheduleRestore(after: 0.65) { [weak self] in
            self?.transient = nil
        }
    }

    func syncExternal(loading: String?, status: String?) {
        externalLoading = loading
        externalStatus = status
        recompute()
    }

    private func cancelTransient() {
        restoreTask?.cancel()
        restoreTask = nil
        transient = nil
    }

    private func scheduleRestore(after seconds: Double, action: @escaping @MainActor () -> Void) {
        restoreTask?.cancel()
        restoreTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    /// Strict priority order: active user seeking > transient volume/immersive >
    /// pinned nowPlaying > trackChanged > loading/status > hover > idle.
    private func recompute() {
        let next: MeltCoreState
        if isActivelyDraggingSeek || isSeeking {
            next = .seeking
        } else if case .immersiveTransition = transient {
            next = .immersiveTransition
        } else if case .volumeChanging(let p) = transient {
            next = .volumeChanging(p)
        } else if pinnedNowPlaying {
            next = .nowPlaying
        } else if case .trackChanged = transient {
            next = .trackChanged
        } else if let load = externalLoading, !load.isEmpty {
            next = .loading(load)
        } else if isHovered {
            next = .hovered
        } else if let msg = externalStatus, !msg.isEmpty {
            next = .statusMessage(msg)
        } else {
            next = .idle
        }
        if resolved != next {
            resolved = next
        }
    }
}

// MARK: - Status badge

struct MeltStatusBadge: View {
    let text: String
    var tone: Color = .secondary
    var filled: Bool = true

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tone).frame(width: 4.5, height: 4.5)
            Text(text)
                .font(MeltFont.badge)
                .foregroundStyle(meltColors(scheme).isDark ? tone.opacity(0.95) : tone.opacity(0.92))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule(style: .continuous).fill(tone.opacity(filled ? 0.13 : 0)))
        .overlay(Capsule(style: .continuous).strokeBorder(tone.opacity(0.22), lineWidth: 0.6))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Segmented control (travelling Liquid Glass lens — tabs.md)

struct MeltSegmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var compact: Bool = false

    @Namespace private var lens
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var travelling = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let active = selection == value
                Button {
                    if !reduce {
                        travelling = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { travelling = false }
                    }
                    withAnimation(reduce ? nil : MeltMotion.bouncy) { selection = value }
                } label: {
                    Text(title)
                        .font(MeltFont.control)
                        .foregroundStyle(active ? meltColors(scheme).textPrimary : meltColors(scheme).textSecondary)
                        .padding(.horizontal, compact ? 10 : 13)
                        .frame(height: compact ? 26 : 30)
                        .background {
                            if active {
                                Group {
                                    if #available(macOS 26.0, *) {
                                        Capsule(style: .continuous)
                                            .fill(meltColors(scheme).selected.opacity(0.55))
                                            .glassEffect(.clear, in: Capsule(style: .continuous))
                                    } else {
                                        Capsule(style: .continuous)
                                            .fill(meltColors(scheme).selected)
                                            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                                    }
                                }
                                .scaleEffect(travelling ? 1.06 : 1.0)
                                .matchedGeometryEffect(id: "segment", in: lens)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(MeltBouncyButtonStyle())
                .focusEffectDisabled()
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(meltColors(scheme).surfaceSunken))
        .overlay(Capsule(style: .continuous).strokeBorder(meltColors(scheme).separator, lineWidth: 0.6))
    }
}

// MARK: - Liquid Switch (travelling lens toggle — switch.md)

struct MeltLiquidSwitch: View {
    @Binding var isOn: Bool
    var tint: Color? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var pressing = false
    @State private var inFlight = false

    var body: some View {
        let colors = meltColors(scheme)
        let activeColor = tint ?? colors.accent
        let isLens = !reduce && (pressing || inFlight)
        Button {
            if !reduce {
                inFlight = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { inFlight = false }
            }
            withAnimation(reduce ? nil : .spring(response: 0.34, dampingFraction: 0.66)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? activeColor : colors.surfaceSunken)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isOn ? activeColor.opacity(0.25) : colors.separator, lineWidth: 0.7)
                    )
                    .frame(width: 44, height: 24)

                Group {
                    if isLens, #available(macOS 26.0, *) {
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.28))
                            .glassEffect(.clear, in: Capsule(style: .continuous))
                            .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 0.75))
                            .frame(width: 28, height: 22)
                    } else {
                        Capsule(style: .continuous)
                            .fill(Color.white)
                            .frame(width: isLens ? 26 : 19, height: 19)
                            .shadow(color: .black.opacity(0.20), radius: 2.5, y: 1.5)
                    }
                }
                .padding(.horizontal, isLens ? 1 : 2.5)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !pressing { pressing = true } }
                .onEnded { _ in pressing = false }
        )
        .animation(reduce ? nil : .spring(response: 0.24, dampingFraction: 0.72), value: isLens)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? tr("已开启", "On") : tr("已关闭", "Off"))
    }
}

// MARK: - Glass Button Group (shared single glass body — button-group.md)

struct MeltGlassButtonGroup<Content: View>: View {
    var height: CGFloat = 36
    @ViewBuilder var content: Content

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false

    var body: some View {
        let colors = meltColors(scheme)
        HStack(spacing: 4) {
            content
        }
        .padding(.horizontal, 8)
        .frame(height: height)
        .meltGlass(.floating, radius: MeltRadius.capsule, shadow: false)
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(colors.separator.opacity(0.7), lineWidth: 0.6)
                .allowsHitTesting(false)
        )
        .scaleEffect(!reduce && hovering ? 1.016 : 1.0)
        .onHover { hovering = $0 }
        .animation(reduce ? nil : .easeOut(duration: 0.16), value: hovering)
    }
}

// MARK: - Settings primitives (Glass on controls, clean restrained panels — layout.md)

struct MeltSettingsSection<Content: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder var content: Content

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = meltColors(scheme)
        VStack(alignment: .leading, spacing: MeltSpace.xs) {
            Text(title)
                .font(MeltFont.micro)
                .foregroundStyle(colors.textTertiary)
                .textCase(.uppercase)
                .tracking(0.6)
                .padding(.leading, 2)
            VStack(spacing: 0) { content }
                .background(
                    RoundedRectangle(cornerRadius: MeltRadius.cardLarge, style: .continuous)
                        .fill(colors.surfaceSunken)
                )
                .clipShape(RoundedRectangle(cornerRadius: MeltRadius.cardLarge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MeltRadius.cardLarge, style: .continuous)
                        .strokeBorder(colors.separator, lineWidth: 0.7)
                )
            if let footnote {
                Text(footnote)
                    .font(MeltFont.caption)
                    .foregroundStyle(colors.textTertiary)
                    .padding(.leading, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct MeltSettingsRow<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    var showsDivider: Bool = true
    @ViewBuilder var trailing: Trailing

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .center, spacing: MeltSpace.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(MeltFont.body)
                    .foregroundStyle(meltColors(scheme).textPrimary)
                if let detail {
                    Text(detail)
                        .font(MeltFont.caption)
                        .foregroundStyle(meltColors(scheme).textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MeltSpace.s)
            trailing
        }
        .padding(.horizontal, MeltSpace.s + 2)
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle().fill(meltColors(scheme).separator).frame(height: 0.6).padding(.leading, MeltSpace.s + 2)
            }
        }
    }
}

// MARK: - Ambient light (album derived)

struct AlbumAmbientColors: Equatable {
    var primary: Color
    var secondary: Color
    var accent: Color

    static let fallback = AlbumAmbientColors(
        primary: Color(red: 0.44, green: 0.52, blue: 0.62),
        secondary: Color(red: 0.36, green: 0.44, blue: 0.54),
        accent: Color(red: 0.52, green: 0.58, blue: 0.66))
}

enum MeltGlowLevel: String, CaseIterable, Identifiable {
    case off, subtle, balanced, immersive, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return tr("关闭", "Off")
        case .subtle: return tr("柔和", "Subtle")
        case .balanced: return tr("平衡", "Balanced")
        case .immersive: return tr("沉浸", "Immersive")
        case .custom: return tr("自定义", "Custom")
        }
    }

    var detail: String {
        switch self {
        case .off: return tr("不显示环境光晕", "No ambient light")
        case .subtle: return tr("适合设置与列表页面", "Quiet, for settings and lists")
        case .balanced: return tr("日常播放的默认强度", "Default for everyday listening")
        case .immersive: return tr("更明显的氛围，适合沉浸播放", "Fuller atmosphere for immersive playback")
        case .custom: return tr("自己决定强度", "Set the strength yourself")
        }
    }
}

/// Samples three horizontal bands of the cover so the three lights are related
/// to the artwork but not identical. Cached per track / cover URL.
@MainActor
final class AlbumAmbientStore {
    static let shared = AlbumAmbientStore()
    private init() {}

    private var cache: [String: AlbumAmbientColors] = [:]
    private var order: [String] = []
    private let limit = 120

    func colors(for track: Track?) -> AlbumAmbientColors {
        if UserDefaults.standard.bool(forKey: "customAccentEnabled") {
            let r = UserDefaults.standard.object(forKey: "customAccentR") as? Double ?? 0.42
            let g = UserDefaults.standard.object(forKey: "customAccentG") as? Double ?? 0.68
            let b = UserDefaults.standard.object(forKey: "customAccentB") as? Double ?? 0.98
            return AlbumAmbientColors(
                primary: Color(red: r, green: g, blue: b),
                secondary: Color(red: min(1, r * 0.72 + 0.14), green: min(1, g * 0.90 + 0.08), blue: min(1, b * 0.95)),
                accent: Color(red: min(1, r * 0.95 + 0.05), green: min(1, g * 0.65 + 0.22), blue: min(1, b * 0.85 + 0.12))
            )
        }
        guard let track, let data = track.artwork else { return .fallback }
        return colors(for: data, key: track.id)
    }

    func colors(for image: NSImage?, key: String) -> AlbumAmbientColors {
        guard let image, let data = image.tiffRepresentation else { return .fallback }
        return colors(for: data, key: key)
    }

    func colors(for data: Data, key: String) -> AlbumAmbientColors {
        if let cached = cache[key] { return cached }
        let value = Self.extract(data) ?? .fallback
        if cache.count >= limit, let oldest = order.first {
            order.removeFirst()
            cache.removeValue(forKey: oldest)
        }
        if cache[key] == nil { order.append(key) }
        cache[key] = value
        return value
    }

    private nonisolated static func extract(_ data: Data) -> AlbumAmbientColors? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 24
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let width = 12, height = 12
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        func average(_ columns: Range<Int>) -> (Double, Double, Double) {
            var r = 0.0, g = 0.0, b = 0.0, n = 0.0
            for y in 0..<height {
                for x in columns {
                    let i = (y * width + x) * 4
                    r += Double(pixels[i]); g += Double(pixels[i + 1]); b += Double(pixels[i + 2]); n += 1
                }
            }
            return (r / n / 255, g / n / 255, b / n / 255)
        }

        return AlbumAmbientColors(
            primary: refine(average(0..<5), key: keySalt(key: "p")),
            secondary: refine(average(4..<9), key: keySalt(key: "s")),
            accent: refine(average(8..<12), key: keySalt(key: "a")))
    }

    private nonisolated static func keySalt(key: String) -> Double {
        Double(abs(key.hashValue % 100)) / 100.0
    }

    /// Pull saturation toward a usable band and keep value away from pure
    /// black / white so the glow never becomes a neon stripe.
    private nonisolated static func refine(_ rgb: (Double, Double, Double), key: Double) -> Color {
        var (r, g, b) = rgb
        let maxV = max(r, max(g, b)), minV = min(r, min(g, b))
        var v = maxV
        var s = maxV <= 0 ? 0 : (maxV - minV) / maxV
        var h: Double = 0
        if maxV > minV {
            if maxV == r { h = (g - b) / (maxV - minV) }
            else if maxV == g { h = 2 + (b - r) / (maxV - minV) }
            else { h = 4 + (r - g) / (maxV - minV) }
            h = (h / 6).truncatingRemainder(dividingBy: 1)
            if h < 0 { h += 1 }
        }
        // Keep a hint of the artwork's hue variation without drifting wildly.
        h = (h + (key - 0.5) * 0.05).truncatingRemainder(dividingBy: 1)
        if h < 0 { h += 1 }
        s = min(0.62, max(0.22, s * 0.9 + 0.10))
        v = min(0.86, max(0.30, v))

        let c = v * s
        let x = c * (1 - abs((h * 6).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        switch Int(h * 6) % 6 {
        case 0: r = c; g = x; b = 0
        case 1: r = x; g = c; b = 0
        case 2: r = 0; g = c; b = x
        case 3: r = 0; g = x; b = c
        case 4: r = x; g = 0; b = c
        default: r = c; g = 0; b = x
        }
        return Color(red: r + m, green: g + m, blue: b + m)
    }
}

/// Explicit ambient light source model (AETHER AURA).
struct AmbientLightSource {
    var position: CGPoint
    var radius: CGFloat
    var intensity: Double
    var color: Color
    var falloff: Double
    var softness: Double
    var depth: Double
    var temperature: Double
    var exposure: Double
    /// TSA-A010 — vertical radius; nil keeps a circle. Different axes give the
    /// field a direction instead of three round blobs.
    var radiusY: CGFloat? = nil
    /// Ellipse lean in radians.
    var angle: Double = 0
}

/// sRGB components of a SwiftUI Color, for luminance / exposure math.
func meltAmbientRGB(_ c: Color) -> (Double, Double, Double) {
    let ns = NSColor(c).usingColorSpace(.sRGB) ?? NSColor.gray
    return (Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent))
}

/// TSA-C012 / C014 — one curvature-aware rim instead of a uniform white line.
/// Corners concentrate the reflection, straight edges stay calm, and the shared
/// environment tints the silver slightly so glass belongs to the room's light.
func meltCrystalRim(scheme: ColorScheme, edgeReflection: Double, environment: Color) -> AngularGradient {
    let env = meltAmbientRGB(environment)
    let silver: (Double, Double, Double) = scheme == .dark ? (0.92, 0.95, 1.0) : (1.0, 1.0, 1.0)
    let base = crystalMix(silver, env, t: 0.16)
    let f = crystalFresnel(cosTheta: 0.35, f0: 0.04)
    let corner = crystalCurvatureBoost(u: 0.06, v: 0.06, cornerFraction: 0.22)
    let edge = crystalCurvatureBoost(u: 0.5, v: 0.02, cornerFraction: 0.22)
    func sample(_ boost: Double) -> Color {
        let a = crystalRimAlpha(edgeReflection: edgeReflection, curvature: boost, fresnel: f)
        return Color(red: base.0, green: base.1, blue: base.2).opacity(a)
    }
    var stops: [Gradient.Stop] = []
    for i in 0...8 {
        stops.append(.init(color: sample(i % 2 == 1 ? corner : edge), location: Double(i) / 8.0))
    }
    return AngularGradient(stops: stops, center: .center, angle: .degrees(-45))
}

/// Shared global Aura color coordinator with monotonic generation guard
/// (fixes rapid track/album switching color races, TSA-138 / TSA-141).
@MainActor
final class MeltAuraCoordinator: ObservableObject {
    static let shared = MeltAuraCoordinator()
    @Published private(set) var colors: AlbumAmbientColors = .fallback
    /// TSA-A012 — what is actually on screen. Springs from the current displayed
    /// environment toward `colors`, preserving velocity across rapid switches.
    @Published private(set) var displayed: AlbumAmbientColors = .fallback
    private var generation: UInt64 = 0
    private var memories: [AuraEnvironmentMemory] = []
    private var targets: [(Double, Double, Double)] = []
    private var timer: Timer?
    private var lastTick: CFTimeInterval = 0

    func update(forLocal track: Track?) {
        generation &+= 1
        colors = AlbumAmbientStore.shared.colors(for: track)
        retarget()
    }

    func update(forRemoteImage image: NSImage?, key: String) {
        generation &+= 1
        colors = AlbumAmbientStore.shared.colors(for: image, key: key)
        retarget()
    }

    /// Non-UI deterministic update used in tests to prove generation cancellation.
    func beginAsyncGeneration() -> UInt64 {
        generation &+= 1
        return generation
    }

    func commitIfCurrent(_ token: UInt64, colors: AlbumAmbientColors) -> Bool {
        guard token == generation else { return false }
        self.colors = colors
        retarget()
        return true
    }

    // MARK: light memory

    private static func rgb(_ c: Color) -> (Double, Double, Double) {
        let ns = NSColor(c).usingColorSpace(.sRGB) ?? NSColor.gray
        return (Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent))
    }

    private static func color(_ t: (Double, Double, Double)) -> Color {
        Color(red: min(1, max(0, t.0)), green: min(1, max(0, t.1)), blue: min(1, max(0, t.2)))
    }

    private func retarget() {
        let want = [Self.rgb(colors.primary), Self.rgb(colors.secondary), Self.rgb(colors.accent)]
        if memories.isEmpty {
            memories = want.map { AuraEnvironmentMemory(r: $0.0, g: $0.1, b: $0.2) }
            displayed = colors
        }
        targets = want
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0.001, now - lastTick))
        lastTick = now
        let speed = UserDefaults.standard.object(forKey: "auraTransitionSpeed") as? Double ?? 1.0
        let omega = 2.4 * min(2.0, max(0.4, speed))
        var done = true
        for i in memories.indices {
            memories[i].step(target: targets[i], dt: dt, omega: omega)
            if !memories[i].settled(target: targets[i]) { done = false }
        }
        if done {
            displayed = colors
            timer?.invalidate()
            timer = nil
        } else {
            displayed = AlbumAmbientColors(
                primary: Self.color(memories[0].triplet),
                secondary: Self.color(memories[1].triplet),
                accent: Self.color(memories[2].triplet))
        }
    }
}

/// Three wide, low-opacity lights + domain-warped atmospheric wash.
/// Cross-fades between songs instead of swapping the background in one frame.
struct MeltAmbientBackdrop: View {
    var colors: AlbumAmbientColors
    var scheme: ColorScheme
    /// Slow drift while music plays; still when paused or Reduce Motion is on.
    var drifting: Bool = false
    /// Immersive mode asks the same lights for more; it never adds a palette.
    var boost: Double = 1
    /// Floor for immersive rooms, so a user set to "subtle" still gets depth.
    var minStrength: Double = 0
    @ObservedObject private var visibility = MeltVisibility.shared

    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("auraEnabled") private var auraEnabled = true
    @AppStorage("glowLevel") private var glowRaw = MeltGlowLevel.balanced.rawValue
    @AppStorage("glowStrength") private var customStrength = 0.5
    @AppStorage("appBrightness") private var appBrightness = 1.0
    @AppStorage("auraDiffusion") private var auraDiffusion = 1.0
    @AppStorage("auraSaturation") private var auraSaturation = 1.0
    @AppStorage("auraTransitionSpeed") private var transitionSpeed = 1.0
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue

    private var level: MeltGlowLevel { MeltGlowLevel(rawValue: glowRaw) ?? .balanced }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }

    private var strength: Double {
        guard auraEnabled else { return 0 }
        let base: Double
        switch level {
        case .off: base = 0
        case .subtle: base = 0.08
        case .balanced: base = 0.18
        case .immersive: base = 0.28
        case .custom: base = min(0.32, max(0, customStrength * 0.32))
        }
        let clampedBrightness = min(1.5, max(0.35, appBrightness))
        let scaled = base * quality.ambientScale * boost * clampedBrightness
        return base > 0 ? max(scaled, minStrength * quality.ambientScale * clampedBrightness) : 0
    }

    private var multiplier: Double { scheme == .dark ? 1.35 : 1.0 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !drifting || reduce || !visibility.visible || strength == 0)) { ctx in
            field(t: drifting && !reduce ? ctx.date.timeIntervalSinceReferenceDate : 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sources(in size: CGSize, t: Double, amount: Double) -> [AmbientLightSource] {
        let w = size.width, h = size.height
        let diff = min(1.6, max(0.5, auraDiffusion))
        let warpX = sin(t * 0.045) * 0.035 + sin(t * 0.023 + 1.2) * 0.018
        let warpY = cos(t * 0.037) * 0.028 + cos(t * 0.019 + 0.7) * 0.015
        return [
            // TSA-076/077 — near field. A tight, chromatic pool locked to the
            // cover itself, so the light visibly comes *from* the artwork
            // instead of being a wide wash that only says "somewhere behind".
            AmbientLightSource(
                position: CGPoint(x: w * (0.55 + warpX * 0.4), y: h * (0.47 + warpY * 0.4)),
                radius: w * 0.26 * min(1.25, diff), intensity: amount * 1.55, color: colors.primary,
                falloff: 0.48, softness: 0.86, depth: 1.0, temperature: 0.02, exposure: 1.05,
                radiusY: w * 0.24 * min(1.25, diff), angle: -0.16
            ),
            AmbientLightSource(
                position: CGPoint(x: w * (0.56 + warpX), y: h * (0.34 + warpY)),
                radius: w * 0.44 * diff, intensity: amount * 0.62, color: colors.primary,
                falloff: 0.30, softness: 0.62, depth: 0.9, temperature: 0.0, exposure: 1.0,
                radiusY: w * 0.44 * diff * 0.62, angle: -0.16
            ),
            AmbientLightSource(
                position: CGPoint(x: w * (0.24 - warpX * 0.8), y: h * (0.78 - warpY)),
                radius: w * 0.32 * diff, intensity: amount * 0.44, color: colors.secondary,
                falloff: 0.32, softness: 0.60, depth: 0.7, temperature: -0.05, exposure: 0.95,
                radiusY: w * 0.32 * diff * 1.10, angle: 0.24
            ),
            AmbientLightSource(
                position: CGPoint(x: w * (0.84 + warpY * 0.6), y: h * (0.70 + warpX * 0.5)),
                radius: w * 0.26 * diff, intensity: amount * 0.38, color: colors.accent,
                falloff: 0.30, softness: 0.58, depth: 0.5, temperature: 0.05, exposure: 0.90,
                radiusY: w * 0.26 * diff * 0.74, angle: -0.40
            )
        ]
    }

    private func field(t: Double) -> some View {
        GeometryReader { geo in
            // TSA-A014 — bright art compresses the room, dark art stays restrained.
            let lp = meltAmbientRGB(colors.primary)
            let ls = meltAmbientRGB(colors.secondary)
            let lum = (auraLuminance(r: lp.0, g: lp.1, b: lp.2)
                       + auraLuminance(r: ls.0, g: ls.1, b: ls.2)) / 2
            let amount = strength * multiplier * auraExposureCompensation(luminance: lum)
            let lights = amount > 0 ? sources(in: geo.size, t: t, amount: amount) : []
            ZStack {
                if amount > 0 {
                    ForEach(Array(lights.enumerated()), id: \.offset) { _, src in
                        light(src)
                    }
                    // TSA-077 — a window sky, not a diagonal painted band. The
                    // old corner-to-corner gradient left a visible diagonal seam
                    // and flattened the depth into a grey wash.
                    LinearGradient(stops: [
                        .init(color: colors.primary.opacity(amount * 0.16), location: 0),
                        .init(color: .clear, location: 0.34),
                        .init(color: .clear, location: 0.68),
                        .init(color: colors.secondary.opacity(amount * 0.10), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
            .saturation(min(1.4, max(0.4, auraSaturation)))
            .animation(reduce ? nil : MeltMotion.theme, value: glowRaw)
            .animation(reduce ? nil : MeltMotion.theme, value: qualityRaw)
            .animation(reduce ? nil : MeltMotion.theme, value: scheme)
        }
    }

    private func light(_ src: AmbientLightSource) -> some View {
        let energy = src.intensity * src.exposure
        let ry = src.radiusY ?? src.radius
        return RadialGradient(stops: [
            .init(color: src.color.opacity(energy), location: 0),
            .init(color: src.color.opacity(energy * 0.45), location: src.falloff),
            .init(color: src.color.opacity(energy * 0.12), location: src.softness),
            .init(color: .clear, location: 1)
        ], center: .center, startRadius: 0, endRadius: src.radius)
        .frame(width: src.radius * 2, height: src.radius * 2)
        .scaleEffect(x: 1, y: max(0.2, ry / src.radius))
        .rotationEffect(.radians(src.angle))
        .position(src.position)
    }
}


// MARK: - Scroll view chrome

/// SwiftUI's macOS ScrollView is an NSScrollView that paints
/// `controlBackgroundColor` behind its content. On a glass page that reads as a
/// grey rectangle around every card, so switch it off from the inside.
struct TransparentScrollBackground: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }
        func apply() {
            var current: NSView? = superview
            var depth = 0
            if ProcessInfo.processInfo.environment["MELT_DEBUG_SCROLL"] == "1" {
                var chain: [String] = []
                var probe: NSView? = superview
                while let view = probe, chain.count < 12 { chain.append(String(describing: type(of: view))); probe = view.superview }
                FileHandle.standardError.write("scrollchain \(chain.joined(separator: " > "))\n".data(using: .utf8)!)
            }
            while let view = current, depth < 10 {
                if let scroll = view as? NSScrollView {
                    scroll.drawsBackground = false
                    scroll.backgroundColor = .clear
                    if ProcessInfo.processInfo.environment["MELT_DEBUG_SCROLL"] == "1" {
                        FileHandle.standardError.write("scrollchrome \(type(of: scroll)) draws=\(scroll.drawsBackground) frame=\(scroll.frame)\n".data(using: .utf8)!)
                    }
                }
                current = view.superview
                depth += 1
            }
        }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) { nsView.apply() }
}

extension View {
    func transparentScrollBackground() -> some View {
        background(TransparentScrollBackground().frame(width: 1, height: 1).opacity(0.001).allowsHitTesting(false))
    }
}


// MARK: - AETHER layer
//
// Internal code names only (never shown in the UI):
//   AETHER AURA  – shared ambient light state (MeltAmbientBackdrop + slow drift)
//   AETHER TRACE – one cursor light field, rendered *behind* content
//   AETHER FIELD – fixed-pool, stateless particle field (no per-frame allocation)
//   AETHER ADAPT – everything scales with MeltQuality, Reduce Motion,
//                  Reduce Transparency and window occlusion.
// All colours come from AlbumAmbientColors / MeltColors above; no new palette.

enum MeltParticles: String, CaseIterable, Identifiable {
    case off, ambient, flow, aurora
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return tr("关闭", "Off")
        case .ambient: return tr("微尘", "Ambient")
        case .flow: return tr("流场", "Flow")
        case .aurora: return tr("极光", "Aurora")
        }
    }
    var detail: String {
        switch self {
        case .off: return tr("不显示粒子", "No particles")
        case .ambient: return tr("极少量缓慢的环境微尘", "A few slow specks of dust for depth")
        case .flow: return tr("沿平滑流场漂移的光点", "Light points drifting along a smooth flow field")
        case .aurora: return tr("柔和的生成式极光光带与光丝", "Soft generative aurora ribbons and light filaments")
        }
    }
}

enum MeltPointer: String, CaseIterable, Identifiable {
    case off, subtle, interactive
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return tr("关闭", "Off")
        case .subtle: return tr("柔和", "Subtle")
        case .interactive: return tr("交互", "Interactive")
        }
    }
    var detail: String {
        switch self {
        case .off: return tr("鼠标不产生光线", "The pointer casts no light")
        case .subtle: return tr("鼠标附近有极淡的环境光", "A faint light follows the pointer")
        case .interactive: return tr("更明显的光场，点击时轻微扩散", "A fuller light that blooms softly on click")
        }
    }
    var strength: Double {
        switch self {
        case .off: return 0
        case .subtle: return 0.07
        case .interactive: return 0.12
        }
    }
}

/// Chapter 14 — MELT NEXT 10 Visual Presets + Validated Export/Import & Profiles.
enum MeltVisualPreset: String, CaseIterable, Identifiable {
    case signature, pure, crystal, aura, obsidian, orbit, prism, nebula, studio, eco
    var id: String { rawValue }

    /// Migrates legacy preset names from earlier MELT builds cleanly.
    static func resolve(_ raw: String) -> MeltVisualPreset? {
        if let direct = MeltVisualPreset(rawValue: raw) { return direct }
        switch raw {
        case "aether": return .signature
        case "halo": return .aura
        case "eclipse": return .obsidian
        case "fluid": return .nebula
        case "performance": return .eco
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .signature: return tr("MELT 旗舰", "MELT Signature")
        case .pure: return tr("纯净极简", "Pure")
        case .crystal: return tr("晶透材质", "Crystal")
        case .aura: return tr("浮光视界", "Aura")
        case .obsidian: return tr("曜黑空间", "Obsidian")
        case .orbit: return tr("空间轨道", "Orbit")
        case .prism: return tr("晶棱光学", "Prism")
        case .nebula: return tr("生成星云", "Nebula")
        case .studio: return tr("收藏工作室", "Studio")
        case .eco: return tr("节能模式", "Eco")
        }
    }

    var detail: String {
        switch self {
        case .signature: return tr("平衡晶透玻璃、浮光视界、空间深度与物理弹性", "Balanced Crystal Glass, Aura, depth & elastic physics")
        case .pure: return tr("高级极简，低动态与清晰排版", "Quiet minimalism with restrained motion")
        case .crystal: return tr("高通透液态玻璃与精密边缘反射", "High-transmittance Liquid Glass & edge speculars")
        case .aura: return tr("浮光视界动态专辑取色与柔和散射", "Dynamic Aura Environment drawn from cover art")
        case .obsidian: return tr("深黑空间与曜黑晶透材质，适合黑胶收藏", "Deep black space with Crystal Obsidian surfaces")
        case .orbit: return tr("增强 Cover Flow 空间透视与倒影", "Enhanced Cover Flow perspective & reflections")
        case .prism: return tr("精细光学高光与克制边缘色散", "Crisp optical refraction and subtle edge dispersion")
        case .nebula: return tr("柔和生成式流场粒子与极光光带", "Soft generative flow particles and aurora ribbons")
        case .studio: return tr("专业音乐收藏模式，降低装饰突出资料库", "Collector focus mode prioritizing library clarity")
        case .eco: return tr("性能优先，关闭持续高成本渲染", "Performance first, background effects off")
        }
    }

    @MainActor func apply() {
        let d = UserDefaults.standard
        func set(
            _ material: MeltMaterial,
            _ glow: MeltGlowLevel,
            _ quality: MeltQuality,
            _ particles: MeltParticles,
            _ pointer: MeltPointer,
            transmittance: Double = 0.85,
            haze: Double = 0.14,
            specular: Double = 1.0,
            reflection: Double = 0.20,
            auraOn: Bool = true
        ) {
            d.set(material.rawValue, forKey: "materialMode")
            d.set(glow.rawValue, forKey: "glowLevel")
            d.set(quality.rawValue, forKey: "visualQuality")
            d.set(particles.rawValue, forKey: "particleMode")
            d.set(pointer.rawValue, forKey: "pointerMode")
            d.set(transmittance, forKey: "crystalTransmittance")
            d.set(haze, forKey: "crystalHaze")
            d.set(specular, forKey: "crystalSpecular")
            d.set(reflection, forKey: "spaceReflection")
            d.set(auraOn, forKey: "auraEnabled")
            d.set(true, forKey: "crystalEnabled")
        }
        switch self {
        case .signature: set(.liquid, .balanced, .high, .ambient, .subtle, transmittance: 0.88, haze: 0.12, specular: 1.05)
        case .pure: set(.frosted, .subtle, .balanced, .off, .off, transmittance: 0.72, haze: 0.22, specular: 0.65)
        case .crystal: set(.liquid, .subtle, .high, .off, .subtle, transmittance: 0.96, haze: 0.06, specular: 1.25)
        case .aura: set(.adaptive, .immersive, .high, .off, .subtle, transmittance: 0.85, haze: 0.15, specular: 0.95)
        case .obsidian: set(.liquid, .subtle, .high, .ambient, .subtle, transmittance: 0.80, haze: 0.10, specular: 0.90); d.set("dark", forKey: "appearance"); d.set(true, forKey: "deepBlackPreserve")
        case .orbit: set(.liquid, .balanced, .high, .ambient, .interactive, reflection: 0.30)
        case .prism: set(.liquid, .balanced, .high, .off, .interactive, transmittance: 0.94, haze: 0.08, specular: 1.40)
        case .nebula: set(.adaptive, .immersive, .high, .aurora, .subtle)
        case .studio: set(.frosted, .off, .balanced, .off, .off, transmittance: 0.68, haze: 0.26, specular: 0.55, auraOn: false)
        case .eco: set(.solid, .off, .performance, .off, .off, transmittance: 0.40, haze: 0.0, specular: 0.0, auraOn: false)
        }
        d.set(rawValue, forKey: "visualPreset")
    }
}

/// Safe, validated visual configuration for JSON export/import and Appearance Profiles.
/// Contains zero sensitive account, cookie, or local file path data.
struct MeltVisualConfiguration: Codable, Equatable {
    var version: Int = 2
    var appearance: String = "dark"
    var materialMode: String = MeltMaterial.liquid.rawValue
    var glowLevel: String = MeltGlowLevel.balanced.rawValue
    var visualQuality: String = MeltQuality.high.rawValue
    var particleMode: String = MeltParticles.off.rawValue
    var pointerMode: String = MeltPointer.subtle.rawValue
    var auraEnabled: Bool = true
    var appBrightness: Double = 1.0
    var auraDiffusion: Double = 1.0
    var auraSaturation: Double = 1.0
    var crystalTransmittance: Double = 0.85
    var crystalHaze: Double = 0.14
    var crystalSpecular: Double = 1.0
    var crystalElasticity: Double = 0.75
    var spaceCoverScale: Double = 1.0
    var spaceReflection: Double = 0.20

    func validated() -> MeltVisualConfiguration {
        var copy = self
        copy.version = 2
        if !["system", "light", "dark"].contains(copy.appearance) { copy.appearance = "dark" }
        if MeltMaterial(rawValue: copy.materialMode) == nil { copy.materialMode = MeltMaterial.liquid.rawValue }
        if MeltGlowLevel(rawValue: copy.glowLevel) == nil { copy.glowLevel = MeltGlowLevel.balanced.rawValue }
        if MeltQuality(rawValue: copy.visualQuality) == nil { copy.visualQuality = MeltQuality.high.rawValue }
        if MeltParticles(rawValue: copy.particleMode) == nil { copy.particleMode = MeltParticles.off.rawValue }
        if MeltPointer(rawValue: copy.pointerMode) == nil { copy.pointerMode = MeltPointer.subtle.rawValue }
        copy.appBrightness = min(1.45, max(0.35, copy.appBrightness))
        copy.auraDiffusion = min(1.6, max(0.5, copy.auraDiffusion))
        copy.auraSaturation = min(1.4, max(0.4, copy.auraSaturation))
        copy.crystalTransmittance = min(1.0, max(0.10, copy.crystalTransmittance))
        copy.crystalHaze = min(0.60, max(0.0, copy.crystalHaze))
        copy.crystalSpecular = min(1.5, max(0.0, copy.crystalSpecular))
        copy.crystalElasticity = min(1.0, max(0.0, copy.crystalElasticity))
        copy.spaceCoverScale = min(1.25, max(0.80, copy.spaceCoverScale))
        copy.spaceReflection = min(0.40, max(0.0, copy.spaceReflection))
        return copy
    }

    @MainActor static func captureCurrent(from d: UserDefaults = .standard) -> MeltVisualConfiguration {
        MeltVisualConfiguration(
            appearance: d.string(forKey: "appearance") ?? "dark",
            materialMode: d.string(forKey: "materialMode") ?? MeltMaterial.liquid.rawValue,
            glowLevel: d.string(forKey: "glowLevel") ?? MeltGlowLevel.balanced.rawValue,
            visualQuality: d.string(forKey: "visualQuality") ?? MeltQuality.high.rawValue,
            particleMode: d.string(forKey: "particleMode") ?? MeltParticles.off.rawValue,
            pointerMode: d.string(forKey: "pointerMode") ?? MeltPointer.subtle.rawValue,
            auraEnabled: d.object(forKey: "auraEnabled") as? Bool ?? true,
            appBrightness: d.object(forKey: "appBrightness") as? Double ?? 1.0,
            auraDiffusion: d.object(forKey: "auraDiffusion") as? Double ?? 1.0,
            auraSaturation: d.object(forKey: "auraSaturation") as? Double ?? 1.0,
            crystalTransmittance: d.object(forKey: "crystalTransmittance") as? Double ?? 0.85,
            crystalHaze: d.object(forKey: "crystalHaze") as? Double ?? 0.14,
            crystalSpecular: d.object(forKey: "crystalSpecular") as? Double ?? 1.0,
            crystalElasticity: d.object(forKey: "crystalElasticity") as? Double ?? 0.75,
            spaceCoverScale: d.object(forKey: "spaceCoverScale") as? Double ?? 1.0,
            spaceReflection: d.object(forKey: "spaceReflection") as? Double ?? 0.20
        ).validated()
    }

    @MainActor func apply(to d: UserDefaults = .standard) {
        let v = validated()
        d.set(v.appearance, forKey: "appearance")
        d.set(v.materialMode, forKey: "materialMode")
        d.set(v.glowLevel, forKey: "glowLevel")
        d.set(v.visualQuality, forKey: "visualQuality")
        d.set(v.particleMode, forKey: "particleMode")
        d.set(v.pointerMode, forKey: "pointerMode")
        d.set(v.auraEnabled, forKey: "auraEnabled")
        d.set(v.appBrightness, forKey: "appBrightness")
        d.set(v.auraDiffusion, forKey: "auraDiffusion")
        d.set(v.auraSaturation, forKey: "auraSaturation")
        d.set(v.crystalTransmittance, forKey: "crystalTransmittance")
        d.set(v.crystalHaze, forKey: "crystalHaze")
        d.set(v.crystalSpecular, forKey: "crystalSpecular")
        d.set(v.crystalElasticity, forKey: "crystalElasticity")
        d.set(v.spaceCoverScale, forKey: "spaceCoverScale")
        d.set(v.spaceReflection, forKey: "spaceReflection")
        d.set("", forKey: "visualPreset")
    }
}

struct MeltAppearanceProfile: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var config: MeltVisualConfiguration
}

/// Non-destructive Library Health Checker (Chapter 15 #09).
struct LibraryHealthReport: Equatable {
    let totalTracks: Int
    let missingFileIDs: [String]
    let missingArtworkCount: Int
    let duplicateCount: Int
    let invalidDurationCount: Int

    static func scan(_ tracks: [Track]) -> LibraryHealthReport {
        var missingFiles: [String] = []
        var missingArt = 0
        var invalidDur = 0
        var seenSignatures = Set<String>()
        var dupes = 0
        let fm = FileManager.default
        for t in tracks {
            if !fm.fileExists(atPath: t.path) { missingFiles.append(t.id) }
            if t.artwork == nil { missingArt += 1 }
            if !t.duration.isFinite || t.duration <= 0 { invalidDur += 1 }
            let sig = "\(t.title.lowercased())|\(t.artist.lowercased())"
            if !seenSignatures.insert(sig).inserted { dupes += 1 }
        }
        return LibraryHealthReport(
            totalTracks: tracks.count,
            missingFileIDs: missingFiles,
            missingArtworkCount: missingArt,
            duplicateCount: dupes,
            invalidDurationCount: invalidDur
        )
    }
}

/// Pauses continuous rendering while the window is hidden or minimised.
@MainActor
final class MeltVisibility: ObservableObject {
    static let shared = MeltVisibility()
    @Published private(set) var visible = true
    private var token: NSObjectProtocol?
    private init() {
        token = NotificationCenter.default.addObserver(forName: NSApplication.didChangeOcclusionStateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MeltVisibility.shared.refresh() }
        }
    }
    func refresh() { visible = NSApp.occlusionState.contains(.visible) }
}

// MARK: AETHER TRACE (Restrained Optical Room Light — No Cursor Trail Spam)

struct MeltPointerLight: View {
    var tint: Color

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("pointerMode") private var pointerRaw = MeltPointer.subtle.rawValue
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue
    @State private var point: CGPoint?

    private var mode: MeltPointer { MeltPointer(rawValue: pointerRaw) ?? .subtle }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }
    private var active: Bool { mode != .off && quality != .performance && !reduceTransparency }

    var body: some View {
        GeometryReader { geo in
            let radius = min(geo.size.width, geo.size.height) * 0.32
            ZStack {
                if active, let point {
                    let amount = (mode == .interactive ? 0.065 : 0.04) * (scheme == .dark ? 1.0 : 0.65)
                    RadialGradient(colors: [tint.opacity(amount), tint.opacity(amount * 0.28), .clear],
                                   center: .center, startRadius: 0, endRadius: radius)
                        .frame(width: radius * 2.0, height: radius * 2.0)
                        .position(point)
                        .blendMode(scheme == .dark ? .plusLighter : .normal)
                }
            }
            .background(PointerTracking { value in
                guard active else { if point != nil { point = nil }; return }
                withAnimation(reduce ? nil : .easeOut(duration: 0.38)) { point = value }
            })
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Notification.Name {
    static let meltPointerClick = Notification.Name("melt.pointer.click")
}

// MARK: AETHER FIELD

/// Fixed particle pool. Each particle is a pure function of time, so the
/// field allocates nothing per frame and has no unbounded memory growth.
struct MeltParticleField: View {
    var colors: AlbumAmbientColors
    var playing: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("particleMode") private var modeRaw = MeltParticles.flow.rawValue
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue
    @ObservedObject private var visibility = MeltVisibility.shared

    private var mode: MeltParticles { MeltParticles(rawValue: modeRaw) ?? .off }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }

    private struct Seed { let x, y, z, phase, life, hue: Double }
    private static let pool: [Seed] = {
        var state: UInt64 = 0x9E3779B97F4A7C15
        func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        return (0..<260).map { _ in Seed(x: next(), y: next(), z: next(), phase: next(), life: 9 + next() * 14, hue: next()) }
    }()

    @State private var sim = MeltParticleSim(unitHomes: [])
    @State private var lastTick: Double = 0
    @State private var builtCount = -1

    private var count: Int {
        guard !reduce, quality != .performance else { return 0 }
        let base: Int
        switch mode {
        case .off: base = 0
        case .ambient: base = 90
        case .flow: base = 220
        case .aurora: base = 60
        }
        return quality == .balanced ? base * 6 / 10 : base
    }

    var body: some View {
        if count > 0 {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !visibility.visible)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                Canvas { gc, size in
                    if builtCount != count {
                        builtCount = count
                        sim = MeltParticleSim(unitHomes: Self.pool.prefix(count).map { ($0.x, $0.y) })
                        lastTick = 0
                    }
                    let dt = lastTick == 0 ? 1.0 / 30.0 : t - lastTick
                    lastTick = t
                    sim.step(dt: dt, t: t, sizeX: size.width, sizeY: size.height,
                             originX: 0, originY: 0,
                             pointer: MeltPointerStore.point, reach: 92, push: 70,
                             driftAmp: mode == .flow ? 20 : 12,
                             stiffness: 6, damping: 3.4)
                    if mode == .aurora {
                        drawAurora(&gc, size: size, t: t)
                    }
                    draw(&gc, size: size, t: t)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }

    /// TSA-103 / TSA-104 / TSA-105: Generative ribbon & aurora light filaments.
    private func drawAurora(_ gc: inout GraphicsContext, size: CGSize, t: Double) {
        let palette = [colors.primary, colors.secondary, colors.accent]
        let dark = scheme == .dark
        let speed = playing ? 0.14 : 0.05
        gc.blendMode = dark ? .plusLighter : .normal
        let ribbons = quality == .balanced ? 2 : 3
        for r in 0..<ribbons {
            var path = Path()
            let baseY = size.height * (0.28 + Double(r) * 0.24)
            let amp = size.height * (0.06 + Double(r) * 0.025)
            let steps = 28
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let phase = u * 4.2 + t * speed * (1.0 + Double(r) * 0.25) + Double(r) * 1.7
                let y = baseY + sin(phase) * amp + cos(phase * 0.63 + 1.1) * (amp * 0.45)
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            let color = palette[r % palette.count]
            let alpha = dark ? 0.13 : 0.09
            gc.stroke(path, with: .color(color.opacity(alpha)),
                      style: StrokeStyle(lineWidth: size.height * 0.075, lineCap: .round, lineJoin: .round))
            gc.stroke(path, with: .color(color.opacity(alpha * 1.4)),
                      style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }

    private func draw(_ gc: inout GraphicsContext, size: CGSize, t: Double) {
        let palette = [colors.primary, colors.secondary, colors.accent]
        let dark = scheme == .dark
        let speed = playing ? 1.0 : 0.45
        gc.blendMode = dark ? .plusLighter : .normal
        for i in 0..<min(count, sim.count) {
            let p = Self.pool[i]
            let depth = 0.35 + p.z * 0.65
            let o = sim.offset(i)
            let x = p.x * size.width + o.0
            let y = p.y * size.height + o.1
            // Lifetime: fade in and out so nothing pops.
            let cycle = ((t * speed + p.phase * p.life) / p.life).truncatingRemainder(dividingBy: 1)
            let life = sin(cycle * .pi)
            let alpha = life * (dark ? 0.48 : 0.16) * depth
            guard alpha > 0.02 else { continue }
            let r = (0.9 + depth * 1.8) * (mode == .flow ? 1.05 : 0.9)
            let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            let color = dark ? palette[Int(p.hue * 3) % 3] : Color.white
            if dark {
                gc.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                if depth > 0.65 {
                    let halo = rect.insetBy(dx: -r * 2.8, dy: -r * 2.8)
                    gc.fill(Path(ellipseIn: halo), with: .color(color.opacity(alpha * 0.16)))
                }
            } else {
                // In Light Mode, draw soft luminous bokeh instead of dark specks.
                let halo = rect.insetBy(dx: -r * 3.2, dy: -r * 3.2)
                gc.fill(Path(ellipseIn: halo), with: .color(palette[Int(p.hue * 3) % 3].opacity(alpha * 0.35)))
                gc.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha * 1.4)))
            }
        }
    }
}

// MARK: AETHER AURA – shared environment stack

/// Cached loader for user-selected custom background wallpaper in Custom Studio.
@MainActor
final class MeltWallpaperStore: ObservableObject {
    static let shared = MeltWallpaperStore()
    @Published private(set) var cachedPath: String = ""
    @Published private(set) var image: NSImage?

    func resolve(path: String) -> NSImage? {
        guard !path.isEmpty else {
            if image != nil { image = nil; cachedPath = "" }
            return nil
        }
        if path == cachedPath, let image { return image }
        if let loaded = NSImage(contentsOfFile: path) {
            cachedPath = path
            image = loaded
            return loaded
        }
        return nil
    }
}

/// The single environment behind every page: base colour, optional custom
/// wallpaper, album light, particles and the cursor particle trail.
struct MeltEnvironment: View {
    var colors: AlbumAmbientColors
    var scheme: ColorScheme
    var playing: Bool = false
    var isObsidianPage: Bool = false

    @AppStorage("customWallpaperPath") private var wallpaperPath = ""
    @AppStorage("customWallpaperOpacity") private var wallpaperOpacity = 0.55
    @AppStorage("customWallpaperBlur") private var wallpaperBlur = 8.0
    @AppStorage("deepBlackPreserve") private var deepBlackPreserve = true
    @ObservedObject private var wallStore = MeltWallpaperStore.shared

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if isObsidianPage {
                    Color(red: 0.012, green: 0.014, blue: 0.020)
                } else {
                    // TSA-078 — the room itself is crystal, not system grey.
                    // `windowBackgroundColor` is #1E1E1E in dark mode and that
                    // single value is what lifted the whole window into plastic
                    // grey: every glass sat on grey, so every glass read grey.
                    // An opaque near-black base also stops the desktop from
                    // bleeding through the atmosphere at the window corners.
                    if scheme == .dark {
                        Color(red: 0.020, green: 0.023, blue: 0.032)
                    } else {
                        Color(red: 0.965, green: 0.968, blue: 0.976)
                    }
                    if let img = wallStore.resolve(path: wallpaperPath) {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .blur(radius: wallpaperBlur)
                            .opacity(wallpaperOpacity)
                    }
                    if scheme == .dark && deepBlackPreserve {
                        Color.black.opacity(0.24)
                    }
                }
                MeltAmbientBackdrop(
                    colors: colors,
                    scheme: isObsidianPage ? .dark : scheme,
                    drifting: playing,
                    boost: isObsidianPage ? 0.24 : 1.0
                )
                if !isObsidianPage {
                    MeltParticleField(colors: colors, playing: playing)
                    MeltPointerLight(tint: colors.primary)
                }
            }
        }
        .ignoresSafeArea()
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let pt): MeltPointerStore.point = pt
            case .ended: MeltPointerStore.point = nil
            }
        }
    }
}

// MARK: - AURA BRIDGE

/// A crystal sidebar surface: clear Liquid Glass, no milky underlay, one thin
/// rim light. The old `.floating` panel laid a grey slab over the environment
/// and that slab is what made the window read as two stitched apps.
struct MeltCrystalSurface: ViewModifier {
    var radius: CGFloat = MeltRadius.panel

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("auraClarity") private var clarity = 90.0
    @ObservedObject private var aura = MeltAuraCoordinator.shared

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let colors = meltColors(scheme)
        let solid = reduceTransparency || MeltMaterial(rawValue: materialRaw) == .solid
        Group {
            if solid {
                content.background(shape.fill(colors.surfaceElevated.opacity(0.92)))
            } else if #available(macOS 26.0, *) {
                content.glassEffect(.clear, in: shape)
            } else {
                content.background(shape.fill(.ultraThinMaterial))
                    .background(shape.fill(colors.glassUnderlay.opacity(0.35)))
            }
        }
        .overlay {
            shape.strokeBorder(
                meltCrystalRim(scheme: scheme,
                               edgeReflection: 0.45 + 0.55 * min(1, max(0, clarity / 100)),
                               environment: aura.displayed.primary),
                lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.08), radius: 16, y: 7)
        .opacity(0.72 + 0.28 * min(1, max(0, clarity / 100)))
    }
}

/// MELT OPTICAL FADE 7.0 — a full-window spatial canvas, not a gradient patch.
/// One continuous luminance field runs from the crystal sidebar into the black
/// content space. Because it covers the whole window there is no rectangle to
/// see: no start edge, no end edge, no vignette box. Every channel decays on
/// its own curve; the far field is exactly zero so the album space stays black.
enum MeltOpticalDefaults {
    /// One-time migration to the recommended optical profile.
    static func migrate() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "optFadeDefaultsV7") else { return }
        d.set(true, forKey: "optFadeEnabled")
        d.set(180.0, forKey: "optFadeWidth")
        d.set(90.0, forKey: "optFadeSoftness")
        d.set(35.0, forKey: "optFadeSilver")
        d.set(100.0, forKey: "optFadeBlack")
        d.set(85.0, forKey: "optFadeDissolve")
        d.set(900.0, forKey: "optFadeDuration")
        d.set(12.0, forKey: "optFadeOrganic")
        d.set(40.0, forKey: "optFadeLens")
        d.set(true, forKey: "optFadeDefaultsV7")
    }
}

struct OpticalFade: View {
    static var logged = false
    var boundaryX: CGFloat = 218
    var colors: AlbumAmbientColors
    var scheme: ColorScheme
    var playing: Bool = false
    var previewScale: Double = 1

    @AppStorage("optFadeEnabled") private var enabled = true
    @AppStorage("optFadeWidth") private var width = 180.0
    @AppStorage("optFadeSoftness") private var softness = 90.0
    @AppStorage("optFadeSilver") private var silver = 35.0
    @AppStorage("optFadeBlack") private var blackPreserve = 100.0
    @AppStorage("optFadeDissolve") private var dissolution = 85.0
    @AppStorage("optFadeDuration") private var duration = 900.0
    @AppStorage("optFadeOrganic") private var organic = 12.0
    @AppStorage("optFadeLens") private var lens = 40.0
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue

    @Environment(\.accessibilityReduceMotion) private var reduce

    private var quality: Double { (MeltQuality(rawValue: qualityRaw) ?? .high).ambientScale }
    private var turning: Bool { playing && organic > 0.5 && !reduce }

    private static func smoother(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !enabled || !turning)) { ctx in
            Canvas(opaque: false) { g, size in
                guard enabled, quality > 0, size.width > 60,
                      ProcessInfo.processInfo.environment["MELT_FADE_OFF"] != "1" else { return }
                let t = turning ? ctx.date.timeIntervalSinceReferenceDate : 0
                let w = max(40, min(320, width)) * previewScale
                let lead = max(40, min(70, w * 0.34))
                let soft = 0.55 + softness / 100 * 1.3
                let breathe = 1 + (turning ? sin(t * 0.15) * 0.07 * (organic / 100) : 0)
                let sway = turning ? sin(t * 0.09) * (5 * organic / 100) : 0
                let rim = boundaryX + sway
                let startX = rim - lead
                let endX = rim + w
                let preserve = min(1, max(0, blackPreserve / 100))
                let dissolve = min(1, max(0, dissolution / 100))
                let lensGain = min(1, max(0, lens / 100))
                let base = 0.215 * dissolve
                let dark = scheme == .dark

                // One analytic profile. The value just left of the rim is
                // interpolated towards the exact value just right of it, so
                // there is no step at the boundary — that step was the seam.
                func rightAlpha(_ d: Double) -> Double {
                    let absorb = 1 - preserve * Self.smoother(min(1, d))
                    let body = base * pow(1 - Self.smoother(min(1, d / soft)), 1.3)
                    let crest = 0.05 * (silver / 100) * exp(-pow((d - 0.025) / 0.085, 2))
                    let edge = 0.026 * lensGain * exp(-pow(d / 0.035, 2))
                    return (body + crest + edge) * absorb * breathe
                }
                func rightChroma(_ d: Double) -> Double {
                    let absorb = 1 - preserve * Self.smoother(min(1, d))
                    return 0.05 * pow(1 - Self.smoother(min(1, d / 0.8)), 1.7) * absorb * quality
                }
                let rimAlpha = rightAlpha(0)
                let rimChroma = rightChroma(0)
                // TSA-077 — the old version painted one flat white value across
                // the whole sidebar (0.18 in dark mode) and that slab is the
                // "grey panel". The veil now clears out to almost nothing at the
                // window edge and only gathers as it approaches the seam, so the
                // column keeps its contrast without ever becoming a rectangle.
                let sidePeak = base * 0.62 * breathe
                func leftAlpha(_ x: Double) -> Double {
                    let u = min(1, max(0, x / max(1, startX)))
                    return sidePeak * (0.05 + 0.95 * pow(u, 2.1))
                }
                let sideAlpha = sidePeak
                let sideChroma = 0.028 * quality

                var veil = [Gradient.Stop]()
                var chroma = [Gradient.Stop]()
                let steps = 96
                let span = size.width
                for i in 0...steps {
                    let p = Double(i) / Double(steps)
                    let x = span * p
                    let a: Double
                    let c: Double
                    if x <= startX {
                        a = leftAlpha(x)
                        c = sideChroma * (0.3 + 0.7 * min(1, x / max(1, startX)))
                    } else if x <= rim {
                        let u = Self.smoother((x - startX) / max(1, lead))
                        a = sideAlpha + (rimAlpha - sideAlpha) * u
                        c = sideChroma + (rimChroma - sideChroma) * u
                    } else {
                        let d = (x - rim) / max(1, w)
                        a = rightAlpha(d)
                        c = rightChroma(d)
                    }
                    veil.append(.init(color: Color.white.opacity(dark ? a : a * 0.35), location: p))
                    chroma.append(.init(color: colors.primary.opacity(c), location: p))
                }
                if ProcessInfo.processInfo.environment["MELT_FADE_DEBUG"] == "1", !OpticalFade.logged {
                    OpticalFade.logged = true
                    FileHandle.standardError.write("FADE size=\(size) rim=\(rim) start=\(startX) w=\(w) base=\(base) side=\(sideAlpha) rimA=\(rimAlpha) right0=\(rightAlpha(0)) right01=\(rightAlpha(0.1)) preserve=\(preserve) silver=\(silver)\n".data(using: .utf8)!)
                }
                let full = CGRect(origin: .zero, size: size)
                let p0 = CGPoint.zero
                let p1 = CGPoint(x: span, y: 0)
                g.fill(Path(full), with: .linearGradient(Gradient(stops: veil), startPoint: p0, endPoint: p1))
                g.fill(Path(full), with: .linearGradient(Gradient(stops: chroma), startPoint: p0, endPoint: p1))

                // Vertical shaping across the whole window, so top and bottom
                // keep text contrast without any column-shaped rectangle.
                let shade = Gradient(stops: [
                    .init(color: Color.black.opacity(dark ? 0.34 : 0.10), location: 0),
                    .init(color: Color.black.opacity(dark ? 0.10 : 0.03), location: 0.22),
                    .init(color: .clear, location: 0.45),
                    .init(color: .clear, location: 0.62),
                    .init(color: Color.black.opacity(dark ? 0.16 : 0.04), location: 0.82),
                    .init(color: Color.black.opacity(dark ? 0.40 : 0.12), location: 1)
                ])
                g.fill(Path(full), with: .linearGradient(shade,
                                                        startPoint: .zero,
                                                        endPoint: CGPoint(x: 0, y: size.height)))

                // Vertical breathing: a soft radial pool centred on the seam,
                // additive so it never draws a box edge.
                let pool = max(span * 0.5, size.height * 0.9)
                g.drawLayer { layer in
                    let centre = CGPoint(x: rim + w * 0.12, y: size.height * 0.52)
                    let rect = CGRect(x: centre.x - pool, y: centre.y - pool * 0.75,
                                      width: pool * 2, height: pool * 1.5)
                    layer.fill(Path(ellipseIn: rect),
                               with: .radialGradient(
                                Gradient(colors: [Color.white.opacity(0.055 * dissolve * (dark ? 1 : 0.5) * breathe),
                                                  Color.white.opacity(0.018 * dissolve),
                                                  .clear]),
                                center: centre, startRadius: 0, endRadius: pool))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(reduce ? nil : .easeInOut(duration: max(0.2, duration / 1000)), value: scheme)
        .animation(reduce ? nil : .easeInOut(duration: max(0.2, duration / 1000)), value: colors)
    }
}
