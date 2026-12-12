import XCTest
import CoreGraphics
@testable import Kavach

@MainActor
final class RiskModelTests: XCTestCase {
    private let world = Fixture.world
    private let base = Fixture.risk
    /// An ordinary spot, away from main roads and dark lanes.
    private let spot = CityWorld.gridPoint(5.5, 12.5)

    private func pins(_ type: PinType, count: Int, severity: Int = 4, status: PinStatus = .applied,
                      at point: CGPoint? = nil) -> [SafetyPin] {
        (0..<count).map {
            SafetyPin(id: $0 + 1, type: type, position: point ?? spot, severity: severity, status: status,
                      isMine: false, note: "", hoursAgo: 1)
        }
    }

    // MARK: Clusters

    func testFourClustersWithDistinctTiers() {
        XCTAssertEqual(RiskModel.k, 4)
        XCTAssertEqual(base.centroids.count, 4)
        XCTAssertTrue(base.centroids.allSatisfy { $0.count == 5 })
        XCTAssertEqual(base.hazards.count, 4)
        XCTAssertEqual(Set(base.tierOfCluster).count, 4)
    }

    func testHazardRisesWithTier() {
        let ordered = RiskTier.allCases.map { tier in
            base.hazards[base.tierOfCluster.firstIndex(of: tier) ?? 0]
        }
        for index in 1..<ordered.count {
            XCTAssertGreaterThan(ordered[index], ordered[index - 1])
        }
    }

    func testEveryZoneHasAClusterAndARisk() {
        XCTAssertEqual(base.zoneCluster.count, 2500)
        XCTAssertEqual(base.zoneRisk.count, 2500)
        XCTAssertTrue(base.zoneCluster.allSatisfy { (0..<4).contains($0) })
        let low = (base.hazards.min() ?? 0) - 1e-6, high = (base.hazards.max() ?? 1) + 1e-6
        XCTAssertTrue(base.zoneRisk.allSatisfy { $0 >= low && $0 <= high })
        XCTAssertGreaterThan(low, 0)
        XCTAssertLessThan(high, 1)
    }

    func testZoneCountsAddUp() {
        let counts = RiskTier.allCases.map { base.zoneCount(in: $0) }
        XCTAssertEqual(counts.reduce(0, +), 2500)
        XCTAssertTrue(counts.allSatisfy { $0 > 0 })
    }

    func testFitConvergesAndIsDeterministic() {
        XCTAssertLessThan(base.iterations, 100)
        XCTAssertGreaterThan(base.wcss, 0)
        XCTAssertGreaterThanOrEqual(base.fitMillis, 0)
        let again = RiskModel(world: world, pins: [])
        XCTAssertEqual(again.zoneRisk, base.zoneRisk)
        XCTAssertEqual(again.zoneCluster, base.zoneCluster)
        XCTAssertEqual(again.wcss, base.wcss, accuracy: 1e-12)
    }

    func testHazardFormula() {
        XCTAssertEqual(RiskModel.hazard(1, 0, 0), 0.4, accuracy: 1e-12)
        XCTAssertEqual(RiskModel.hazard(0, 1, 0), 0.3, accuracy: 1e-12)
        XCTAssertEqual(RiskModel.hazard(0, 0, 1), 0.3, accuracy: 1e-12)
        XCTAssertEqual(RiskModel.hazard(0.5, 0.5, 0.5), 0.5, accuracy: 1e-12)
    }

    // MARK: Risk lookups

    func testRiskAtZoneCentreIsTheZoneRisk() {
        for zone in [0, 777, 1275, 2499] {
            XCTAssertEqual(base.risk(at: CityWorld.zoneCenter(zone)), base.zoneRisk[zone], accuracy: 1e-9)
        }
    }

    func testRiskStaysInsideTheZoneRange() {
        let low = (base.zoneRisk.min() ?? 0) - 1e-9, high = (base.zoneRisk.max() ?? 1) + 1e-9
        for x in stride(from: -300.0, through: 6300.0, by: 330) {
            for y in stride(from: -300.0, through: 6300.0, by: 330) {
                let value = base.risk(at: CGPoint(x: x, y: y))
                XCTAssertGreaterThanOrEqual(value, low)
                XCTAssertLessThanOrEqual(value, high)
            }
        }
    }

    func testDarkLaneIsRiskierThanAMainRoad() {
        XCTAssertGreaterThan(base.risk(at: world.pockets[0].center), 0.6)
        XCTAssertLessThan(base.risk(at: CityWorld.gridPoint(20, 12)), 0.3)
        XCTAssertEqual(base.tier(at: world.pockets[0].center), .highRisk)
        XCTAssertEqual(base.tier(at: CityWorld.gridPoint(20, 12)), .highSafety)
    }

    func testTierLookupsAgree() {
        for zone in [3, 640, 1999] {
            XCTAssertEqual(base.tier(at: CityWorld.zoneCenter(zone)), base.tier(ofZone: zone))
        }
    }

    func testMeanRiskAlongAPolyline() {
        let line = world.serviceRoad
        let samples = Geo.resample(line, every: 50)
        let expected = samples.reduce(0) { $0 + base.risk(at: $1) } / Double(samples.count)
        XCTAssertEqual(base.meanRisk(along: line), expected, accuracy: 1e-12)
        XCTAssertEqual(base.meanRisk(along: []), 0)
    }

    // MARK: Community reports

    func testOnlyAppliedReportsChangeTheModel() {
        let seeded = RiskModel(world: world, pins: SeedData.pins(world: world))
        XCTAssertEqual(seeded.zoneRisk, base.zoneRisk)
        let waiting = RiskModel(world: world, pins: pins(.poorLighting, count: 5, status: .pending))
        XCTAssertEqual(waiting.zoneRisk, base.zoneRisk)
        let older = RiskModel(world: world, pins: pins(.poorLighting, count: 5, status: .baseline))
        XCTAssertEqual(older.zoneRisk, base.zoneRisk)
    }

    func testPoorLightingReportsRaiseRiskNearby() {
        let model = RiskModel(world: world, pins: pins(.poorLighting, count: 3))
        XCTAssertGreaterThan(model.risk(at: spot), base.risk(at: spot) + 0.1)
        let zone = CityWorld.zoneIndex(at: spot)
        XCTAssertGreaterThan(model.lighting[zone], base.lighting[zone])
        XCTAssertGreaterThan(model.isolation[zone], base.isolation[zone])
        XCTAssertGreaterThan(model.incident[zone], base.incident[zone])
    }

    func testDesertedReportsRaiseRiskNearby() {
        let model = RiskModel(world: world, pins: pins(.deserted, count: 3))
        XCTAssertGreaterThan(model.risk(at: spot), base.risk(at: spot) + 0.1)
    }

    func testSafeSpotReportsLowerRiskNearby() {
        let model = RiskModel(world: world, pins: pins(.safeSpot, count: 3, severity: 5))
        XCTAssertLessThan(model.risk(at: spot), base.risk(at: spot) - 0.05)
    }

    func testReportsDoNotReachFarZones() {
        let model = RiskModel(world: world, pins: pins(.poorLighting, count: 3))
        let far = CityWorld.zoneIndex(at: CityWorld.gridPoint(20, 2))
        XCTAssertEqual(model.lighting[far], base.lighting[far])
        XCTAssertEqual(model.isolation[far], base.isolation[far])
        XCTAssertEqual(model.incident[far], base.incident[far])
    }

    func testSevereReportsCountForMore() {
        let zone = CityWorld.zoneIndex(at: spot)
        let mild = RiskModel(world: world, pins: pins(.poorLighting, count: 1, severity: 1))
        let severe = RiskModel(world: world, pins: pins(.poorLighting, count: 1, severity: 5))
        XCTAssertGreaterThan(mild.lighting[zone], base.lighting[zone])
        XCTAssertGreaterThan(severe.lighting[zone], mild.lighting[zone])
    }

    func testReportsReinforceEachOther() {
        let zone = CityWorld.zoneIndex(at: spot)
        let one = RiskModel(world: world, pins: pins(.poorLighting, count: 1, severity: 3))
        let three = RiskModel(world: world, pins: pins(.poorLighting, count: 3, severity: 3))
        XCTAssertGreaterThan(three.lighting[zone], one.lighting[zone])
    }

    func testFeaturesStayClampedUnderManyReports() {
        let heavy = RiskModel(world: world, pins: pins(.poorLighting, count: 25, severity: 5) + pins(.deserted, count: 25, severity: 5))
        for values in [heavy.incident, heavy.lighting, heavy.isolation] {
            XCTAssertLessThanOrEqual(values.max() ?? 2, 0.98)
            XCTAssertGreaterThanOrEqual(values.min() ?? -1, 0.02)
        }
        let safe = RiskModel(world: world, pins: pins(.safeSpot, count: 25, severity: 5))
        XCTAssertGreaterThanOrEqual(safe.lighting.min() ?? -1, 0.02)
    }

    // MARK: Refits

    func testWarmStartKeepsTheSameTiers() {
        let warm = RiskModel(world: world, pins: [], previous: base.centroids)
        XCTAssertLessThanOrEqual(warm.iterations, 2)
        XCTAssertEqual(warm.zoneCluster, base.zoneCluster)
        XCTAssertEqual(warm.tierOfCluster, base.tierOfCluster)
        for index in 0..<4 {
            XCTAssertEqual(warm.hazards[index], base.hazards[index], accuracy: 1e-9)
        }
    }

    func testWarmStartIgnoresMalformedCentroids() {
        let odd = RiskModel(world: world, pins: [], previous: [[1, 2], [3, 4]])
        XCTAssertEqual(odd.zoneRisk, base.zoneRisk)
    }

    // MARK: Names

    func testTierAndPinNames() {
        XCTAssertEqual(RiskTier.allCases.map(\.title), ["High Safety", "Moderate", "Elevated Caution", "High Risk"])
        XCTAssertEqual(PinType.allCases.count, 3)
        for type in PinType.allCases {
            XCTAssertFalse(type.title.isEmpty)
            XCTAssertFalse(type.symbol.isEmpty)
            XCTAssertEqual(type.id, type.rawValue)
        }
    }
}

@MainActor
final class HeatMapTests: XCTestCase {
    func testColourClampsAtBothEnds() {
        let first = HeatMap.stops[0], last = HeatMap.stops[HeatMap.stops.count - 1]
        let low = HeatMap.rgba(-1), high = HeatMap.rgba(5)
        XCTAssertEqual(low.a, first.a)
        XCTAssertEqual(low.g, first.g)
        XCTAssertEqual(high.a, last.a)
        XCTAssertEqual(high.r, last.r)
    }

    func testOrdinaryStreetsAreLeftClear() {
        XCTAssertEqual(HeatMap.rgba(0.38).a, 0, accuracy: 1e-12)
    }

    func testOpacityGrowsWithRisk() {
        var previous = HeatMap.rgba(0.44).a
        for risk in stride(from: 0.46, through: 0.95, by: 0.02) {
            let alpha = HeatMap.rgba(risk).a
            XCTAssertGreaterThanOrEqual(alpha, previous - 1e-12)
            previous = alpha
        }
        XCTAssertGreaterThan(previous, 0.6)
    }

    func testChannelsStayInUnitRange() {
        for risk in stride(from: 0.0, through: 1.0, by: 0.05) {
            let c = HeatMap.rgba(risk)
            for value in [c.r, c.g, c.b, c.a] {
                XCTAssertGreaterThanOrEqual(value, 0)
                XCTAssertLessThanOrEqual(value, 1)
            }
        }
    }

    func testStopsAreSortedByRisk() {
        let risks = HeatMap.stops.map(\.risk)
        XCTAssertEqual(risks, risks.sorted())
    }

    func testImageSize() {
        let image = HeatMap.image(for: Fixture.risk)
        XCTAssertEqual(image?.width, 240)
        XCTAssertEqual(image?.height, 240)
        XCTAssertEqual(HeatMap.image(for: Fixture.risk, size: 64)?.width, 64)
    }
}
