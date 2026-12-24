import XCTest
@testable import TrackCore

final class GestureTests: XCTestCase {
    func testClassify() {
        XCTAssertEqual(classify(x: 0.05, y: 0.95, edgeWidth: 0.12), .corner(.topLeft))
        XCTAssertEqual(classify(x: 0.95, y: 0.95, edgeWidth: 0.12), .corner(.topRight))
        XCTAssertEqual(classify(x: 0.05, y: 0.05, edgeWidth: 0.12), .corner(.bottomLeft))
        XCTAssertEqual(classify(x: 0.95, y: 0.05, edgeWidth: 0.12), .corner(.bottomRight))
        XCTAssertEqual(classify(x: 0.95, y: 0.5, edgeWidth: 0.12), .edge(.right))
        XCTAssertEqual(classify(x: 0.5, y: 0.95, edgeWidth: 0.12), .edge(.top))
        XCTAssertEqual(classify(x: 0.5, y: 0.05, edgeWidth: 0.12), .edge(.bottom))
        XCTAssertEqual(classify(x: 0.5, y: 0.5, edgeWidth: 0.12), .center)
        XCTAssertEqual(classify(x: 0.15, y: 0.5, edgeWidth: 0.2), .edge(.left))
    }

    private func tap(_ e: GestureEngine, x: Double, y: Double, at t: Double) -> [GestureEvent] {
        _ = e.process([Touch(id: 1, x: x, y: y)], time: t)
        return e.process([], time: t + 0.1)
    }

    func testCornerDoubleTap() {
        let e = GestureEngine()
        XCTAssertEqual(tap(e, x: 0.97, y: 0.97, at: 0), [])
        XCTAssertEqual(tap(e, x: 0.97, y: 0.97, at: 0.2), [.cornerDoubleTap(.topRight)])
        XCTAssertEqual(tap(e, x: 0.97, y: 0.97, at: 0.4), [], "third tap starts a new pair")
        XCTAssertEqual(tap(e, x: 0.03, y: 0.03, at: 0.6), [], "different corner does not pair")
        XCTAssertEqual(tap(e, x: 0.03, y: 0.03, at: 2.0), [], "too slow")
    }

    func testMultiFingerCancels() {
        let e = GestureEngine()
        _ = tap(e, x: 0.03, y: 0.97, at: 0)
        _ = e.process([Touch(id: 1, x: 0.03, y: 0.97), Touch(id: 2, x: 0.5, y: 0.5)], time: 0.2)
        XCTAssertEqual(e.process([], time: 0.25), [])
    }

    func testRightEdgeSlideAfterRest() {
        let e = GestureEngine()
        e.sensitivity = 0  // gain 0.5
        _ = e.process([Touch(id: 1, x: 0.95, y: 0.3)], time: 0)
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.95, y: 0.3)], time: 0.15), [], "rested: armed")
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.95, y: 0.31)], time: 0.16), [], "below threshold")
        let ev = e.process([Touch(id: 1, x: 0.95, y: 0.5)], time: 0.17)
        guard case .slide(.right, let d)? = ev.first else { return XCTFail("\(ev)") }
        XCTAssertEqual(d, 0.095, accuracy: 1e-9)
        XCTAssertEqual(e.process([], time: 0.5), [.slideEnded(.right)])
    }

    func testPointerMoveFromEdgeDoesNotSlide() {
        let e = GestureEngine()
        _ = e.process([Touch(id: 1, x: 0.5, y: 0.95)], time: 0)
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.52, y: 0.95)], time: 0.03), [], "moved before resting")
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.7, y: 0.95)], time: 0.2), [])
        XCTAssertEqual(e.process([], time: 0.3), [])
    }

    func testSlideEndsWhenLeavingEdge() {
        let e = GestureEngine()
        _ = e.process([Touch(id: 1, x: 0.95, y: 0.3)], time: 0)
        _ = e.process([Touch(id: 1, x: 0.95, y: 0.3)], time: 0.15)
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.95, y: 0.4)], time: 0.2).count, 1)
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.6, y: 0.5)], time: 0.25), [.slideEnded(.right)])
        XCTAssertEqual(e.process([Touch(id: 1, x: 0.6, y: 0.7)], time: 0.3), [], "no slide after leaving")
        XCTAssertEqual(e.process([], time: 0.4), [])
    }

    func testBottomEdgeNeedsDoubleTap() {
        let e = GestureEngine()
        XCTAssertEqual(tap(e, x: 0.5, y: 0.05, at: 0), [], "single tap or click does nothing")
        XCTAssertEqual(tap(e, x: 0.5, y: 0.05, at: 0.2), [.mediaTap(.playPause)])
        XCTAssertEqual(tap(e, x: 0.2, y: 0.05, at: 1), [])
        XCTAssertEqual(tap(e, x: 0.8, y: 0.05, at: 1.2), [], "different third does not pair")
        XCTAssertEqual(tap(e, x: 0.8, y: 0.05, at: 1.4), [.mediaTap(.next)])
        XCTAssertEqual(tap(e, x: 0.2, y: 0.05, at: 2), [])
        XCTAssertEqual(tap(e, x: 0.2, y: 0.05, at: 2.2), [.mediaTap(.previous)])
    }
}
