import Foundation
import CoreGraphics

/// One candidate route with everything the app shows about it.
nonisolated struct RouteOption: Identifiable {
    let id: Int
    let nodes: [Int]
    let points: [CGPoint]
    /// Waypoints sampled every 50 m along the route (Algorithm 3.1, step 5).
    let waypoints: [CGPoint]
    let waypointRisk: [Double]
    let distance: Double
    let time: Double
    let meanRisk: Double
    let peakRisk: Double
    /// Share of waypoints in each of the four safety tiers.
    let tierShare: [Double]
    /// Metres travelled through zones above the risk threshold.
    let exposure: Double
    let streetNames: [String]
    var score: Double

    var minutes: Double { time / 60 }
    var kilometres: Double { distance / 1000 }
}

nonisolated struct RoutePlan {
    let origin: Int
    let destination: Int
    var options: [RouteOption]
    var fastest: Int
    var safest: Int
    var alpha: Double
    let tMax: Double
    let scoringMillis: Double

    var fastestRoute: RouteOption { options[fastest] }
    var safestRoute: RouteOption { options[safest] }
    var waypointCount: Int { options.reduce(0) { $0 + $1.waypoints.count } }

    /// Relative drop in mean risk when taking the safest route instead of the fastest one.
    var riskReduction: Double {
        let f = fastestRoute.meanRisk
        return f > 0 ? max(0, (f - safestRoute.meanRisk) / f) : 0
    }

    var overheadMinutes: Double { max(0, (safestRoute.time - fastestRoute.time) / 60) }
}

/// Candidate generation and multi objective ranking: J(p) = a * T(p)/Tmax + (1 - a) * mean risk(p).
nonisolated struct Router {
    static let waypointSpacing = 50.0
    static let riskThreshold = 0.60
    static let defaultAlpha = 0.35
    /// Fixed part of every trip: reaching the pickup point and boarding.
    static let boardingSeconds = 180.0
    static let lambdas: [Double] = [0, 0.5, 1.2, 2.5, 5, 10, 20]

    let world: CityWorld
    let edgeRisk: [Double]
    let edgeTime: [Double]

    init(world: CityWorld, model: RiskModel) {
        self.world = world
        var risks = [Double](repeating: 0, count: world.edges.count)
        var times = [Double](repeating: 0, count: world.edges.count)
        for e in world.edges {
            let a = world.nodes[e.a], b = world.nodes[e.b]
            var sum = 0.0
            for t in [0.1, 0.3, 0.5, 0.7, 0.9] { sum += model.risk(at: Geo.lerp(a, b, t)) }
            risks[e.id] = sum / 5
            times[e.id] = e.length / Self.speed(e.kind)
        }
        edgeRisk = risks
        edgeTime = times
    }

    /// Night time cruising speed in metres per second. Empty lanes are quick, which is why they tempt.
    static func speed(_ kind: StreetKind) -> Double {
        switch kind {
        case .arterial: return 6.8
        case .local: return 7.0
        case .lane: return 9.0
        }
    }

    /// Dijkstra over the street graph. `lambda` is how strongly risk is penalised (0 gives the fastest path).
    func path(from start: Int, to goal: Int, lambda: Double) -> [Int]? {
        let count = world.nodes.count
        guard start >= 0, goal >= 0, start < count, goal < count else { return nil }
        if start == goal { return [start] }
        var cost = [Double](repeating: .infinity, count: count)
        var previous = [Int](repeating: -1, count: count)
        var done = [Bool](repeating: false, count: count)
        cost[start] = 0
        var heap = MinHeap()
        heap.push(0, start)
        var reached = false
        while let top = heap.pop() {
            let current = top.node
            if done[current] { continue }
            done[current] = true
            if current == goal {
                reached = true
                break
            }
            for link in world.adjacency[current] where !done[link.to] {
                let risk = edgeRisk[link.edge]
                let step = edgeTime[link.edge] * (1 + lambda * risk * risk * 4)
                if cost[current] + step < cost[link.to] {
                    cost[link.to] = cost[current] + step
                    previous[link.to] = current
                    heap.push(cost[link.to], link.to)
                }
            }
        }
        guard reached else { return nil }
        var out = [goal]
        var cursor = goal
        while cursor != start {
            cursor = previous[cursor]
            if cursor < 0 { return nil }
            out.append(cursor)
        }
        return out.reversed()
    }

    /// The shortest street path from `start` to a junction at least `offset` metres away from `route`.
    /// The commute simulator uses it to drive the cab off the planned route.
    func detour(from start: Int, awayFrom route: [CGPoint], offset: Double) -> [Int]? {
        let count = world.nodes.count
        guard start >= 0, start < count else { return nil }
        var cost = [Double](repeating: .infinity, count: count)
        var previous = [Int](repeating: -1, count: count)
        var done = [Bool](repeating: false, count: count)
        cost[start] = 0
        var heap = MinHeap()
        heap.push(0, start)
        var target = -1
        while let top = heap.pop() {
            let current = top.node
            if done[current] { continue }
            done[current] = true
            if Geo.distToPolyline(world.nodes[current], route) >= offset {
                target = current
                break
            }
            for link in world.adjacency[current] where !done[link.to] {
                let step = world.edges[link.edge].length
                if cost[current] + step < cost[link.to] {
                    cost[link.to] = cost[current] + step
                    previous[link.to] = current
                    heap.push(cost[link.to], link.to)
                }
            }
        }
        guard target >= 0 else { return nil }
        var out = [target]
        var cursor = target
        while cursor != start {
            cursor = previous[cursor]
            if cursor < 0 { return nil }
            out.append(cursor)
        }
        return out.reversed()
    }

    private func edge(between a: Int, and b: Int) -> StreetEdge? {
        for link in world.adjacency[a] where link.to == b { return world.edges[link.edge] }
        return nil
    }

    /// Builds the full description of a route from its node sequence.
    func describe(_ nodes: [Int], id: Int, model: RiskModel, includeBoarding: Bool = true) -> RouteOption {
        let points = nodes.map { world.nodes[$0] }
        var time = includeBoarding ? Self.boardingSeconds : 0
        var names: [String] = []
        if nodes.count > 1 {
            for i in 0..<(nodes.count - 1) {
                guard let e = edge(between: nodes[i], and: nodes[i + 1]) else { continue }
                time += edgeTime[e.id]
                if let name = e.name, !names.contains(name) { names.append(name) }
            }
        }
        let waypoints = Geo.resample(points, every: Self.waypointSpacing)
        let risks = waypoints.map { model.risk(at: $0) }
        var tiers = [Double](repeating: 0, count: RiskTier.allCases.count)
        var above = 0
        for (index, p) in waypoints.enumerated() {
            tiers[model.tier(at: p).rawValue] += 1
            if risks[index] >= Self.riskThreshold { above += 1 }
        }
        let total = Double(max(1, waypoints.count))
        return RouteOption(id: id, nodes: nodes, points: points, waypoints: waypoints, waypointRisk: risks,
                           distance: Geo.length(points), time: time,
                           meanRisk: risks.reduce(0, +) / total,
                           peakRisk: risks.max() ?? 0,
                           tierShare: tiers.map { $0 / total },
                           exposure: Double(above) * Self.waypointSpacing,
                           streetNames: names, score: 0)
    }

    /// Candidate routes for an origin and a destination, scored and ranked.
    func plan(from start: Int, to goal: Int, alpha: Double, model: RiskModel) -> RoutePlan? {
        let started = Date()
        var seen: [[Int]] = []
        for lambda in Self.lambdas {
            guard let nodes = path(from: start, to: goal, lambda: lambda) else { continue }
            if !seen.contains(nodes) { seen.append(nodes) }
        }
        guard !seen.isEmpty else { return nil }
        let options = seen.enumerated().map { describe($0.element, id: $0.offset, model: model) }
        let tMax = options.map(\.time).max() ?? 1
        var plan = RoutePlan(origin: start, destination: goal, options: options, fastest: 0, safest: 0,
                             alpha: alpha, tMax: max(1, tMax),
                             scoringMillis: 0)
        plan = Self.rank(plan, alpha: alpha)
        return RoutePlan(origin: plan.origin, destination: plan.destination, options: plan.options,
                         fastest: plan.fastest, safest: plan.safest, alpha: alpha, tMax: plan.tMax,
                         scoringMillis: Date().timeIntervalSince(started) * 1000)
    }

    /// Re-ranks an existing plan for a new time weight. Cheap enough to call while a slider moves.
    static func rank(_ plan: RoutePlan, alpha: Double) -> RoutePlan {
        var out = plan
        out.alpha = alpha
        var fastest = 0
        var safest = 0
        for index in out.options.indices {
            let option = out.options[index]
            out.options[index].score = alpha * option.time / plan.tMax + (1 - alpha) * option.meanRisk
            if option.time < out.options[fastest].time { fastest = index }
        }
        for index in out.options.indices where out.options[index].score < out.options[safest].score - 1e-9 {
            safest = index
        }
        out.fastest = fastest
        out.safest = safest
        return out
    }
}
