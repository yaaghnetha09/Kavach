import Foundation
import CoreGraphics

/// Small deterministic random generator so the demo city is identical on every launch.
nonisolated struct SeededRNG {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform value in 0..<1.
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
}

/// Planar geometry helpers. World coordinates are metres, x to the east and y to the south.
nonisolated enum Geo {
    static func dist(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = Double(a.x - b.x), dy = Double(a.y - b.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    static func distToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let vx = Double(b.x - a.x), vy = Double(b.y - a.y)
        let wx = Double(p.x - a.x), wy = Double(p.y - a.y)
        let len2 = vx * vx + vy * vy
        guard len2 > 0 else { return dist(p, a) }
        let t = max(0, min(1, (wx * vx + wy * vy) / len2))
        return dist(p, CGPoint(x: Double(a.x) + vx * t, y: Double(a.y) + vy * t))
    }

    /// Shortest distance from a point to a polyline (the cross track distance used by the off route monitor).
    static func distToPolyline(_ p: CGPoint, _ pts: [CGPoint]) -> Double {
        guard pts.count > 1 else { return pts.first.map { dist(p, $0) } ?? .infinity }
        var best = Double.infinity
        for i in 0..<(pts.count - 1) {
            best = min(best, distToSegment(p, pts[i], pts[i + 1]))
        }
        return best
    }

    static func length(_ pts: [CGPoint]) -> Double {
        guard pts.count > 1 else { return 0 }
        var total = 0.0
        for i in 0..<(pts.count - 1) { total += dist(pts[i], pts[i + 1]) }
        return total
    }

    /// Point and heading (radians) at distance `s` along a polyline.
    static func point(on pts: [CGPoint], at s: Double) -> (point: CGPoint, heading: Double) {
        guard let first = pts.first else { return (.zero, 0) }
        guard pts.count > 1 else { return (first, 0) }
        var remaining = max(0, s)
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            let d = dist(a, b)
            if remaining <= d || i == pts.count - 2 {
                let t = d > 0 ? min(1, remaining / d) : 0
                return (lerp(a, b, t), atan2(Double(b.y - a.y), Double(b.x - a.x)))
            }
            remaining -= d
        }
        return (pts[pts.count - 1], 0)
    }

    /// Waypoints at a fixed spacing along a polyline, always including both ends.
    static func resample(_ pts: [CGPoint], every step: Double) -> [CGPoint] {
        let total = length(pts)
        guard total > 0, step > 0 else { return pts }
        var out: [CGPoint] = []
        var s = 0.0
        while s < total {
            out.append(point(on: pts, at: s).point)
            s += step
        }
        out.append(pts[pts.count - 1])
        return out
    }

    static func bounds(_ pts: [CGPoint]) -> CGRect {
        guard let f = pts.first else { return .zero }
        var minX = f.x, maxX = f.x, minY = f.y, maxY = f.y
        for p in pts {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Binary min heap of (cost, node) pairs for Dijkstra.
nonisolated struct MinHeap {
    private var items: [(cost: Double, node: Int)] = []

    var isEmpty: Bool { items.isEmpty }

    mutating func push(_ cost: Double, _ node: Int) {
        items.append((cost: cost, node: node))
        var child = items.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            if items[parent].cost <= items[child].cost { break }
            items.swapAt(parent, child)
            child = parent
        }
    }

    mutating func pop() -> (cost: Double, node: Int)? {
        guard let first = items.first else { return nil }
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var parent = 0
            while true {
                let left = parent * 2 + 1, right = left + 1
                var smallest = parent
                if left < items.count, items[left].cost < items[smallest].cost { smallest = left }
                if right < items.count, items[right].cost < items[smallest].cost { smallest = right }
                if smallest == parent { break }
                items.swapAt(parent, smallest)
                parent = smallest
            }
        }
        return first
    }
}
