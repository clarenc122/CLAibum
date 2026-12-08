import Foundation

enum MotionMath {
    static func clamp(_ point: CGPoint, width: Double, height: Double) -> CGPoint {
        CGPoint(x: max(0, min(width, point.x)), y: max(0, min(height, point.y)))
    }
    static func particle(index: Int, age: Double) -> (x: Double, y: Double, opacity: Double) {
        let t = max(0, min(1, age / 1.2))
        let angle = Double(index) * 2.3999632297
        let spread = 4 + (1 - pow(1-t, 3)) * (19 + Double(index % 7) * 4)
        return (cos(angle)*spread, sin(angle)*spread*0.72 + t*t*8, age < 0 || age >= 1.2 ? 0 : pow(1-t, 1.3))
    }
}
