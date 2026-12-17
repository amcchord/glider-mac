import XCTest

final class HouseMapUITests: XCTestCase {
    func testSelectRoomByNumberWithoutPanning() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-autoexploreHouse", "The House"]
        app.launch()
        let find = app.buttons["map.find"]
        XCTAssertTrue(find.waitForExistence(timeout: 15))
        find.tap()
        let query = app.textFields["map.query"]
        query.tap()
        query.typeText("missing room")
        XCTAssertTrue(app.staticTexts["No matching rooms"].waitForExistence(timeout: 5))
        app.buttons["map.query.clear"].tap()
        query.typeText("#40")
        let room = app.buttons["map.result.39"]
        XCTAssertTrue(room.waitForExistence(timeout: 5))
        XCTAssertEqual(room.label, "Room 40, Monty Hall")
        room.tap()
        let selected = app.staticTexts["map.selectedRoom"]
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        XCTAssertEqual(selected.label, "Monty Hall")
    }

    func testFindMontyHallZoomAndFitFromLandscapePhone() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-autoexploreHouse", "The House"]
        app.launch()
        let find = app.buttons["map.find"]
        XCTAssertTrue(find.waitForExistence(timeout: 15))
        find.tap()
        let query = app.textFields["map.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 5))
        query.tap()
        query.typeText("Monty Hall\n")
        let selected = app.staticTexts["map.selectedRoom"]
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        XCTAssertTrue(selected.label.localizedCaseInsensitiveContains("Monty Hall"))

        let zoomIn = app.buttons["map.zoomIn"]
        let zoomOut = app.buttons["map.zoomOut"]
        let fit = app.buttons["map.fit"]
        for control in [zoomIn, zoomOut, fit] {
            XCTAssertTrue(control.isHittable)
            XCTAssertGreaterThanOrEqual(control.frame.width, 44)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        }
        let before = zoomIn.value as? String
        XCTAssertNotNil(before)
        zoomIn.tap()
        XCTAssertNotEqual(zoomIn.value as? String, before)
        zoomOut.tap()
        XCTAssertEqual(zoomIn.value as? String, before)
        fit.tap()
        XCTAssertNotEqual(fit.value as? String, before)
        XCTAssertTrue(app.staticTexts["map.selectedRoom"].label.localizedCaseInsensitiveContains("Monty Hall"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "House map · whole-house fit"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
