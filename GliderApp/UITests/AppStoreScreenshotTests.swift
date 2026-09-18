import XCTest

/// Opt-in artifact capture. Run with GLIDER_CAPTURE_APP_STORE=1 in the test runner.
final class AppStoreScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GLIDER_CAPTURE_APP_STORE"] == "1",
                          "App Store screenshot capture is opt-in.")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func capture(_ name: String, arguments: [String], ready: String) {
        let app = XCUIApplication()
        app.launchArguments = arguments + ["-musicEnabled", "NO", "-autoKeyboardAttached", "0"]
        app.launch()
        XCTAssertTrue(app.buttons[ready].waitForExistence(timeout: 15))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }

    func testCaptureStoreScreenshots() {
        capture("01-classic-flight", arguments: ["-autostartHouse", "Demo House", "-autoplay", "1"],
                ready: "Pause game")
        capture("02-glider-four", arguments: ["-autostartHouse", "The House", "-autoplay", "1"],
                ready: "Pause game")
        capture("03-explore-houses", arguments: [], ready: "Import a house")
        capture("04-flight-school", arguments: ["-autostartHouse", "The House", "-autopause", "1", "-automodal", "help"],
                ready: "dialog.close")
    }
}
