import Foundation
import CoreGraphics

nonisolated enum RiskTier: Int, CaseIterable {
    case highSafety = 0, moderate, elevated, highRisk

    var title: String {
        switch self {
        case .highSafety: return "High Safety"
        case .moderate: return "Moderate"
        case .elevated: return "Elevated Caution"
        case .highRisk: return "High Risk"
        }
    }
}

nonisolated enum PinType: String, CaseIterable, Identifiable {
    case poorLighting, deserted, safeSpot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .poorLighting: return "Poor lighting"
        case .deserted: return "Deserted stretch"
        case .safeSpot: return "Verified safe spot"
        }
    }

    var symbol: String {
        switch self {
        case .poorLighting: return "lightbulb.slash.fill"
        case .deserted: return "figure.walk"
        case .safeSpot: return "checkmark.shield.fill"
        }
    }
}

nonisolated enum PinStatus {
    /// Older report that the stored zone features already reflect.
    case baseline
    /// Stored, waiting for the next model refresh.
    case pending
    /// Folded into the zone features by a refresh.
    case applied
}

nonisolated struct SafetyPin: Identifiable {
    let id: Int
    var type: PinType
    var position: CGPoint
    var severity: Int
    var status: PinStatus
    var isMine: Bool
    var note: String
    var hoursAgo: Double
}

/// K-Means spatial risk model over the 2,500 micro zones (Algorithm 3.1, steps 8 to 11).
nonisolated struct RiskModel {
    static let k = 4
    static let spatialWeight = 0.06
    /// Reach of one community report in metres (Gaussian fall off).
    static let reportRadius = 220.0
    /// Weighted reports near a zone that give the full feature adjustment.
    static let reportsForFullEffect = 1.8

    let incident: [Double]
    let lighting: [Double]
    let isolation: [Double]
    let centroids: [[Double]]
    let hazards: [Double]
    let tierOfCluster: [RiskTier]
    let zoneCluster: [Int]
    let zoneRisk: [Double]
    let wcss: Double
    let iterations: Int
    let fitMillis: Double

    /// `previous` lets a refresh start from the centroids already in use, as the nightly job does.
    init(world: CityWorld, pins: [SafetyPin], previous: [[Double]]? = nil) {
        let started = Date()
        let zones = CityWorld.zoneCount * CityWorld.zoneCount
        var c = world.baseIncident, l = world.baseLighting, d = world.baseIsolation

        // 1. Fold applied community reports into the zone features. Reports that agree reinforce each other.
        let applied = pins.filter { $0.status == .applied }
        if !applied.isEmpty {
            let reach = Self.reportRadius * 2.6
            for z in 0..<zones {
                let centre = CityWorld.zoneCenter(z)
                var weight: [PinType: Double] = [:]
                for pin in applied {
                    let dist = Geo.dist(pin.position, centre)
                    guard dist < reach else { continue }
                    let fall = exp(-(dist / Self.reportRadius) * (dist / Self.reportRadius))
                    weight[pin.type, default: 0] += fall * (0.5 + 0.1 * Double(max(1, min(5, pin.severity))))
                }
                for (type, sum) in weight {
                    let w = min(1, sum / Self.reportsForFullEffect)
                    switch type {
                    case .poorLighting:
                        l[z] = min(0.98, l[z] + 0.62 * w)
                        d[z] = min(0.98, d[z] + 0.48 * w)
                        c[z] = min(0.98, c[z] + 0.40 * w)
                    case .deserted:
                        d[z] = min(0.98, d[z] + 0.60 * w)
                        l[z] = min(0.98, l[z] + 0.30 * w)
                        c[z] = min(0.98, c[z] + 0.40 * w)
                    case .safeSpot:
                        l[z] = max(0.02, l[z] - 0.24 * w)
                        d[z] = max(0.02, d[z] - 0.28 * w)
                        c[z] = max(0.02, c[z] - 0.12 * w)
                    }
                }
            }
        }

        // 2. Feature vectors [x, y, incident density, lighting deficit, isolation index], stored flat.
        let dims = 5
        var features = [Double](repeating: 0, count: zones * dims)
        for z in 0..<zones {
            let p = CityWorld.zoneCenter(z)
            features[z * dims] = Self.spatialWeight * Double(p.x) / CityWorld.size
            features[z * dims + 1] = Self.spatialWeight * Double(p.y) / CityWorld.size
            features[z * dims + 2] = c[z]
            features[z * dims + 3] = l[z]
            features[z * dims + 4] = d[z]
        }

        // 3. K-Means with a fixed seed (k-means++ start, then Lloyd iterations).
        var rng = SeededRNG(seed: 7)
        var cents = [Double](repeating: 0, count: Self.k * dims)
        var assign = [Int](repeating: -1, count: zones)
        var rounds = 0
        var inertia = 0.0
        features.withUnsafeBufferPointer { f in
            func sq(_ z: Int, _ cent: UnsafeMutablePointer<Double>, _ index: Int) -> Double {
                var total = 0.0
                for j in 0..<dims {
                    let diff = f[z * dims + j] - cent[index * dims + j]
                    total += diff * diff
                }
                return total
            }
            cents.withUnsafeMutableBufferPointer { cb in
                guard let cp = cb.baseAddress else { return }
                let firstZone = Int(rng.unit() * Double(zones))
                for j in 0..<dims { cp[j] = f[firstZone * dims + j] }
                var nearest = [Double](repeating: .infinity, count: zones)
                var seeded = 1
                if let previous, previous.count == Self.k, previous.allSatisfy({ $0.count == dims }) {
                    for index in 0..<Self.k {
                        for j in 0..<dims { cp[index * dims + j] = previous[index][j] }
                    }
                    seeded = Self.k
                }
                for chosenCount in seeded..<Self.k {
                    var total = 0.0
                    for z in 0..<zones {
                        nearest[z] = min(nearest[z], sq(z, cp, chosenCount - 1))
                        total += nearest[z]
                    }
                    var pick = rng.unit() * total
                    var chosen = zones - 1
                    for z in 0..<zones {
                        pick -= nearest[z]
                        if pick <= 0 { chosen = z; break }
                    }
                    for j in 0..<dims { cp[chosenCount * dims + j] = f[chosen * dims + j] }
                }
                var sums = [Double](repeating: 0, count: Self.k * dims)
                var counts = [Int](repeating: 0, count: Self.k)
                while rounds < 100 {
                    rounds += 1
                    var changed = false
                    for z in 0..<zones {
                        var best = 0
                        var bestD = Double.infinity
                        for index in 0..<Self.k {
                            let dd = sq(z, cp, index)
                            if dd < bestD { bestD = dd; best = index }
                        }
                        if assign[z] != best { assign[z] = best; changed = true }
                    }
                    if !changed { break }
                    for i in 0..<sums.count { sums[i] = 0 }
                    for i in 0..<counts.count { counts[i] = 0 }
                    for z in 0..<zones {
                        let cluster = assign[z]
                        counts[cluster] += 1
                        for j in 0..<dims { sums[cluster * dims + j] += f[z * dims + j] }
                    }
                    for index in 0..<Self.k where counts[index] > 0 {
                        for j in 0..<dims { cp[index * dims + j] = sums[index * dims + j] / Double(counts[index]) }
                    }
                }
                for z in 0..<zones { inertia += sq(z, cp, assign[z]) }
            }
        }

        // 4. Hazard weight of each cluster and its tier (ranked from safest to riskiest).
        var hazardSum = [Double](repeating: 0, count: Self.k)
        var counts = [Int](repeating: 0, count: Self.k)
        for z in 0..<zones {
            hazardSum[assign[z]] += Self.hazard(c[z], l[z], d[z])
            counts[assign[z]] += 1
        }
        let hz = (0..<Self.k).map { counts[$0] > 0 ? hazardSum[$0] / Double(counts[$0]) : 0 }
        let order = (0..<Self.k).sorted { hz[$0] < hz[$1] }
        var tiers = [RiskTier](repeating: .moderate, count: Self.k)
        for (rank, cluster) in order.enumerated() {
            tiers[cluster] = RiskTier(rawValue: rank) ?? .moderate
        }

        // 5. Continuous risk per zone: inverse distance weighting between the cluster hazards.
        var risk = [Double](repeating: 0, count: zones)
        for z in 0..<zones {
            var num = 0.0, den = 0.0
            for index in 0..<Self.k {
                var d2 = 0.0
                for j in 0..<dims {
                    let diff = features[z * dims + j] - cents[index * dims + j]
                    d2 += diff * diff
                }
                let dist = d2.squareRoot()
                let w = 1 / (dist * dist * dist + 1e-6)
                num += w * hz[index]
                den += w
            }
            risk[z] = num / den
        }

        incident = c
        lighting = l
        isolation = d
        centroids = (0..<Self.k).map { index in Array(cents[(index * dims)..<((index + 1) * dims)]) }
        hazards = hz
        tierOfCluster = tiers
        zoneCluster = assign
        zoneRisk = risk
        wcss = inertia
        iterations = rounds
        fitMillis = Date().timeIntervalSince(started) * 1000
    }

    static func hazard(_ incident: Double, _ lighting: Double, _ isolation: Double) -> Double {
        0.4 * incident + 0.3 * lighting + 0.3 * isolation
    }

    /// Risk score in 0...1 at a world point, interpolated between neighbouring zone centres.
    func risk(at p: CGPoint) -> Double {
        let n = CityWorld.zoneCount
        let fx = max(0, min(Double(n - 1), Double(p.x) / CityWorld.zoneSize - 0.5))
        let fy = max(0, min(Double(n - 1), Double(p.y) / CityWorld.zoneSize - 0.5))
        let x0 = Int(fx), y0 = Int(fy)
        let x1 = min(n - 1, x0 + 1), y1 = min(n - 1, y0 + 1)
        let tx = fx - Double(x0), ty = fy - Double(y0)
        let top = zoneRisk[y0 * n + x0] * (1 - tx) + zoneRisk[y0 * n + x1] * tx
        let bottom = zoneRisk[y1 * n + x0] * (1 - tx) + zoneRisk[y1 * n + x1] * tx
        return top * (1 - ty) + bottom * ty
    }

    /// Mean risk over waypoints sampled every 50 m along a polyline.
    func meanRisk(along points: [CGPoint]) -> Double {
        let samples = Geo.resample(points, every: 50)
        guard !samples.isEmpty else { return 0 }
        return samples.reduce(0) { $0 + risk(at: $1) } / Double(samples.count)
    }

    func tier(ofZone z: Int) -> RiskTier { tierOfCluster[zoneCluster[z]] }

    func tier(at p: CGPoint) -> RiskTier { tier(ofZone: CityWorld.zoneIndex(at: p)) }

    func zoneCount(in tier: RiskTier) -> Int {
        zoneCluster.reduce(0) { $0 + (tierOfCluster[$1] == tier ? 1 : 0) }
    }
}
