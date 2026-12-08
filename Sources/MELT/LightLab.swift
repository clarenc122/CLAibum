import SwiftUI

// MARK: - MELT LIGHT LAB (GENERATION II, ch.43)
//
// A real optical bench inside the Control Center. Every surface here is drawn
// with the same resolver and rim optics the app uses, fed by explicit slider
// values, so Before/After compares two genuine material configurations instead
// of a canned demo. "Apply" writes the bench values into the live settings.

enum MeltLabMode: String, CaseIterable, Identifiable {
    case light, dark, obsidian, artwork, motion

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return tr("浅色", "Light")
        case .dark: return tr("深色", "Dark")
        case .obsidian: return tr("黑曜", "Obsidian")
        case .artwork: return tr("封面", "Artwork")
        case .motion: return tr("动态", "Motion")
        }
    }

    var scheme: ColorScheme { self == .light ? .light : .dark }
}

struct MeltLightLab: View {
    let artwork: NSImage?
    let ambient: AlbumAmbientColors

    @Environment(\.colorScheme) private var appScheme
    @AppStorage("materialMode") private var materialRaw = MeltMaterial.liquid.rawValue
    @AppStorage("visualQuality") private var qualityRaw = MeltQuality.high.rawValue
    @AppStorage("crystalEnabled") private var crystalEnabled = true
    @AppStorage("crystalTransmittance") private var liveTransmittance = 0.85
    @AppStorage("crystalHaze") private var liveHaze = 0.14
    @AppStorage("crystalSpecular") private var liveSpecular = 1.0
    @AppStorage("crystalEdgeReflection") private var liveEdge = 0.65

    @State private var mode: MeltLabMode = .dark
    @State private var compare = false

    private var colors: MeltColors { meltColors(mode.scheme) }
    private var material: MeltMaterial { MeltMaterial(rawValue: materialRaw) ?? .liquid }
    private var quality: MeltQuality { MeltQuality(rawValue: qualityRaw) ?? .high }

    var body: some View {
        VStack(alignment: .leading, spacing: MeltSpace.s) {
            HStack(spacing: MeltSpace.s) {
                MeltSegmented(options: MeltLabMode.allCases.map { ($0.rawValue, $0.title) },
                              selection: Binding(get: { mode.rawValue }, set: { mode = MeltLabMode(rawValue: $0) ?? .dark }),
                              compact: true)
                Spacer(minLength: MeltSpace.xs)
                Text(tr("对比默认", "Compare"))
                    .font(MeltFont.caption).foregroundStyle(colors.textSecondary)
                MeltLiquidSwitch(isOn: $compare)
            }

            if compare {
                HStack(spacing: MeltSpace.m) {
                    bench(transmittance: 0.85, haze: 0.14, specular: 1.0, edge: 0.65,
                          enabled: true, label: tr("默认", "Before"))
                    bench(transmittance: liveTransmittance, haze: liveHaze,
                          specular: liveSpecular, edge: liveEdge,
                          enabled: crystalEnabled, label: tr("当前", "After"))
                }
            } else {
                bench(transmittance: liveTransmittance, haze: liveHaze,
                      specular: liveSpecular, edge: liveEdge,
                      enabled: crystalEnabled, label: nil)
            }
        }
    }

    // MARK: bench

    private func bench(transmittance: Double, haze: Double, specular: Double, edge: Double,
                       enabled: Bool, label: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label {
                Text(label).font(MeltFont.micro).tracking(1.2).foregroundStyle(colors.textTertiary)
            }
            ZStack {
                background
                // crystal → pure black dissolution strip, real OpticalFade params
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    OpticalFade(colors: ambient, scheme: mode.scheme,
                                playing: mode == .motion, previewScale: 0.42)
                        .frame(height: 44)
                        .allowsHitTesting(false)
                }
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        labGlass(radius: MeltRadius.capsule, transmittance: transmittance,
                                 haze: haze, specular: specular, edge: edge, enabled: enabled) {
                            HStack(spacing: 7) {
                                Image(systemName: "play.fill").font(.system(size: 10, weight: .bold))
                                Text(tr("晶透按钮", "Crystal button")).font(MeltFont.control)
                            }
                            .foregroundStyle(colors.textPrimary)
                            .padding(.horizontal, 14).frame(height: 28)
                        }
                        Spacer(minLength: 4)
                        MeltBrandMark(iconSize: 20, showWordmark: true, style: .optical)
                    }
                    // miniature dock model: one continuous curved bar
                    labGlass(radius: MeltRadius.capsule, transmittance: transmittance,
                             haze: haze, specular: specular, edge: edge, enabled: enabled) {
                        HStack(spacing: 12) {
                            Image(systemName: "backward.fill")
                            Image(systemName: "pause.fill")
                            Image(systemName: "forward.fill")
                            Capsule(style: .continuous).fill(colors.textTertiary.opacity(0.5))
                                .frame(height: 3)
                            Image(systemName: "speaker.wave.2.fill")
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(colors.textSecondary)
                        .padding(.horizontal, 16).frame(height: 30)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: MeltRadius.cardLarge, style: .continuous))
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var background: some View {
        switch mode {
        case .light:
            Color(white: 0.93)
        case .dark:
            Color(white: 0.10)
        case .obsidian:
            Color.black
        case .artwork:
            if let artwork {
                Image(nsImage: artwork)
                    .resizable().scaledToFill()
                    .blur(radius: 14)
                    .overlay(Color.black.opacity(0.25))
            } else {
                LinearGradient(colors: [ambient.primary.opacity(0.5), ambient.secondary.opacity(0.3), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        case .motion:
            MeltEnvironment(colors: ambient, scheme: .dark, playing: true)
        }
    }

    /// Same resolver + rim optics as MeltGlassSurface, fed by bench values.
    private func labGlass<Content: View>(radius: CGFloat, transmittance: Double, haze: Double,
                                         specular: Double, edge: Double, enabled: Bool,
                                         @ViewBuilder content: () -> Content) -> some View {
        let res = MeltMaterialResolution.resolve(
            level: .premium, material: material, quality: quality, scheme: mode.scheme,
            reduceTransparency: false, tint: nil, crystalEnabled: enabled,
            transmittanceSlider: transmittance, hazeSlider: haze,
            specularSlider: specular, edgeReflectionSlider: edge)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inner = content()
        return Group {
            if res.isSolid {
                inner.background(shape.fill(colors.surfaceElevated))
            } else if res.wantsNativeGlass, #available(macOS 26.0, *) {
                inner
                    .background {
                        if res.haze > 0.04 {
                            shape.fill((mode.scheme == .dark ? Color.black : Color.white).opacity(res.haze * 0.25))
                        }
                    }
                    .overlay {
                        shape.strokeBorder(
                            meltCrystalRim(scheme: mode.scheme, edgeReflection: res.edgeReflection,
                                           environment: ambient.primary),
                            lineWidth: 0.75)
                    }
                    .glassEffect(res.wantsClearStyle ? .clear : .regular, in: shape)
                    .opacity(0.84 + 0.16 * res.transmittance)
            } else {
                inner
                    .background(shape.fill(.ultraThinMaterial))
                    .overlay {
                        shape.strokeBorder(
                            meltCrystalRim(scheme: mode.scheme, edgeReflection: res.edgeReflection,
                                           environment: ambient.primary),
                            lineWidth: 0.75)
                    }
            }
        }
    }
}