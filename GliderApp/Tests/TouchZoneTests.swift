import XCTest

@testable import Glider

/// The iPhone controls: fire above movement and energize below it on both
/// screen edges. An explicit movement hold wins over an energize button's
/// own side, allowing the second thumb to boost the held direction.
final class TouchZoneTests: XCTestCase {
    private let layout = TouchLayout.standard(for: CGSize(width: 1000, height: 500))
    private let thumbZones: [TouchZone] = [.fireLeft, .moveLeft, .energizeLeft,
                                           .fireRight, .moveRight, .energizeRight]

    private func assertFits(_ layout: TouchLayout, outside obstacles: [CGRect] = [], fullPaneRoom: CGRect? = nil,
                            file: StaticString = #filePath, line: UInt = #line) {
        let bounds = CGRect(origin: .zero, size: layout.size)
        XCTAssertTrue(bounds.contains(layout.gameRect), file: file, line: line)
        if let fullPaneRoom {
            XCTAssertEqual(layout.roomRect, fullPaneRoom, file: file, line: line)
        } else {
            XCTAssertEqual(layout.roomRect.width / layout.roomRect.height, 512 / 322.0,
                           accuracy: 0.0001, file: file, line: line)
        }
        for obstacle in obstacles {
            XCTAssertTrue(layout.roomRect.intersection(obstacle).isEmpty, file: file, line: line)
            XCTAssertTrue(layout.scoreboardRect.intersection(obstacle).isEmpty, file: file, line: line)
        }
        if layout.padWidth == 0 { return }
        for zone in thumbZones {
            let rect = layout.rect(of: zone)
            XCTAssertTrue(bounds.contains(rect), file: file, line: line)
            XCTAssertGreaterThanOrEqual(rect.width, 43.999, file: file, line: line)
            XCTAssertGreaterThanOrEqual(rect.height, 43.999, file: file, line: line)
            XCTAssertTrue(rect.intersection(layout.roomRect).isEmpty, file: file, line: line)
            XCTAssertTrue(rect.intersection(layout.scoreboardRect).isEmpty, file: file, line: line)
            for obstacle in obstacles {
                XCTAssertTrue(rect.intersection(obstacle).isEmpty, file: file, line: line)
            }
            XCTAssertEqual(layout.zone(at: CGPoint(x: rect.midX, y: rect.midY)), zone, file: file, line: line)
        }
    }

    func testDuoOuterOpenAndSplitWindowsFitWithAndWithoutKeyboard() {
        // Outer and inner App Store screenshot sizes at their 3× logical scale;
        // also cover 320- and 385-point resized scenes independently of model.
        for size in [CGSize(width: 466, height: 678), CGSize(width: 678, height: 466),
                     CGSize(width: 951, height: 669), CGSize(width: 669, height: 951),
                     CGSize(width: 385, height: 575), CGSize(width: 320, height: 440)] {
            for keyboard in [false, true] {
                let flight = TouchLayout.standard(for: size, displayScale: 3, keyboardAttached: keyboard)
                assertFits(flight)
                if keyboard {
                    XCTAssertEqual(flight.padWidth, 0)
                } else if size.width < size.height {
                    XCTAssertGreaterThan(flight.rect(of: .fireLeft).minY, flight.gameRect.maxY)
                }
            }
        }
    }

    func testShortWindowKeepsThumbsAtSidesAndRoomPlayable() {
        let compact = TouchLayout.standard(for: CGSize(width: 340, height: 280))
        assertFits(compact)
        XCTAssertGreaterThan(compact.roomRect.height, 134)
        XCTAssertLessThanOrEqual(compact.rect(of: .moveLeft).maxX, compact.gameRect.minX)
    }

    func testBookFoldKeepsEachThumbOnItsOwnSideAndRoomOffHinge() {
        let size = CGSize(width: 951, height: 669)
        let hinge = CGRect(x: 455.5, y: -20, width: 40, height: 730)
        let camera = CGRect(x: 226, y: -10, width: 46, height: 48)
        for keyboard in [false, true] {
            let flight = TouchLayout.standard(for: size, displayScale: 3, keyboardAttached: keyboard,
                                              divisions: [hinge], occlusions: [camera])
            assertFits(flight, outside: [hinge, camera])
            XCTAssertLessThanOrEqual(flight.roomRect.maxX, hinge.minX)
            XCTAssertGreaterThanOrEqual(flight.scoreboardRect.minX, hinge.maxX)
            XCTAssertGreaterThan(flight.roomRect.width, size.width * 0.45)
            if !keyboard {
                XCTAssertGreaterThan(flight.rect(of: .moveRight).minX, hinge.maxX)
                XCTAssertLessThan(flight.rect(of: .moveLeft).maxX, hinge.minX)
            }
        }
    }

    func testLaptopFillsUpperPaneAndMovesEntireScoreboardBelowFold() {
        let size = CGSize(width: 669, height: 951)
        let hinge = CGRect(x: -20, y: 455.5, width: 730, height: 40)
        let camera = CGRect(x: 260, y: 902, width: 46, height: 54)
        for keyboard in [false, true] {
            let flight = TouchLayout.standard(for: size, displayScale: 3, keyboardAttached: keyboard,
                                              divisions: [hinge], occlusions: [camera])
            assertFits(flight, outside: [hinge, camera], fullPaneRoom:
                        CGRect(x: 0, y: 0, width: size.width, height: hinge.minY))
            XCTAssertGreaterThanOrEqual(flight.scoreboardRect.minY, hinge.maxY)
            XCTAssertGreaterThanOrEqual(flight.scoreboardHeight, 44)
            if keyboard {
                XCTAssertEqual(flight.padWidth, 0)
            } else {
                XCTAssertGreaterThanOrEqual(flight.padTop, flight.scoreboardRect.maxY)
            }
        }
    }

    func testShortLaptopDeckFitsCountersBetweenThumbsAndKeepsCameraClear() {
        let size = CGSize(width: 400, height: 450)
        let hinge = CGRect(x: 0, y: 270, width: 400, height: 20)
        let camera = CGRect(x: 180, y: 0, width: 40, height: 24)
        let flight = TouchLayout.standard(for: size, divisions: [hinge], occlusions: [camera])
        assertFits(flight, outside: [hinge, camera], fullPaneRoom: CGRect(x: 0, y: 24, width: 400, height: 246))
        XCTAssertGreaterThanOrEqual(flight.padTop, hinge.maxY)
        XCTAssertGreaterThanOrEqual(flight.scoreboardRect.minY, hinge.maxY)
        XCTAssertGreaterThanOrEqual(flight.scoreboardRect.width, 220)
        XCTAssertEqual(flight.scoreboardHeight, 132)
    }

    func testReservedAreasAndReleasedPreResizeTouchesCannotPauseOrMove() {
        let size = CGSize(width: 951, height: 669)
        let hinge = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let camera = CGRect(x: 820, y: -12, width: 44, height: 50)
        let flight = TouchLayout.standard(for: size, divisions: [hinge], occlusions: [camera])
        var inputs = TouchZoneState()
        for obstacle in [hinge, camera] {
            inputs.touchBegan(1, at: CGPoint(x: obstacle.midX, y: obstacle.midY), in: flight)
            XCTAssertFalse(inputs.touchEnded(1).wasPauseTap)
        }
        let oldForward = flight.rect(of: .moveRight)
        inputs.touchBegan(2, at: CGPoint(x: oldForward.midX, y: oldForward.midY), in: flight)
        inputs.touchBegan(3, at: CGPoint(x: flight.roomRect.midX, y: flight.roomRect.midY), in: flight)
        XCTAssertTrue(inputs.moveRightHeld)
        inputs.reset() // TouchControlsUIView changes geometry during the same session.
        XCTAssertFalse(inputs.moveRightHeld)
        XCTAssertFalse(inputs.touchEnded(3).wasPauseTap)
    }

    func testFoldAtWindowEdgeNeverAssignsTheSmallSliverOrLeavesAnInvisibleZone() {
        let size = CGSize(width: 385, height: 600)
        let clippedHinge = CGRect(x: 8, y: -50, width: 40, height: 900)
        let camera = CGRect(x: 365, y: 180, width: 40, height: 40)
        let regions = MobileDisplayRegions(size: size, divisions: [clippedHinge], occlusions: [camera])
        XCTAssertNil(regions.panes)
        XCTAssertGreaterThanOrEqual(regions.preferredPane.minX, clippedHinge.maxX)
        XCTAssertLessThanOrEqual(regions.preferredPane.maxX, camera.minX)
        let flight = TouchLayout.standard(for: size, displayScale: 3, divisions: [clippedHinge], occlusions: [camera])
        assertFits(flight, outside: [clippedHinge, camera])
        XCTAssertEqual(flight.zone(at: CGPoint(x: 10, y: flight.rect(of: .moveLeft).midY)), .center)
    }

    func testGameFrameUsesLargestAspectFitScaleOnSeveralIPhones() {
        let phoneSizes = [
            CGSize(width: 874, height: 402),  // iPhone 17 Pro
            CGSize(width: 956, height: 440),  // iPhone 17 Pro Max
            CGSize(width: 780, height: 360),  // compact 6.1-inch class
            CGSize(width: 667, height: 375),  // iPhone SE
        ]

        for phoneSize in phoneSizes {
            let phoneLayout = TouchLayout.standard(for: phoneSize)
            XCTAssertLessThanOrEqual(phoneLayout.gameSize.width, phoneSize.width + 0.0001)
            XCTAssertLessThanOrEqual(phoneLayout.gameSize.height, phoneSize.height + 0.0001)
            XCTAssertEqual(
                phoneLayout.roomRect.width / phoneLayout.roomRect.height,
                CGFloat(GC.roomWide) / CGFloat(GC.tileHigh),
                accuracy: 0.0001)
        }
    }

    func testEachSideHasFireMovementAndEnergizeRegions() {
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 60)), .fireLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 250)), .moveLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 40, y: 450)), .energizeLeft)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 60)), .fireRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 250)), .moveRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 960, y: 450)), .energizeRight)
        XCTAssertEqual(layout.zone(at: CGPoint(x: 500, y: 250)), .center)
    }

    func testTabletControlsStayOutsideRoomAndWithinThumbReach() {
        for size in [CGSize(width: 1133, height: 744), CGSize(width: 1194, height: 834),
                     CGSize(width: 1366, height: 1024)] {
            let tablet = TouchLayout.standard(for: size)
            XCTAssertEqual(tablet.roomRect.width / tablet.roomRect.height, 512 / 322.0, accuracy: 0.0001)
            XCTAssertGreaterThanOrEqual(tablet.gameRect.minX, tablet.padWidth)
            for zone in [TouchZone.fireLeft, .moveLeft, .energizeLeft,
                         .fireRight, .moveRight, .energizeRight] {
                let rect = tablet.rect(of: zone)
                XCTAssertFalse(rect.intersects(tablet.gameRect))
                XCTAssertGreaterThanOrEqual(rect.height, 100)
                XCTAssertLessThanOrEqual(rect.height, 120.0001)
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(rect))
                XCTAssertEqual(tablet.zone(at: CGPoint(x: rect.midX, y: rect.midY)), zone)
            }
            XCTAssertEqual(tablet.zone(at: CGPoint(x: 25, y: 25)), .center)
        }
    }

    func testPortraitAndNarrowIPadWindowsKeepControlsBelowRoom() {
        for size in [CGSize(width: 744, height: 1133), CGSize(width: 1024, height: 1366),
                     CGSize(width: 600, height: 800), CGSize(width: 500, height: 700)] {
            let layout = TouchLayout.standard(for: size)
            XCTAssertGreaterThanOrEqual(layout.gameSize.width, size.width * 0.5)
            XCTAssertGreaterThanOrEqual(layout.rect(of: .fireLeft).minY, layout.gameRect.maxY)
            for zone in [TouchZone.fireLeft, .moveLeft, .energizeLeft, .fireRight, .moveRight, .energizeRight] {
                let rect = layout.rect(of: zone)
                XCTAssertFalse(rect.intersects(layout.gameRect))
                XCTAssertGreaterThanOrEqual(rect.height, 44)
                XCTAssertEqual(layout.zone(at: CGPoint(x: rect.midX, y: rect.midY)), zone)
            }
        }
    }

    func testIPadArtworkUsesWholeDisplayPixelsAndAlignedOrigins() {
        for size in [CGSize(width: 1210, height: 834), CGSize(width: 834, height: 1210),
                     CGSize(width: 1366, height: 1024), CGSize(width: 1133, height: 744),
                     CGSize(width: 500, height: 700), CGSize(width: 320, height: 600)] {
            for density: CGFloat in [1, 2, 3] {
                let layout = TouchLayout.standard(for: size, displayScale: density)
                let scale = layout.roomRect.width * density / 512
                if scale >= 1 { XCTAssertEqual(scale, scale.rounded(), accuracy: 0.00001) }
                XCTAssertEqual(layout.roomRect.height * density / 322, scale, accuracy: 0.00001)
                for origin in [layout.roomRect.minX, layout.roomRect.minY] {
                    XCTAssertEqual(origin * density, (origin * density).rounded(), accuracy: 0.00001)
                }
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(layout.gameRect))
                for zone in [TouchZone.fireLeft, .moveLeft, .energizeLeft, .fireRight, .moveRight, .energizeRight] {
                    XCTAssertFalse(layout.rect(of: zone).intersects(layout.gameRect))
                }
            }
        }
        let eleven = TouchLayout.standard(for: CGSize(width: 1210, height: 834), displayScale: 2)
        XCTAssertEqual(eleven.roomRect.size, CGSize(width: 1024, height: 644))
        let thirteen = TouchLayout.standard(for: CGSize(width: 1366, height: 1024), displayScale: 2)
        XCTAssertEqual(thirteen.roomRect.size, CGSize(width: 1024, height: 644))
    }

    func testKeyboardLayoutUsesTheWholeCanvasWithoutHiddenTouchZones() {
        for size in [CGSize(width: 1210, height: 834), CGSize(width: 834, height: 1210),
                     CGSize(width: 1376, height: 1032), CGSize(width: 600, height: 800)] {
            let touch = TouchLayout.standard(for: size, displayScale: 2)
            let keyboard = TouchLayout.standard(for: size, displayScale: 2, keyboardAttached: true)
            XCTAssertEqual(keyboard.padWidth, 0)
            XCTAssertEqual(keyboard.zone(at: CGPoint(x: 10, y: size.height / 2)), .center)
            XCTAssertGreaterThanOrEqual(keyboard.roomRect.width, touch.roomRect.width)
            let nextScale = keyboard.roomRect.width / 512 + 0.5
            XCTAssertTrue(512 * nextScale > size.width || 322 * nextScale + keyboard.scoreboardHeight > size.height)
            XCTAssertEqual(keyboard.roomRect.width * 2 / 512, (keyboard.roomRect.width * 2 / 512).rounded())
        }
        let thirteen = TouchLayout.standard(for: CGSize(width: 1376, height: 1032))
        XCTAssertEqual(thirteen.roomRect.size, CGSize(width: 1280, height: 805))
    }

    func testOppositeEnergizeFollowsHeldForwardMovement() {
        var state = TouchZoneState()
        state.touchBegan("forward", at: CGPoint(x: 950, y: 250), in: layout)
        state.touchBegan("left-energy", at: CGPoint(x: 40, y: 450), in: layout)

        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.moveLeftHeld)
        XCTAssertTrue(state.energizeHeld)
        XCTAssertEqual(state.activeZones, [.moveRight, .energizeLeft])
    }

    func testOppositeEnergizeFollowsHeldBackMovement() {
        var state = TouchZoneState()
        state.touchBegan("back", at: CGPoint(x: 40, y: 250), in: layout)
        state.touchBegan("right-energy", at: CGPoint(x: 950, y: 450), in: layout)

        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertFalse(state.moveRightHeld)
        XCTAssertTrue(state.energizeHeld)
        XCTAssertEqual(state.activeZones, [.moveLeft, .energizeRight])
    }

    func testEnergizeAloneSuppliesItsOwnDirection() {
        var state = TouchZoneState()
        state.touchBegan("left", at: CGPoint(x: 40, y: 450), in: layout)
        XCTAssertTrue(state.energizeHeld)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertFalse(state.moveRightHeld)

        state.touchEnded("left")
        state.touchBegan("right", at: CGPoint(x: 950, y: 450), in: layout)
        XCTAssertTrue(state.energizeHeld)
        XCTAssertFalse(state.moveLeftHeld)
        XCTAssertTrue(state.moveRightHeld)
    }

    func testReleasingMovementLetsHeldEnergizeTakeDirection() {
        var state = TouchZoneState()
        state.touchBegan("forward", at: CGPoint(x: 950, y: 250), in: layout)
        state.touchBegan("left-energy", at: CGPoint(x: 40, y: 450), in: layout)
        XCTAssertTrue(state.moveRightHeld)
        XCTAssertFalse(state.moveLeftHeld)

        state.touchEnded("forward")
        XCTAssertFalse(state.moveRightHeld)
        XCTAssertTrue(state.moveLeftHeld)
        XCTAssertTrue(state.energizeHeld)
    }

    func testRubberBandButtonsDoNotSupplyDirection() {
        var state = TouchZoneState()
        state.touchBegan("left-fire", at: CGPoint(x: 40, y: 60), in: layout)
        state.touchBegan("right-fire", at: CGPoint(x: 950, y: 60), in: layout)
        XCTAssertTrue(state.fireHeld)
        XCTAssertFalse(state.moveLeftHeld)
        XCTAssertFalse(state.moveRightHeld)
        XCTAssertEqual(state.activeZones, [.fireLeft, .fireRight])
    }

    /// A thumb keeps the control where it began, even when it wanders into
    /// another control or across the middle of the screen.
    func testDriftingThumbKeepsItsBoundControl() {
        var state = TouchZoneState()
        state.touchBegan("fire", at: CGPoint(x: 40, y: 60), in: layout)
        XCTAssertFalse(state.touchMoved("fire", to: CGPoint(x: 950, y: 450)))
        XCTAssertTrue(state.fireHeld)
        XCTAssertEqual(state.activeZones, [.fireLeft])
        XCTAssertFalse(state.energizeHeld)
        XCTAssertFalse(state.moveRightHeld)
    }

    /// A touch that starts in the middle never becomes a control, however
    /// far it slides.
    func testCenterTouchNeverDrivesAControl() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 500, y: 250), in: layout)
        state.touchMoved("a", to: CGPoint(x: 950, y: 450))
        XCTAssertEqual(state.activeZones, [])
    }

    func testQuickCenterTapPausesButRestingFingerDoesNot() {
        var state = TouchZoneState()
        state.touchBegan("tap", at: CGPoint(x: 500, y: 250), in: layout, at: 10)
        XCTAssertTrue(state.touchEnded("tap", at: 10.1).wasPauseTap)

        state.touchBegan("rest", at: CGPoint(x: 500, y: 250), in: layout, at: 20)
        XCTAssertFalse(state.touchEnded("rest", at: 25).wasPauseTap)

        state.touchBegan("swipe", at: CGPoint(x: 500, y: 250), in: layout, at: 30)
        state.touchMoved("swipe", to: CGPoint(x: 620, y: 250))
        XCTAssertFalse(state.touchEnded("swipe", at: 30.1).wasPauseTap)

        state.touchBegan("pad", at: CGPoint(x: 40, y: 250), in: layout, at: 40)
        XCTAssertFalse(state.touchEnded("pad", at: 40.1).wasPauseTap)
    }

    func testTwoFingersOnOneControlReleaseIndependently() {
        var state = TouchZoneState()
        state.touchBegan("a", at: CGPoint(x: 40, y: 250), in: layout)
        state.touchBegan("b", at: CGPoint(x: 60, y: 250), in: layout)
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("a")
        XCTAssertTrue(state.moveLeftHeld)
        state.touchEnded("b")
        XCTAssertFalse(state.moveLeftHeld)
    }

    func testControlSnapshotAppliesDirectionSmartsWithoutTouches() {
        let oppositeEnergy = ControlZoneSnapshot(
            activeZones: [.moveRight, .energizeLeft])
        XCTAssertFalse(oppositeEnergy.moveLeftHeld)
        XCTAssertTrue(oppositeEnergy.moveRightHeld)
        XCTAssertTrue(oppositeEnergy.energizeHeld)

        let energyAlone = ControlZoneSnapshot(activeZones: [.energizeLeft])
        XCTAssertTrue(energyAlone.moveLeftHeld)
        XCTAssertFalse(energyAlone.moveRightHeld)
        XCTAssertTrue(energyAlone.energizeHeld)
    }

    func testInputMixerPreservesTouchDirectionAcrossHardwareEnergize() {
        var mixer = ControlInputMixer()
        mixer.set(
            ControlZoneSnapshot(activeZones: [.moveRight]),
            for: .touch)
        mixer.set(
            ControlZoneSnapshot(activeZones: [.energizeLeft]),
            for: .gamepad)

        XCTAssertFalse(mixer.combined.leftHeld)
        XCTAssertTrue(mixer.combined.rightHeld)
        XCTAssertTrue(mixer.combined.batteryHeld)
    }

    func testClearingOneInputSourcePreservesTheOther() {
        var mixer = ControlInputMixer()
        mixer.set(
            ControlZoneSnapshot(activeZones: [.moveLeft]),
            for: .touch)
        mixer.set(
            ControlZoneSnapshot(activeZones: [.fireRight]),
            for: .keyboard)
        mixer.clear(.keyboard)

        XCTAssertTrue(mixer.combined.leftHeld)
        XCTAssertFalse(mixer.combined.bandHeld)
    }
}
