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
}
