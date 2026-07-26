import XCTest

@testable import Glider

/// The iPhone chord pads: left thumb holds back, right thumb holds forward,
/// and either held thumb can slide upward to add fire or downward to add
/// energize. A quick tap between the pads pauses.
final class TouchZoneTests: XCTestCase {
    // 1000x500 -> the game fills the height and is 748.5 points wide. The
    // 0.17 thumb-width floor makes padWidth 170.
    private let layout = TouchLayout.standard(for: CGSize(width: 1000, height: 500))

    func testGameFrameUsesTheLargestAspectFitScale() {
        let phoneSize = CGSize(width: 874, height: 402)
        let phoneLayout = TouchLayout.standard(for: phoneSize)
        XCTAssertEqual(phoneLayout.gameSize.height, phoneSize.height, accuracy: 0.0001)
        XCTAssertGreaterThan(phoneLayout.gameSize.width, 600)
        XCTAssertEqual(
            phoneLayout.gameSize.width / phoneLayout.gameSize.height,
            CGFloat(GC.roomWide) / CGFloat(GC.tileHigh + GC.scoreboardTall),
            accuracy: 0.0001)
    }

    func testLeftPadIsBackAndRightPadIsForwardAtEveryHeight() {
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 20)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 250)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 480)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 20)), .moveRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 250)), .moveRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 480)), .moveRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 500, y: 250)), .center)
    }

    func testForwardThumbSlidesBetweenMovementFireAndEnergize() {
        var state = TouchZoneState()
        state.touchBegan("right", at: CGPoint(x: 950, y: 250), in: layout)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.fireHeld)
        XCTAssertFalse(state.energizeHeld)

        XCTAssertTrue(state.touchMoved("right", to: CGPoint(x: 950, y: 60), in: layout))
        XCTAssertTrue(state.moveRightHeld, "Sliding to fire must keep forward held")
        XCTAssertTrue(state.fireHeld)
        XCTAssertFalse(state.energizeHeld)

        XCTAssertTrue(state.touchMoved("right", to: CGPoint(x: 950, y: 450), in: layout))
        XCTAssertTrue(state.moveRightHeld, "Sliding to energize must keep forward held")
        XCTAssertFalse(state.fireHeld)
        XCTAssertTrue(state.energizeHeld)
    }

    func testBackThumbCanChordBothActionsToo() {
        var state = TouchZoneState()
        state.touchBegan("left", at: CGPoint(x: 40, y: 60), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.fireHeld)

        state.touchMoved("left", to: CGPoint(x: 40, y: 250), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertFalse(state.fireHeld)
        XCTAssertFalse(state.energizeHeld)

        state.touchMoved("left", to: CGPoint(x: 40, y: 450), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.energizeHeld)
    }

    func testTwoThumbDirectionsAndActionsCoexist() {
        var state = TouchZoneState()
        state.touchBegan("left", at: CGPoint(x: 40, y: 60), in: layout)
        state.touchBegan("right", at: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertTrue(state.fireHeld)
        XCTAssertTrue(state.energizeHeld)

        state.touchEnded("left")
        XCTAssertFalse(state.moveLeftHeld)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.fireHeld)
        XCTAssertTrue(state.energizeHeld)
    }

    /// A thumb that wanders inward stays bound to the side where it began;
    /// its vertical slide can still add an action.
    func testDriftingOffThePadKeepsDirectionAndCanChord() {
        var state = TouchZoneState()
        state.touchBegan("right", at: CGPoint(x: 950, y: 250), in: layout)
        state.touchMoved("right", to: CGPoint(x: 600, y: 450), in: layout)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertTrue(state.energizeHeld)
        state.touchEnded("right")
        XCTAssertFalse(state.moveRightHeld)
        XCTAssertFalse(state.energizeHeld)
    }

    /// A touch that starts in the middle never becomes a control, however
    /// far it slides.
    func testCenterTouchNeverDrivesAControl() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 500, y: 250), in: layout)
        state.touchMoved("a", to: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertEqual(state.activeZones, [])
    }

    func testQuickCenterTapPausesButRestingFingerDoesNot() {
        var state = TouchZoneState()
        state.touchBegan("tap", at: CGPoint(x: 500, y: 250), in: layout, at: 10)
        XCTAssertTrue(state.touchEnded("tap", at: 10.1).wasPauseTap)

        state.touchBegan("rest", at: CGPoint(x: 500, y: 250), in: layout, at: 20)
        XCTAssertFalse(state.touchEnded("rest", at: 25).wasPauseTap)

        state.touchBegan("swipe", at: CGPoint(x: 500, y: 250), in: layout, at: 30)
        state.touchMoved("swipe", to: CGPoint(x: 620, y: 250), in: layout)
        XCTAssertFalse(state.touchEnded("swipe", at: 30.1).wasPauseTap)

        state.touchBegan("pad", at: CGPoint(x: 40, y: 250), in: layout, at: 40)
        XCTAssertFalse(state.touchEnded("pad", at: 40.1).wasPauseTap)
    }

    func testTwoFingersOnOneSideReleaseIndependently() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 40, y: 250), in: layout)
        state.touchBegan("b", at: CGPoint(x: 60, y: 250), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("a")
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("b")
        XCTAssertFalse(state.moveLeftHeld)
    }
}
