import XCTest

final class RemoteTests: XCTestCase {
    func testRemotePausesAndResumes() {
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "The House", "-autoplay", "1"]
        game.launch()
        let remote = XCUIRemote.shared
        remote.press(.right, forDuration: 0.3)
        let screenshot = XCTAttachment(screenshot: game.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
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
