import XCTest
import CoreGraphics
@testable import Kavach

final class CityWorldTests: XCTestCase {
    private let world = Fixture.world

    // MARK: Grid helpers

    func testNodeIndex() {
        XCTAssertEqual(CityWorld.node(0, 0), 0)
        XCTAssertEqual(CityWorld.node(3, 4), 4 * 25 + 3)
        XCTAssertEqual(CityWorld.node(24, 24), 624)
    }

    func testGridPoint() {
        assertClose(CityWorld.gridPoint(0, 0), CGPoint(x: 120, y: 120))
        assertClose(CityWorld.gridPoint(2, 3), CGPoint(x: 600, y: 840))
    }

    func testZoneIndexAndCentreRoundTrip() {
        for zone in [0, 49, 50, 1234, 2450, 2499] {
            XCTAssertEqual(CityWorld.zoneIndex(at: CityWorld.zoneCenter(zone)), zone)
        }
    }

    func testZoneIndexClampsOutsideTheCity() {
        XCTAssertEqual(CityWorld.zoneIndex(at: CGPoint(x: -500, y: -500)), 0)
        XCTAssertEqual(CityWorld.zoneIndex(at: CGPoint(x: 99_999, y: 99_999)), 2499)
    }

    // MARK: Generation

    func testSizes() {
        XCTAssertEqual(world.nodes.count, 625)
        XCTAssertEqual(world.nodeExists.count, 625)
        XCTAssertEqual(world.adjacency.count, 625)
        XCTAssertEqual(world.baseIncident.count, 2500)
        XCTAssertEqual(world.baseLighting.count, 2500)
        XCTAssertEqual(world.baseIsolation.count, 2500)
    }

    func testGenerationIsDeterministic() {
        let again = CityWorld()
        XCTAssertEqual(again.nodes, world.nodes)
        XCTAssertEqual(again.edges.count, world.edges.count)
        XCTAssertEqual(again.baseIncident, world.baseIncident)
        XCTAssertEqual(again.baseLighting, world.baseLighting)
    }

    func testAnotherSeedGivesAnotherCity() {
        XCTAssertNotEqual(CityWorld(seed: 1).nodes, world.nodes)
    }

    func testArterialRoadsAreStraight() {
        for col in CityWorld.arterialCols {
            for row in 0..<CityWorld.gridCount {
                XCTAssertEqual(Double(world.nodes[CityWorld.node(col, row)].x), 120 + 240 * Double(col), accuracy: 1e-9)
            }
        }
        for row in CityWorld.arterialRows {
            for col in 0..<CityWorld.gridCount {
                XCTAssertEqual(Double(world.nodes[CityWorld.node(col, row)].y), 120 + 240 * Double(row), accuracy: 1e-9)
            }
        }
    }

    func testJunctionsStayNearTheirGridPoint() {
        for row in 0..<CityWorld.gridCount {
            for col in 0..<CityWorld.gridCount {
                let offset = Geo.dist(world.nodes[CityWorld.node(col, row)], CityWorld.gridPoint(Double(col), Double(row)))
                XCTAssertLessThanOrEqual(offset, 43)
            }
        }
    }

    func testLakeAndParkHaveNoStreets() {
        for node in [CityWorld.node(17, 17), CityWorld.node(19, 16), CityWorld.node(11, 12)] {
            XCTAssertFalse(world.nodeExists[node])
            XCTAssertTrue(world.adjacency[node].isEmpty)
        }
    }

    // MARK: Streets

    func testEdgesAreValid() {
        XCTAssertGreaterThan(world.edges.count, 900)
        for (index, edge) in world.edges.enumerated() {
            XCTAssertEqual(edge.id, index)
            XCTAssertNotEqual(edge.a, edge.b)
            XCTAssertTrue(world.nodeExists[edge.a])
            XCTAssertTrue(world.nodeExists[edge.b])
            XCTAssertGreaterThan(edge.length, 0)
            XCTAssertEqual(edge.length, Geo.dist(world.nodes[edge.a], world.nodes[edge.b]), accuracy: 1e-9)
        }
    }

    func testAdjacencyMirrorsEdges() {
        var links = 0
        for list in world.adjacency { links += list.count }
        XCTAssertEqual(links, world.edges.count * 2)
        for edge in world.edges {
            XCTAssertTrue(world.adjacency[edge.a].contains { $0.to == edge.b && $0.edge == edge.id })
            XCTAssertTrue(world.adjacency[edge.b].contains { $0.to == edge.a && $0.edge == edge.id })
        }
    }

    func testArterialEdgesAreMarked() {
        func kind(_ a: Int, _ b: Int) -> StreetKind? {
            world.adjacency[a].first { $0.to == b }.map { world.edges[$0.edge].kind }
        }
        XCTAssertEqual(kind(CityWorld.node(4, 3), CityWorld.node(5, 3)), .arterial)
        XCTAssertEqual(kind(CityWorld.node(8, 5), CityWorld.node(8, 6)), .arterial)
    }

    func testFourDarkLanes() {
        XCTAssertEqual(world.pockets.count, 4)
        for pocket in world.pockets {
            XCTAssertGreaterThanOrEqual(pocket.lane.count, 6)
            XCTAssertFalse(pocket.name.isEmpty)
        }
        let lanes = world.edges.filter { $0.kind == .lane }
        XCTAssertEqual(lanes.count, 23)
        XCTAssertEqual(Set(lanes.compactMap(\.name)),
                       ["Industrial Estate Lane", "Market Yard Lane", "Lake Bund Road", "Campus Back Road"])
    }

    func testServiceRoad() {
        XCTAssertEqual(world.serviceRoad.count, 3)
        assertClose(world.serviceRoad[0], world.nodes[CityWorld.node(8, 5)])
        assertClose(world.serviceRoad[2], world.nodes[CityWorld.node(10, 3)])
        XCTAssertEqual(world.edges.filter { $0.name == "Station Service Road" }.count, 2)
    }

    // MARK: Places

    func testPlacesAndCorridors() {
        XCTAssertEqual(world.places.count, 10)
        XCTAssertEqual(world.places.map(\.id), Array(0..<10))
        XCTAssertEqual(Set(world.places.map(\.name)).count, 10)
        for place in world.places {
            XCTAssertTrue(world.nodeExists[place.node])
            XCTAssertFalse(world.adjacency[place.node].isEmpty)
            XCTAssertFalse(place.symbol.isEmpty)
        }
        XCTAssertEqual(world.corridors.count, 5)
        for (index, corridor) in world.corridors.enumerated() {
            XCTAssertEqual(corridor.id, index)
            XCTAssertEqual(corridor.origin, index * 2)
            XCTAssertEqual(corridor.destination, index * 2 + 1)
        }
        XCTAssertEqual(world.corridorTitle(world.corridors[0]), "Tech Park Gate 2 to Metro Station")
    }

    func testAllPlacesAreConnected() {
        var seen = Set([world.places[0].node])
        var queue = [world.places[0].node]
        while let node = queue.popLast() {
            for link in world.adjacency[node] where !seen.contains(link.to) {
                seen.insert(link.to)
                queue.append(link.to)
            }
        }
        for place in world.places {
            XCTAssertTrue(seen.contains(place.node), "\(place.name) is cut off")
        }
    }

    func testNearestNode() {
        let metro = world.places[1].node
        XCTAssertEqual(world.nearestNode(to: world.nodes[metro]), metro)
        let nearLake = world.nearestNode(to: CityWorld.gridPoint(18, 17))
        XCTAssertTrue(world.nodeExists[nearLake])
        XCTAssertFalse(world.adjacency[nearLake].isEmpty)
    }

    func testMapDecorations() {
        XCTAssertGreaterThanOrEqual(world.lake.count, 3)
        XCTAssertEqual(world.park.count, 4)
        XCTAssertEqual(world.districts.count, 3)
        XCTAssertGreaterThanOrEqual(world.metroLine.count, 2)
    }

    // MARK: Hazard features

    func testBaseFeaturesStayInRange() {
        for values in [world.baseIncident, world.baseLighting, world.baseIsolation] {
            XCTAssertGreaterThanOrEqual(values.min() ?? -1, 0.02)
            XCTAssertLessThanOrEqual(values.max() ?? 2, 0.98)
        }
    }

    func testDarkLaneIsMoreHazardousThanAMainRoad() {
        func hazard(_ p: CGPoint) -> Double {
            let z = CityWorld.zoneIndex(at: p)
            return RiskModel.hazard(world.baseIncident[z], world.baseLighting[z], world.baseIsolation[z])
        }
        let lane = hazard(world.pockets[0].center)
        let mainRoad = hazard(CityWorld.gridPoint(20, 12))
        XCTAssertGreaterThan(lane, 0.7)
        XCTAssertLessThan(mainRoad, 0.3)
    }
}
