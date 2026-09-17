import XCTest
@testable import Glider

final class FlightMenuTests: XCTestCase {
    private func session() throws -> GameSession {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        return try XCTUnwrap(GameSession(bundle: bundle))
    }

    func testSecondaryPanelCannotBeDismissedByGameplayOrPauseKeys() throws {
        let game = try session()
        game.startNewGame()
        game.beginPlay()
        game.togglePause()
        game.hardwareControlsSuspended = true
        game.handleGameplayControl()
        game.handlePrimaryControl()
        game.handlePauseControl()
        guard case .paused = game.phase else { return XCTFail("Panel must keep the game paused") }
        game.hardwareControlsSuspended = false
        game.handlePrimaryControl()
        guard case .playing = game.phase else { return XCTFail("Return works again after closing the panel") }
        game.togglePause()
    }

    func testHelpCannotStartBannerBehindPanel() throws {
        let game = try session()
        game.hardwareControlsSuspended = true
        game.handleGameplayControl()
        game.handlePrimaryControl()
        game.handlePauseControl()
        guard case .banner = game.phase else { return XCTFail("Flight school must own input") }
    }

    func testNameEntryCannotRestartResults() throws {
        let game = try session()
        game.phase = .gameOver(.died, score: 1234)
        game.hardwareControlsSuspended = true
        game.handlePrimaryControl()
        game.handlePauseControl()
        guard case let .gameOver(.died, score) = game.phase else { return XCTFail("Keep the results during name entry") }
        XCTAssertEqual(score, 1234)
    }
}
