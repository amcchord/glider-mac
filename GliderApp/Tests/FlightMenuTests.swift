import XCTest
@testable import Glider

final class FlightMenuTests: XCTestCase {
    private func session(named name: String? = nil, savedGames: SavedGameStore? = nil, defaults: UserDefaults? = nil) throws -> GameSession {
        let bundle: HouseBundle
        if let name {
            bundle = try XCTUnwrap(AssetStore.bundledHouses.first(where: { $0.name == name }))
        } else {
            bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        }
        return try XCTUnwrap(GameSession(
            bundle: bundle,
            savedGames: savedGames ?? .standard,
            defaults: defaults ?? .standard))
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
        guard case .banner = game.phase else { return XCTFail("How to fly must own input") }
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

    func testPauseControlNeverRestartsGameOverOrDismissesBanner() throws {
        let game = try session(named: "Slumberland")
        game.startNewGame()
        game.handlePauseControl()
        guard case .banner = game.phase else { return XCTFail("Pause control must not dismiss banner") }

        game.beginPlay()
        game.quitGame()
        game.handlePauseControl()
        guard case .gameOver = game.phase else { return XCTFail("Pause control must never restart gameOver") }
    }

    func testPrimaryControlDoesNotDiscardPendingHighScoreEntry() throws {
        let suite = "GliderTests.FlightMenu.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: scratch)
        }
        let saves = SavedGameStore(directory: scratch)
        let game = try session(named: "Slumberland", savedGames: saves, defaults: defaults)
        game.startNewGame()
        game.beginPlay()
        game.play.theScore = 9876
        game.quitGame()

        XCTAssertNotNil(game.pendingHighScoreRank)
        game.handlePrimaryControl()
        guard case let .gameOver(.quit, score) = game.phase else {
            return XCTFail("Primary control must confirm pending high score without discarding results")
        }
        XCTAssertEqual(score, 9876)
    }

    func testEmptyBannerHouseKeepsBannerWhenSavedGameExists() throws {
        let suite = "GliderTests.EmptyBanner.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: scratch)
        }
        let saves = SavedGameStore(directory: scratch)
        let game = try session(named: "Fun House", savedGames: saves, defaults: defaults)
        XCTAssertTrue(game.bannerText.isEmpty)

        game.startNewGame()
        guard case .playing = game.phase else {
            return XCTFail("Empty-banner house without save should jump straight into play")
        }
        XCTAssertTrue(game.saveGame())
        game.togglePause()

        let reopened = try session(named: "Fun House", savedGames: saves, defaults: defaults)
        XCTAssertTrue(reopened.hasSavedGame)
        reopened.startNewGame()
        guard case .banner = reopened.phase else {
            return XCTFail("Empty-banner house with a saved game must stay on banner so the user can resume")
        }
    }
}
