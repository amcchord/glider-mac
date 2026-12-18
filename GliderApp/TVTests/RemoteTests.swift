import XCTest

final class RemoteTests: XCTestCase {
    private let remote = XCUIRemote.shared

    private func capture(_ game: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: game.screenshot())
        shot.lifetime = .keepAlways
        shot.name = name
        add(shot)
    }

    private func expectFocus(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let ready = NSPredicate(format: "hasFocus == true")
        let wait = XCTNSPredicateExpectation(predicate: ready, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [wait], timeout: 4), .completed,
                       "Expected focus on \(element)", file: file, line: line)
    }

    func testBrowseEditions() {
        continueAfterFailure = false
        let game = XCUIApplication()
        game.launchArguments = ["-tvSelectedHouse", "Combo House"]
        game.launch()
        expectFocus(game.buttons["house-Combo House"])
        remote.press(.down)
        expectFocus(game.buttons["house-Glass House"])
        remote.press(.right)
        expectFocus(game.buttons["house-Slumberland"])
        XCTAssertTrue(game.staticTexts["Slumberland"].waitForExistence(timeout: 4))
        capture(game, "Library-PRO")
        remote.press(.down)
        expectFocus(game.buttons["house-Art Museum"])
        remote.press(.left)
        let shortcut = game.buttons["continue-house"]
        if shortcut.exists && shortcut.hasFocus { remote.press(.down) }
        expectFocus(game.buttons["house-The House"])
        capture(game, "Library-Classic")
    }

    func testFullHeightAndEdgeToEdge() {
        continueAfterFailure = false
        let game = XCUIApplication()
        for mode in ["0", "1"] {
            game.launchArguments = ["-autostartHouse", "Slumberland", "-autoplay", "1",
                                    "-autoStatusPreview", "1", "-tvFillScreen", mode]
            game.launch()
            let room = game.descendants(matching: .any)["game-room"]
            XCTAssertTrue(room.waitForExistence(timeout: 5))
            let size = game.frame.size
            XCTAssertEqual(room.frame.height, size.height, accuracy: 1)
            let score = game.staticTexts["flight-score"]
            if mode == "0" {
                XCTAssertEqual(room.frame.width, size.height * 512 / 322, accuracy: 1)
                XCTAssertEqual(score.label, "123456789")
                XCTAssertGreaterThanOrEqual(score.frame.minX, room.frame.maxX - 1)
                capture(game, "Original")
            } else {
                XCTAssertEqual(room.frame.width, size.width, accuracy: 1)
                XCTAssertFalse(score.exists)
                capture(game, "Full-screen")
                remote.press(.menu)
                expectFocus(game.buttons["resume"])
                XCTAssertEqual(game.staticTexts["menu-score"].label, "123456789")
            }
            game.terminate()
        }
    }

    func testQuickPlay() {
        continueAfterFailure = false
        let game = XCUIApplication()
        game.launchArguments = ["-tvSelectedHouse", "Titanic"]
        game.launch()
        expectFocus(game.buttons["house-Titanic"])
        capture(game, "End-of-library")
        remote.press(.playPause)
        let room = game.descendants(matching: .any)["game-room"]
        XCTAssertTrue(room.waitForExistence(timeout: 4))
        remote.press(.menu)
        expectFocus(game.buttons["resume"])
        XCTAssertTrue(game.staticTexts["Titanic"].exists)
    }

    func testCompletionAndBackToLibrary() {
        continueAfterFailure = false
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "Davis Station", "-autoplay", "1", "-autoTVResult", "won"]
        game.launch()
        expectFocus(game.buttons["new-game"])
        XCTAssertTrue(game.staticTexts["House complete"].exists)
        XCTAssertFalse(game.buttons["retry"].exists)
        capture(game, "Complete")
        remote.press(.menu)
        expectFocus(game.buttons["house-Davis Station"])
        remote.press(.select)
        // This PRO house has no opening message. It must still show Play.
        expectFocus(game.buttons["new-game"])
        XCTAssertTrue(game.buttons["controls"].exists)
    }

    func testSettingsAndFocusRestoration() {
        continueAfterFailure = false
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "The House", "-autoplay", "1", "-autopause", "1"]
        game.launch()
        expectFocus(game.buttons["resume"])
        capture(game, "Paused")
        remote.press(.down)
        remote.press(.down)
        expectFocus(game.buttons["options"])
        remote.press(.select)
        expectFocus(game.buttons["display"])
        let initial = game.buttons["display"].label
        capture(game, "Options")
        remote.press(.select)
        XCTAssertNotEqual(game.buttons["display"].label, initial)
        remote.press(.select)
        XCTAssertEqual(game.buttons["display"].label, initial)
        remote.press(.menu)
        expectFocus(game.buttons["options"])
        for key in ["controls", "scores", "exit"] {
            remote.press(.down)
            expectFocus(game.buttons[key])
            remote.press(.select)
            expectFocus(game.buttons["back"])
            capture(game, key)
            remote.press(.menu)
            expectFocus(game.buttons[key])
        }
        remote.press(.menu)
        XCTAssertTrue(game.buttons["resume"].waitForNonExistence(timeout: 4))
    }

    func testPracticeAfterLoss() {
        continueAfterFailure = false
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "Slumberland", "-autoplay", "1", "-autoTVResult", "lost"]
        game.launch()
        expectFocus(game.buttons["retry"])
        XCTAssertFalse(game.staticTexts["result-rank"].label.contains("#0"))
        capture(game, "Out-of-gliders")
        remote.press(.select)
        XCTAssertTrue(game.buttons["retry"].waitForNonExistence(timeout: 4))
        remote.press(.menu)
        expectFocus(game.buttons["resume"])
        XCTAssertTrue(game.staticTexts["Practice"].exists)
    }

    func testRemotePausesAndResumes() {
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "The House", "-autoplay", "1"]
        game.launch()
        remote.press(.right, forDuration: 0.3)
        capture(game, "Classic-in-flight")
        remote.press(.menu)
        let resume = game.buttons["resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), game.debugDescription)
        guard resume.exists else { return }
        let position = game.staticTexts["paused"]
        XCTAssertGreaterThan(Int(position.value as? String ?? "") ?? -1, 5)
        XCTAssertTrue(resume.hasFocus, game.debugDescription)
        remote.press(.select)
        XCTAssertTrue(resume.waitForNonExistence(timeout: 4))
        remote.press(.menu)
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
        remote.press(.down)
        XCTAssertTrue(game.buttons["save-exit"].hasFocus)
        remote.press(.select)
        let saved = game.buttons["continue-house"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5), game.debugDescription)
        guard saved.exists else { return }
        XCTAssertTrue(saved.hasFocus)
        remote.press(.select)
        XCTAssertTrue(saved.waitForNonExistence(timeout: 4))
        remote.press(.menu)
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
    }
}
