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

    func testShortBookKeepsFullStatusCardAndUsableThumbTargets() {
        for height: CGFloat in [144, 200, 254, 288, 320] {
            let size = CGSize(width: 620, height: height)
            let hinge = CGRect(x: 290, y: 0, width: 40, height: height)
            let flight = TouchLayout.standard(for: size, displayScale: 3, divisions: [hinge])
            assertFits(flight, outside: [hinge])
            XCTAssertGreaterThanOrEqual(flight.padWidth, 44)
            XCTAssertGreaterThan(flight.roomRect.height, 90)
            XCTAssertEqual(flight.scoreboardHeight, 132)
            XCTAssertLessThanOrEqual(flight.roomRect.maxX, hinge.minX)
            XCTAssertGreaterThanOrEqual(flight.scoreboardRect.minX, hinge.maxX)
        }
    }

    func testBookBottomOcclusionCannotPushBothPadsOntoOnePage() {
        let size = CGSize(width: 650, height: 500)
        let hinge = CGRect(x: 280, y: 0, width: 40, height: 500)
        let camera = CGRect(x: 180, y: 410, width: 90, height: 90)
        let flight = TouchLayout.standard(for: size, divisions: [hinge], occlusions: [camera])
        assertFits(flight, outside: [hinge, camera])
        XCTAssertGreaterThanOrEqual(flight.padWidth, 44)
        XCTAssertEqual(flight.rect(of: .moveLeft).minX, 0)
        XCTAssertEqual(flight.rect(of: .moveRight).maxX, size.width)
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
            let moveRect = tablet.rect(of: .moveLeft)
            let fireRect = tablet.rect(of: .fireLeft)
            let energyRect = tablet.rect(of: .energizeLeft)
            let totalHeight = fireRect.height + moveRect.height + energyRect.height
            XCTAssertLessThanOrEqual(totalHeight, 380.0001)
            XCTAssertGreaterThan(moveRect.height, fireRect.height)
            XCTAssertGreaterThan(moveRect.height, energyRect.height)
            XCTAssertEqual(moveRect.height / totalHeight, 0.46, accuracy: 0.025)
            for zone in [TouchZone.fireLeft, .moveLeft, .energizeLeft,
                         .fireRight, .moveRight, .energizeRight] {
                let rect = tablet.rect(of: zone)
                XCTAssertFalse(rect.intersects(tablet.gameRect))
                XCTAssertGreaterThanOrEqual(rect.height, 90)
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
        for (size, density) in [(CGSize(width: 1210, height: 834), CGFloat(2)),
                                (CGSize(width: 834, height: 1210), CGFloat(2)),
                                (CGSize(width: 1366, height: 1024), CGFloat(2)),
                                (CGSize(width: 1133, height: 744), CGFloat(2)),
                                (CGSize(width: 1210, height: 834), CGFloat(3)),
                                (CGSize(width: 1366, height: 1024), CGFloat(3))] {
            let layout = TouchLayout.standard(for: size, displayScale: density)
            let scale = layout.roomRect.width * density / 512
            XCTAssertGreaterThanOrEqual(scale, 1)
            XCTAssertEqual(scale, scale.rounded(), accuracy: 0.00001)
            XCTAssertEqual(layout.roomRect.height * density / 322, scale, accuracy: 0.00001)
            for origin in [layout.roomRect.minX, layout.roomRect.minY] {
                XCTAssertEqual(origin * density, (origin * density).rounded(), accuracy: 0.00001)
            }
            XCTAssertTrue(CGRect(origin: .zero, size: size).contains(layout.gameRect))
            for zone in [TouchZone.fireLeft, .moveLeft, .energizeLeft, .fireRight, .moveRight, .energizeRight] {
                XCTAssertFalse(layout.rect(of: zone).intersects(layout.gameRect))
            }
        }
        let eleven = TouchLayout.standard(for: CGSize(width: 1210, height: 834), displayScale: 2)
        XCTAssertEqual(eleven.roomRect.size, CGSize(width: 1024, height: 644))
        let thirteen = TouchLayout.standard(for: CGSize(width: 1366, height: 1024), displayScale: 2)
        XCTAssertEqual(thirteen.roomRect.size, CGSize(width: 1024, height: 644))
    }

    func testPortraitPhonesSplitViewAndIPadMiniFillWidthWithoutCollapse() {
        let cases: [(CGSize, CGFloat)] = [
            (CGSize(width: 375, height: 667), 2),   // iPhone SE portrait
            (CGSize(width: 402, height: 780), 3),   // iPhone 18 Pro portrait
            (CGSize(width: 440, height: 863), 3),   // iPhone 17 Pro Max portrait
            (CGSize(width: 466, height: 630), 3),   // iPhone Duo cover portrait
            (CGSize(width: 500, height: 700), 2),   // iPad 1/2 Split View
            (CGSize(width: 375, height: 834), 2),   // iPad 1/3 Split View
            (CGSize(width: 744, height: 1133), 2),  // iPad mini portrait (avoids >20% floor drop)
        ]
        for (size, density) in cases {
            let flight = TouchLayout.standard(for: size, displayScale: density)
            assertFits(flight)
            XCTAssertEqual(flight.roomRect.width, size.width, accuracy: 0.5)
        }
    }

    func testThumbDominantZoneProportionsAndWidenedLowerBanks() {
        let portraitPhone = TouchLayout.standard(for: CGSize(width: 402, height: 780), displayScale: 3)
        assertFits(portraitPhone)
        let portraitMove = portraitPhone.rect(of: .moveLeft)
        let portraitFire = portraitPhone.rect(of: .fireLeft)
        let portraitEnergy = portraitPhone.rect(of: .energizeLeft)
        let portraitTotal = portraitFire.height + portraitMove.height + portraitEnergy.height
        XCTAssertEqual(portraitMove.height / portraitTotal, 0.46, accuracy: 0.02)
        XCTAssertGreaterThan(portraitPhone.padWidth, 402 * 0.34)

        let landscapePhone = TouchLayout.standard(for: CGSize(width: 874, height: 381), displayScale: 3)
        assertFits(landscapePhone)
        let landMove = landscapePhone.rect(of: .moveRight)
        let landFire = landscapePhone.rect(of: .fireRight)
        let landEnergy = landscapePhone.rect(of: .energizeRight)
        let landTotal = landFire.height + landMove.height + landEnergy.height
        XCTAssertEqual(landMove.height / landTotal, 0.46, accuracy: 0.02)
        XCTAssertGreaterThanOrEqual(landFire.height, 44)
        XCTAssertGreaterThanOrEqual(landEnergy.height, 44)

        // Compact 132pt-tall lower bank still guarantees at least 44pt per zone.
        let compact = TouchLayout.standard(for: CGSize(width: 320, height: 440), displayScale: 2)
        assertFits(compact)
        for zone in thumbZones {
            XCTAssertGreaterThanOrEqual(compact.rect(of: zone).height, 43.999)
        }

        // Duo laptop lower bank widens thumb columns (~34%, up to 180pt) and keeps
        // the scoreboard right below the hinge as a buffer.
        let laptopHinge = CGRect(x: -20, y: 455.5, width: 730, height: 40)
        let laptop = TouchLayout.standard(
            for: CGSize(width: 669, height: 951), displayScale: 3, divisions: [laptopHinge])
        assertFits(laptop, outside: [laptopHinge], fullPaneRoom: CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertEqual(laptop.padWidth, 180, accuracy: 0.5)
        XCTAssertEqual(laptop.scoreboardRect.minY, laptopHinge.maxY, accuracy: 0.5)
        let laptopMove = laptop.rect(of: .moveRight)
        let laptopFire = laptop.rect(of: .fireRight)
        XCTAssertGreaterThan(laptopMove.height, laptopFire.height)
    }

    func testFullBleedEdgePadsAndSafeGlyphInsets() {
        // Landscape Face ID iPhone: pads bleed to 0 and 874 while glyphs and room
        // stay clear of the 59pt horizontal safe areas.
        let safeEdges = TouchEdgeInsets(leading: 59, trailing: 59)
        let landscape = TouchLayout.standard(
            for: CGSize(width: 874, height: 381), displayScale: 3, safeEdgeInsets: safeEdges)
        assertFits(landscape)
        XCTAssertEqual(landscape.rect(of: .moveLeft).minX, 0, accuracy: 0.001)
        XCTAssertEqual(landscape.rect(of: .moveRight).maxX, 874, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(landscape.roomRect.minX, 59)
        XCTAssertLessThanOrEqual(landscape.roomRect.maxX, 874 - 59)
        XCTAssertGreaterThanOrEqual(landscape.glyphRect(of: .moveLeft).minX, 59)
        XCTAssertLessThanOrEqual(landscape.glyphRect(of: .moveRight).maxX, 874 - 59)
        XCTAssertEqual(landscape.zone(at: CGPoint(x: 10, y: landscape.rect(of: .moveLeft).midY)), .moveLeft)
        XCTAssertEqual(landscape.zone(at: CGPoint(x: 864, y: landscape.rect(of: .moveRight).midY)), .moveRight)

        // Duo cover portrait with 84pt trailing safe inset: right pad still reaches
        // the physical right edge (466) and room fills centered width without shifting.
        let duoCover = TouchLayout.standard(
            for: CGSize(width: 466, height: 630), displayScale: 3,
            safeEdgeInsets: TouchEdgeInsets(leading: 0, trailing: 84))
        assertFits(duoCover)
        XCTAssertEqual(duoCover.rect(of: .moveLeft).minX, 0, accuracy: 0.001)
        XCTAssertEqual(duoCover.rect(of: .moveRight).maxX, 466, accuracy: 0.001)
        XCTAssertEqual(duoCover.roomRect.width, 466, accuracy: 0.5)
        XCTAssertEqual(duoCover.zone(at: CGPoint(x: 456, y: duoCover.rect(of: .moveRight).midY)), .moveRight)
    }

    func testCornerCameraOcclusionKeepsThumbBanksFlushAndSymmetric() {
        // Duo cover landscape with a small top-left corner camera cutout should
        // trim a slim top band rather than slicing a full-height left column.
        let coverCam = CGRect(x: 0, y: 0, width: 62, height: 48)
        let coverRegions = MobileDisplayRegions(
            size: CGSize(width: 678, height: 466), occlusions: [coverCam])
        let clearCover = coverRegions.unobstructed(coverRegions.bounds)
        XCTAssertEqual(clearCover.minX, 0, accuracy: 0.001)
        XCTAssertEqual(clearCover.maxX, 678, accuracy: 0.001)
        XCTAssertEqual(clearCover.minY, 48, accuracy: 0.001)

        let coverFlight = TouchLayout.standard(
            for: CGSize(width: 678, height: 466), displayScale: 3, occlusions: [coverCam])
        assertFits(coverFlight, outside: [coverCam])
        XCTAssertEqual(coverFlight.rect(of: .moveLeft).minX, 0, accuracy: 0.001)
        XCTAssertEqual(coverFlight.rect(of: .moveRight).maxX, 678, accuracy: 0.001)

        // Duo Book pose with a top-right corner camera should keep the bottom
        // right thumb pad flush against the physical right bezel.
        let hinge = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let bookCam = CGRect(x: 905, y: 0, width: 46, height: 48)
        let bookFlight = TouchLayout.standard(
            for: CGSize(width: 951, height: 669), displayScale: 3,
            divisions: [hinge], occlusions: [bookCam])
        assertFits(bookFlight, outside: [hinge, bookCam])
        XCTAssertEqual(bookFlight.rect(of: .moveLeft).minX, 0, accuracy: 0.001)
        XCTAssertEqual(bookFlight.rect(of: .moveRight).maxX, 951, accuracy: 0.001)
    }

    func testShortLandscapeKeepsControlsVisibleWithoutDoubleCountingTheCamera() {
        let size = CGSize(width: 720, height: 425)
        let margins = TouchEdgeInsets(leading: 59, trailing: 59)
        let phone = TouchLayout.standard(for: size, displayScale: 3, safeEdgeInsets: margins)
        assertFits(phone)
        for zone in thumbZones {
            let glyph = phone.glyphRect(of: zone)
            XCTAssertGreaterThanOrEqual(glyph.minX, margins.leading)
            XCTAssertLessThanOrEqual(glyph.maxX, size.width - margins.trailing)
            XCTAssertGreaterThanOrEqual(glyph.width, 44)
        }
        XCTAssertEqual(phone.rect(of: .moveLeft).minX, 0)
        XCTAssertEqual(phone.rect(of: .moveRight).maxX, size.width)

        // A corner camera is already above the flight area. Its horizontal
        // inset shouldn't shrink the room a second time or shift it sideways.
        let sizeCover = CGSize(width: 678, height: 466)
        let camera = CGRect(x: 0, y: 0, width: 85, height: 72)
        let cover = TouchLayout.standard(for: sizeCover, displayScale: 3,
                                         occlusions: [camera], safeEdgeInsets: TouchEdgeInsets(leading: 85))
        assertFits(cover, outside: [camera])
        XCTAssertEqual(cover.roomRect.midX, sizeCover.width / 2, accuracy: 0.34)
        XCTAssertEqual(cover.roomRect.height, sizeCover.height - camera.height - 44, accuracy: 0.34)
    }

    func testNarrowWindowsKeepTheFullScoreAndPauseOutsideTheRoom() {
        let size = CGSize(width: 320, height: 168)
        let flight = TouchLayout.standard(for: size)
        assertFits(flight)
        XCTAssertEqual(flight.scoreboardHeight, 88)
        XCTAssertEqual(flight.scoreboardRows, .compactPairs)
        XCTAssertGreaterThanOrEqual(flight.roomRect.height, 80)
        XCTAssertGreaterThanOrEqual(flight.roomRect.minY, flight.scoreboardRect.maxY)

        let bookSize = CGSize(width: 600, height: 500)
        let hinge = CGRect(x: 410, y: 0, width: 40, height: bookSize.height)
        for keyboard in [false, true] {
            let book = TouchLayout.standard(for: bookSize, keyboardAttached: keyboard, divisions: [hinge])
            assertFits(book, outside: [hinge])
            XCTAssertEqual(book.scoreboardRows, .column)
            XCTAssertEqual(book.scoreboardHeight, 44 + 4 * 22)
            XCTAssertGreaterThanOrEqual(book.scoreboardRect.minX, hinge.maxX)
        }
    }

    func testDuoPostOcclusionPaneValidityAndNarrowLaptopDeck() {
        // An occlusion shrinking the lower laptop pane from 160pt to 110pt must
        // fail the 144pt pane gate after occlusion subtraction and fall back cleanly.
        let hinge = CGRect(x: 0, y: 270, width: 400, height: 20)
        let lowerOcclusion = CGRect(x: 0, y: 400, width: 400, height: 50)
        let regions = MobileDisplayRegions(
            size: CGSize(width: 400, height: 450),
            divisions: [hinge], occlusions: [lowerOcclusion])
        XCTAssertNil(regions.panes)
        let collapsedLaptop = TouchLayout.standard(
            for: CGSize(width: 400, height: 450), divisions: [hinge], occlusions: [lowerOcclusion])
        assertFits(collapsedLaptop, outside: [hinge, lowerOcclusion])

        // Narrow split with a short deck: a single column of counters fits
        // between both thumb banks, keeping the full room above the fold.
        let narrowHinge = CGRect(x: 0, y: 220, width: 240, height: 20)
        let narrowSplit = TouchLayout.standard(
            for: CGSize(width: 240, height: 450), divisions: [narrowHinge])
        assertFits(narrowSplit, outside: [narrowHinge])
        XCTAssertEqual(narrowSplit.scoreboardRows, .column)
        XCTAssertGreaterThanOrEqual(narrowSplit.scoreboardRect.minY, narrowHinge.maxY)
        XCTAssertGreaterThanOrEqual(narrowSplit.padTop, narrowHinge.maxY)
        XCTAssertEqual(narrowSplit.roomRect.width, 240, accuracy: 0.001)

        // Narrow tall split over a horizontal fold with valid deck height preserves
        // native room aspect ratio instead of stretching vertically.
        let tallNarrowHinge = CGRect(x: 0, y: 340, width: 280, height: 20)
        let tallNarrowSplit = TouchLayout.standard(
            for: CGSize(width: 280, height: 720), divisions: [tallNarrowHinge])
        assertFits(tallNarrowSplit, outside: [tallNarrowHinge])
        XCTAssertEqual(tallNarrowSplit.roomRect.width / tallNarrowSplit.roomRect.height,
                       512 / 322.0, accuracy: 0.001)
    }

    func testDuoResizingAcrossTheFoldKeepsEveryControlAndInstrumentUsable() {
        // The window can move across the fold while a flight is running.
        // Exercise both sides of the thresholds for using one or two panes.
        let heights: [CGFloat] = [144, 184, 241, 275, 276, 320, 669]
        let widths: [CGFloat] = [240, 308, 320, 360, 490, 669]
        for keyboard in [false, true] {
            for height in heights {
                for right: CGFloat in [119, 120, 160, 219, 220, 360] {
                    let hinge = CGRect(x: 320, y: 0, width: 40, height: height)
                    let size = CGSize(width: hinge.maxX + right, height: height)
                    let layout = TouchLayout.standard(for: size, displayScale: 3,
                                                      keyboardAttached: keyboard, divisions: [hinge])
                    assertFits(layout, outside: [hinge])
                    XCTAssertGreaterThan(layout.roomRect.height, 0)
                    if !keyboard { XCTAssertGreaterThanOrEqual(layout.padWidth, 44) }
                    assertScoreFits(layout)
                }
            }

            for width in widths {
                for deck: CGFloat in [143, 144, 176, 188, 205, 245, 264, 440] {
                    let hinge = CGRect(x: 0, y: 245, width: width, height: 40)
                    let size = CGSize(width: width, height: hinge.maxY + deck)
                    let layout = TouchLayout.standard(for: size, displayScale: 3,
                                                      keyboardAttached: keyboard, divisions: [hinge])
                    XCTAssertGreaterThanOrEqual(layout.roomRect.height, 44, "width \(width), deck \(deck)")
                    XCTAssertTrue(layout.roomRect.intersection(hinge).isEmpty)
                    XCTAssertTrue(layout.scoreboardRect.intersection(hinge).isEmpty)
                    if !keyboard { XCTAssertGreaterThanOrEqual(layout.padWidth, 44) }
                    assertScoreFits(layout)
                }
            }
        }
    }

    private func assertScoreFits(_ layout: TouchLayout, file: StaticString = #filePath, line: UInt = #line) {
        let required: CGFloat
        switch layout.scoreboardRows {
        case .single: required = 44
        case .stacked, .compactPairs: required = 88
        case .pairs, .column: required = 132
        }
        XCTAssertGreaterThanOrEqual(layout.scoreboardHeight, required, "\(layout.size)", file: file, line: line)
        XCTAssertTrue(layout.scoreboardRect.intersection(layout.roomRect).isEmpty, file: file, line: line)
    }

    func testAccidentalMidFlightPauseGuards() {
        // Portrait lower-bank layout: taps in the gap between pads or on the
        // scoreboard must never pause; tapping inside the room with another
        // thumb actively flying must never pause either.
        let portrait = TouchLayout.standard(for: CGSize(width: 402, height: 780), displayScale: 3)
        var state = TouchZoneState()

        // Tap between left and right lower-bank pads.
        let betweenPads = CGPoint(x: 201, y: portrait.rect(of: .moveLeft).midY)
        state.touchBegan("gap", at: betweenPads, in: portrait, at: 1.0)
        XCTAssertFalse(state.touchEnded("gap", at: 1.1).wasPauseTap)

        // Tap on the scoreboard.
        let onScoreboard = CGPoint(x: portrait.scoreboardRect.midX, y: portrait.scoreboardRect.midY)
        state.touchBegan("hud", at: onScoreboard, in: portrait, at: 2.0)
        XCTAssertFalse(state.touchEnded("hud", at: 2.1).wasPauseTap)

        // Tap inside room while right thumb is holding FORWARD.
        let forward = CGPoint(x: portrait.rect(of: .moveRight).midX, y: portrait.rect(of: .moveRight).midY)
        let roomCenter = CGPoint(x: portrait.roomRect.midX, y: portrait.roomRect.midY)
        state.touchBegan("fly", at: forward, in: portrait, at: 3.0)
        state.touchBegan("misfire", at: roomCenter, in: portrait, at: 3.05)
        XCTAssertFalse(state.touchEnded("misfire", at: 3.1).wasPauseTap)
        state.touchEnded("fly", at: 3.2)

        // Tap in the room first, then a second thumb starts moving before release.
        state.touchBegan("first", at: roomCenter, in: portrait, at: 4.0)
        state.touchBegan("second", at: forward, in: portrait, at: 4.05)
        XCTAssertFalse(state.touchEnded("first", at: 4.1).wasPauseTap)
        state.touchEnded("second", at: 4.2)

        // Deliberate single-finger tap strictly inside the room pauses cleanly.
        state.touchBegan("ok", at: roomCenter, in: portrait, at: 5.0)
        XCTAssertTrue(state.touchEnded("ok", at: 5.1).wasPauseTap)

        // Landscape: tapping right beside a pad edge (within buffer) or in the
        // empty corner above floating tablet pads must not pause.
        let tablet = TouchLayout.standard(for: CGSize(width: 1210, height: 834), displayScale: 2)
        let cornerAboveFire = CGPoint(x: 25, y: 25)
        state.touchBegan("corner", at: cornerAboveFire, in: tablet, at: 6.0)
        XCTAssertFalse(state.touchEnded("corner", at: 6.1).wasPauseTap)

        let landscape = TouchLayout.standard(for: CGSize(width: 874, height: 381), displayScale: 3)
        let nearPadEdge = CGPoint(x: landscape.rect(of: .moveLeft).maxX + 2, y: landscape.roomRect.midY)
        state.touchBegan("edge", at: nearPadEdge, in: landscape, at: 7.0)
        XCTAssertFalse(state.touchEnded("edge", at: 7.1).wasPauseTap)
    }

    func testOverlappingRoomTouchesNeverCountAsSingleFingerPause() {
        let room = CGPoint(x: layout.roomRect.midX, y: layout.roomRect.midY)
        var state = TouchZoneState()
        state.touchBegan(1, at: room, in: layout)
        state.touchBegan(2, at: room, in: layout)
        XCTAssertFalse(state.touchEnded(2).wasPauseTap)
        XCTAssertFalse(state.touchEnded(1).wasPauseTap)
        state.touchBegan(3, at: room, in: layout)
        XCTAssertTrue(state.touchEnded(3).wasPauseTap)
    }

    func testAlwaysShowTouchControlsOverrideLayout() {
        let size = CGSize(width: 1210, height: 834)
        let hidden = TouchLayout.standard(for: size, displayScale: 2, keyboardAttached: true)
        XCTAssertEqual(hidden.padWidth, 0)
        // When `alwaysShowTouchControls` is enabled, MobileGameView passes
        // `keyboardAttached: false`, restoring full 44pt+ pads outside the room.
        let forcedOn = TouchLayout.standard(for: size, displayScale: 2, keyboardAttached: false)
        assertFits(forcedOn)
        XCTAssertGreaterThanOrEqual(forcedOn.padWidth, 44)
    }

    func testNeutralEnergizeSnapshotDoesNotForceDirection() {
        let neutralOnly = ControlZoneSnapshot(activeZones: [], neutralEnergizeHeld: true)
        XCTAssertTrue(neutralOnly.energizeHeld)
        XCTAssertFalse(neutralOnly.moveLeftHeld)
        XCTAssertFalse(neutralOnly.moveRightHeld)

        let movingLeft = ControlZoneSnapshot(activeZones: [.moveLeft], neutralEnergizeHeld: true)
        XCTAssertTrue(movingLeft.energizeHeld)
        XCTAssertTrue(movingLeft.moveLeftHeld)
        XCTAssertFalse(movingLeft.moveRightHeld)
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

    func testPreferredPaneRespectsHorizontalSafeAreaWithoutDoubleSubtractingCornerOcclusion() {
        // iPhone Duo cover portrait: top-right corner camera occlusion is
        // trimmed as a top band, so the trailing safe inset must not also shift
        // dialogs 85pt left.
        let duoCover = MobileDisplayRegions(
            size: CGSize(width: 466, height: 643),
            occlusions: [CGRect(x: 381, y: 0, width: 85, height: 82)]
        )
        let duoPane = duoCover.preferredPane(
            safeEdgeInsets: TouchEdgeInsets(leading: 0, trailing: 85)
        )
        XCTAssertEqual(duoPane.minX, 0, accuracy: 0.5)
        XCTAssertEqual(duoPane.width, 466, accuracy: 0.5)
        XCTAssertEqual(duoPane.minY, 82, accuracy: 0.5)

        // iPhone 18 Pro landscape: no reserved occlusion, Dynamic Island lives
        // in horizontal safe areas, so dialogs stay inset from both sides.
        let landscapePhone = MobileDisplayRegions(size: CGSize(width: 874, height: 381))
        let phonePane = landscapePhone.preferredPane(
            safeEdgeInsets: TouchEdgeInsets(leading: 62, trailing: 62)
        )
        XCTAssertEqual(phonePane.minX, 62, accuracy: 0.5)
        XCTAssertEqual(phonePane.width, 750, accuracy: 0.5)
        XCTAssertEqual(phonePane.minY, 0, accuracy: 0.5)
    }

    func testClippedBookDialogInsetsRemainInWindowCoordinates() {
        let size = CGSize(width: 640, height: 540)
        let margins = TouchEdgeInsets(leading: 20, trailing: 32)
        for x: CGFloat in [24, 570] {
            let cut = CGRect(x: x, y: 0, width: 40, height: size.height)
            let regions = MobileDisplayRegions(size: size, divisions: [cut])
            let pane = regions.preferredPane(safeEdgeInsets: margins)
            XCTAssertNil(regions.panes)
            XCTAssertEqual(pane.minX, max(margins.leading, regions.bounds.minX))
            XCTAssertEqual(pane.maxX, min(size.width - margins.trailing, regions.bounds.maxX))
        }
    }
}
