import XCTest
import CoreGraphics
@testable import Kavach

final class RouterTests: XCTestCase {
    private let world = Fixture.world
    private let risk = Fixture.risk
    private let router = Fixture.router

    private func plan(_ corridor: Int, alpha: Double = Router.defaultAlpha) -> RoutePlan {
        let ends = Fixture.ends(of: corridor)
        guard let plan = router.plan(from: ends.start, to: ends.goal, alpha: alpha, model: risk) else {
            XCTFail("no plan for corridor \(corridor)")
            fatalError("no plan")
        }
        return plan
    }

    private func assertConnected(_ nodes: [Int], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Set(nodes).count, nodes.count, "path visits a junction twice", file: file, line: line)
        guard nodes.count > 1 else { return }
        for index in 0..<(nodes.count - 1) {
            XCTAssertTrue(world.adjacency[nodes[index]].contains { $0.to == nodes[index + 1] },
                          "no street between \(nodes[index]) and \(nodes[index + 1])", file: file, line: line)
        }
    }

    // MARK: Graph tables

    func testSpeeds() {
        XCTAssertGreaterThan(Router.speed(.lane), Router.speed(.local))
        XCTAssertGreaterThan(Router.speed(.local), Router.speed(.arterial))
    }

    func testEdgeTablesMatchTheGraph() {
        XCTAssertEqual(router.edgeRisk.count, world.edges.count)
        XCTAssertEqual(router.edgeTime.count, world.edges.count)
        for edge in world.edges {
            XCTAssertEqual(router.edgeTime[edge.id], edge.length / Router.speed(edge.kind), accuracy: 1e-9)
            XCTAssertGreaterThan(router.edgeRisk[edge.id], 0)
            XCTAssertLessThan(router.edgeRisk[edge.id], 1)
        }
    }

    // MARK: Paths

    func testFastestPathIsConnected() {
        let ends = Fixture.ends(of: 0)
        let path = router.path(from: ends.start, to: ends.goal, lambda: 0)
        XCTAssertEqual(path?.first, ends.start)
        XCTAssertEqual(path?.last, ends.goal)
        assertConnected(path ?? [])
    }

    func testPathToTheSameJunction() {
        let start = Fixture.ends(of: 0).start
        XCTAssertEqual(router.path(from: start, to: start, lambda: 0), [start])
    }

    func testPathRejectsBadJunctions() {
        let start = Fixture.ends(of: 0).start
        XCTAssertNil(router.path(from: -1, to: start, lambda: 0))
        XCTAssertNil(router.path(from: start, to: 99_999, lambda: 0))
    }

    func testNoPathIntoTheLake() {
        let start = Fixture.ends(of: 0).start
        XCTAssertNil(router.path(from: start, to: CityWorld.node(17, 17), lambda: 0))
        XCTAssertNil(router.plan(from: start, to: CityWorld.node(17, 17), alpha: 0.35, model: risk))
    }

    func testRiskPenaltyTradesTimeForSafety() {
        let ends = Fixture.ends(of: 0)
        guard let quick = router.path(from: ends.start, to: ends.goal, lambda: 0),
              let careful = router.path(from: ends.start, to: ends.goal, lambda: 20) else {
            return XCTFail("missing path")
        }
        let quickRoute = router.describe(quick, id: 0, model: risk)
        let carefulRoute = router.describe(careful, id: 1, model: risk)
        XCTAssertLessThan(carefulRoute.meanRisk, quickRoute.meanRisk)
        XCTAssertGreaterThan(carefulRoute.time, quickRoute.time)
        assertConnected(careful)
    }

    // MARK: Plans

    func testEveryCorridorHasASaferRoute() {
        for corridor in world.corridors.indices {
            let plan = plan(corridor)
            XCTAssertGreaterThanOrEqual(plan.options.count, 2)
            XCTAssertEqual(plan.fastestRoute.time, plan.options.map(\.time).min())
            XCTAssertEqual(plan.safestRoute.score, plan.options.map(\.score).min())
            XCTAssertLessThan(plan.safestRoute.meanRisk, plan.fastestRoute.meanRisk)
            XCTAssertGreaterThan(plan.safestRoute.time, plan.fastestRoute.time)
            XCTAssertGreaterThan(plan.riskReduction, 0.3)
            XCTAssertLessThan(plan.riskReduction, 1)
            XCTAssertGreaterThan(plan.overheadMinutes, 0)
            XCTAssertGreaterThanOrEqual(plan.scoringMillis, 0)
            for option in plan.options { assertConnected(option.nodes) }
        }
    }

    func testOptionsAreUniqueAndNumbered() {
        let plan = plan(1)
        XCTAssertEqual(plan.options.map(\.id), Array(plan.options.indices))
        XCTAssertEqual(Set(plan.options.map(\.nodes)).count, plan.options.count)
        XCTAssertEqual(plan.origin, Fixture.ends(of: 1).start)
        XCTAssertEqual(plan.destination, Fixture.ends(of: 1).goal)
    }

    func testScoreFormula() {
        let plan = plan(0)
        XCTAssertEqual(plan.tMax, plan.options.map(\.time).max() ?? 0, accuracy: 1e-9)
        for option in plan.options {
            let expected = 0.35 * option.time / plan.tMax + 0.65 * option.meanRisk
            XCTAssertEqual(option.score, expected, accuracy: 1e-9)
        }
    }

    func testTimeFirstPreferencePicksTheFastestRoute() {
        let ranked = Router.rank(plan(0), alpha: 1)
        XCTAssertEqual(ranked.safest, ranked.fastest)
        XCTAssertEqual(ranked.alpha, 1)
        XCTAssertEqual(ranked.riskReduction, 0)
        XCTAssertEqual(ranked.overheadMinutes, 0)
    }

    func testSafetyFirstPreferencePicksTheLowestRisk() {
        let ranked = Router.rank(plan(0), alpha: 0)
        XCTAssertEqual(ranked.safestRoute.meanRisk, ranked.options.map(\.meanRisk).min())
    }

    func testRankKeepsTheOptions() {
        let original = plan(2)
        let ranked = Router.rank(original, alpha: 0.6)
        XCTAssertEqual(ranked.options.map(\.nodes), original.options.map(\.nodes))
        XCTAssertEqual(ranked.fastest, original.fastest)
        XCTAssertEqual(ranked.tMax, original.tMax)
    }

    func testSafestRouteAvoidsTheDarkLane() {
        let plan = plan(0)
        XCTAssertTrue(plan.fastestRoute.streetNames.contains("Industrial Estate Lane"))
        XCTAssertFalse(plan.safestRoute.streetNames.contains("Industrial Estate Lane"))
        XCTAssertEqual(plan.safestRoute.exposure, 0)
        XCTAssertGreaterThan(plan.fastestRoute.exposure, 1000)
        XCTAssertGreaterThan(plan.fastestRoute.peakRisk, Router.riskThreshold)
        XCTAssertLessThan(plan.safestRoute.peakRisk, Router.riskThreshold)
    }

    // MARK: Route details

    func testWaypointsEveryFiftyMetres() {
        let route = plan(0).safestRoute
        XCTAssertEqual(route.waypoints.count, Int((route.distance / 50).rounded(.up)) + 1)
        XCTAssertEqual(route.waypointRisk.count, route.waypoints.count)
        assertClose(route.waypoints[0], route.points[0])
        assertClose(route.waypoints[route.waypoints.count - 1], route.points[route.points.count - 1])
        for index in 1..<route.waypoints.count {
            XCTAssertLessThanOrEqual(Geo.dist(route.waypoints[index - 1], route.waypoints[index]), 50 + 1e-6)
        }
    }

    func testRouteMetrics() {
        let route = plan(3).fastestRoute
        XCTAssertEqual(route.points, route.nodes.map { world.nodes[$0] })
        XCTAssertEqual(route.distance, Geo.length(route.points), accuracy: 1e-9)
        XCTAssertEqual(route.meanRisk, route.waypointRisk.reduce(0, +) / Double(route.waypointRisk.count), accuracy: 1e-12)
        XCTAssertEqual(route.peakRisk, route.waypointRisk.max())
        XCTAssertEqual(route.tierShare.count, 4)
        XCTAssertEqual(route.tierShare.reduce(0, +), 1, accuracy: 1e-9)
        let risky = route.waypointRisk.filter { $0 >= Router.riskThreshold }.count
        XCTAssertEqual(route.exposure, Double(risky) * 50, accuracy: 1e-9)
        XCTAssertEqual(route.minutes, route.time / 60, accuracy: 1e-12)
        XCTAssertEqual(route.kilometres, route.distance / 1000, accuracy: 1e-12)
    }

    func testBoardingTimeIsAddedOnce() {
        let nodes = plan(0).fastestRoute.nodes
        let withBoarding = router.describe(nodes, id: 0, model: risk)
        let moving = router.describe(nodes, id: 0, model: risk, includeBoarding: false)
        XCTAssertEqual(withBoarding.time - moving.time, Router.boardingSeconds, accuracy: 1e-9)
        var expected = 0.0
        for index in 0..<(nodes.count - 1) {
            if let link = world.adjacency[nodes[index]].first(where: { $0.to == nodes[index + 1] }) {
                expected += router.edgeTime[link.edge]
            }
        }
        XCTAssertEqual(moving.time, expected, accuracy: 1e-9)
    }

    // MARK: Calibration against the evaluation corridors

    func testCorridorDistancesMatchTheEvaluation() {
        let fastest = [2.3, 5.3, 3.7, 1.9, 7.1]
        let safest = [2.8, 6.3, 4.6, 2.6, 8.7]
        for corridor in world.corridors.indices {
            let plan = plan(corridor)
            XCTAssertEqual(plan.fastestRoute.kilometres, fastest[corridor], accuracy: 0.15)
            XCTAssertEqual(plan.safestRoute.kilometres, safest[corridor], accuracy: 0.15)
        }
    }

    func testAverageTradeOffAcrossCorridors() {
        let plans = world.corridors.indices.map { plan($0) }
        let reduction = plans.map(\.riskReduction).reduce(0, +) / Double(plans.count)
        let overhead = plans.map(\.overheadMinutes).reduce(0, +) / Double(plans.count)
        XCTAssertGreaterThan(reduction, 0.55)
        XCTAssertLessThan(reduction, 0.75)
        XCTAssertGreaterThan(overhead, 3)
        XCTAssertLessThan(overhead, 4.5)
    }

    // MARK: Detours

    func testDetourLeavesTheRoute() {
        let route = plan(0).safestRoute
        let start = route.nodes[route.nodes.count / 2]
        guard let detour = router.detour(from: start, awayFrom: route.points, offset: 560) else {
            return XCTFail("no detour")
        }
        XCTAssertEqual(detour.first, start)
        XCTAssertGreaterThan(detour.count, 1)
        assertConnected(detour)
        XCTAssertGreaterThanOrEqual(Geo.distToPolyline(world.nodes[detour[detour.count - 1]], route.points), 560)
        for node in detour.dropLast() {
            XCTAssertLessThan(Geo.distToPolyline(world.nodes[node], route.points), 560)
        }
    }

    func testDetourRejectsBadStart() {
        XCTAssertNil(router.detour(from: -1, awayFrom: [.zero, CGPoint(x: 10, y: 0)], offset: 100))
        XCTAssertNil(router.detour(from: 99_999, awayFrom: [.zero, CGPoint(x: 10, y: 0)], offset: 100))
    }

    func testDetourIsNilWhenNothingIsFarEnough() {
        let start = Fixture.ends(of: 0).start
        XCTAssertNil(router.detour(from: start, awayFrom: [world.nodes[start]], offset: 1_000_000))
    }
}
