import Foundation
import CoreGraphics

// MARK: - MELT FIELD 2.0 — living particles (GENERATION II, ch.45/46)
//
// Real floating dust: every particle owns a position and velocity, drifts on a
// continuous curl-noise flow, and is gently pushed aside by the pointer then
// springs back home. Nothing is a pure function of time any more, so motion
// never snaps and the pointer interaction has memory ("避开，又轻轻合上").

/// Window-local pointer, written by the environment hover and read by the sims.
enum MeltPointerStore {
    /// Main-thread only: written by the environment hover, read by particle sims.
    nonisolated(unsafe) static var point: CGPoint?
}

// MARK: pure field math (regression-provable)

private func meltHash(_ ix: Int, _ iy: Int) -> Double {
    var h = UInt64(bitPattern: Int64(ix &* 374761393 &+ iy &* 668265263))
    h = (h ^ (h >> 13)) &* 1274126177
    return Double((h ^ (h >> 16)) & 0xFFFF) / 65535.0
}

/// Smooth value noise in 0...1, continuous across cell borders.
func meltValueNoise(_ x: Double, _ y: Double) -> Double {
    let ix = Int(floor(x)), iy = Int(floor(y))
    let fx = x - floor(x), fy = y - floor(y)
    let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
    let a = meltHash(ix, iy), b = meltHash(ix + 1, iy)
    let c = meltHash(ix, iy + 1), d = meltHash(ix + 1, iy + 1)
    return (a + (b - a) * sx) + ((c + (d - c) * sx) - (a + (b - a) * sx)) * sy
}

/// TSA-VECTOR001 — curl of a drifting scalar noise: divergence-free swirls,
/// temporally coherent (same seed every frame, time enters as a slow offset).
func meltFlowField(x: Double, y: Double, t: Double) -> (Double, Double) {
    let e = 0.35
    let nx = x * 0.9 + t * 0.05
    let ny = y * 0.9 - t * 0.037
    let dNdy = (meltValueNoise(nx, ny + e) - meltValueNoise(nx, ny - e)) / (2 * e)
    let dNdx = (meltValueNoise(nx + e, ny) - meltValueNoise(nx - e, ny)) / (2 * e)
    return (dNdy, -dNdx)
}

/// TSA-F004 — gentle pointer repulsion: smooth quadratic falloff, exactly zero
/// at and beyond `reach`, so particles part softly and never explode.
func meltPointerPush(dx: Double, dy: Double, reach: Double) -> (Double, Double) {
    let d = (dx * dx + dy * dy).squareRoot()
    guard d > 0.0001, d < reach else { return (0, 0) }
    let k = (1 - d / reach)
    let s = k * k / d
    return (dx * s, dy * s)
}

// MARK: simulation

/// Fixed-pool spring simulation. Offsets are relative to each particle's home;
/// the flow field moves the home target, the pointer adds a soft force, and a
/// damped spring always brings the particle back — no per-frame allocation.
final class MeltParticleSim {
    let ux: [Double]
    let uy: [Double]
    private(set) var ox: [Double]
    private(set) var oy: [Double]
    private var vx: [Double]
    private var vy: [Double]

    init(unitHomes: [(Double, Double)]) {
        ux = unitHomes.map { $0.0 }
        uy = unitHomes.map { $0.1 }
        ox = .init(repeating: 0, count: ux.count)
        oy = .init(repeating: 0, count: ux.count)
        vx = .init(repeating: 0, count: ux.count)
        vy = .init(repeating: 0, count: ux.count)
    }

    var count: Int { ux.count }

    /// Track-change burst: kick velocities outward so the cloud scatters and
    /// then coalesces back through the spring instead of teleporting.
    func radialImpulse(strength: Double) {
        for i in 0..<count {
            let dx = ux[i] - 0.5, dy = uy[i] - 0.5
            let d = max(0.05, (dx * dx + dy * dy).squareRoot())
            vx[i] += dx / d * strength
            vy[i] += dy / d * strength
        }
    }

    func step(dt: Double, t: Double, sizeX: Double, sizeY: Double,
              originX: Double, originY: Double,
              pointer: CGPoint?, reach: Double, push: Double,
              driftAmp: Double, stiffness: Double, damping: Double) {
        let h = min(0.033, max(0.001, dt))
        for i in 0..<count {
            let hx = originX + ux[i] * sizeX
            let hy = originY + uy[i] * sizeY
            let flow = meltFlowField(x: ux[i] * 3.1, y: uy[i] * 3.1, t: t)
            let tx = flow.0 * driftAmp
            let ty = flow.1 * driftAmp
            var ax = stiffness * (tx - ox[i]) - damping * vx[i]
            var ay = stiffness * (ty - oy[i]) - damping * vy[i]
            if let p = pointer {
                let f = meltPointerPush(dx: hx + ox[i] - p.x, dy: hy + oy[i] - p.y, reach: reach)
                ax += f.0 * push
                ay += f.1 * push
            }
            vx[i] += ax * h
            vy[i] += ay * h
            ox[i] += vx[i] * h
            oy[i] += vy[i] * h
        }
    }

    func offset(_ i: Int) -> (Double, Double) { (ox[i], oy[i]) }
}