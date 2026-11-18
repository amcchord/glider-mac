import GameController
import XCTest
@testable import Glider

final class GameControllerTests: XCTestCase {
    @MainActor func testControllerTargetsOnlyTheActiveWindowAndRequiresReleaseAfterPause() throws {
        let controller = GCController.withExtendedGamepad()
        let pad = try XCTUnwrap(controller.extendedGamepad)
        let input = GameControllerInput(controllers: { [controller] }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let first = try XCTUnwrap(GameSession(bundle: bundle))
        let second = try XCTUnwrap(GameSession(bundle: bundle))
        first.phase = .playing
        second.phase = .playing
        input.attach(session: first)
        pad.dpad.xAxis.setValue(1)
        pad.leftTrigger.setValue(1)
        pad.leftShoulder.setValue(1)
        input.controllerChanged()
        XCTAssertTrue(first.play.input.rightHeld)
        XCTAssertFalse(first.play.input.leftHeld)
        XCTAssertTrue(first.play.input.batteryHeld)
        XCTAssertTrue(first.play.input.bandHeld)
        first.togglePause()
        first.phase = .playing
        input.controllerChanged()
        XCTAssertFalse(first.play.input.rightHeld)
        XCTAssertFalse(first.play.input.batteryHeld)
        input.attach(session: second)
        input.detach(session: first)
        pad.dpad.xAxis.setValue(0)
        pad.leftTrigger.setValue(0)
        pad.leftShoulder.setValue(0)
        input.controllerChanged()
        pad.dpad.xAxis.setValue(-1)
        input.controllerChanged()
        XCTAssertTrue(second.play.input.leftHeld)
        XCTAssertFalse(first.play.input.leftHeld)
        input.detach(session: second)
        XCTAssertFalse(second.play.input.leftHeld)
    }
}
