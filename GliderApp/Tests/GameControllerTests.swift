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

    @MainActor func testAnalogTriggerThresholdPreventsHairTriggerEnergize() throws {
        let controller = GCController.withExtendedGamepad()
        let pad = try XCTUnwrap(controller.extendedGamepad)
        let input = GameControllerInput(controllers: { [controller] }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        session.phase = .playing
        input.attach(session: session)

        pad.leftTrigger.setValue(0.15)
        pad.rightTrigger.setValue(0.20)
        input.controllerChanged()
        XCTAssertFalse(session.play.input.batteryHeld)

        pad.rightTrigger.setValue(0.35)
        input.controllerChanged()
        XCTAssertTrue(session.play.input.batteryHeld)
        XCTAssertTrue(session.play.input.rightHeld)
        input.detach(session: session)
    }

    @MainActor func testDisconnectAutoPausesActiveFlightAndClearsInput() throws {
        let controller = GCController.withExtendedGamepad()
        let pad = try XCTUnwrap(controller.extendedGamepad)
        var connected: [GCController] = [controller]
        let input = GameControllerInput(controllers: { connected }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        session.startNewGame()
        session.beginPlay()
        input.attach(session: session)

        pad.dpad.xAxis.setValue(1)
        input.controllerChanged()
        XCTAssertTrue(session.play.input.rightHeld)

        connected = []
        input.handleControllerDisconnected()
        XCTAssertFalse(session.play.input.rightHeld)
        guard case .paused = session.phase else {
            return XCTFail("Expected disconnect during flight to pause the session")
        }
        input.detach(session: session)
    }

    @MainActor func testReattachRefreshesShowZonesClosureAndCombinesMultipleControllers() throws {
        let first = GCController.withExtendedGamepad()
        let second = GCController.withExtendedGamepad()
        let pad1 = try XCTUnwrap(first.extendedGamepad)
        let pad2 = try XCTUnwrap(second.extendedGamepad)
        let input = GameControllerInput(controllers: { [first, second] }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        session.phase = .playing

        var staleCount = 0
        var freshZones = Set<TouchZone>()
        input.attach(session: session) { _ in staleCount += 1 }
        let beforeReattach = staleCount
        input.attach(session: session) { zones in freshZones = zones }

        pad1.dpad.xAxis.setValue(-1)
        pad2.rightShoulder.setValue(1)
        input.controllerChanged()

        XCTAssertEqual(staleCount, beforeReattach)
        XCTAssertEqual(freshZones, [.moveLeft, .fireRight])
        XCTAssertTrue(session.play.input.leftHeld)
        XCTAssertTrue(session.play.input.bandHeld)
        input.detach(session: session)
    }

    @MainActor func testMenuActionsNavigateMenusAndProtectGameOver() throws {
        let controller = GCController.withExtendedGamepad()
        let input = GameControllerInput(controllers: { [controller] }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        session.startNewGame()
        input.attach(session: session)

        session.phase = .gameOver(.died, score: 4500)
        input.dispatchMenuAction(.menu)
        input.dispatchMenuAction(.confirm)
        input.dispatchMenuAction(.cancel)
        guard case let .gameOver(.died, score) = session.phase else {
            return XCTFail("Menu actions without an explicit handler must never discard game over")
        }
        XCTAssertEqual(score, 4500)

        var received: [GameControllerMenuAction] = []
        input.onMenuAction = { action in
            received.append(action)
            return true
        }
        input.dispatchMenuAction(.down)
        input.dispatchMenuAction(.confirm)
        XCTAssertEqual(received, [.down, .confirm])

        input.onMenuAction = nil
        session.phase = .paused
        input.dispatchMenuAction(.cancel)
        guard case .playing = session.phase else {
            return XCTFail("Cancel fallback should resume from paused")
        }
        session.togglePause()
        input.detach(session: session)
    }

    @MainActor func testConfirmFromPausedBlocksEnergizeUntilButtonRelease() throws {
        let controller = GCController.withExtendedGamepad()
        let pad = try XCTUnwrap(controller.extendedGamepad)
        let input = GameControllerInput(controllers: { [controller] }, observeConnections: false)
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        session.startNewGame()
        session.beginPlay()
        session.togglePause()
        input.attach(session: session)

        // Pressing A while paused resumes play via menu action, then controllerChanged
        // runs on the same event while A is still held. Energize must stay blocked.
        pad.buttonA.setValue(1)
        input.dispatchMenuAction(.confirm)
        guard case .playing = session.phase else {
            return XCTFail("Expected confirm on pause to resume play")
        }
        input.controllerChanged()
        XCTAssertFalse(session.play.input.batteryHeld, "Confirm button A must not leak energize into frame 1")

        // Releasing and pressing A again activates energize normally.
        pad.buttonA.setValue(0)
        input.controllerChanged()
        pad.buttonA.setValue(1)
        input.controllerChanged()
        XCTAssertTrue(session.play.input.batteryHeld)
        input.detach(session: session)
    }
}
