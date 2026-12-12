import XCTest
import CoreGraphics
@testable import Kavach

final class GeometryTests: XCTestCase {
    // MARK: Random generator

    func testSeededRNGIsDeterministic() {
        var a = SeededRNG(seed: 42)
        var b = SeededRNG(seed: 42)
        for _ in 0..<50 { XCTAssertEqual(a.next(), b.next()) }
    }

    func testSeededRNGDiffersBySeed() {
        var a = SeededRNG(seed: 1)
        var b = SeededRNG(seed: 2)
        let first = (0..<8).map { _ in a.next() }
        let second = (0..<8).map { _ in b.next() }
        XCTAssertNotEqual(first, second)
    }

    func testUnitStaysInHalfOpenRange() {
        var rng = SeededRNG(seed: 7)
        for _ in 0..<2000 {
            let value = rng.unit()
            XCTAssertGreaterThanOrEqual(value, 0)
            XCTAssertLessThan(value, 1)
        }
    }

    func testRangeStaysInsideBounds() {
        var rng = SeededRNG(seed: 9)
        for _ in 0..<1000 {
            let value = rng.range(-30, 30)
            XCTAssertGreaterThanOrEqual(value, -30)
            XCTAssertLessThan(value, 30)
        }
    }

    // MARK: Distances

    func testDistance() {
        XCTAssertEqual(Geo.dist(CGPoint(x: 0, y: 0), CGPoint(x: 3, y: 4)), 5, accuracy: 1e-9)
        XCTAssertEqual(Geo.dist(CGPoint(x: 2, y: 2), CGPoint(x: 2, y: 2)), 0, accuracy: 1e-9)
    }

    func testLerp() {
        let a = CGPoint(x: 0, y: 10), b = CGPoint(x: 100, y: 30)
        assertClose(Geo.lerp(a, b, 0), a)
        assertClose(Geo.lerp(a, b, 1), b)
        assertClose(Geo.lerp(a, b, 0.25), CGPoint(x: 25, y: 15))
    }

    func testDistanceToSegmentInsideAndBeyondEnds() {
        let a = CGPoint(x: 0, y: 0), b = CGPoint(x: 10, y: 0)
        XCTAssertEqual(Geo.distToSegment(CGPoint(x: 5, y: 3), a, b), 3, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToSegment(CGPoint(x: -4, y: 3), a, b), 5, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToSegment(CGPoint(x: 13, y: 4), a, b), 5, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToSegment(CGPoint(x: 7, y: 0), a, b), 0, accuracy: 1e-9)
    }

    func testDistanceToZeroLengthSegment() {
        let a = CGPoint(x: 2, y: 2)
        XCTAssertEqual(Geo.distToSegment(CGPoint(x: 5, y: 6), a, a), 5, accuracy: 1e-9)
    }

    func testDistanceToPolyline() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)]
        XCTAssertEqual(Geo.distToPolyline(CGPoint(x: 5, y: 2), line), 2, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToPolyline(CGPoint(x: 13, y: 5), line), 3, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToPolyline(CGPoint(x: 10, y: 10), line), 0, accuracy: 1e-9)
    }

    func testDistanceToPolylineWithFewerThanTwoPoints() {
        XCTAssertEqual(Geo.distToPolyline(CGPoint(x: 3, y: 4), [CGPoint.zero]), 5, accuracy: 1e-9)
        XCTAssertEqual(Geo.distToPolyline(CGPoint(x: 3, y: 4), []), .infinity)
    }

    // MARK: Polylines

    func testLength() {
        XCTAssertEqual(Geo.length([]), 0)
        XCTAssertEqual(Geo.length([CGPoint(x: 1, y: 1)]), 0)
        XCTAssertEqual(Geo.length([CGPoint(x: 0, y: 0), CGPoint(x: 3, y: 4), CGPoint(x: 3, y: 14)]), 15, accuracy: 1e-9)
    }

    func testPointOnPolyline() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)]
        assertClose(Geo.point(on: line, at: 0).point, CGPoint(x: 0, y: 0))
        assertClose(Geo.point(on: line, at: 4).point, CGPoint(x: 4, y: 0))
        assertClose(Geo.point(on: line, at: 15).point, CGPoint(x: 10, y: 5))
        XCTAssertEqual(Geo.point(on: line, at: 4).heading, 0, accuracy: 1e-9)
        XCTAssertEqual(Geo.point(on: line, at: 15).heading, .pi / 2, accuracy: 1e-9)
    }

    func testPointOnPolylineClampsToEnds() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)]
        assertClose(Geo.point(on: line, at: -5).point, CGPoint(x: 0, y: 0))
        assertClose(Geo.point(on: line, at: 500).point, CGPoint(x: 10, y: 0))
    }

    func testPointOnDegeneratePolyline() {
        assertClose(Geo.point(on: [], at: 3).point, .zero)
        assertClose(Geo.point(on: [CGPoint(x: 7, y: 8)], at: 3).point, CGPoint(x: 7, y: 8))
    }

    func testResampleSpacingAndEnds() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 120, y: 0)]
        let samples = Geo.resample(line, every: 50)
        XCTAssertEqual(samples.count, 4)
        assertClose(samples[0], CGPoint(x: 0, y: 0))
        assertClose(samples[1], CGPoint(x: 50, y: 0))
        assertClose(samples[2], CGPoint(x: 100, y: 0))
        assertClose(samples[3], CGPoint(x: 120, y: 0))
    }

    func testResampleLeavesDegenerateInputAlone() {
        let single = [CGPoint(x: 4, y: 4)]
        XCTAssertEqual(Geo.resample(single, every: 50), single)
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)]
        XCTAssertEqual(Geo.resample(line, every: 0), line)
    }

    func testBounds() {
        let box = Geo.bounds([CGPoint(x: 3, y: 9), CGPoint(x: -2, y: 4), CGPoint(x: 8, y: 6)])
        XCTAssertEqual(box, CGRect(x: -2, y: 4, width: 10, height: 5))
        XCTAssertEqual(Geo.bounds([]), .zero)
    }

    // MARK: Heap

    func testMinHeapPopsInCostOrder() {
        var heap = MinHeap()
        XCTAssertTrue(heap.isEmpty)
        let costs: [Double] = [5, 1, 9, 3, 7, 2, 8, 0.5, 6, 4]
        for (index, cost) in costs.enumerated() { heap.push(cost, index) }
        XCTAssertFalse(heap.isEmpty)
        var popped: [Double] = []
        while let top = heap.pop() { popped.append(top.cost) }
        XCTAssertEqual(popped, costs.sorted())
        XCTAssertTrue(heap.isEmpty)
        XCTAssertNil(heap.pop())
    }

    func testMinHeapKeepsNodeWithItsCost() {
        var heap = MinHeap()
        heap.push(2.5, 11)
        heap.push(1.5, 22)
        XCTAssertEqual(heap.pop()?.node, 22)
        XCTAssertEqual(heap.pop()?.node, 11)
    }
}
