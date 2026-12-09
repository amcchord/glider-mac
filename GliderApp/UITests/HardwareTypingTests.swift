import XCTest

final class HardwareTypingTests: XCTestCase {
    func testAKeyWhileEditingThePilotNameStaysInTheField() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostartHouse", "The House", "-autogameover", "1", "-automodal", "results"]
        app.launch()
        let name = app.textFields["score.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.doubleTap()
        let before = name.value as? String ?? ""
        var key = "j"
        if before == "j" { key = "k" }
        app.typeKey(key, modifierFlags: [])
        XCTAssertNotEqual(name.value as? String, before)
        XCTAssertTrue(app.buttons["score.done"].exists)
    }

    func testEscapeClosesSecondaryDialogsAndMapDismissRestoresResponder() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostartHouse", "The House", "-autopause", "1"]
        app.launch()
        let resume = app.buttons["flight.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))

        // Open "How to fly" and verify Escape closes it via cancelAction.
        let help = app.buttons["menu.help"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
        XCTAssertTrue(app.staticTexts["How to fly"].waitForExistence(timeout: 5))
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        XCTAssertTrue(resume.waitForExistence(timeout: 5))

        // Open and close the House Explorer map, then verify Return resumes play.
        let map = app.buttons["menu.map"]
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        map.tap()
        let closeMap = app.buttons["map.close"]
        XCTAssertTrue(closeMap.waitForExistence(timeout: 10))
        closeMap.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        app.typeKey(XCUIKeyboardKey.return, modifierFlags: [])
        XCTAssertTrue(resume.wait(for: \.exists, toEqual: false, timeout: 5))
    }

    func testEscapeAndPauseDoNotDiscardResultsScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostartHouse", "The House", "-autogameover", "1", "-automodal", "results"]
        app.launch()
        let title = app.staticTexts["Out of gliders"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        app.typeKey("p", modifierFlags: [])
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.textFields["score.name"].exists)
    }
}
