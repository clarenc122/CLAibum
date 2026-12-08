import Foundation

// MARK: - CRYSTAL 5.0 optics mathematics (GENERATION II, ch.36)
//
// Pure, UI-free helpers shared by the real material pipeline and the Light Lab
// preview, so both draw from the same optics and the regression harness can
// prove the curves without AppKit/SwiftUI.

/// TSA-C011 — variable optical thickness weight from a distance field.
/// Centre stays clear; edges and corners carry more glass. Approximation only.
func crystalThicknessProfile(distanceToEdge: Double, edgeWidth: Double) -> Double {
    let x = min(1, max(0, distanceToEdge / max(edgeWidth, 0.001)))
    return pow(1 - x, 2.2)
}

/// TSA-C018 — subpixel coverage from a signed distance field.
/// `pixelWidth` stands in for fwidth() so edges stay clean at any scale.
func crystalBevelCoverage(distanceField: Double, pixelWidth: Double) -> Double {
    let aa = max(pixelWidth, 0.0001)
    let t = min(1, max(0, (distanceField + aa) / (2 * aa)))
    return t * t * (3 - 2 * t) // smoothstep(-aa, aa, d)
}

/// TSA-C014 — Schlick Fresnel term weighting the rim reflection.
func crystalFresnel(cosTheta: Double, f0: Double) -> Double {
    let x = 1 - min(1, max(0, cosTheta))
    let x2 = x * x
    return f0 + (1 - f0) * x2 * x2 * x
}

/// TSA-C012 — curvature-aware rim concentration.
/// `u, v` are normalized surface coordinates; corners (both u and v near an
/// edge) reflect more than the middle of a straight edge.
func crystalCurvatureBoost(u: Double, v: Double, cornerFraction: Double) -> Double {
    let c = max(0.02, cornerFraction)
    let du = min(u, 1 - u)
    let dv = min(v, 1 - v)
    let pu = 1 - min(1, du / c)
    let pv = 1 - min(1, dv / c)
    return 1 + 0.65 * pu * pv
}

/// Linear blend of two sRGB triplets, used to let the shared environment tint
/// the silver rim without dyeing the whole control (TSA-A017 / TSA-C014).
func crystalMix(_ a: (Double, Double, Double),
                _ b: (Double, Double, Double),
                t: Double) -> (Double, Double, Double) {
    let k = min(1, max(0, t))
    return (a.0 + (b.0 - a.0) * k,
            a.1 + (b.1 - a.1) * k,
            a.2 + (b.2 - a.2) * k)
}

/// Rim alpha for one perimeter sample: curvature concentrates it, Fresnel
/// lifts it at grazing angles, and the user's edge slider scales the whole.
func crystalRimAlpha(edgeReflection: Double, curvature: Double, fresnel: Double) -> Double {
    let e = min(1.5, max(0, edgeReflection))
    // TSA-074: hard cap so the rim never becomes a white outline or blows out.
    return min(0.60, e * (0.10 + 0.16 * curvature) * (0.75 + 0.5 * fresnel))
}