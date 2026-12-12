import XCTest
import SwiftUI
@testable import Kavach

@MainActor
final class FormatTests: XCTestCase {
    func testMinutes() {
        XCTAssertEqual(Format.minutes(9.87), "9.9 min")
        XCTAssertEqual(Format.minutes(18.4), "18.4 min")
        XCTAssertEqual(Format.minutes(120), "120 min")
    }

    func testDistance() {
        XCTAssertEqual(Format.km(950), "950 m")
        XCTAssertEqual(Format.km(1000), "1.0 km")
        XCTAssertEqual(Format.km(2820), "2.8 km")
    }

    func testRiskAndPercent() {
        XCTAssertEqual(Format.risk(0.254), "0.25")
        XCTAssertEqual(Format.risk(0.7), "0.70")
        XCTAssertEqual(Format.percent(0.64), "64%")
        XCTAssertEqual(Format.percent(0), "0%")
    }

    func testClock() {
        XCTAssertEqual(Format.clock(0), "0:00")
        XCTAssertEqual(Format.clock(75), "1:15")
        XCTAssertEqual(Format.clock(599.6), "10:00")
        XCTAssertEqual(Format.clock(-5), "0:00")
    }
}

@MainActor
final class MapGeometryTests: XCTestCase {
    private let city = CGRect(x: 0, y: 0, width: 6000, height: 6000)

    func testViewportIsFullyVisible() {
        let transform = MapTransform(size: CGSize(width: 400, height: 800), viewport: city)
        XCTAssertEqual(transform.scale, 400.0 / 6000.0, accuracy: 1e-12)
        assertClose(transform.view(CGPoint(x: 3000, y: 3000)), CGPoint(x: 200, y: 400))
        assertClose(transform.view(CGPoint(x: 0, y: 3000)), CGPoint(x: 0, y: 400))
        assertClose(transform.view(CGPoint(x: 6000, y: 3000)), CGPoint(x: 400, y: 400))
    }

    func testViewAndWorldAreInverse() {
        let transform = MapTransform(size: CGSize(width: 402, height: 310),
                                     viewport: CGRect(x: 1200, y: 400, width: 2100, height: 2600))
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 1234.5, y: 987.6), CGPoint(x: 6000, y: 6000)] {
            assertClose(transform.world(transform.view(point)), point, accuracy: 1e-6)
        }
    }

    func testAffineMatchesView() {
        let transform = MapTransform(size: CGSize(width: 300, height: 300),
                                     viewport: CGRect(x: 500, y: 500, width: 1500, height: 1500))
        let point = CGPoint(x: 900, y: 1700)
        assertClose(point.applying(transform.affine), transform.view(point), accuracy: 1e-9)
    }

    func testEmptyViewportStaysFinite() {
        let transform = MapTransform(size: CGSize(width: 300, height: 300), viewport: .zero)
        let point = transform.view(CGPoint(x: 10, y: 10))
        XCTAssertTrue(point.x.isFinite && point.y.isFinite)
        XCTAssertGreaterThan(transform.scale, 0)
    }

    func testViewportFittingPoints() {
        let points = [CGPoint(x: 1000, y: 1000), CGPoint(x: 4000, y: 2000)]
        let box = MapScene.viewport(fitting: points, pad: 0.2)
        for point in points { XCTAssertTrue(box.contains(point)) }
        XCTAssertEqual(Double(box.midX), 2500, accuracy: 1e-9)
        XCTAssertEqual(Double(box.midY), 1500, accuracy: 1e-9)
        XCTAssertEqual(Double(box.width), 3000 * 1.4, accuracy: 1e-9)
        XCTAssertEqual(Double(box.height), 1500, accuracy: 1e-9)
    }

    func testViewportHasAMinimumSpan() {
        let box = MapScene.viewport(fitting: [CGPoint(x: 100, y: 100)], minSpan: 900)
        XCTAssertEqual(Double(box.width), 900, accuracy: 1e-9)
        XCTAssertEqual(Double(box.height), 900, accuracy: 1e-9)
    }

    func testViewportWithoutPointsShowsTheCity() {
        XCTAssertEqual(MapScene.viewport(fitting: []), city)
        XCTAssertEqual(MapScene().viewport, city)
    }

    func testViewportAroundAPoint() {
        let box = MapScene.viewport(around: CGPoint(x: 2000, y: 3000), span: 1000)
        XCTAssertEqual(box, CGRect(x: 1500, y: 2500, width: 1000, height: 1000))
    }
}

@MainActor
final class PaletteTests: XCTestCase {
    func testRiskColoursFollowTheScale() {
        XCTAssertEqual(Palette.risk(0.10), Palette.safe)
        XCTAssertEqual(Palette.risk(0.40), Palette.blue)
        XCTAssertEqual(Palette.risk(0.55), Palette.amber)
        XCTAssertEqual(Palette.risk(0.80), Palette.coral)
    }

    func testTierColoursAreDistinct() {
        let colours = RiskTier.allCases.map { Palette.tier($0) }
        XCTAssertEqual(Set(colours).count, 4)
        XCTAssertEqual(colours.first, Palette.safe)
        XCTAssertEqual(colours.last, Palette.coral)
    }

    func testPinAndEventColours() {
        XCTAssertEqual(Palette.pin(.safeSpot), Palette.safe)
        XCTAssertEqual(Palette.pin(.poorLighting), Palette.amber)
        XCTAssertEqual(Palette.pin(.deserted), Palette.coral)
        XCTAssertEqual(Palette.level(.good), Palette.safe)
        XCTAssertEqual(Palette.level(.warn), Palette.amber)
        XCTAssertEqual(Palette.level(.alert), Palette.coral)
    }
}
