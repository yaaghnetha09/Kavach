import Foundation
import CoreGraphics

/// Colours for risk values and the heat layer drawn over the map.
enum HeatMap {
    struct Stop {
        let risk: Double
        let r: Double
        let g: Double
        let b: Double
        let a: Double
    }

    static let stops: [Stop] = [
        Stop(risk: 0.14, r: 0.204, g: 0.827, b: 0.600, a: 0.30),
        Stop(risk: 0.25, r: 0.204, g: 0.827, b: 0.600, a: 0.15),
        Stop(risk: 0.33, r: 0.204, g: 0.827, b: 0.600, a: 0.0),
        Stop(risk: 0.44, r: 0.984, g: 0.749, b: 0.141, a: 0.0),
        Stop(risk: 0.54, r: 0.984, g: 0.749, b: 0.141, a: 0.32),
        Stop(risk: 0.66, r: 0.984, g: 0.573, b: 0.235, a: 0.50),
        Stop(risk: 0.78, r: 0.984, g: 0.380, b: 0.420, a: 0.64),
        Stop(risk: 0.92, r: 0.937, g: 0.267, b: 0.267, a: 0.70)
    ]

    /// Interpolated colour and opacity of the heat layer for a risk value.
    static func rgba(_ risk: Double) -> (r: Double, g: Double, b: Double, a: Double) {
        guard let first = stops.first, let last = stops.last else { return (0, 0, 0, 0) }
        if risk <= first.risk { return (first.r, first.g, first.b, first.a) }
        if risk >= last.risk { return (last.r, last.g, last.b, last.a) }
        for i in 0..<(stops.count - 1) where risk <= stops[i + 1].risk {
            let a = stops[i], b = stops[i + 1]
            let t = (risk - a.risk) / (b.risk - a.risk)
            return (a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
        }
        return (last.r, last.g, last.b, last.a)
    }

    /// One pixel per 25 m, sampled from a lightly blurred copy of the zone grid so zone edges do not show.
    static func image(for model: RiskModel, size: Int = 240) -> CGImage? {
        let n = CityWorld.zoneCount
        var grid = model.zoneRisk
        guard grid.count == n * n else { return nil }
        for _ in 0..<2 {
            var next = grid
            for y in 0..<n {
                for x in 0..<n {
                    var sum = 0.0, weight = 0.0
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let xx = x + dx, yy = y + dy
                            guard xx >= 0, yy >= 0, xx < n, yy < n else { continue }
                            let w = Double((2 - abs(dx)) * (2 - abs(dy)))
                            sum += grid[yy * n + xx] * w
                            weight += w
                        }
                    }
                    next[y * n + x] = sum / weight
                }
            }
            grid = next
        }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            let fy = max(0, min(Double(n - 1), (Double(y) + 0.5) / Double(size) * Double(n) - 0.5))
            let y0 = Int(fy), y1 = min(n - 1, y0 + 1)
            let ty = fy - Double(y0)
            for x in 0..<size {
                let fx = max(0, min(Double(n - 1), (Double(x) + 0.5) / Double(size) * Double(n) - 0.5))
                let x0 = Int(fx), x1 = min(n - 1, x0 + 1)
                let tx = fx - Double(x0)
                let top = grid[y0 * n + x0] * (1 - tx) + grid[y0 * n + x1] * tx
                let bottom = grid[y1 * n + x0] * (1 - tx) + grid[y1 * n + x1] * tx
                let c = rgba(top * (1 - ty) + bottom * ty)
                let i = (y * size + x) * 4
                bytes[i] = UInt8(max(0, min(255, c.r * c.a * 255)))
                bytes[i + 1] = UInt8(max(0, min(255, c.g * c.a * 255)))
                bytes[i + 2] = UInt8(max(0, min(255, c.b * c.a * 255)))
                bytes[i + 3] = UInt8(max(0, min(255, c.a * 255)))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
