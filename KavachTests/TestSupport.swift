import XCTest
import CoreGraphics
@testable import Kavach

/// One city, risk model and router shared by the tests that only read them.
enum Fixture {
    static let world = CityWorld()
    static let risk = RiskModel(world: world, pins: [])
    static let router = Router(world: world, model: risk)

    /// The start and end junctions of an evaluation corridor.
    static func ends(of corridor: Int) -> (start: Int, goal: Int) {
        let c = world.corridors[corridor]
        return (world.places[c.origin].node, world.places[c.destination].node)
    }
}

extension AppModel {
    /// Advances the simulation in 30 Hz steps for `seconds`, or until `stop` returns true.
    @discardableResult
    func run(seconds: Double, until stop: () -> Bool = { false }) -> Double {
        var elapsed = 0.0
        let step = 1.0 / 30.0
        while elapsed < seconds {
            tick(step)
            elapsed += step
            if stop() { break }
        }
        return elapsed
    }

    /// Waits, without blocking the main actor, until `done` returns true. Returns false on timeout.
    @discardableResult
    func wait(upTo seconds: Double, until done: () -> Bool) async -> Bool {
        let start = Date()
        while !done() {
            if Date().timeIntervalSince(start) > seconds { return false }
            await pause(0.03)
        }
        return true
    }

    /// A signed in model with the route plan for the first corridor ready.
    static func planned(kind: RouteKind = .safest) -> AppModel {
        let model = AppModel()
        model.isSignedIn = true
        model.plan = model.computePlan()
        model.planStage = 6
        model.selectedKind = kind
        return model
    }
}

func assertClose(_ a: CGPoint, _ b: CGPoint, accuracy: Double = 1e-6, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(Double(a.x), Double(b.x), accuracy: accuracy, file: file, line: line)
    XCTAssertEqual(Double(a.y), Double(b.y), accuracy: accuracy, file: file, line: line)
}
