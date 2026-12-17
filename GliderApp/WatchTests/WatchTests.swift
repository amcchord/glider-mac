import XCTest

final class WatchTests: XCTestCase {
    func testCrownSteers() {
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "The House", "-autoplay", "1"]
        game.launch()
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.25, velocity: .fast)
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let position = game.staticTexts["paused"]
        XCTAssertTrue(position.waitForExistence(timeout: 4))
        XCTAssertGreaterThan(Int(position.value as? String ?? "") ?? -1, 5)
    }

    func testTouchPauseAndResume() {
        let game = XCUIApplication()
        game.launchArguments = ["-autostartHouse", "The House", "-autoplay", "1"]
        game.launch()
        let room = game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let right = game.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.8))
        right.press(forDuration: 0.35)
        let picture = XCTAttachment(screenshot: game.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
        room.tap()
        let resume = game.buttons["resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 4), game.debugDescription)
        guard resume.exists else { return }
        XCTAssertGreaterThan(Int(game.staticTexts["paused"].value as? String ?? "") ?? -1, 5)
        resume.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 4))
        room.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
        game.buttons["save-exit"].tap()
        let saved = game.buttons["continue-house"]
        XCTAssertTrue(saved.waitForExistence(timeout: 4))
        guard saved.exists else { return }
        saved.tap()
        XCTAssertTrue(saved.waitForNonExistence(timeout: 4))
        room.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
    }
}
