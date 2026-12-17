import XCTest
@testable import Glider

final class WristControlsTests: XCTestCase {
    func testAllPadBoundaries() {
        for width: CGFloat in [162, 184, 208, 224] {
            for pad in WristControls.Pad.allCases {
                let origin = CGFloat(pad.rawValue) * width / 4
                XCTAssertEqual(WristControls.Pad.at(x: origin, width: width), pad)
                XCTAssertEqual(WristControls.Pad.at(x: origin + width / 8, width: width), pad)
            }
            XCTAssertNil(WristControls.Pad.at(x: width, width: width))
            XCTAssertNil(WristControls.Pad.at(x: -1, width: width))
        }
        XCTAssertNil(WristControls.Pad.at(x: 0, width: 0))
    }

    func testSlidingOntoActionsKeepsDirectionUntilReleased() {
        var control = WristControls()
        control.touch(.left)
        control.touch(.energize)
        XCTAssertEqual(control.input, ControlInputState(leftHeld: true, batteryHeld: true))
        control.touch(.right)
        control.touch(.fire)
        XCTAssertEqual(control.input, ControlInputState(rightHeld: true, bandHeld: true))
        control.touch(nil)
        XCTAssertEqual(control.input, ControlInputState())
        control.touch(.energize)
        XCTAssertEqual(control.input, ControlInputState(rightHeld: true, batteryHeld: true))
        control.touch(nil)
        control.touch(.fire)
        XCTAssertEqual(control.input, ControlInputState(bandHeld: true))
    }

    func testCrownAndFingerAreIndependent() {
        var control = WristControls()
        control.turn(-0.2)
        control.touch(.energize)
        XCTAssertEqual(control.input, ControlInputState(leftHeld: true, batteryHeld: true))
        control.touch(.right)
        XCTAssertEqual(control.input, ControlInputState(rightHeld: true))
        control.touch(nil)
        XCTAssertEqual(control.input, ControlInputState(leftHeld: true))
        control.turn(0.1)
        XCTAssertEqual(control.input, ControlInputState(rightHeld: true))
        control.turn(0)
        XCTAssertEqual(control.input, ControlInputState())
    }
}
