import XCTest

/// Real presentation/input checks; attachments preserve the rendered panels.
final class FlightPanelUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 10), id)
        for _ in 0..<12 where !button.isHittable {
            let scroll = app.scrollViews.firstMatch
            if scroll.exists {
                // Small drags avoid skipping an entire row in short phone
                // windows at accessibility text sizes. Recover if overshot.
                let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                if button.frame.maxY < scroll.frame.minY {
                    upper.press(forDuration: 0.05, thenDragTo: lower)
                } else {
                    lower.press(forDuration: 0.05, thenDragTo: upper)
                }
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    func testPauseHelpSaveAndEndConfirmation() {
        let app = launch(["-autostartHouse", "The House", "-autopause", "1"])
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 10))
        capture("pause-landscape")
        tap("menu.help", in: app)
        XCTAssertTrue(app.staticTexts["How to fly"].exists)
        capture("help-landscape")
        tap("menu.keyboard", in: app)
        tap("dialog.close", in: app)
        XCTAssertTrue(app.staticTexts["How to fly"].exists)
        tap("dialog.close", in: app)
        tap("flight.save", in: app)
        XCTAssertTrue(app.otherElements["save.feedback"].exists || app.staticTexts["save.feedback"].exists)
        capture("save-feedback")
        tap("flight.resume", in: app)
        tap("Pause game", in: app)
        XCTAssertFalse(app.otherElements["save.feedback"].exists || app.staticTexts["save.feedback"].exists)
        tap("flight.end", in: app)
        capture("end-confirmation")
        tap("end.cancel", in: app)
        XCTAssertTrue(app.buttons["flight.resume"].exists)
        tap("flight.end", in: app)
        tap("end.confirm", in: app)
        XCTAssertTrue(app.staticTexts["Flight finished"].waitForExistence(timeout: 5))
    }

    func testResultsPracticeAndScores() {
        let app = launch(["-autostartHouse", "The House", "-autogameover", "1", "-automodal", "results"])
        XCTAssertTrue(app.buttons["flight.practice"].waitForExistence(timeout: 10))
        capture("results-landscape")
        tap("menu.scores", in: app)
        capture("scores-landscape")
        tap("dialog.close", in: app)
        // Closing the score book restores the results, not a fresh run.
        XCTAssertTrue(app.staticTexts["Out of gliders"].exists)
        tap("flight.practice", in: app)
        capture("practice-confirmation")
        tap("practice.cancel", in: app)
        XCTAssertTrue(app.staticTexts["Out of gliders"].exists)
        tap("flight.practice", in: app)
        tap("practice.confirm", in: app)
        XCTAssertFalse(app.buttons["practice.confirm"].exists)
    }

    func testImportErrorIsThemedAndDismissible() {
        let app = launch(["-autoImportError", "1"])
        XCTAssertTrue(app.buttons["import.cancel"].waitForExistence(timeout: 10))
        capture("import-error")
        tap("import.cancel", in: app)
        XCTAssertFalse(app.buttons["import.cancel"].exists)
    }

    func testPortraitAndLargeText() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-autostartHouse", "The House", "-autopause", "1",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 10))
        capture("pause-large-text")
        tap("menu.help", in: app)
        capture("help-large-text")
        tap("dialog.close", in: app)
        // Returning from help restores the pause panel at its initial position.
        if !app.buttons["flight.resume"].isHittable { app.scrollViews.firstMatch.swipeDown() }
        tap("flight.resume", in: app)
    }

    func testWelcomeMapAndNameEntry() {
        let app = launch(["-autostartHouse", "The House"])
        XCTAssertTrue(app.buttons["flight.start"].waitForExistence(timeout: 10))
        capture("welcome-landscape")
        tap("menu.map", in: app)
        XCTAssertTrue(app.buttons["map.close"].waitForExistence(timeout: 10))
        capture("map-header")
        tap("map.close", in: app)
        app.terminate()
        app.launchArguments = ["-autostartHouse", "The House", "-autogameover", "1", "-automodal", "results"]
        app.launch()
        let name = app.textFields["score.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        // XCTest reveals the software keyboard when text input begins.
        name.typeText(" ")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["score.done"].isHittable)
        XCTAssertLessThan(name.frame.maxY, app.keyboards.firstMatch.frame.minY)
        capture("name-entry-keyboard")
        name.typeText("Pilot\n")
        XCTAssertTrue(app.staticTexts["Out of gliders"].exists)
        capture("name-entry-return")
        name.tap()
        tap("score.done", in: app)
        XCTAssertTrue(app.staticTexts["Out of gliders"].exists)
    }
    func testStatusBarKeepsFullScoreAfterRotationRequest() {
        let app = launch(["-autostartHouse", "The House", "-autoplay", "1", "-autoStatusPreview", "1", "-autoKeyboardAttached", "0"])
        let score = app.descendants(matching: .any)["status.score"].firstMatch
        let pause = app.buttons["Pause game"]
        let window = app.windows.firstMatch
        func checkCounters(_ captureName: String) {
            XCTAssertTrue(score.waitForExistence(timeout: 10))
            XCTAssertEqual(score.value as? String, "123,456,789")
            XCTAssertTrue(pause.isHittable)
            // Accessibility converts frames between displays; tolerate
            // floating-point roundoff, not a missing physical pixel.
            XCTAssertGreaterThanOrEqual(pause.frame.width, 44 - 0.001)
            XCTAssertGreaterThanOrEqual(pause.frame.height, 44 - 0.001)
            XCTAssertTrue(window.frame.contains(score.frame))
            XCTAssertTrue(window.frame.contains(pause.frame))
            // Stacked scoreboards can legitimately share x coordinates.
            XCTAssertTrue(score.frame.intersection(pause.frame).isEmpty)
            let size = window.frame.size
            capture("\(captureName)-\(Int(size.width))x\(Int(size.height))")
        }
        checkCounters("pixel-room-before-rotation")
        // The Duo simulator doesn't always rotate the scene in response
        // to this sensor request. Name the attachment for the actual viewport.
        // Device Hub's Rotate and fold controls exercise live pose changes.
        XCUIDevice.shared.orientation = .portrait
        checkCounters("pixel-room-after-rotation")
    }

    func testKeyboardRemappingPersistsAndRestoresGameplayFocus() {
        let app = launch(["-autostartHouse", "The House", "-autopause", "1", "-automodal", "keyboard"])
        tap("keyboard.reset", in: app)
        tap("keyboard.moveLeft", in: app)
        app.typeKey("j", modifierFlags: [])
        XCTAssertEqual(app.buttons["keyboard.moveLeft"].value as? String, "J")
        tap("keyboard.fire", in: app)
        app.typeKey("j", modifierFlags: [])
        XCTAssertEqual(app.buttons["keyboard.fire"].value as? String, "J")
        XCTAssertEqual(app.buttons["keyboard.moveLeft"].value as? String, "Space")
        capture("keyboard-custom-mappings")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["keyboard.fire"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["keyboard.fire"].value as? String, "J")
        tap("keyboard.pause", in: app)
        app.typeKey("k", modifierFlags: [])
        XCTAssertEqual(app.buttons["keyboard.pause"].value as? String, "K")
        tap("dialog.close", in: app)
        XCTAssertTrue(app.buttons["flight.resume"].exists)
        app.typeKey("k", modifierFlags: [])
        XCTAssertTrue(app.buttons["flight.resume"].wait(for: \.exists, toEqual: false, timeout: 5))
        app.typeKey("k", modifierFlags: [])
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 5))
        tap("menu.keyboard", in: app)
        tap("keyboard.reset", in: app)
        XCTAssertEqual(app.buttons["keyboard.fire"].value as? String, "Space / ↑ / W")
        capture("keyboard-default-mappings")
    }

    func testAttachedKeyboardHidesControlsAndKeepsPauseAccessible() {
        let app = launch(["-autostartHouse", "The House", "-autoplay", "1",
                          "-autoStatusPreview", "1", "-autoKeyboardAttached", "1",
                          "-alwaysShowTouchControls", "NO"])
        XCTAssertTrue(app.buttons["Pause game"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["FORWARD"].exists)
        XCTAssertFalse(app.staticTexts["ENERGIZE"].exists)
        capture("keyboard-fullscreen-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["Pause game"].isHittable)
        XCTAssertFalse(app.staticTexts["FORWARD"].exists)
        capture("keyboard-fullscreen-portrait")
        tap("Pause game", in: app)
        XCTAssertTrue(app.buttons["flight.resume"].exists)
    }

    func testHousePickerSearchHelpLicensesAndHidesEmptyHouse() {
        let app = launch([])
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Import a house"].exists)
        XCTAssertTrue(app.buttons["picker.help"].exists)
        capture("picker-home")

        search.tap()
        search.typeText("Empty House\n")
        XCTAssertTrue(app.staticTexts["No matching houses"].waitForExistence(timeout: 5))
        let clear = app.buttons["picker.clearSearch"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(clear.frame.width, 44 - 0.001)
        XCTAssertGreaterThanOrEqual(clear.frame.height, 44 - 0.001)
        clear.tap()

        tap("picker.help", in: app)
        XCTAssertTrue(app.staticTexts["How to fly"].waitForExistence(timeout: 5))
        tap("dialog.close", in: app)

        let licenses = app.buttons["picker.licenses"]
        let list = app.collectionViews.firstMatch
        for _ in 0..<14 where !licenses.isHittable {
            if list.exists {
                list.swipeUp()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(licenses.waitForExistence(timeout: 5))
        licenses.tap()
        capture("picker-licenses")
        if app.buttons["dialog.close"].waitForExistence(timeout: 3) {
            app.buttons["dialog.close"].tap()
        } else if app.buttons["Done"].exists {
            app.buttons["Done"].tap()
        } else if app.buttons["Close"].exists {
            app.buttons["Close"].tap()
        }
    }

    func testLandscapePauseFitsAllSettingsWithoutClipping() {
        let app = launch(["-autostartHouse", "Slumberland", "-autopause", "1"])
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        for id in ["setting.music", "setting.airflow", "setting.haptics", "setting.touchPads"] {
            let control = app.descendants(matching: .any)[id].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 5), id)
            XCTAssertTrue(control.isHittable, id)
            XCTAssertTrue(window.frame.contains(control.frame), id)
        }
        capture("pause-landscape-all-settings")
    }

    func testAccessibilityXXXLDialogsRemainNavigable() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-autostartHouse", "The House", "-autopause", "1",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 10))
        capture("pause-ax5")
        tap("menu.scores", in: app)
        XCTAssertTrue(app.staticTexts["High scores"].waitForExistence(timeout: 5))
        capture("scores-ax5")
        tap("dialog.close", in: app)
        tap("menu.keyboard", in: app)
        XCTAssertTrue(app.staticTexts["Keyboard controls"].waitForExistence(timeout: 5))
        capture("keyboard-ax5")
        tap("dialog.close", in: app)
        XCTAssertTrue(app.buttons["flight.resume"].waitForExistence(timeout: 5))
    }

    func testGlider4ClassicResultsReachesFlightResults() {
        let app = launch(["-autostartHouse", "The House", "-autogameover", "1"])
        XCTAssertTrue(app.buttons["menu.results"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["flight.practice"].exists)
        capture("g4-classic-results")
        tap("menu.results", in: app)
        XCTAssertTrue(app.staticTexts["Out of gliders"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["score.name"].exists)
    }

}
