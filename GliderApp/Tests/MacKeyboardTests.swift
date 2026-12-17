import AppKit
import XCTest
@testable import Glider

final class MacKeyboardTests: XCTestCase {
    func testRemappingSwapsOccupiedKeyAndPreservesOtherBindings() {
        var keys = KeyBindings()
        XCTAssertTrue(keys.assign(keys.band, to: .right))
        XCTAssertEqual(keys.band, 124)
        XCTAssertEqual(keys.right, 49)
        XCTAssertTrue(keys.assign(38, to: .right))
        XCTAssertEqual(keys.right, 38)
        XCTAssertEqual(keys.left, 123)
        XCTAssertEqual(keys.battery, 125)
    }

    func testReservedKeysLeaveBindingsIntact() {
        var keys = KeyBindings()
        for key: UInt16 in [36, 48, 53, 55, 56, 58, 76] {
            XCTAssertFalse(keys.assign(key, to: .band))
        }
        XCTAssertEqual(keys, KeyBindings())
    }

    func testKeyBindingsNamesCoverNumpadFunctionAndPunctuationAndCacheReads() {
        XCTAssertEqual(KeyBindings.keyName(122), "F1")
        XCTAssertEqual(KeyBindings.keyName(111), "F12")
        XCTAssertEqual(KeyBindings.keyName(82), "Numpad 0")
        XCTAssertEqual(KeyBindings.keyName(76), "Numpad Enter")
        XCTAssertFalse(KeyBindings.keyName(39).hasPrefix("Key "))
        XCTAssertFalse(KeyBindings.keyName(33).hasPrefix("Key "))
        XCTAssertFalse(KeyBindings.keyName(30).hasPrefix("Key "))
        XCTAssertFalse(KeyBindings.keyName(27).hasPrefix("Key "))
        XCTAssertFalse(KeyBindings.keyName(24).hasPrefix("Key "))

        let original = KeyBindings.current
        defer { KeyBindings.current = original }
        var updated = KeyBindings()
        XCTAssertTrue(updated.assign(0, to: .left))
        KeyBindings.current = updated
        XCTAssertEqual(KeyBindings.current.left, 0)
        KeyBindings.invalidateCache()
        XCTAssertEqual(KeyBindings.current.left, 0)
    }

    @MainActor func testGameplayKeysCannotResumeOrRestartAndFocusLossClearsMovement() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let input = GameScreenRepresentable.Coordinator(session: session)
        let view = PixelScreenNSView(frame: .zero)
        input.attach(view: view)
        let right = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: KeyBindings.current.right))
        session.phase = .playing
        input.handleKey(right, down: true)
        XCTAssertTrue(session.play.input.rightHeld)
        view.onWindowInactive?()
        guard case .paused = session.phase else { return XCTFail("Losing the key window must pause the game") }
        XCTAssertFalse(session.play.input.rightHeld)
        input.handleKey(right, down: true)
        XCTAssertFalse(session.play.input.rightHeld)
        guard case .paused = session.phase else { return XCTFail("A movement key resumed a paused game") }
        session.phase = .gameOver(.died, score: 0)
        let space = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
            isARepeat: false, keyCode: 49))
        input.handleKey(space, down: true)
        guard case .gameOver = session.phase else { return XCTFail("Space discarded the result") }
    }

    @MainActor func testReturnDoesNotRestartGameOverWhileHighScoreEntryIsPending() throws {
        let suiteName = "GliderTests.MacKeyboard." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let savesDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: savesDir, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: savesDir)
        }

        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first { $0.name == "Fun House" })
        let session = try XCTUnwrap(GameSession(
            bundle: bundle,
            savedGames: SavedGameStore(directory: savesDir),
            defaults: defaults
        ))
        let input = GameScreenRepresentable.Coordinator(session: session)
        let view = PixelScreenNSView(frame: .zero)
        input.attach(view: view)

        session.startNewGame()
        session.beginPlay()
        session.play.theScore = 4200
        session.quitGame()

        XCTAssertNotNil(session.pendingHighScoreRank, "Qualifying score should present name entry")
        guard case .gameOver = session.phase else {
            return XCTFail("Expected .gameOver after quitGame")
        }

        let returnKey = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
            isARepeat: false, keyCode: 36))
        let numpadEnter = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "\u{3}", charactersIgnoringModifiers: "\u{3}",
            isARepeat: false, keyCode: 76))
        let tabKey = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "\t", charactersIgnoringModifiers: "\t",
            isARepeat: false, keyCode: 48))

        XCTAssertFalse(input.handleKey(returnKey, down: true))
        XCTAssertFalse(input.handleKey(numpadEnter, down: true))
        XCTAssertFalse(input.handleKey(tabKey, down: true), "Tab must forward to AppKit on game-over overlay")
        guard case .gameOver = session.phase else {
            return XCTFail("Return or Tab discarded pending high-score entry")
        }
    }

    @MainActor func testRestartCommandKeepsActiveFlightUntilConfirmed() throws {
        let model = AppModel()
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        model.session = session
        let original = session.play
        session.phase = .playing
        model.requestRestart()
        guard case .paused = session.phase else { return XCTFail("Expected paused flight") }
        XCTAssertTrue(model.confirmRestart)
        model.confirmRestart = false
        session.hardwareControlsSuspended = true
        model.requestRestart()
        XCTAssertFalse(model.confirmRestart)
        session.hardwareControlsSuspended = false
        model.requestRestart()
        XCTAssertTrue(model.confirmRestart)
        XCTAssertTrue(original === session.play)
        model.session = nil
        XCTAssertFalse(model.confirmRestart)
    }

    @MainActor func testCommandFlagsAndMenuTrackingReleaseHeldKeysAndPause() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let input = GameScreenRepresentable.Coordinator(session: session)
        let view = PixelScreenNSView(frame: .zero)
        input.attach(view: view)

        session.phase = .playing
        let rightDown = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: KeyBindings.current.right))
        XCTAssertTrue(input.handleKey(rightDown, down: true))
        XCTAssertTrue(session.play.input.rightHeld)

        // Pressing Command suppresses AppKit keyUp; flagsChanged must release held keys.
        let commandFlags = try XCTUnwrap(NSEvent.keyEvent(
            with: .flagsChanged, location: .zero, modifierFlags: [.command],
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: 55))
        view.flagsChanged(with: commandFlags)
        XCTAssertFalse(session.play.input.rightHeld)

        // Opening a menu must clear held input and pause active play.
        let leftDown = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: KeyBindings.current.left))
        XCTAssertTrue(input.handleKey(leftDown, down: true))
        XCTAssertTrue(session.play.input.leftHeld)

        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: nil)
        XCTAssertFalse(session.play.input.leftHeld)
        guard case .paused = session.phase else {
            return XCTFail("Opening a menu must pause active gameplay")
        }
    }
}
