import XCTest

@testable import Glider

/// The iPhone thumb-pad layout: each side edge is a pad as wide as the
/// pillarbox beside the game screen. The left pad steers (outer half LEFT,
/// inner half RIGHT), the right pad acts (upper part FIRE, lower part
/// ENERGIZE), and a quick tap in the middle pauses.
final class TouchZoneTests: XCTestCase {
    // 1000x500 at 3x -> the game uses a 4-physical-pixel scale and is
    // 682.67 points wide. The 0.17 thumb-width floor makes padWidth 170:
    // left pad 0...170 split at 85, right pad 830...1000 split at y = 210.
    private let layout = TouchLayout.standard(
        for: CGSize(width: 1000, height: 500), displayScale: 3)

    func testGameFrameUsesIntegerPhysicalPixelScaling() {
        // iPhone 17 simulator in landscape: a 3x screen can show every
        // original game pixel as exactly 3x3 physical pixels.
        let phoneSize = CGSize(width: 874, height: 402)
        let phoneScale: CGFloat = 3
        let phoneLayout = TouchLayout.standard(for: phoneSize, displayScale: phoneScale)
        XCTAssertEqual(phoneLayout.gameSize, CGSize(width: 512, height: 342))
        XCTAssertEqual(phoneLayout.padWidth, 181)

        // A larger container selects the largest whole physical scale that
        // fits. Its point dimensions may be fractional, but source pixels
        // remain equal-sized 4x4 blocks on the display.
        let physicalWidth = layout.gameSize.width * 3
        let physicalHeight = layout.gameSize.height * 3
        XCTAssertEqual(physicalWidth / CGFloat(GC.roomWide), 4, accuracy: 0.0001)
        XCTAssertEqual(
            physicalHeight / CGFloat(GC.tileHigh + GC.scoreboardTall), 4, accuracy: 0.0001)
    }

    func testZoneLayout() {
        // Left pad: x < 170, split at 85.
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 250)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 140, y: 250)), .moveRight)
        // Right pad: x > 830, split at y = 210.
        XCTAssertEqual(layout.zone(at: CGPoint(x: 950, y: 100)), .fire)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 950, y: 400)), .energize)
        // Everything between the pads is the pause area.
        XCTAssertEqual(layout.zone(at: CGPoint(x: 500, y: 250)), .center)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 500, y: 10)), .center)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 500, y: 490)), .center)
    }

    func testPadsCoverFullHeightIncludingCorners() {
        // Thumbs sit in the bottom corners; both corners of a pad must
        // work, at any height.
        XCTAssertEqual(layout.zone(at: CGPoint(x: 10, y: 10)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 10, y: 490)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 990, y: 10)), .fire)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 990, y: 490)), .energize)
    }

    /// The whole point of the layout: one thumb steers while the other
    /// energizes or fires, in every combination.
    func testMoveCombinesWithEnergizeAndFire() {
        var state = TouchZoneState()
        state.touchBegan("left", at: CGPoint(x: 40, y: 450), in: layout)
        state.touchBegan("right", at: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.energizeHeld)
        XCTAssertFalse(state.fireHeld)

        // Slide the action thumb up onto FIRE; the steer hold is untouched.
        state.touchMoved("right", to: CGPoint(x: 950, y: 100), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.fireHeld)
        XCTAssertFalse(state.energizeHeld)

        // And a third finger can hold energize at the same time.
        state.touchBegan("third", at: CGPoint(x: 960, y: 480), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.fireHeld)
        XCTAssertTrue(state.energizeHeld)
    }

    func testSlidingBetweenLeftAndRightWithoutLifting() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 40, y: 400), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.touchMoved("a", to: CGPoint(x: 140, y: 400), in: layout))
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.moveLeftHeld)
        XCTAssertTrue(state.touchMoved("a", to: CGPoint(x: 40, y: 400), in: layout))
        XCTAssertTrue(state.moveLeftHeld)
    }

    /// A thumb that wanders off its pad must keep holding what it held -
    /// losing thrust because a finger drifted 10 px inward is maddening.
    func testDriftingOffThePadKeepsTheHold() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertTrue(state.energizeHeld)
        state.touchMoved("a", to: CGPoint(x: 600, y: 450), in: layout)
        XCTAssertTrue(state.energizeHeld)
        state.touchEnded("a")
        XCTAssertFalse(state.energizeHeld)
    }

    /// A touch that starts in the middle never becomes a control, however
    /// far it slides.
    func testCenterTouchNeverDrivesAControl() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 500, y: 250), in: layout)
        state.touchMoved("a", to: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertEqual(state.activeZones, [])
        XCTAssertFalse(state.energizeHeld)
    }

    func testQuickCenterTapPausesButRestingFingerDoesNot() {
        var state = TouchZoneState()
        state.touchBegan("tap", at: CGPoint(x: 500, y: 250), in: layout, at: 10)
        XCTAssertTrue(state.touchEnded("tap", at: 10.1).wasPauseTap)

        state.touchBegan("rest", at: CGPoint(x: 500, y: 250), in: layout, at: 20)
        XCTAssertFalse(state.touchEnded("rest", at: 25).wasPauseTap)

        // A tap that wanders is a swipe, not a pause.
        state.touchBegan("swipe", at: CGPoint(x: 500, y: 250), in: layout, at: 30)
        state.touchMoved("swipe", to: CGPoint(x: 620, y: 250), in: layout)
        XCTAssertFalse(state.touchEnded("swipe", at: 30.1).wasPauseTap)

        // And a release on a control pad is never a pause.
        state.touchBegan("pad", at: CGPoint(x: 40, y: 250), in: layout, at: 40)
        XCTAssertFalse(state.touchEnded("pad", at: 40.1).wasPauseTap)
    }

    func testTwoFingersInSameZone() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 40, y: 100), in: layout)
        state.touchBegan("b", at: CGPoint(x: 60, y: 400), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("a")
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("b")
        XCTAssertFalse(state.moveLeftHeld)
    }
}
