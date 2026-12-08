import Foundation

// MARK: - AURA 4.0 field mathematics (GENERATION II, ch.35)
//
// Pure, UI-free functions so the regression harness can compile and prove them
// without AppKit/SwiftUI. The renderer consumes these; nothing here draws.

/// TSA-A010 — directional (elliptical) diffusion instead of circular blobs.
/// `dx, dy` are offsets from the light centre in the same units as `rx, ry`.
/// `angle` rotates the ellipse so each light can lean along its own axis.
func auraEllipticalFalloff(dx: Double, dy: Double,
                           rx: Double, ry: Double,
                           angle: Double = 0) -> Double {
    let safeX = max(rx, 0.0001)
    let safeY = max(ry, 0.0001)
    let c = cos(angle), s = sin(angle)
    let ux = (dx * c + dy * s) / safeX
    let uy = (-dx * s + dy * c) / safeY
    return exp(-(ux * ux + uy * uy) * 2.0)
}

/// Rec.709 relative luminance of a linear-ish sRGB triplet in 0...1.
func auraLuminance(r: Double, g: Double, b: Double) -> Double {
    let clamp: (Double) -> Double = { min(1, max(0, $0)) }
    return 0.2126 * clamp(r) + 0.7152 * clamp(g) + 0.0722 * clamp(b)
}

/// TSA-A014 — ambient exposure compensation.
/// Very bright artwork must not blow the room out; very dark artwork must not
/// be forced into a bright halo. Mid-range art passes through untouched.
func auraExposureCompensation(luminance: Double) -> Double {
    let l = min(1, max(0, luminance))
    if l > 0.62 { return max(0.55, 1.0 - (l - 0.62) * 1.1) }
    if l < 0.18 { return max(0.35, 0.45 + l * 3.0) }
    return 1.0
}

/// TSA-A012 — one critically damped spring channel.
/// Closed-form solution of x'' + 2ω x' + ω² x = 0 about the target, so a
/// retarget mid-flight keeps the current velocity instead of restarting.
struct AuraSpring: Equatable {
    var value: Double
    var velocity: Double = 0

    mutating func step(target: Double, dt: Double, omega: Double) {
        guard dt > 0, omega > 0 else { return }
        let x = value - target
        let b = velocity + omega * x
        let e = exp(-omega * dt)
        value = target + (x + b * dt) * e
        velocity = (b - omega * (x + b * dt)) * e
    }

    func settled(target: Double, epsilon: Double = 0.0015) -> Bool {
        abs(value - target) < epsilon && abs(velocity) < epsilon * 8
    }
}

/// TSA-A012 — environmental light memory: three colour channels, each a spring.
/// The displayed environment always continues from what is on screen now.
struct AuraEnvironmentMemory: Equatable {
    var r = AuraSpring(value: 0)
    var g = AuraSpring(value: 0)
    var b = AuraSpring(value: 0)

    init(r: Double = 0, g: Double = 0, b: Double = 0) {
        self.r = AuraSpring(value: r)
        self.g = AuraSpring(value: g)
        self.b = AuraSpring(value: b)
    }

    var triplet: (Double, Double, Double) { (r.value, g.value, b.value) }

    mutating func step(target: (Double, Double, Double), dt: Double, omega: Double) {
        r.step(target: target.0, dt: dt, omega: omega)
        g.step(target: target.1, dt: dt, omega: omega)
        b.step(target: target.2, dt: dt, omega: omega)
    }

    func settled(target: (Double, Double, Double), epsilon: Double = 0.0015) -> Bool {
        r.settled(target: target.0, epsilon: epsilon)
            && g.settled(target: target.1, epsilon: epsilon)
            && b.settled(target: target.2, epsilon: epsilon)
    }
}