import XCTest

@testable import Glider

/// The iPhone tap-zone layout: top/bottom 20% rows energize/fire (full
/// width, so the panel corners where their labels sit count), left/right
/// 20% columns move, middle pauses.
final class TouchZoneTests: XCTestCase {
    private let size = CGSize(width: 1000, height: 500)

    func testZoneLayout() {
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 50, y: 250), in: size), .moveLeft)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 950, y: 250), in: size), .moveRight)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 500, y: 30), in: size), .energize)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 500, y: 470), in: size), .fire)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 500, y: 250), in: size), .center)
    }

    func testCornersBelongToEnergizeAndFire() {
        // The ENERGIZE and FIRE labels sit at the top and bottom of the
        // side panels; touches there must trigger those actions.
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 10, y: 10), in: size), .energize)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 990, y: 10), in: size), .energize)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 10, y: 490), in: size), .fire)
        XCTAssertEqual(TouchZoneMap.zone(at: CGPoint(x: 990, y: 490), in: size), .fire)
    }

    func testTouchesBindToZoneAtTouchDown() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 950, y: 250), in: size)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.energizeHeld)

        // A second finger taps energize while the first keeps holding right.
        state.touchBegan("b", at: CGPoint(x: 500, y: 30), in: size)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertTrue(state.energizeHeld)

        state.touchEnded("b")
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.energizeHeld)

        state.touchEnded("a")
        XCTAssertEqual(state.activeZones, [])
    }

    func testTwoFingersInSameZone() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 50, y: 100), in: size)
        state.touchBegan("b", at: CGPoint(x: 100, y: 400), in: size)
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("a")
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("b")
        XCTAssertFalse(state.moveLeftHeld)
    }
}
