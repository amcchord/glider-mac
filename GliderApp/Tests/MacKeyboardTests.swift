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

    @MainActor func testGameplayKeysCannotResumeOrRestartAndFocusLossClearsMovement() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first)
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let input = GameScreenRepresentable.Coordinator(session: session)
        let view = PixelScreenNSView(frame: .zero)
        input.attach(view: view)
        let right = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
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
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
            isARepeat: false, keyCode: 49))
        input.handleKey(space, down: true)
        guard case .gameOver = session.phase else { return XCTFail("Space discarded the result") }
    }
}
