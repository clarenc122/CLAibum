import SwiftUI
import AppKit

// MARK: - Shared Cinematic Helpers

struct IgnitionSceneTiming {
    let time: Double
    let duration: Double
    let u: Double            // 0...1 normalized film progress
    let logoStartU: Double   // exact normalized point where CLAibum logo begins emerging
    let spotlight: Double
    let glass: Double
    let particles: Double
    let logoOnly: Bool

    var sceneAlpha: Double {
        guard !logoOnly else { return 0 }
        let fadeIn = MeltIgnitionEase.window(u, 0.0, 0.03)
        let fadeOut = 1 - MeltIgnitionEase.window(u, logoStartU - 0.115, logoStartU - 0.062)
        return fadeIn * fadeOut
    }

    var logoAlpha: Double {
        if logoOnly {
            return MeltIgnitionEase.window(u, 0.18, 0.44)
        }
        return MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp((u - logoStartU) / 0.105))
    }

    var logoScale: Double {
        let e = logoAlpha
        let exitLift = MeltIgnitionEase.window(u, logoOnly ? 0.84 : 0.925, 1.0) * 0.045
        return 0.90 + 0.10 * e + exitLift
    }

    /// Stays pure pitch-black during the opening acts, then as the arrival cue resolves and the
    /// CLAibum logo emerges, softens into a smoky translucent obsidian veil (0.54 -> 0.46)
    /// so the live CLAibum interface glows softly underneath the hovering logo & spotlight halo.
    var grandBackdropOpacity: Double {
        if logoOnly {
            return 0.56 - 0.10 * MeltIgnitionEase.window(u, 0.16, 0.80)
        }
        let openCurtain = MeltIgnitionEase.smootherstep(
            MeltIgnitionEase.clamp((u - (logoStartU - 0.065)) / 0.075)
        )
        let gentleClear = MeltIgnitionEase.window(u, logoStartU + 0.04, 0.92)
        return 1.0 - 0.46 * openCurtain - 0.08 * gentleClear
    }

    var logoOffsetY: Double {
        (1 - logoAlpha) * 8
    }

    var logoBlur: Double {
        (1 - logoAlpha) * (7.0 * MeltIgnitionEase.clamp(glass) + 1.0)
    }

    /// Pre-logo arrival cue finishes cleanly BEFORE `logoAlpha` begins so nothing overlaps the emblem.
    var arrivalCueProgress: Double {
        let start = logoOnly ? 0.01 : max(0, logoStartU - 0.068)
        let span = logoOnly ? 0.15 : 0.062
        return MeltIgnitionEase.clamp((u - start) / span)
    }

    /// Contracting focus ring / recursive squircles complete and vanish strictly BEFORE the logo appears.
    var lockRingProgress: Double {
        let start = logoOnly ? 0.02 : max(0, logoStartU - 0.060)
        let span = logoOnly ? 0.15 : 0.056
        return MeltIgnitionEase.clamp((u - start) / span)
    }

    var wordmarkAlpha: Double {
        if logoOnly { return MeltIgnitionEase.window(u, 0.30, 0.58) }
        return MeltIgnitionEase.window(u, logoStartU + 0.045, logoStartU + 0.125)
    }

    var wordmarkTracking: Double {
        14.5 - 4.5 * wordmarkAlpha
    }

    var subtitleAlpha: Double {
        if logoOnly { return MeltIgnitionEase.window(u, 0.40, 0.68) * 0.62 }
        return MeltIgnitionEase.window(u, logoStartU + 0.078, logoStartU + 0.158) * 0.62
    }

    var sweepProgress: Double {
        if logoOnly { return -0.35 + 1.7 * MeltIgnitionEase.window(u, 0.42, 0.80) }
        return -0.35 + 1.7 * MeltIgnitionEase.window(u, logoStartU + 0.068, min(0.95, logoStartU + 0.195))
    }

    var cornerGlintAlpha: Double {
        let start = logoOnly ? 0.48 : logoStartU + 0.095
        return MeltIgnitionEase.pulse(u, in: start, full: start + 0.032, down: start + 0.052, out: min(0.95, start + 0.115))
    }

    var veil: Double {
        let outStart = logoOnly ? 0.85 : 0.935
        return 1 - MeltIgnitionEase.window(u, outStart, 1.0)
    }

    var skipAlpha: Double {
        let outStart = logoOnly ? 0.80 : 0.915
        return MeltIgnitionEase.window(u, 0.04, 0.10) * (1 - MeltIgnitionEase.window(u, outStart, 0.97))
    }
}

private func seededHash(_ n: Int) -> Double {
    let x = sin(Double(n) * 127.1 + 311.7) * 43758.5453123
    return x - floor(x)
}

private func easeOutExpo(_ t: Double) -> Double {
    let x = MeltIgnitionEase.clamp(t)
    return x >= 1 ? 1 : 1 - pow(2, -10 * x)
}

private let coldSilver = Color(red: 0.90, green: 0.96, blue: 1.0)
private let glacialCyan = Color(red: 0.54, green: 0.84, blue: 1.0)
private let champagneGold = Color(red: 1.0, green: 0.92, blue: 0.76)

/// Precision 4-point diamond optical star glint (used selectively for horology, diamond ring, & blade tip).
func drawDiamondCrossGlint(
    in layer: inout GraphicsContext,
    at center: CGPoint,
    primaryLen: Double,
    secondaryLen: Double,
    tint: Color,
    alpha: Double,
    tiltRadians: Double = 0
) {
    guard alpha > 0.004, primaryLen > 1 else { return }

    let haloR = max(4, primaryLen * 0.22)
    layer.fill(
        Path(ellipseIn: CGRect(x: center.x - haloR, y: center.y - haloR, width: haloR * 2, height: haloR * 2)),
        with: .radialGradient(
            Gradient(stops: [
                .init(color: Color.white.opacity(0.96 * alpha), location: 0.0),
                .init(color: coldSilver.opacity(0.55 * alpha), location: 0.22),
                .init(color: tint.opacity(0.24 * alpha), location: 0.56),
                .init(color: .clear, location: 1.0)
            ]),
            center: center,
            startRadius: 0.5,
            endRadius: haloR
        )
    )

    let axes: [(Double, Double, Double)] = [
        (tiltRadians, primaryLen, max(1.1, primaryLen * 0.015)),
        (tiltRadians + .pi * 0.5, secondaryLen, max(0.85, secondaryLen * 0.020))
    ]
    for (ang, halfL, halfW) in axes {
        let ca = cos(ang)
        let sa = sin(ang)
        let nx = -sa * halfW
        let ny = ca * halfW
        let p0 = CGPoint(x: center.x - ca * halfL, y: center.y - sa * halfL)
        let p1 = CGPoint(x: center.x + nx, y: center.y + ny)
        let p2 = CGPoint(x: center.x + ca * halfL, y: center.y + sa * halfL)
        let p3 = CGPoint(x: center.x - nx, y: center.y - ny)
        var needle = Path()
        needle.move(to: p0)
        needle.addLine(to: p1)
        needle.addLine(to: p2)
        needle.addLine(to: p3)
        needle.closeSubpath()
        layer.fill(
            needle,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: tint.opacity(0.52 * alpha), location: 0.30),
                    .init(color: Color.white.opacity(0.98 * alpha), location: 0.50),
                    .init(color: tint.opacity(0.52 * alpha), location: 0.70),
                    .init(color: .clear, location: 1.0)
                ]),
                startPoint: p0,
                endPoint: p2
            )
        )
    }
}

/// Signature cold-silver blade slash ("人未到，寒芒先到") — EXCLUSIVE to Style 1 (Grand Odyssey).
private func drawColdBladeSlash(
    in layer: inout GraphicsContext,
    from start: CGPoint,
    to end: CGPoint,
    progress: Double,
    accent: Color,
    intensity: Double,
    sparkDensity: Double = 1.0,
    seedOffset: Int = 0
) {
    let p = MeltIgnitionEase.clamp(progress)
    guard p > 0.002 && p < 0.998 else { return }

    let tipP = easeOutExpo(MeltIgnitionEase.clamp(p / 0.42))
    let tailP = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp((p - 0.08) / 0.88)) * 0.42
    let fadeOut = 1 - MeltIgnitionEase.window(p, 0.44, 1.0)
    let flashPeak = MeltIgnitionEase.pulse(p, in: 0.0, full: 0.14, down: 0.30, out: 0.82)
    guard fadeOut > 0.004 else { return }

    let dx = end.x - start.x
    let dy = end.y - start.y
    let totalLen = max(1, hypot(dx, dy))
    let ux = dx / totalLen
    let uy = dy / totalLen
    let nx = -uy
    let ny = ux
    let angle = atan2(dy, dx)

    let pTail = CGPoint(x: start.x + dx * tailP, y: start.y + dy * tailP)
    let pTip = CGPoint(x: start.x + dx * tipP, y: start.y + dy * tipP)
    let pMid = CGPoint(x: (pTail.x + pTip.x) * 0.5, y: (pTail.y + pTip.y) * 0.5)

    let sheathW = (4.5 + 11.0 * flashPeak) * intensity
    var sheath = Path()
    sheath.move(to: pTail)
    sheath.addLine(to: CGPoint(x: pMid.x + nx * sheathW, y: pMid.y + ny * sheathW))
    sheath.addLine(to: pTip)
    sheath.addLine(to: CGPoint(x: pMid.x - nx * sheathW, y: pMid.y - ny * sheathW))
    sheath.closeSubpath()
    layer.fill(
        sheath,
        with: .linearGradient(
            Gradient(stops: [
                .init(color: .clear, location: 0.0),
                .init(color: glacialCyan.opacity(0.22 * fadeOut * intensity), location: 0.35),
                .init(color: accent.opacity(0.28 * fadeOut * intensity), location: 0.65),
                .init(color: coldSilver.opacity(0.52 * fadeOut * intensity), location: 0.88),
                .init(color: .clear, location: 1.0)
            ]),
            startPoint: pTail,
            endPoint: pTip
        )
    )

    let coreHalfW = (0.75 + 1.35 * flashPeak) * min(1.25, intensity)
    let pApex = CGPoint(
        x: pTail.x + (pTip.x - pTail.x) * 0.78,
        y: pTail.y + (pTip.y - pTail.y) * 0.78
    )
    var blade = Path()
    blade.move(to: pTail)
    blade.addLine(to: CGPoint(x: pApex.x + nx * coreHalfW, y: pApex.y + ny * coreHalfW))
    blade.addLine(to: pTip)
    blade.addLine(to: CGPoint(x: pApex.x - nx * coreHalfW, y: pApex.y - ny * coreHalfW))
    blade.closeSubpath()
    layer.fill(
        blade,
        with: .linearGradient(
            Gradient(stops: [
                .init(color: .clear, location: 0.0),
                .init(color: coldSilver.opacity(0.75 * fadeOut * intensity), location: 0.45),
                .init(color: Color.white.opacity(0.98 * fadeOut * intensity), location: 0.86),
                .init(color: Color.white.opacity(0.90 * fadeOut * intensity), location: 1.0)
            ]),
            startPoint: pTail,
            endPoint: pTip
        )
    )

    var hairline = Path()
    hairline.move(to: pTail)
    hairline.addLine(to: pTip)
    layer.stroke(
        hairline,
        with: .linearGradient(
            Gradient(colors: [.clear, Color.white.opacity(0.88 * fadeOut), coldSilver.opacity(0.65 * fadeOut), .clear]),
            startPoint: pTail,
            endPoint: pTip
        ),
        lineWidth: 0.85
    )

    let tipGlintAlpha = MeltIgnitionEase.pulse(p, in: 0.01, full: 0.12, down: 0.28, out: 0.62) * intensity
    if tipGlintAlpha > 0.008 {
        drawDiamondCrossGlint(
            in: &layer,
            at: pTip,
            primaryLen: 74 * (0.55 + 0.65 * flashPeak),
            secondaryLen: 26 * (0.55 + 0.65 * flashPeak),
            tint: glacialCyan,
            alpha: tipGlintAlpha,
            tiltRadians: angle
        )
    }

    let sparkCount = Int(10 + 16 * MeltIgnitionEase.clamp(sparkDensity))
    for i in 0..<sparkCount {
        let frac = 0.12 + seededHash(i * 19 + seedOffset + 1) * 0.82
        guard frac <= tipP else { continue }
        let bornP = max(0.01, frac * 0.42)
        let age = MeltIgnitionEase.clamp((p - bornP) / 0.58)
        guard age > 0 && age < 1 else { continue }
        let sparkAlpha = sin(age * .pi) * (1 - age * 0.45) * fadeOut * intensity
        let side = (i % 2 == 0 ? 1.0 : -1.0) * (6.0 + seededHash(i * 23 + seedOffset + 2) * 34.0) * easeOutExpo(age)
        let alongDrift = (seededHash(i * 31 + seedOffset + 3) - 0.2) * 18.0 * age
        let bx = start.x + dx * frac + ux * alongDrift + nx * side
        let by = start.y + dy * frac + uy * alongDrift + ny * side
        let r = (0.7 + seededHash(i * 37 + seedOffset + 4) * 1.1) * (1 - age * 0.4)
        let col = i % 3 == 0 ? accent : coldSilver
        layer.fill(
            Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)),
            with: .color(col.opacity(0.88 * sparkAlpha))
        )
    }
}

// MARK: - Style 1: Grand Odyssey (Exclusive 「人未到，寒芒先到」 5-Act Luxury Film)

struct GrandOdysseyStage: View {
    let size: CGSize
    let timing: IgnitionSceneTiming
    let accent: Color
    let secondary: Color

    var body: some View {
        let u = timing.u
        let t = timing.time
        let lightBoost = 0.62 + 0.48 * MeltIgnitionEase.clamp(timing.spotlight)
        let dustFactor = 0.35 + 0.65 * MeltIgnitionEase.clamp(timing.particles)

        let act1 = MeltIgnitionEase.pulse(u, in: 0.005, full: 0.04, down: 0.17, out: 0.24)
        let act2 = MeltIgnitionEase.pulse(u, in: 0.18, full: 0.25, down: 0.38, out: 0.46)
        let act3 = MeltIgnitionEase.pulse(u, in: 0.37, full: 0.45, down: 0.58, out: 0.66)
        let act4 = MeltIgnitionEase.pulse(u, in: 0.57, full: 0.64, down: 0.715, out: 0.748)

        ZStack {
            Canvas(rendersAsynchronously: true) { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let cx = w * 0.5
                let cy = h * 0.5
                let minDim = min(w, h)

                let ambientDust = (1 - MeltIgnitionEase.window(u, 0.70, 0.745)) * dustFactor
                if ambientDust > 0.01 {
                    let count = Int(22 + 30 * dustFactor)
                    for i in 0..<count {
                        let depth = 0.25 + seededHash(i * 7 + 1) * 0.75
                        let baseX = seededHash(i * 11 + 2) * w
                        let baseY = seededHash(i * 13 + 3) * h
                        let driftX = sin(t * 0.14 * depth + Double(i)) * 18 * depth
                        let driftY = -t * (4.2 * depth)
                        let px = (baseX + driftX).truncatingRemainder(dividingBy: max(1, w))
                        let py = ((baseY + driftY).truncatingRemainder(dividingBy: max(1, h)) + h)
                            .truncatingRemainder(dividingBy: max(1, h))
                        let twinkle = 0.4 + 0.6 * sin(t * (0.85 + depth * 1.3) + Double(i) * 1.9)
                        let r = 0.55 + depth * 1.05
                        let tint = i % 5 == 0 ? accent : coldSilver
                        context.fill(
                            Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                            with: .color(tint.opacity(0.28 * depth * twinkle * ambientDust))
                        )
                    }
                }

                // ACT I: 「人未到，寒芒先到」 — Dual Razor-Silver Blade Slashes Piercing Obsidian Silence
                if act1 > 0.004 {
                    let slash1P = MeltIgnitionEase.clamp((u - 0.012) / 0.165)
                    let slash2P = MeltIgnitionEase.clamp((u - 0.078) / 0.145)
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter

                        drawColdBladeSlash(
                            in: &layer,
                            from: CGPoint(x: cx - w * 0.44, y: cy + h * 0.19),
                            to: CGPoint(x: cx + w * 0.44, y: cy - h * 0.19),
                            progress: slash1P,
                            accent: accent,
                            intensity: lightBoost,
                            sparkDensity: dustFactor,
                            seedOffset: 11
                        )

                        if slash2P > 0.002 {
                            drawColdBladeSlash(
                                in: &layer,
                                from: CGPoint(x: cx + w * 0.34, y: cy + h * 0.05),
                                to: CGPoint(x: cx - w * 0.34, y: cy - h * 0.05),
                                progress: slash2P,
                                accent: secondary,
                                intensity: lightBoost * 0.82,
                                sparkDensity: dustFactor * 0.65,
                                seedOffset: 73
                            )
                        }

                        let crossHit = MeltIgnitionEase.pulse(u, in: 0.088, full: 0.115, down: 0.145, out: 0.21)
                        if crossHit > 0.005 {
                            drawDiamondCrossGlint(
                                in: &layer,
                                at: CGPoint(x: cx, y: cy),
                                primaryLen: minDim * 0.34 * crossHit,
                                secondaryLen: minDim * 0.11 * crossHit,
                                tint: accent,
                                alpha: crossHit * lightBoost
                            )
                        }
                    }
                }

                // ACT II: Horological Shockwave & 72-Tick Precision Caliper
                if act2 > 0.004 {
                    let act2P = MeltIgnitionEase.clamp((u - 0.18) / 0.27)
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter

                        for idx in 0..<6 {
                            let delay = Double(idx) * 0.085
                            let rp = MeltIgnitionEase.clamp((act2P - delay) / 0.66)
                            guard rp > 0.002 else { continue }
                            let eased = easeOutExpo(rp)
                            let radius = minDim * (0.03 + eased * (0.37 + Double(idx) * 0.038))
                            let ringFade = sin(rp * .pi) * act2
                            let col = idx % 2 == 0 ? coldSilver : accent
                            layer.stroke(
                                Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)),
                                with: .color(col.opacity((0.52 - Double(idx) * 0.05) * ringFade * lightBoost)),
                                lineWidth: idx == 0 ? 1.3 : 0.75
                            )
                        }

                        let dialR = minDim * (0.21 + 0.045 * easeOutExpo(act2P))
                        let rot = t * 0.14
                        for tick in 0..<72 {
                            let a = Double(tick) * (.pi * 2.0 / 72.0) + rot
                            let isMajor = tick % 9 == 0
                            let r0 = dialR - (isMajor ? 10.0 : 4.0)
                            let r1 = dialR
                            var seg = Path()
                            seg.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
                            seg.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
                            layer.stroke(
                                seg,
                                with: .color((isMajor ? Color.white : coldSilver).opacity((isMajor ? 0.56 : 0.20) * act2 * lightBoost)),
                                lineWidth: isMajor ? 1.15 : 0.65
                            )
                        }
                    }
                }

                // ACT III: 5 Ultra-Slim Obsidian Crystal Blades & Surgical Laser Scan
                if act3 > 0.004 {
                    let act3P = MeltIgnitionEase.clamp((u - 0.37) / 0.28)
                    let scanX = w * (0.10 + 0.80 * MeltIgnitionEase.smootherstep(act3P))

                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter

                        var laser = Path()
                        laser.move(to: CGPoint(x: scanX, y: h * 0.08))
                        laser.addLine(to: CGPoint(x: scanX, y: h * 0.92))
                        layer.stroke(
                            laser,
                            with: .linearGradient(
                                Gradient(colors: [.clear, coldSilver.opacity(0.75 * act3 * lightBoost), .clear]),
                                startPoint: CGPoint(x: scanX, y: h * 0.08),
                                endPoint: CGPoint(x: scanX, y: h * 0.92)
                            ),
                            lineWidth: 1.1
                        )

                        let veilRect = CGRect(x: scanX - w * 0.11, y: h * 0.10, width: w * 0.16, height: h * 0.80)
                        layer.fill(
                            Path(veilRect),
                            with: .linearGradient(
                                Gradient(stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: accent.opacity(0.11 * act3 * lightBoost), location: 0.52),
                                    .init(color: coldSilver.opacity(0.16 * act3 * lightBoost), location: 0.70),
                                    .init(color: .clear, location: 1.0)
                                ]),
                                startPoint: CGPoint(x: veilRect.minX, y: cy),
                                endPoint: CGPoint(x: veilRect.maxX, y: cy)
                            )
                        )

                        let offsets: [Double] = [-0.24, -0.12, 0.0, 0.12, 0.24]
                        let heights: [Double] = [0.38, 0.50, 0.62, 0.50, 0.38]
                        let widths: [Double] = [0.042, 0.056, 0.072, 0.056, 0.042]

                        for i in 0..<5 {
                            let slide = easeOutExpo(MeltIgnitionEase.clamp((act3P - Double(i) * 0.045) / 0.38))
                            let px = cx + w * offsets[i]
                            let py = cy + (1 - slide) * 34
                            let pw = minDim * widths[i]
                            let ph = minDim * heights[i]
                            let rect = CGRect(x: px - pw / 2, y: py - ph / 2, width: pw, height: ph)
                            let bladePath = Path(roundedRect: rect, cornerRadius: 8)

                            let dist = abs(px - scanX) / max(1, w * 0.15)
                            let proximity = pow(max(0, 1 - dist), 1.6)
                            let fillAlpha = (0.03 + 0.12 * proximity) * act3

                            layer.fill(
                                bladePath,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        Color.white.opacity(fillAlpha * 1.4),
                                        accent.opacity(fillAlpha * 0.85),
                                        secondary.opacity(fillAlpha * 0.35)
                                    ]),
                                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                                )
                            )

                            layer.stroke(
                                bladePath,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        Color.white.opacity((0.16 + 0.76 * proximity) * act3),
                                        glacialCyan.opacity((0.08 + 0.45 * proximity) * act3),
                                        Color.white.opacity((0.05 + 0.28 * proximity) * act3)
                                    ]),
                                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                                ),
                                lineWidth: 0.85 + proximity * 0.85
                            )

                            if proximity > 0.45 {
                                drawDiamondCrossGlint(
                                    in: &layer,
                                    at: CGPoint(x: rect.minX + 1, y: rect.minY + ph * 0.22),
                                    primaryLen: 26 * proximity,
                                    secondaryLen: 10 * proximity,
                                    tint: glacialCyan,
                                    alpha: proximity * act3 * 0.85
                                )
                            }
                        }
                    }
                }

                // ACT IV: 24 Cold-Light Needles Collapsing into Singularity
                if act4 > 0.004 {
                    let conv = easeOutExpo(MeltIgnitionEase.clamp((u - 0.57) / 0.16))
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter

                        for f in 0..<24 {
                            let baseA = Double(f) * (.pi * 2.0 / 24.0) + conv * 0.55
                            let outerR = minDim * (0.50 * (1 - conv * 0.94))
                            let innerR = max(1.5, outerR * (0.28 + conv * 0.45))
                            let p0 = CGPoint(x: cx + cos(baseA) * outerR, y: cy + sin(baseA) * outerR)
                            let p1 = CGPoint(x: cx + cos(baseA) * innerR, y: cy + sin(baseA) * innerR)
                            var needle = Path()
                            needle.move(to: p0)
                            needle.addLine(to: p1)
                            let col = f % 3 == 0 ? Color.white : (f % 3 == 1 ? glacialCyan : accent)
                            layer.stroke(
                                needle,
                                with: .linearGradient(
                                    Gradient(colors: [.clear, col.opacity(0.62 * act4 * lightBoost)]),
                                    startPoint: p0,
                                    endPoint: p1
                                ),
                                lineWidth: f % 3 == 0 ? 1.15 : 0.75
                            )
                        }

                        let starPulse = sin(MeltIgnitionEase.clamp((u - 0.58) / 0.155) * .pi)
                        drawDiamondCrossGlint(
                            in: &layer,
                            at: CGPoint(x: cx, y: cy),
                            primaryLen: minDim * (0.08 + 0.30 * starPulse),
                            secondaryLen: minDim * (0.03 + 0.09 * starPulse),
                            tint: accent,
                            alpha: act4 * lightBoost * (0.5 + 0.5 * starPulse)
                        )
                    }
                }
            }

            VStack {
                Spacer()
                let chapterText: String = {
                    if u < 0.21 { return "I  ·  FIRST GLEAM" }
                    if u < 0.43 { return "II  ·  RESONANCE" }
                    if u < 0.63 { return "III  ·  MONOLITH" }
                    if u < 0.745 { return "IV  ·  CONVERGENCE" }
                    return ""
                }()
                let chapterAlpha: Double = {
                    if u < 0.21 { return act1 }
                    if u < 0.43 { return act2 }
                    if u < 0.63 { return act3 }
                    if u < 0.745 { return act4 }
                    return 0
                }()
                if !chapterText.isEmpty && chapterAlpha > 0.02 {
                    Text(chapterText)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .tracking(6.0)
                        .foregroundStyle(coldSilver.opacity(0.36 * chapterAlpha))
                        .padding(.bottom, 34)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Style 2: Infinite Corridor (「无限流 · 维度回廊」 Recursive Architectural Glass Portal)

struct LiquidPrismStage: View {
    let size: CGSize
    let timing: IgnitionSceneTiming
    let accent: Color
    let secondary: Color

    var body: some View {
        let u = timing.u
        let t = timing.time
        let lightBoost = 0.62 + 0.48 * MeltIgnitionEase.clamp(timing.spotlight)
        let dustFactor = 0.35 + 0.65 * MeltIgnitionEase.clamp(timing.particles)
        let alpha = MeltIgnitionEase.pulse(u, in: 0.005, full: 0.14, down: 0.58, out: 0.675)

        // Smooth acceleration as the viewer dives deeper through the infinite corridor
        let dive = u * 2.6 + pow(MeltIgnitionEase.clamp(u / 0.67), 2.15) * 2.4
        // Gentle hypnotic corridor torsion twist that straightens right before Logo Lock
        let twistEnvelope = sin(MeltIgnitionEase.clamp(u / 0.67) * .pi)
        let subtleTilt = sin(t * 0.55) * 0.16 * twistEnvelope

        ZStack {
            Canvas(rendersAsynchronously: true) { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let cx = w * 0.5
                let cy = h * 0.5
                let maxSpan = max(w, h) * 1.18

                context.drawLayer { layer in
                    layer.blendMode = .plusLighter

                    // 1. Deep infinity vanishing-point luminous core (never harsh, pure depth)
                    let coreR = min(w, h) * (0.20 + 0.06 * sin(t * 1.4))
                    layer.fill(
                        Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(0.28 * alpha * lightBoost), location: 0.0),
                                .init(color: accent.opacity(0.22 * alpha * lightBoost), location: 0.35),
                                .init(color: secondary.opacity(0.08 * alpha * lightBoost), location: 0.70),
                                .init(color: .clear, location: 1.0)
                            ]),
                            center: CGPoint(x: cx, y: cy),
                            startRadius: 1,
                            endRadius: coreR
                        )
                    )

                    // 2. Four razor-thin architectural vanishing-point perspective rails
                    for corner in 0..<4 {
                        let a = (Double(corner) * 0.5 + 0.25) * .pi + subtleTilt * 0.55
                        let innerR = 14.0
                        let outerR = hypot(w, h) * 0.62
                        let p0 = CGPoint(x: cx + cos(a) * innerR, y: cy + sin(a) * innerR)
                        let p1 = CGPoint(x: cx + cos(a) * outerR, y: cy + sin(a) * outerR)
                        var rail = Path()
                        rail.move(to: p0)
                        rail.addLine(to: p1)
                        layer.stroke(
                            rail,
                            with: .linearGradient(
                                Gradient(stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: coldSilver.opacity(0.24 * alpha * lightBoost), location: 0.28),
                                    .init(color: accent.opacity(0.18 * alpha * lightBoost), location: 0.68),
                                    .init(color: .clear, location: 1.0)
                                ]),
                                startPoint: p0,
                                endPoint: p1
                            ),
                            lineWidth: 0.75
                        )
                    }

                    // 3. 24 Endless Recursive Squircle Glass Portals diving from infinity -> viewer
                    let frameCount = 24
                    for i in 0..<frameCount {
                        // z = 0 (far vanishing point) ... 1 (passing the viewer camera)
                        let rawZ = (Double(i) / Double(frameCount) + dive).truncatingRemainder(dividingBy: 1.0)
                        let z = rawZ < 0 ? rawZ + 1.0 : rawZ
                        // True perspective exponential growth: 0.014 -> 1.0
                        let persp = pow(z, 2.85)
                        let side = max(6.0, persp * maxSpan)
                        let cornerR = side * 0.24 // Matches CLAibum's iconic squircle proportion!

                        // Fade smoothly out of infinity and softly dissolve as it passes camera plane
                        let depthFade = MeltIgnitionEase.window(z, 0.04, 0.26) * (1 - MeltIgnitionEase.window(z, 0.84, 1.0))
                        guard depthFade > 0.004 else { continue }

                        // Progressive spiral torsion: deeper portals twist subtly into the dimension
                        let twist = (1.0 - z) * 0.62 * twistEnvelope + subtleTilt * (1.0 - z * 0.5)
                        // Subtle breathing parallax shift
                        let ox = sin(t * 0.7 + (1.0 - z) * 2.4) * (1.0 - z) * 14.0
                        let oy = cos(t * 0.6 + (1.0 - z) * 2.1) * (1.0 - z) * 10.0

                        var frameLayer = layer
                        frameLayer.translateBy(x: cx + ox, y: cy + oy)
                        frameLayer.rotate(by: .radians(twist))

                        let rect = CGRect(x: -side * 0.5, y: -side * 0.5, width: side, height: side)
                        let portal = Path(roundedRect: rect, cornerRadius: cornerR)

                        let isAccentFrame = (i % 4 == 0)
                        let isPureWhiteFrame = (i % 4 == 2)
                        let strokeCol: Color = isPureWhiteFrame ? .white : (isAccentFrame ? accent : secondary)
                        let lineW = (0.55 + 1.65 * persp) * (isPureWhiteFrame ? 1.15 : 0.92)
                        let frameAlpha = depthFade * alpha * lightBoost

                        // Delicate frosted-glass edge fill on closer portals for tactile architectural depth
                        if z > 0.42 {
                            frameLayer.fill(
                                portal,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        strokeCol.opacity(0.028 * frameAlpha),
                                        .clear,
                                        Color.white.opacity(0.020 * frameAlpha)
                                    ]),
                                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                                )
                            )
                        }

                        frameLayer.stroke(
                            portal,
                            with: .linearGradient(
                                Gradient(colors: [
                                    Color.white.opacity(0.78 * frameAlpha),
                                    strokeCol.opacity(0.62 * frameAlpha),
                                    Color.white.opacity(0.24 * frameAlpha),
                                    strokeCol.opacity(0.54 * frameAlpha)
                                ]),
                                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                            ),
                            lineWidth: lineW
                        )

                        // Tiny luminous precision corner anchor dots on every 3rd portal
                        if i % 3 == 0 && z > 0.24 && z < 0.92 {
                            let inset = side * 0.5
                            let dotR = 1.1 + 1.4 * persp
                            for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)] {
                                let px = sx * (inset - cornerR * 0.28)
                                let py = sy * (inset - cornerR * 0.28)
                                frameLayer.fill(
                                    Path(ellipseIn: CGRect(x: px - dotR, y: py - dotR, width: dotR * 2, height: dotR * 2)),
                                    with: .color(Color.white.opacity(0.72 * frameAlpha))
                                )
                            }
                        }
                    }

                    // 4. Streaming warp parallax micro-streaks flying past along the infinite axis
                    let streakCount = Int(16 + 24 * dustFactor)
                    for s in 0..<streakCount {
                        let ang = seededHash(s * 17 + 5) * .pi * 2.0
                        let z0 = (seededHash(s * 23 + 9) + dive * (0.85 + seededHash(s * 29 + 1) * 0.45))
                            .truncatingRemainder(dividingBy: 1.0)
                        let r0 = pow(z0, 2.4) * maxSpan * 0.65
                        let r1 = pow(min(1.0, z0 + 0.045), 2.4) * maxSpan * 0.65
                        let sf = MeltIgnitionEase.window(z0, 0.12, 0.35) * (1 - MeltIgnitionEase.window(z0, 0.85, 1.0)) * alpha
                        guard sf > 0.005 else { continue }
                        let p0 = CGPoint(x: cx + cos(ang) * r0, y: cy + sin(ang) * r0)
                        let p1 = CGPoint(x: cx + cos(ang) * r1, y: cy + sin(ang) * r1)
                        var line = Path()
                        line.move(to: p0)
                        line.addLine(to: p1)
                        layer.stroke(
                            line,
                            with: .color((s % 3 == 0 ? accent : coldSilver).opacity(0.55 * sf * lightBoost)),
                            lineWidth: 0.7 + 0.9 * z0
                        )
                    }
                }
            }

            VStack {
                Spacer()
                if alpha > 0.03 {
                    Text("INFINITE  ·  DIMENSION")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .tracking(6.4)
                        .foregroundStyle(coldSilver.opacity(0.34 * alpha))
                        .padding(.bottom, 34)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Style 3: Chladni Resonance (「声雕 · 克拉尼音场」 Polar Hi-Fi Acoustic Cymatics)

struct AcousticResonanceStage: View {
    let size: CGSize
    let timing: IgnitionSceneTiming
    let accent: Color
    let secondary: Color

    var body: some View {
        let u = timing.u
        let t = timing.time
        let lightBoost = 0.62 + 0.48 * MeltIgnitionEase.clamp(timing.spotlight)
        let dustFactor = 0.35 + 0.65 * MeltIgnitionEase.clamp(timing.particles)
        let alpha = MeltIgnitionEase.pulse(u, in: 0.015, full: 0.16, down: 0.56, out: 0.665)
        let morph = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp(u / 0.64))

        ZStack {
            Canvas(rendersAsynchronously: true) { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let cx = w * 0.5
                let cy = h * 0.5
                let baseR = min(w, h) * 0.255

                context.drawLayer { layer in
                    layer.blendMode = .plusLighter

                    // 1. Subtle anechoic acoustic measurement stage ring + cardinal dB micro-ticks
                    let stageR = baseR * 1.24
                    layer.stroke(
                        Path(ellipseIn: CGRect(x: cx - stageR, y: cy - stageR, width: stageR * 2, height: stageR * 2)),
                        with: .color(Color.white.opacity(0.14 * alpha)),
                        lineWidth: 0.7
                    )
                    for tick in 0..<48 {
                        let a = Double(tick) * (.pi * 2.0 / 48.0) + t * 0.05
                        let major = tick % 6 == 0
                        let r0 = stageR + 3.0
                        let r1 = stageR + (major ? 11.0 : 5.5)
                        var seg = Path()
                        seg.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
                        seg.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
                        layer.stroke(
                            seg,
                            with: .color((major ? accent : Color.white).opacity((major ? 0.45 : 0.16) * alpha)),
                            lineWidth: major ? 1.0 : 0.6
                        )
                    }

                    // 2. Sculptural Polar Chladni / Cymatic Standing-Wave Filigree (4 nested harmonic shells)
                    // Smoothly shifts from 3-fold -> 5-fold -> 7-fold pure harmonic symmetry
                    let lobeOrder = 3.0 + 4.0 * morph
                    let steps = 220
                    for shell in 0..<4 {
                        let fs = Double(shell)
                        let rShell = baseR * (0.48 + fs * 0.22)
                        let amp = baseR * (0.14 + 0.045 * sin(t * 1.6 + fs)) * sin(MeltIgnitionEase.clamp(u / 0.65) * .pi)
                        let phase = t * (shell % 2 == 0 ? 0.52 : -0.44) + fs * 0.78

                        var path = Path()
                        for s in 0...steps {
                            let theta = Double(s) / Double(steps) * .pi * 2.0
                            let harmonicA = cos(lobeOrder * theta + phase)
                            let harmonicB = cos((lobeOrder * 2.0 - 1.0) * theta - phase * 0.6) * 0.32
                            let r = rShell + (harmonicA + harmonicB) * amp
                            let pt = CGPoint(x: cx + cos(theta) * r, y: cy + sin(theta) * r)
                            if s == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                        path.closeSubpath()

                        let col: Color = shell == 1 ? .white : (shell % 2 == 0 ? accent : secondary)
                        layer.stroke(
                            path,
                            with: .color(col.opacity((shell == 1 ? 0.68 : 0.44) * alpha * lightBoost)),
                            lineWidth: shell == 1 ? 1.35 : 0.85
                        )
                    }

                    // 3. 140 Luminous Cymatic Resonance Grains settling onto the standing-wave nodal curves
                    let grainCount = Int(72 + 96 * dustFactor)
                    let breathe = sin(MeltIgnitionEase.clamp(u / 0.65) * .pi)
                    for g in 0..<grainCount {
                        let theta = Double(g) / Double(grainCount) * .pi * 2.0 + t * 0.09
                        let tier = Double(g % 4)
                        let rBase = baseR * (0.48 + tier * 0.22)
                        let phase = t * (g % 2 == 0 ? 0.52 : -0.44) + tier * 0.78
                        let mod = cos(lobeOrder * theta + phase) + cos((lobeOrder * 2.0 - 1.0) * theta - phase * 0.6) * 0.32
                        let scatter = (seededHash(g * 13 + 7) - 0.5) * 18.0 * (1.0 - breathe)
                        let r = rBase + mod * baseR * 0.145 * breathe + scatter
                        let gx = cx + cos(theta) * r
                        let gy = cy + sin(theta) * r
                        let dotR = 0.85 + seededHash(g * 19 + 3) * 1.15
                        let col = g % 3 == 0 ? Color.white : (g % 3 == 1 ? accent : secondary)
                        layer.fill(
                            Path(ellipseIn: CGRect(x: gx - dotR, y: gy - dotR, width: dotR * 2, height: dotR * 2)),
                            with: .color(col.opacity(0.76 * alpha * lightBoost))
                        )
                    }

                    // 4. Restrained center acoustic core glow
                    let coreR = baseR * 0.34
                    layer.fill(
                        Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(0.24 * alpha * lightBoost), location: 0.0),
                                .init(color: accent.opacity(0.16 * alpha * lightBoost), location: 0.45),
                                .init(color: .clear, location: 1.0)
                            ]),
                            center: CGPoint(x: cx, y: cy),
                            startRadius: 1,
                            endRadius: coreR
                        )
                    )
                }
            }

            VStack {
                Spacer()
                if alpha > 0.03 {
                    Text("CHLADNI  ·  ACOUSTIC FIELD")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .tracking(6.0)
                        .foregroundStyle(Color.white.opacity(0.32 * alpha))
                        .padding(.bottom, 34)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Style 4: Obsidian Eclipse (「黑曜 · 蚀日钻戒」 Real Moving Totality + Champagne Diamond Ring)

struct EclipseHaloStage: View {
    let size: CGSize
    let timing: IgnitionSceneTiming
    let accent: Color
    let secondary: Color

    var body: some View {
        let u = timing.u
        let t = timing.time
        let lightBoost = 0.62 + 0.48 * MeltIgnitionEase.clamp(timing.spotlight)
        let eclipseAlpha = MeltIgnitionEase.pulse(u, in: 0.015, full: 0.16, down: 0.56, out: 0.665)

        // Moon glides smoothly from upper-left into exact dead-center totality around u = 0.36
        let alignP = MeltIgnitionEase.smootherstep(MeltIgnitionEase.clamp(u / 0.38))
        let diamondPeak = MeltIgnitionEase.pulse(u, in: 0.28, full: 0.40, down: 0.48, out: 0.61)

        ZStack {
            Canvas(rendersAsynchronously: true) { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let cx = w * 0.5
                let cy = h * 0.5
                let radius = min(w, h) * 0.195

                // Moving obsidian moon center converging onto exact solar center (cx, cy)
                let moonOffset = (1.0 - alignP) * radius * 0.52
                let moonCenter = CGPoint(x: cx - moonOffset * 0.88, y: cy + moonOffset * 0.48)

                // 1. Quiet luxury champagne-gold & platinum solar corona + subtle coronal plumes
                if eclipseAlpha > 0.004 {
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter

                        let haloR = radius * (2.45 + 0.25 * diamondPeak)
                        layer.fill(
                            Path(ellipseIn: CGRect(x: cx - haloR, y: cy - haloR, width: haloR * 2, height: haloR * 2)),
                            with: .radialGradient(
                                Gradient(stops: [
                                    .init(color: champagneGold.opacity(0.45 * eclipseAlpha * lightBoost), location: 0.0),
                                    .init(color: champagneGold.opacity(0.34 * eclipseAlpha * lightBoost), location: 0.42),
                                    .init(color: accent.opacity(0.22 * eclipseAlpha * lightBoost), location: 0.56),
                                    .init(color: secondary.opacity(0.08 * eclipseAlpha * lightBoost), location: 0.78),
                                    .init(color: .clear, location: 1.0)
                                ]),
                                center: CGPoint(x: cx, y: cy),
                                startRadius: 2,
                                endRadius: haloR
                            )
                        )

                        // Delicate equatorial coronal wing plumes (authentic total solar eclipse silhouette)
                        for side in [-1.0, 1.0] {
                            let plumeW = radius * 1.55
                            let plumeH = radius * 0.56
                            let px = cx + side * radius * 1.12
                            let py = cy - side * radius * 0.20
                            let pRect = CGRect(x: px - plumeW * 0.5, y: py - plumeH * 0.5, width: plumeW, height: plumeH)
                            layer.fill(
                                Path(ellipseIn: pRect),
                                with: .radialGradient(
                                    Gradient(colors: [
                                        champagneGold.opacity(0.18 * alignP * eclipseAlpha * lightBoost),
                                        accent.opacity(0.08 * alignP * eclipseAlpha * lightBoost),
                                        .clear
                                    ]),
                                    center: CGPoint(x: px, y: py),
                                    startRadius: 2,
                                    endRadius: plumeW * 0.55
                                )
                            )
                        }

                        // Glowing solar photosphere rim
                        layer.stroke(
                            Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)),
                            with: .color(champagneGold.opacity(0.86 * eclipseAlpha * lightBoost)),
                            lineWidth: 1.5
                        )
                    }

                    // 2. Velvety pure-black eclipsing Moon gliding into totality
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: moonCenter.x - radius * 0.992,
                            y: moonCenter.y - radius * 0.992,
                            width: radius * 1.984,
                            height: radius * 1.984
                        )),
                        with: .color(Color(red: 0.004, green: 0.005, blue: 0.009).opacity(eclipseAlpha))
                    )
                }

                // 3. Baily's Diamond Ring Flare at upper-right 2 o'clock limb + subtle optical lens ghosts
                if diamondPeak > 0.005 {
                    let limbAngle = -Double.pi * 0.22 + sin(t * 0.25) * 0.03
                    let dx = cx + cos(limbAngle) * radius
                    let dy = cy + sin(limbAngle) * radius

                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter
                        drawDiamondCrossGlint(
                            in: &layer,
                            at: CGPoint(x: dx, y: dy),
                            primaryLen: w * 0.30 * diamondPeak,
                            secondaryLen: radius * 0.70 * diamondPeak,
                            tint: champagneGold,
                            alpha: diamondPeak * lightBoost,
                            tiltRadians: -0.08
                        )

                        // Cinema anamorphic circular lens-reflection ghosts along opposite optical axis
                        for (distFrac, ghostR, ghostAlpha) in [(-0.45, 22.0, 0.14), (-0.82, 38.0, 0.09), (-1.18, 14.0, 0.16)] {
                            let gx = cx + (dx - cx) * distFrac
                            let gy = cy + (dy - cy) * distFrac
                            let rect = CGRect(x: gx - ghostR, y: gy - ghostR, width: ghostR * 2, height: ghostR * 2)
                            layer.stroke(
                                Path(ellipseIn: rect),
                                with: .color(champagneGold.opacity(ghostAlpha * diamondPeak * lightBoost)),
                                lineWidth: 1.0
                            )
                        }
                    }
                }
            }

            VStack {
                Spacer()
                if eclipseAlpha > 0.03 {
                    Text("TOTALITY  ·  OBSIDIAN ECLIPSE")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .tracking(6.0)
                        .foregroundStyle(champagneGold.opacity(0.32 * eclipseAlpha))
                        .padding(.bottom, 34)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Tailored CLAibum Logo Finale (Unique Lock-in Signature Per Style, Always Official CLAibum Logo)

struct CLAibumLogoFinale: View {
    let logo: NSImage?
    let style: MeltIgnitionStyle
    let timing: IgnitionSceneTiming
    let accent: Color
    let secondary: Color
    let size: CGSize

    var body: some View {
        let lockP = timing.lockRingProgress
        let cueP = timing.arrivalCueProgress
        let ringScale = 1.54 - 0.54 * easeOutExpo(lockP)
        let ringAlpha = sin(lockP * .pi) * 0.62

        ZStack {
            // 1. Style-Specific Minimalist Arrival Choreography — EXACT dead center (w*0.5, h*0.5)
            // Completes and fades to 0 strictly BEFORE the CLAibum emblem emerges at the exact same center.
            Canvas(rendersAsynchronously: true) { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let cx = w * 0.5
                let cy = h * 0.5

                context.drawLayer { layer in
                    layer.blendMode = .plusLighter

                    switch style {
                    case .grandOdyssey:
                        // Exclusive 「寒芒切幕」 horizontal cold-silver slit + 4-way caliper ticks
                        if cueP > 0.002 && cueP < 0.995 {
                            drawColdBladeSlash(
                                in: &layer,
                                from: CGPoint(x: cx - w * 0.34, y: cy),
                                to: CGPoint(x: cx + w * 0.34, y: cy),
                                progress: cueP,
                                accent: accent,
                                intensity: 0.95,
                                sparkDensity: timing.particles * 0.65,
                                seedOffset: 901
                            )
                        }
                        if ringAlpha > 0.008 {
                            let r1 = 80.0 * ringScale
                            layer.stroke(
                                Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)),
                                with: .color(coldSilver.opacity(0.58 * ringAlpha)),
                                lineWidth: 0.85
                            )
                            let r2 = 94.0 * (1.68 - 0.68 * easeOutExpo(lockP))
                            for k in 0..<4 {
                                let a = Double(k) * (.pi * 0.5)
                                var tick = Path()
                                tick.move(to: CGPoint(x: cx + cos(a) * (r2 - 7), y: cy + sin(a) * (r2 - 7)))
                                tick.addLine(to: CGPoint(x: cx + cos(a) * (r2 + 5), y: cy + sin(a) * (r2 + 5)))
                                layer.stroke(tick, with: .color(Color.white.opacity(0.72 * ringAlpha)), lineWidth: 1.0)
                            }
                        }

                    case .liquidGlass:
                        // 「无限流」 Signature Finale: 4 recursive squircle frames snapping cleanly into the exact 120×120 center!
                        if ringAlpha > 0.006 {
                            for echo in 0..<4 {
                                let delay = Double(echo) * 0.09
                                let ep = MeltIgnitionEase.clamp((lockP - delay) / 0.72)
                                guard ep > 0.002 else { continue }
                                let eScale = 2.65 - 1.65 * easeOutExpo(ep)
                                let side = 120.0 * eScale
                                let eAlpha = sin(ep * .pi) * (0.58 - Double(echo) * 0.11)
                                let rect = CGRect(x: cx - side * 0.5, y: cy - side * 0.5, width: side, height: side)
                                layer.stroke(
                                    Path(roundedRect: rect, cornerRadius: side * 0.242),
                                    with: .color((echo % 2 == 0 ? coldSilver : accent).opacity(eAlpha)),
                                    lineWidth: echo == 0 ? 1.15 : 0.75
                                )
                            }
                        }

                    case .acousticWave:
                        // 「声雕」 Signature Finale: dual harmonic nodal circles settling into exact center
                        if ringAlpha > 0.008 {
                            for k in 0..<2 {
                                let r = (76.0 + Double(k) * 18.0) * (1.42 - 0.42 * easeOutExpo(lockP))
                                layer.stroke(
                                    Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                                    with: .color((k == 0 ? Color.white : accent).opacity(0.54 * ringAlpha)),
                                    lineWidth: k == 0 ? 1.0 : 0.7
                                )
                            }
                        }

                    case .eclipseHalo:
                        // 「黑曜蚀日」 Signature Finale: quiet champagne-gold corona rim tightening into exact center
                        if ringAlpha > 0.008 {
                            let r = 78.0 * ringScale
                            layer.stroke(
                                Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                                with: .color(champagneGold.opacity(0.62 * ringAlpha)),
                                lineWidth: 1.0
                            )
                        }

                    case .orbital:
                        // 「星穹日出」 Signature Finale: quiet sapphire-silver orbital horizon ring centered on emblem
                        if ringAlpha > 0.008 {
                            let r = 82.0 * ringScale
                            layer.stroke(
                                Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                                with: .color(glacialCyan.opacity(0.52 * ringAlpha)),
                                lineWidth: 0.9
                            )
                        }
                    }

                    // Delicate bezel corner glint locked onto the exact corner of the centered 120×120 icon
                    if (style == .grandOdyssey || style == .eclipseHalo) && timing.cornerGlintAlpha > 0.008 {
                        let gx = style == .eclipseHalo ? cx + 50 : cx - 50
                        drawDiamondCrossGlint(
                            in: &layer,
                            at: CGPoint(x: gx, y: cy - 50),
                            primaryLen: 42 * timing.cornerGlintAlpha,
                            secondaryLen: 16 * timing.cornerGlintAlpha,
                            tint: style == .eclipseHalo ? champagneGold : accent,
                            alpha: timing.cornerGlintAlpha
                        )
                    }
                }
            }
            .allowsHitTesting(false)

            // 2. Unified smoky contrast cushion + signature aura — centered at EXACT (w*0.5, h*0.5)
            // Keeps the floating emblem & typography crisp over the translucent live app backdrop for all styles.
            let finaleRimColor = style == .eclipseHalo ? champagneGold : (style == .orbital ? glacialCyan : coldSilver)
            RadialGradient(
                stops: [
                    .init(color: Color(red: 0.03, green: 0.04, blue: 0.09).opacity(0.62 * timing.logoAlpha), location: 0.0),
                    .init(color: Color(red: 0.02, green: 0.03, blue: 0.08).opacity(0.28 * timing.logoAlpha), location: 0.48),
                    .init(color: .clear, location: 0.85)
                ],
                center: .center,
                startRadius: 10,
                endRadius: min(size.width, size.height) * 0.40
            )
            RadialGradient(
                stops: [
                    .init(color: finaleRimColor.opacity(0.32 * timing.logoAlpha), location: 0.0),
                    .init(color: (style == .eclipseHalo ? champagneGold : accent).opacity(0.34 * timing.logoAlpha), location: 0.24),
                    .init(color: secondary.opacity(0.18 * timing.logoAlpha), location: 0.50),
                    .init(color: .clear, location: 0.82)
                ],
                center: .center,
                startRadius: 6,
                endRadius: min(size.width, size.height) * 0.36
            )
            .blendMode(.plusLighter)

            // 3. Official CLAibum Squircle Emblem locked at EXACT DEAD CENTER (w*0.5, h*0.5)
            // Wordmark is placed independently below center so text height NEVER pushes the logo off-center!
            ZStack {
                // Floating outer translucent glass-frame echo hovering over the translucent live UI
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                finaleRimColor.opacity(0.42 * timing.logoAlpha),
                                accent.opacity(0.24 * timing.logoAlpha),
                                Color.white.opacity(0.10 * timing.logoAlpha)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                    .frame(width: 138, height: 138)
                    .scaleEffect(1.0 + (1.0 - timing.logoAlpha) * 0.14)

                if let logo {
                    Image(nsImage: logo)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 120, height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 29, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 29, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent, secondary],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 120, height: 120)
                }

                // 45° refined glass-metal sheen sweeping across the emblem
                RoundedRectangle(cornerRadius: 29, style: .continuous)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: max(0, timing.sweepProgress - 0.14)),
                                .init(color: (style == .eclipseHalo ? champagneGold : coldSilver).opacity(0.46), location: min(1, max(0, timing.sweepProgress))),
                                .init(color: .clear, location: min(1, timing.sweepProgress + 0.14))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 120, height: 120)
                    .blendMode(.plusLighter)

                // Precision milled titanium-glass bezel rim
                RoundedRectangle(cornerRadius: 29, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.58), Color.white.opacity(0.09), accent.opacity(0.34)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                    .frame(width: 120, height: 120)
            }
            .shadow(color: accent.opacity(0.30 * timing.logoAlpha), radius: 26, y: 10)
            .shadow(color: .black.opacity(0.72 * timing.logoAlpha), radius: 22, y: 10)
            .scaleEffect(timing.logoScale)
            .offset(y: timing.logoOffsetY)
            .blur(radius: timing.logoBlur)
            .opacity(timing.logoAlpha)

            // 4. Editorial Wordmark anchored cleanly below the dead-centered emblem
            VStack(spacing: 9) {
                Text("CLAibum")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(timing.wordmarkTracking)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, style == .eclipseHalo ? champagneGold : coldSilver],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: accent.opacity(0.42 * timing.wordmarkAlpha), radius: 16, y: 2)
                    .shadow(color: .black.opacity(0.65 * timing.wordmarkAlpha), radius: 8, y: 2)
                    .opacity(timing.wordmarkAlpha)

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, (style == .eclipseHalo ? champagneGold : coldSilver).opacity(0.48), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 132 * timing.wordmarkAlpha, height: 0.75)
                    .opacity(timing.wordmarkAlpha)

                Text("SPATIAL AUDIO")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(7.2)
                    .foregroundStyle(.white.opacity(0.86))
                    .shadow(color: .black.opacity(0.60 * timing.subtitleAlpha), radius: 6, y: 1)
                    .opacity(timing.subtitleAlpha)
            }
            .offset(y: 118)
        }
    }
}
