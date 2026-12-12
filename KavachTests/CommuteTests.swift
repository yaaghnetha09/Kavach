import XCTest
import CoreGraphics
@testable import Kavach

@MainActor
final class CommuteTests: XCTestCase {
    /// A trip that has left the route and has an open check in prompt.
    private func offRouteModel() -> AppModel {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 5)
        model.simulateDeviation()
        model.run(seconds: 30) { model.checkIn != nil }
        return model
    }

    private func texts(_ model: AppModel) -> [String] {
        model.commute?.events.map(\.text) ?? []
    }

    // MARK: Starting and finishing

    func testStartNeedsAPlan() {
        let model = AppModel()
        model.startCommute()
        XCTAssertNil(model.commute)
    }

    func testStartCommute() {
        let model = AppModel.planned()
        model.startCommute()
        guard let session = model.commute, let route = model.plan?.safestRoute else { return XCTFail("no session") }
        XCTAssertEqual(session.kind, .safest)
        XCTAssertEqual(session.originName, "Tech Park Gate 2")
        XCTAssertEqual(session.destinationName, "Metro Station")
        XCTAssertEqual(session.destinationNode, model.plan?.destination)
        XCTAssertEqual(session.phase, .enRoute)
        XCTAssertEqual(session.travelled, 0)
        XCTAssertEqual(session.path, route.points)
        XCTAssertEqual(session.plannedPoints, route.points)
        XCTAssertEqual(session.pathLength, route.distance, accuracy: 1e-9)
        assertClose(session.position, route.points[0])
        XCTAssertEqual(session.events.count, 1)
        XCTAssertEqual(session.events[0].text, "Commute started on the safest route")
        XCTAssertGreaterThan(session.currentRisk, 0)
    }

    func testStartingTwiceKeepsTheFirstTrip() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 1)
        let clock = model.commute?.clock
        model.startCommute()
        XCTAssertEqual(model.commute?.clock, clock)
        XCTAssertEqual(model.commute?.events.count, 1)
    }

    func testCommuteReachesTheDestination() {
        let model = AppModel.planned()
        model.startCommute()
        guard let route = model.plan?.safestRoute else { return XCTFail("no route") }
        let elapsed = model.run(seconds: 120) { model.commute?.phase == .arrived }
        guard let session = model.commute else { return XCTFail("no session") }
        XCTAssertLessThan(elapsed, 60)
        XCTAssertEqual(session.phase, .arrived)
        XCTAssertEqual(session.progress, 1, accuracy: 1e-3)
        XCTAssertEqual(session.remainingMetres, 0, accuracy: 0.5)
        assertClose(session.position, model.world.nodes[session.destinationNode], accuracy: 0.6)
        XCTAssertEqual(session.events.first?.text, "Arrived at Metro Station")
        XCTAssertEqual(session.clock, route.time - Router.boardingSeconds, accuracy: 1.5)
        XCTAssertEqual(session.meanRiskSoFar, route.meanRisk, accuracy: 0.03)
        XCTAssertEqual(session.gpsChecks, Int(session.clock / 5))
        XCTAssertGreaterThan(session.trail.count, 20)
        XCTAssertEqual(session.alertsRaised, 0)
    }

    func testProgressOnlyMovesForward() {
        let model = AppModel.planned()
        model.startCommute()
        var lastProgress = 0.0
        var lastMinutes = Double.infinity
        for _ in 0..<30 {
            model.run(seconds: 0.5)
            guard let session = model.commute else { return XCTFail("no session") }
            XCTAssertGreaterThanOrEqual(session.progress, lastProgress)
            XCTAssertLessThanOrEqual(session.remainingMinutes, lastMinutes)
            lastProgress = session.progress
            lastMinutes = session.remainingMinutes
        }
        XCTAssertGreaterThan(lastProgress, 0.5)
    }

    func testNothingMovesAfterArrival() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 120) { model.commute?.phase == .arrived }
        let clock = model.commute?.clock
        model.run(seconds: 2)
        XCTAssertEqual(model.commute?.clock, clock)
        XCTAssertEqual(model.commute?.phase, .arrived)
    }

    func testEndCommute() {
        let model = offRouteModel()
        XCTAssertNotNil(model.checkIn)
        model.endCommute()
        XCTAssertNil(model.commute)
        XCTAssertNil(model.checkIn)
    }

    func testEndCommuteKeepsATimerCheckIn() {
        let model = AppModel.planned()
        model.startCommute()
        model.raiseCheckIn(.timer(minutes: 10))
        model.endCommute()
        XCTAssertEqual(model.checkIn?.reason, .timer(minutes: 10))
    }

    func testFastestRoutePassesThroughAHighRiskZone() {
        let model = AppModel.planned(kind: .fastest)
        model.startCommute()
        model.run(seconds: 120) { model.commute?.phase == .arrived }
        let log = texts(model)
        XCTAssertTrue(log.contains { $0.hasPrefix("Entered a high risk zone") })
        XCTAssertTrue(log.contains("Left the high risk zone"))
        XCTAssertGreaterThan(model.commute?.meanRiskSoFar ?? 0, 0.5)
        XCTAssertNil(model.checkIn)
    }

    // MARK: Clock

    func testTickIgnoresZeroAndClampsLargeSteps() {
        let model = AppModel.planned()
        model.startCommute()
        model.tick(0)
        model.tick(-1)
        XCTAssertEqual(model.commute?.clock, 0)
        model.tick(5)
        XCTAssertEqual(model.commute?.clock ?? 0, 0.1 * AppModel.timeScale, accuracy: 1e-9)
    }

    func testSessionArithmetic() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 3)
        guard let session = model.commute else { return XCTFail("no session") }
        XCTAssertEqual(session.cruiseSpeed, session.route.distance / (session.route.time - Router.boardingSeconds), accuracy: 1e-9)
        XCTAssertEqual(session.remainingMetres, session.pathLength - session.travelled, accuracy: 1e-9)
        XCTAssertEqual(session.remainingMinutes, session.remainingMetres / session.cruiseSpeed / 60, accuracy: 1e-9)
        XCTAssertEqual(session.progress, session.travelled / session.pathLength, accuracy: 1e-9)
        XCTAssertEqual(session.travelled, session.cruiseSpeed * session.clock, accuracy: 1e-6)
    }

    func testEventLogIsNewestFirstAndCapped() {
        let model = AppModel.planned()
        model.startCommute()
        guard var session = model.commute else { return XCTFail("no session") }
        for index in 0..<60 { session.log("event \(index)", .info) }
        XCTAssertEqual(session.events.count, 40)
        XCTAssertEqual(session.events.first?.text, "event 59")
        XCTAssertEqual(Set(session.events.map(\.id)).count, 40)
    }

    // MARK: Off route rule

    func testLeavingTheRouteRaisesACheckIn() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 5)
        let before = model.commute?.position ?? .zero
        model.simulateDeviation()
        XCTAssertEqual(model.commute?.phase, .deviating)
        XCTAssertGreaterThan(model.commute?.detour.count ?? 0, 1)
        assertClose(model.commute?.detour.first ?? .zero, before)
        let elapsed = model.run(seconds: 30) { model.checkIn != nil }
        XCTAssertLessThan(elapsed, 15)
        guard case .offRoute(let metres)? = model.checkIn?.reason else { return XCTFail("no off route prompt") }
        XCTAssertGreaterThanOrEqual(metres, 350)
        XCTAssertLessThan(metres, 420)
        XCTAssertGreaterThan(model.commute?.crossTrack ?? 0, AppModel.offRouteLimit)
        XCTAssertEqual(model.commute?.anomalyRaised, true)
        XCTAssertTrue(texts(model).contains { $0.hasPrefix("Off route by") })
        XCTAssertEqual(model.checkIn?.remaining ?? 0, CheckInPrompt.window, accuracy: 0.05)
    }

    func testDeviationNeedsAMovingTrip() {
        let model = AppModel.planned()
        model.simulateDeviation()
        XCTAssertNil(model.commute)
        model.startCommute()
        model.run(seconds: 2)
        model.toggleStop()
        model.simulateDeviation()
        XCTAssertEqual(model.commute?.phase, .stopped)
    }

    func testOnlyOnePromptPerDeviation() {
        let model = offRouteModel()
        model.checkIn = nil
        model.run(seconds: 4)
        XCTAssertNil(model.checkIn)
    }

    func testCabStopsAtTheEndOfTheDetour() {
        let model = offRouteModel()
        model.run(seconds: 12)
        XCTAssertEqual(model.commute?.phase, .holding)
        XCTAssertGreaterThan(model.commute?.crossTrack ?? 0, 500)
        XCTAssertTrue(texts(model).contains("Cab has stopped away from the route"))
    }

    func testConfirmingSafeRecalculatesTheRoute() {
        let model = offRouteModel()
        model.run(seconds: 2)
        let here = model.commute?.position ?? .zero
        model.confirmSafe()
        guard let session = model.commute else { return XCTFail("no session") }
        XCTAssertNil(model.checkIn)
        XCTAssertEqual(session.phase, .enRoute)
        XCTAssertEqual(session.crossTrack, 0)
        XCTAssertTrue(session.detour.isEmpty)
        XCTAssertEqual(session.travelled, 0)
        XCTAssertFalse(session.anomalyRaised)
        XCTAssertEqual(session.checkInsAnswered, 1)
        assertClose(session.path[0], here)
        XCTAssertEqual(session.pathLength, Geo.length(session.path), accuracy: 1e-9)
        XCTAssertEqual(session.events.first?.text, "Route recalculated from the current location")
        model.run(seconds: 200) { model.commute?.phase == .arrived }
        XCTAssertEqual(model.commute?.phase, .arrived)
        assertClose(model.commute?.position ?? .zero, model.world.nodes[session.destinationNode], accuracy: 0.6)
    }

    func testAMissedCheckInRaisesAnSOS() {
        let model = offRouteModel()
        let elapsed = model.run(seconds: 40) { model.sos != nil }
        XCTAssertEqual(elapsed, CheckInPrompt.window, accuracy: 0.2)
        XCTAssertNil(model.checkIn)
        XCTAssertEqual(model.sos?.trigger, .offRoute)
        XCTAssertEqual(model.alerts.count, 1)
        XCTAssertEqual(model.commute?.alertsRaised, 1)
        XCTAssertEqual(model.sos?.contactNames, ["Amma", "Rohan Rao", "Kavya Menon"])
        XCTAssertEqual(model.sos?.dispatchMillis, 410)
        XCTAssertFalse(model.sos?.locationName.isEmpty ?? true)
        assertClose(model.sos?.location ?? .zero, model.commute?.position ?? CGPoint(x: -1, y: -1))
        XCTAssertTrue(texts(model).contains { $0.hasPrefix("SOS raised (Off Route)") })
    }

    func testStandingDownAfterAnSOSResumesTheTrip() {
        let model = offRouteModel()
        model.run(seconds: 40) { model.sos != nil }
        model.resolveSOS()
        XCTAssertNil(model.sos)
        XCTAssertEqual(model.alerts.first?.resolved, true)
        XCTAssertEqual(model.commute?.phase, .enRoute)
        model.run(seconds: 200) { model.commute?.phase == .arrived }
        XCTAssertEqual(model.commute?.phase, .arrived)
    }

    // MARK: Dwell rule

    func testStoppingInAHighRiskZoneRaisesACheckIn() {
        let model = AppModel.planned(kind: .fastest)
        model.startCommute()
        model.run(seconds: 6)
        XCTAssertGreaterThanOrEqual(model.commute?.currentRisk ?? 0, Router.riskThreshold)
        XCTAssertEqual(model.commute?.currentTier, .highRisk)
        model.toggleStop()
        XCTAssertEqual(model.commute?.phase, .stopped)
        let position = model.commute?.position ?? .zero
        let elapsed = model.run(seconds: 20) { model.checkIn != nil }
        XCTAssertEqual(elapsed, AppModel.dwellLimit / AppModel.timeScale, accuracy: 0.2)
        XCTAssertEqual(model.checkIn?.reason, .dwell(seconds: 180))
        XCTAssertGreaterThanOrEqual(model.commute?.dwell ?? 0, AppModel.dwellLimit)
        assertClose(model.commute?.position ?? .zero, position)
        model.confirmSafe()
        XCTAssertEqual(model.commute?.phase, .enRoute)
        XCTAssertEqual(model.commute?.dwell, 0)
        model.run(seconds: 120) { model.commute?.phase == .arrived }
        XCTAssertEqual(model.commute?.phase, .arrived)
    }

    func testStoppingInASafeZoneRaisesNothing() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 3)
        XCTAssertLessThan(model.commute?.currentRisk ?? 1, Router.riskThreshold)
        model.toggleStop()
        model.run(seconds: 15)
        XCTAssertNil(model.checkIn)
        XCTAssertGreaterThan(model.commute?.dwell ?? 0, AppModel.dwellLimit)
        model.toggleStop()
        XCTAssertEqual(model.commute?.phase, .enRoute)
        XCTAssertEqual(model.commute?.dwell, 0)
    }

    func testAMissedDwellCheckInRaisesAnSOS() {
        let model = AppModel.planned(kind: .fastest)
        model.startCommute()
        model.run(seconds: 6)
        model.toggleStop()
        model.run(seconds: 20) { model.checkIn != nil }
        model.run(seconds: 40) { model.sos != nil }
        XCTAssertEqual(model.sos?.trigger, .checkInTimeout)
        model.resolveSOS()
        XCTAssertEqual(model.commute?.phase, .enRoute)
    }

    func testToggleStopWithoutATrip() {
        let model = AppModel()
        model.toggleStop()
        model.resumeFromStop()
        model.recalculateRoute()
        XCTAssertNil(model.commute)
    }

    // MARK: Manual SOS on a trip

    func testManualSOSDoesNotStopTheCab() {
        let model = AppModel.planned()
        model.startCommute()
        model.run(seconds: 2)
        model.raiseSOS(.manual)
        let travelled = model.commute?.travelled ?? 0
        model.run(seconds: 2)
        XCTAssertGreaterThan(model.commute?.travelled ?? 0, travelled)
        XCTAssertEqual(model.commute?.phase, .enRoute)
        model.resolveSOS()
        XCTAssertEqual(model.commute?.phase, .enRoute)
        XCTAssertEqual(model.commute?.alertsRaised, 1)
    }
}
