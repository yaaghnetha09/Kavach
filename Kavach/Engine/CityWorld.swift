import Foundation
import CoreGraphics

nonisolated enum StreetKind: Int {
    case arterial, local, lane
}

nonisolated struct StreetEdge {
    let id: Int
    let a: Int
    let b: Int
    let kind: StreetKind
    let length: Double
    let name: String?
}

nonisolated struct Place: Identifiable {
    let id: Int
    let name: String
    let node: Int
    let symbol: String
}

nonisolated struct Corridor: Identifiable {
    let id: Int
    let origin: Int
    let destination: Int
}

nonisolated struct DarkPocket {
    let name: String
    let lane: [CGPoint]
    let center: CGPoint
}

nonisolated struct MapLabel {
    let name: String
    let point: CGPoint
}

/// The demo city: a stylised 6 km square street network with 2,500 micro zones (50 x 50 cells of 120 m).
/// Everything is generated from a fixed seed, so it is identical on every launch and needs no network.
nonisolated final class CityWorld {
    static let gridCount = 25
    static let spacing = 240.0
    static let margin = 120.0
    static let size = 6000.0
    static let zoneCount = 50
    static let zoneSize = 120.0
    static let arterialCols = [2, 8, 14, 20]
    static let arterialRows = [3, 9, 15, 21]

    let nodes: [CGPoint]
    let nodeExists: [Bool]
    let edges: [StreetEdge]
    let adjacency: [[(to: Int, edge: Int)]]
    let places: [Place]
    let corridors: [Corridor]
    let pockets: [DarkPocket]
    let lake: [CGPoint]
    let park: [CGPoint]
    let districts: [MapLabel]
    let metroLine: [CGPoint]
    let serviceRoad: [CGPoint]
    let baseIncident: [Double]
    let baseLighting: [Double]
    let baseIsolation: [Double]

    static func node(_ i: Int, _ j: Int) -> Int { j * gridCount + i }

    static func gridPoint(_ gx: Double, _ gy: Double) -> CGPoint {
        CGPoint(x: margin + spacing * gx, y: margin + spacing * gy)
    }

    static func zoneCenter(_ index: Int) -> CGPoint {
        let zx = index % zoneCount, zy = index / zoneCount
        return CGPoint(x: (Double(zx) + 0.5) * zoneSize, y: (Double(zy) + 0.5) * zoneSize)
    }

    static func zoneIndex(at p: CGPoint) -> Int {
        let zx = max(0, min(zoneCount - 1, Int(Double(p.x) / zoneSize)))
        let zy = max(0, min(zoneCount - 1, Int(Double(p.y) / zoneSize)))
        return zy * zoneCount + zx
    }

    init(seed: UInt64 = 2026) {
        var rng = SeededRNG(seed: seed)
        let n = Self.gridCount

        // 1. Intersections. Arterials stay straight, local streets wander a little.
        var pos = [CGPoint](repeating: .zero, count: n * n)
        for j in 0..<n {
            for i in 0..<n {
                var x = Self.margin + Self.spacing * Double(i) + rng.range(-30, 30)
                var y = Self.margin + Self.spacing * Double(j) + rng.range(-30, 30)
                if Self.arterialCols.contains(i) { x = Self.margin + Self.spacing * Double(i) }
                if Self.arterialRows.contains(j) { y = Self.margin + Self.spacing * Double(j) }
                pos[Self.node(i, j)] = CGPoint(x: x, y: y)
            }
        }

        // 2. The lake and the park have no streets.
        var exists = [Bool](repeating: true, count: n * n)
        for j in 16..<21 {
            for i in 15..<20 where i - j >= 0 { exists[Self.node(i, j)] = false }
        }
        exists[Self.node(11, 12)] = false

        // 3. Streets.
        var edgeList: [StreetEdge] = []
        func addEdge(_ a: Int, _ b: Int, _ kind: StreetKind, _ name: String? = nil) {
            edgeList.append(StreetEdge(id: edgeList.count, a: a, b: b, kind: kind,
                                       length: Geo.dist(pos[a], pos[b]), name: name))
        }
        let protected: Set<Int> = [
            Self.node(7, 8) * 1000 + Self.node(8, 8),
            Self.node(17, 9) * 1000 + Self.node(17, 10),
            Self.node(16, 10) * 1000 + Self.node(17, 10)
        ]
        for j in 0..<n {
            for i in 0..<n {
                let a = Self.node(i, j)
                if i + 1 < n {
                    let b = Self.node(i + 1, j)
                    let arterial = Self.arterialRows.contains(j)
                    let roll = rng.unit()
                    if exists[a], exists[b], arterial || protected.contains(a * 1000 + b) || roll >= 0.13 {
                        addEdge(a, b, arterial ? .arterial : .local)
                    }
                }
                if j + 1 < n {
                    let b = Self.node(i, j + 1)
                    let arterial = Self.arterialCols.contains(i)
                    let roll = rng.unit()
                    if exists[a], exists[b], arterial || protected.contains(a * 1000 + b) || roll >= 0.13 {
                        addEdge(a, b, arterial ? .arterial : .local)
                    }
                }
            }
        }

        // 4. Dark diagonal lanes: the tempting shortcuts through poorly lit pockets.
        func chain(_ start: (Int, Int), _ step: (Int, Int), _ count: Int) -> [Int] {
            (0...count).map { Self.node(start.0 + step.0 * $0, start.1 + step.1 * $0) }
        }
        let laneSpecs: [(name: String, lane: String, nodes: [Int])] = [
            ("Industrial Estate", "Industrial Estate Lane", chain((8, 9), (1, -1), 6)),
            ("Market Yard", "Market Yard Lane", chain((2, 21), (1, -1), 6)),
            ("Lake Bund", "Lake Bund Road", chain((14, 15), (1, 1), 6)),
            ("Campus Backlands", "Campus Back Road", chain((2, 3), (1, 1), 5))
        ]
        var pocketList: [DarkPocket] = []
        for spec in laneSpecs {
            for k in 0..<(spec.nodes.count - 1) {
                addEdge(spec.nodes[k], spec.nodes[k + 1], .lane, spec.lane)
            }
            let pts = spec.nodes.map { pos[$0] }
            pocketList.append(DarkPocket(name: spec.name, lane: pts,
                                         center: Geo.lerp(pts[0], pts[pts.count - 1], 0.5)))
        }
        let service = chain((8, 5), (1, -1), 2)
        for k in 0..<(service.count - 1) {
            addEdge(service[k], service[k + 1], .local, "Station Service Road")
        }

        var adj = [[(to: Int, edge: Int)]](repeating: [], count: n * n)
        for e in edgeList {
            adj[e.a].append((to: e.b, edge: e.id))
            adj[e.b].append((to: e.a, edge: e.id))
        }

        // 5. Places and the five evaluation corridors.
        let placeSpecs: [(String, (Int, Int), String)] = [
            ("Tech Park Gate 2", (8, 10), "building.2.fill"),
            ("Metro Station", (14, 3), "tram.fill"),
            ("BPO Hub", (2, 21), "headphones"),
            ("Residential Layout A", (17, 10), "house.fill"),
            ("Hospital Campus", (8, 14), "cross.case.fill"),
            ("Bus Terminus", (20, 21), "bus.fill"),
            ("University Gate", (2, 3), "graduationcap.fill"),
            ("Hostel Sector 4", (8, 8), "bed.double.fill"),
            ("Commercial Hub", (2, 4), "bag.fill"),
            ("Transit Junction", (20, 22), "arrow.triangle.branch")
        ]
        let placeList = placeSpecs.enumerated().map { index, spec in
            Place(id: index, name: spec.0, node: Self.node(spec.1.0, spec.1.1), symbol: spec.2)
        }

        // 6. Decorative geometry.
        let lakeGrid: [(Double, Double)] = [
            (15.75, 15.5), (17.5, 15.42), (19.2, 15.45), (19.62, 15.9), (19.6, 17.6),
            (19.58, 19.0), (19.3, 19.05), (18.3, 17.95), (17.3, 16.95), (16.3, 15.95)
        ]
        let parkGrid: [(Double, Double)] = [(10.25, 11.25), (11.75, 11.25), (11.75, 12.75), (10.25, 12.75)]
        let metroGrid: [(Double, Double)] = [(9.4, -0.4), (12.0, 1.6), (14.0, 3.0), (16.6, 3.95), (20.4, 4.55), (24.4, 4.3)]

        // 7. Base hazard features for each micro zone.
        let zones = Self.zoneCount * Self.zoneCount
        var incident = [Double](repeating: 0, count: zones)
        var lighting = [Double](repeating: 0, count: zones)
        var isolation = [Double](repeating: 0, count: zones)
        let artX = Self.arterialCols.map { Self.margin + Self.spacing * Double($0) }
        let artY = Self.arterialRows.map { Self.margin + Self.spacing * Double($0) }
        let calmCentre = Self.gridPoint(11, 12)
        for z in 0..<zones {
            let p = Self.zoneCenter(z)
            var dArt = Double.infinity
            for x in artX { dArt = min(dArt, abs(Double(p.x) - x)) }
            for y in artY { dArt = min(dArt, abs(Double(p.y) - y)) }
            let gArt = exp(-(dArt / 125) * (dArt / 125))

            var dark = 0.0
            for pocket in pocketList {
                let first = pocket.lane[0], last = pocket.lane[pocket.lane.count - 1]
                let len = Geo.dist(first, last)
                let ux = Double(last.x - first.x) / len, uy = Double(last.y - first.y) / len
                let rx = Double(p.x - pocket.center.x), ry = Double(p.y - pocket.center.y)
                let along = rx * ux + ry * uy
                let across = -rx * uy + ry * ux
                let blob = 0.62 * exp(-(along / 980) * (along / 980) - (across / 520) * (across / 520))
                let dLane = Geo.distToPolyline(p, pocket.lane)
                let band = 1 / (1 + exp((dLane - 185) / 26))
                dark = max(dark, max(blob, band))
            }
            let dCalm = Geo.dist(p, calmCentre)
            let calm = 1 - 0.4 * exp(-(dCalm / 700) * (dCalm / 700))
            let lit = (1 - 0.76 * gArt) * calm

            incident[z] = max(0.02, min(0.98, (0.27 + 0.55 * dark) * lit + rng.range(-0.04, 0.04)))
            lighting[z] = max(0.02, min(0.98, (0.50 + 0.47 * dark) * lit + rng.range(-0.04, 0.04)))
            isolation[z] = max(0.02, min(0.98, (0.48 + 0.48 * dark) * lit + rng.range(-0.04, 0.04)))
        }

        nodes = pos
        nodeExists = exists
        edges = edgeList
        adjacency = adj
        places = placeList
        corridors = [
            Corridor(id: 0, origin: 0, destination: 1),
            Corridor(id: 1, origin: 2, destination: 3),
            Corridor(id: 2, origin: 4, destination: 5),
            Corridor(id: 3, origin: 6, destination: 7),
            Corridor(id: 4, origin: 8, destination: 9)
        ]
        pockets = pocketList
        lake = lakeGrid.map { Self.gridPoint($0.0, $0.1) }
        park = parkGrid.map { Self.gridPoint($0.0, $0.1) }
        districts = [
            MapLabel(name: "MAHADEVAPURA", point: Self.gridPoint(17, 6.4)),
            MapLabel(name: "INDIRANAGAR", point: Self.gridPoint(11.4, 13.7)),
            MapLabel(name: "KORAMANGALA", point: Self.gridPoint(11, 18.4))
        ]
        metroLine = metroGrid.map { Self.gridPoint($0.0, $0.1) }
        serviceRoad = service.map { pos[$0] }
        baseIncident = incident
        baseLighting = lighting
        baseIsolation = isolation
    }

    func corridorTitle(_ corridor: Corridor) -> String {
        "\(places[corridor.origin].name) to \(places[corridor.destination].name)"
    }

    /// Nearest street node to a world point.
    func nearestNode(to p: CGPoint) -> Int {
        var best = 0
        var bestD = Double.infinity
        for (index, q) in nodes.enumerated() where nodeExists[index] && !adjacency[index].isEmpty {
            let d = Geo.dist(p, q)
            if d < bestD { bestD = d; best = index }
        }
        return best
    }
}
