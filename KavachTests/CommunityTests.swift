import XCTest
import CoreGraphics
@testable import Kavach

@MainActor
final class CommunityTests: XCTestCase {
    private let quietSpot = CityWorld.gridPoint(5.5, 12.5)

    // MARK: Starting data

    func testSeedPins() {
        let world = Fixture.world
        let pins = SeedData.pins(world: world)
        XCTAssertEqual(pins.count, 119)
        XCTAssertEqual(pins.filter { $0.status == .baseline }.count, 117)
        XCTAssertEqual(pins.filter { $0.status == .applied }.count, 0)
        XCTAssertEqual(Set(pins.map(\.id)).count, 119)
        XCTAssertTrue(pins.allSatisfy { (1...5).contains($0.severity) })
        XCTAssertTrue(pins.allSatisfy { !$0.isMine })
        XCTAssertEqual(pins.filter { $0.type == .safeSpot }.count, 35)
        for pin in pins {
            XCTAssertGreaterThan(Double(pin.position.x), -200)
            XCTAssertLessThan(Double(pin.position.x), CityWorld.size + 200)
            XCTAssertGreaterThan(Double(pin.position.y), -200)
            XCTAssertLessThan(Double(pin.position.y), CityWorld.size + 200)
        }
    }

    func testPendingSeedPinsAreOnTheServiceRoad() {
        let world = Fixture.world
        let pending = SeedData.pins(world: world).filter { $0.status == .pending }
        XCTAssertEqual(pending.count, 2)
        for pin in pending {
            XCTAssertEqual(pin.type, .poorLighting)
            XCTAssertLessThan(Geo.distToPolyline(pin.position, world.serviceRoad), 1)
            XCTAssertFalse(pin.note.isEmpty)
        }
    }

    func testSeedPinsAreDeterministic() {
        let world = Fixture.world
        let first = SeedData.pins(world: world), second = SeedData.pins(world: world)
        XCTAssertEqual(first.map(\.position), second.map(\.position))
        XCTAssertEqual(first.map(\.type), second.map(\.type))
    }

    // MARK: Reporting

    func testReportLocation() {
        let model = AppModel()
        assertClose(model.reportLocation, model.userLocation)
        model.reportPoint = quietSpot
        assertClose(model.reportLocation, quietSpot)
    }

    func testSubmitReport() {
        let model = AppModel()
        model.page = .report
        model.reportPoint = quietSpot
        model.refreshStage = 5
        model.submitReport(type: .deserted, severity: 3, note: "  No one around  ")
        guard let pin = model.pins.last else { return XCTFail("no pin") }
        XCTAssertEqual(model.pins.count, 120)
        XCTAssertEqual(model.pendingPins.count, 3)
        XCTAssertEqual(pin.type, .deserted)
        XCTAssertEqual(pin.severity, 3)
        XCTAssertEqual(pin.status, .pending)
        XCTAssertTrue(pin.isMine)
        XCTAssertEqual(pin.note, "No one around")
        XCTAssertEqual(pin.hoursAgo, 0)
        assertClose(pin.position, quietSpot)
        XCTAssertNil(model.reportPoint)
        XCTAssertNil(model.page)
        XCTAssertEqual(model.refreshStage, 0)
        XCTAssertNil(model.refreshResult)
        XCTAssertNotNil(model.toast)
        XCTAssertEqual(Set(model.pins.map(\.id)).count, 120)
    }

    func testSeverityIsClamped() {
        let model = AppModel()
        model.submitReport(type: .poorLighting, severity: 9, note: "")
        XCTAssertEqual(model.pins.last?.severity, 5)
        model.submitReport(type: .poorLighting, severity: 0, note: "")
        XCTAssertEqual(model.pins.last?.severity, 1)
    }

    func testReportDefaultsToTheCurrentLocation() {
        let model = AppModel()
        model.submitReport(type: .poorLighting, severity: 4, note: "")
        assertClose(model.pins.last?.position ?? .zero, model.world.serviceRoad[1])
    }

    // MARK: Model refresh

    func testRefreshLearnsFromTheReports() {
        let model = AppModel()
        model.submitReport(type: .poorLighting, severity: 4, note: "No street lights")
        let before = model.risk.meanRisk(along: model.world.serviceRoad)
        let result = model.applyRefresh()
        XCTAssertEqual(result.appliedCount, 3)
        XCTAssertEqual(result.totalPins, 120)
        XCTAssertTrue(model.pendingPins.isEmpty)
        XCTAssertEqual(model.pins.filter { $0.status == .applied }.count, 3)
        XCTAssertEqual(model.pins.filter { $0.status == .baseline }.count, 117)
        XCTAssertEqual(model.modelVersion, 13)
        XCTAssertNotNil(model.heat)
        XCTAssertEqual(result.focusName, "Station Service Road")
        XCTAssertEqual(result.focusBefore, before, accuracy: 1e-12)
        XCTAssertEqual(result.focusAfter, model.risk.meanRisk(along: model.world.serviceRoad), accuracy: 1e-12)
        XCTAssertGreaterThan(result.focusAfter, result.focusBefore + 0.2)
        XCTAssertGreaterThan(result.zonesRetiered, 0)
        XCTAssertGreaterThanOrEqual(result.iterations, 1)
        XCTAssertGreaterThanOrEqual(result.durationMillis, 0)
        XCTAssertGreaterThan(result.wcss, 0)
    }

    func testRefreshChangesTheSafestRoute() {
        let model = AppModel.planned()
        let old = model.plan?.safestRoute
        model.submitReport(type: .poorLighting, severity: 4, note: "")
        let result = model.applyRefresh()
        XCTAssertEqual(result.reroutedCorridor, 0)
        XCTAssertEqual(result.oldSafest?.nodes, old?.nodes)
        XCTAssertNotEqual(result.newSafest?.nodes, old?.nodes)
        XCTAssertGreaterThan(result.newSafest?.distance ?? 0, old?.distance ?? .infinity)
        XCTAssertTrue(old?.streetNames.contains("Station Service Road") ?? false)
        XCTAssertFalse(result.newSafest?.streetNames.contains("Station Service Road") ?? true)
        XCTAssertEqual(model.plan?.safestRoute.nodes, result.newSafest?.nodes)
        XCTAssertEqual(model.planStage, 6)
    }

    func testRefreshWithoutMyReportStillUsesTheOthers() {
        let model = AppModel()
        let result = model.applyRefresh()
        XCTAssertEqual(result.appliedCount, 2)
        XCTAssertEqual(result.focusName, "Station Service Road")
        XCTAssertGreaterThan(result.focusAfter, result.focusBefore)
    }

    func testRefreshWithNothingNewChangesNothing() {
        let model = AppModel()
        _ = model.applyRefresh()
        let risk = model.risk.zoneRisk
        let result = model.applyRefresh()
        XCTAssertEqual(result.appliedCount, 0)
        XCTAssertEqual(result.zonesRetiered, 0)
        XCTAssertEqual(result.focusName, "City average")
        XCTAssertEqual(result.focusBefore, result.focusAfter, accuracy: 1e-9)
        XCTAssertNil(result.reroutedCorridor)
        XCTAssertEqual(model.risk.zoneRisk, risk)
    }

    func testALoneReportRaisesRiskAtItsSpot() {
        let model = AppModel()
        _ = model.applyRefresh()
        let before = model.risk.risk(at: quietSpot)
        model.reportPoint = quietSpot
        model.submitReport(type: .deserted, severity: 3, note: "")
        let result = model.applyRefresh()
        XCTAssertEqual(result.appliedCount, 1)
        XCTAssertTrue(result.focusName.hasPrefix("Micro zone"))
        XCTAssertEqual(result.focusBefore, before, accuracy: 1e-12)
        XCTAssertGreaterThan(result.focusAfter, before + 0.05)
        XCTAssertGreaterThan(model.risk.risk(at: quietSpot), before + 0.05)
    }

    func testRefreshLeavesThePlanAloneDuringACommute() {
        let model = AppModel.planned()
        model.startCommute()
        let nodes = model.plan?.safestRoute.nodes
        model.submitReport(type: .poorLighting, severity: 4, note: "")
        _ = model.applyRefresh()
        XCTAssertEqual(model.plan?.safestRoute.nodes, nodes)
    }

    func testRunRefreshNeedsNewReports() {
        let model = AppModel()
        _ = model.applyRefresh()
        model.runRefresh()
        XCTAssertEqual(model.refreshStage, 0)
        XCTAssertNil(model.refreshResult)
    }

    func testRunRefreshWalksThroughTheStages() async {
        let model = AppModel()
        model.runRefresh()
        XCTAssertEqual(model.refreshStage, 1)
        model.runRefresh()
        XCTAssertEqual(model.refreshStage, 1)
        let finished = await model.wait(upTo: 10) { model.refreshStage == 5 }
        XCTAssertTrue(finished)
        XCTAssertEqual(model.refreshResult?.appliedCount, 2)
        XCTAssertTrue(model.pendingPins.isEmpty)
        XCTAssertEqual(model.modelVersion, 13)
    }

    func testShowReroutedCorridor() {
        let model = AppModel()
        model.tab = .community
        model.showReroutedCorridor()
        XCTAssertEqual(model.tab, .community)
        model.corridorIndex = 2
        model.submitReport(type: .poorLighting, severity: 4, note: "")
        model.refreshResult = model.applyRefresh()
        XCTAssertEqual(model.refreshResult?.reroutedCorridor, 0)
        model.showReroutedCorridor()
        XCTAssertEqual(model.tab, .route)
        XCTAssertEqual(model.corridorIndex, 0)
        XCTAssertEqual(model.planStage, 6)
        XCTAssertNotNil(model.plan)
        XCTAssertEqual(model.selectedKind, .safest)
    }
}
