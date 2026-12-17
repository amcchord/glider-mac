import XCTest

@testable import Glider

final class Glider4AccuracyTests: XCTestCase {
    func testGameOverGlyphsUseTopOriginCropCoordinates() throws {
        let sheet = PixelMap(width: 512, height: 342)
        for index in 0..<7 {
            sheet.colorRect(QDRect(x: 375, y: 33 + index * 44, width: 34, height: 45), index * 30)
        }
        let letters = Glider4GameOverArtwork.letters(from: try XCTUnwrap(sheet.makeImage()))
        XCTAssertEqual(letters.count, 7)
        XCTAssertEqual(Glider4GameOverArtwork.wordSequence, [0, 1, 2, 3, 4, 5, 3, 6])
        let bounds = QDRect(x: 0, y: 0, width: 34, height: 45)
        for (index, letter) in letters.enumerated() {
            let actual = PixelMap(bounds)
            actual.copyBits(from: letter, srcRect: bounds, destRect: bounds)
            let expected = PixelMap(bounds)
            expected.colorRect(bounds, index * 30)
            let actualBytes = try XCTUnwrap(actual.context.data).assumingMemoryBound(to: UInt8.self)
            let expectedBytes = try XCTUnwrap(expected.context.data).assumingMemoryBound(to: UInt8.self)
            let center = (22 * 34 + 17) * 4
            XCTAssertEqual(Array(UnsafeBufferPointer(start: actualBytes + center, count: 4)),
                           Array(UnsafeBufferPointer(start: expectedBytes + center, count: 4)),
                           "Glyph \(index) must come from its Pascal top-origin rectangle")
        }
    }

    /// A real THINK Pascal record, with no PRO geometry baked into the
    /// fixture. This exercises the binary importer and engine together.
    private func fixture(_ objects: [Glider4Importer.G4Object], condition: Int16 = 0) throws -> GamePlay {
        var data = Data(repeating: 0, count: Glider4Importer.fileSize)
        data.replaceSubrange(0..<4, with: [1, 0, 0, 1])
        var writer = BinaryWriter()
        PascalString("Accuracy", capacity: 26).write(&writer)
        writer.s16(Int16(objects.count))
        writer.s16(200)
        for i in 0..<8 { writer.s16(Int16(i)) }
        writer.u8(0)
        writer.u8(0)
        writer.s16(-1)
        writer.s16(0)
        writer.s32(0)
        writer.s16(condition)
        for i in 0..<16 {
            var object = Glider4Importer.G4Object()
            if i < objects.count { object = objects[i] }
            writer.s16(Int16(object.objectIs))
            object.bounds.write(&writer)
            writer.s16(Int16(object.amount))
            writer.s16(Int16(object.extra))
            var state: UInt8 = 0
            if object.isOn { state = 1 }
            writer.u8(state)
            writer.u8(0)
        }
        data.replaceSubrange(1270..<1584, with: writer.data)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: "Accuracy fixture")
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let play = session.play
        play.newGame()
        play.flagGliderNormal(play.theGlider)
        play.theGlider.dest = QDRect(x: 200, y: 150, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        return play
    }

    func testIntakeOnlyCatchesAtTheOriginalEightPixelOpening() throws {
        let play = try fixture([.init(objectIs: 10,
            bounds: QDRect(x: 200, y: 24, width: 48, height: 13), amount: 180, extra: 1)])
        let intake = try XCTUnwrap(play.hotSpots.first { $0.action == GC.ductItUp })
        XCTAssertEqual(intake.bounds, QDRect(x: 200, y: 11, width: 48, height: 8))
        play.theGlider.dest = QDRect(x: 200, y: 35, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal,
                       "Flying below a duct must not trigger PRO's oversized suction zone")
    }

    func testInvisibleBonusKeepsFullHouseRectangle() throws {
        let play = try fixture([.init(objectIs: 19,
            bounds: QDRect(x: 100, y: 120, width: 180, height: 70), amount: 750)])
        let bonus = try XCTUnwrap(play.hotSpots.first { $0.action == GC.rewardIt })
        XCTAssertEqual(bonus.bounds, QDRect(x: 100, y: 107, width: 180, height: 70))
        // Far from the PRO 32px token, but inside the original reward area.
        play.theGlider.dest = QDRect(x: 230, y: 130, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.theScore, 750)
        play.stepFrame()
        XCTAssertEqual(play.theScore, 750, "A bonus must only pay once during the visit")
    }

    func testNarrowExitDoesNotExpandToPROWidth() throws {
        let play = try fixture([.init(objectIs: 5,
            bounds: QDRect(x: 100, y: 120, width: 8, height: 100), amount: 0)])
        let exit = try XCTUnwrap(play.hotSpots.first { $0.action == GC.transportIt })
        XCTAssertEqual(exit.bounds, QDRect(x: 100, y: 107, width: 8, height: 100))
        play.theGlider.dest = QDRect(x: 130, y: 130, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertFalse(play.gameOver)
    }

    func testThermostatStaysOnUntilNewGameAndSoundsOnce() throws {
        let play = try fixture([
            .init(objectIs: 8, bounds: QDRect(x: 100, y: 310, width: 40, height: 8), amount: 40),
            .init(objectIs: 9, bounds: QDRect(x: 300, y: 24, width: 40, height: 8), amount: 180),
            .init(objectIs: 26, bounds: QDRect(x: 215, y: 163, width: 30, height: 24)),
        ], condition: 1)
        var sounds: [Int] = []
        play.playSound = { sound, _ in sounds.append(sound) }
        func vents() -> [Bool] {
            play.hotSpots.filter { $0.action == GC.liftIt || $0.action == GC.dropIt }.map(\.isOn)
        }
        XCTAssertEqual(vents(), [false, false])
        let original = play.rt.house
        play.stepFrame()
        XCTAssertEqual(vents(), [true, true])
        XCTAssertEqual(sounds.filter { $0 == Snd.blowerOn }.count, 1)
        play.showAirflow = true
        XCTAssertEqual(vents(), [true, true], "Changing Show Air must not reset the room")
        play.rt.house = SavedGameStore.upgradeHouseState(play.rt.house, using: original)
        play.drawLocale()
        XCTAssertEqual(vents(), [true, true], "SetRoomState clears airOut for later visits")
        play.stepFrame()
        XCTAssertEqual(sounds.filter { $0 == Snd.blowerOn }.count, 1)
        play.newGame()
        XCTAssertEqual(vents(), [false, false], "Starting over restores the authored air outage")
    }

    func testReturningCannotCollectTrickOrPaperTwice() throws {
        let play = try fixture([
            .init(objectIs: 19, bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 150),
            .init(objectIs: 17, bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 250),
        ])
        var sounds: [Int] = []
        play.playSound = { sound, _ in sounds.append(sound) }
        play.stepFrame()
        XCTAssertEqual(play.theScore, 400)
        play.stepFrame()
        XCTAssertEqual(play.theScore, 400)
        play.drawLocale()
        play.stepFrame()
        XCTAssertEqual(play.theScore, 400)
        XCTAssertEqual(sounds.filter { $0 == Snd.bird }.count, 1)
        play.newGame()
        XCTAssertEqual(play.hotSpots.filter { $0.action == GC.rewardIt && $0.isOn }.count, 2)
    }

    func testPickupCaptionShowsHouseAmountInsteadOfPROPointsArt() throws {
        let play = try fixture([.init(objectIs: 21,
            bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 13)])
        let position = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.g4PickupCaption?.amount, 13)
        XCTAssertEqual(play.g4PickupCaption?.origin, QDPoint(v: position.bottom, h: position.left))
        XCTAssertEqual(play.bandsTotal, 13)
        XCTAssertEqual(play.theScore, 0)
        XCTAssertTrue(play.flyingPoints.allSatisfy { $0.mode == -1 })
        play.readyLevel()
        XCTAssertNil(play.g4PickupCaption)
    }

    func testHeldItemsCanUseNewSuppliesOnThePickupFrame() throws {
        let bounds = QDRect(x: 210, y: 160, width: 36, height: 35)
        let play = try fixture([
            .init(objectIs: 20, bounds: bounds, amount: 3),
            .init(objectIs: 21, bounds: bounds, amount: 2),
        ])
        var sounds: [Int] = []
        play.playSound = { sound, _ in sounds.append(sound) }
        play.input.leftHeld = true
        play.input.batteryHeld = true
        play.input.bandHeld = true
        play.stepFrame()
        XCTAssertEqual(play.batteryTotal, 2)
        XCTAssertEqual(play.bandsTotal, 1)
        XCTAssertEqual(play.theGlider.dest.left, 184, "PushIt replaces left thrust with −16")
        XCTAssertEqual(play.bands.first?.dest, QDRect(x: 248, y: 156, width: 16, height: 7),
                       "FireBand launches from the nose before MoveGlider")
        XCTAssertEqual(sounds.filter { [Snd.energize, Snd.typing, Snd.fireBand, Snd.thrust].contains($0) },
                       [Snd.energize, Snd.typing, Snd.fireBand, Snd.thrust])
        play.stepFrame()
        XCTAssertEqual(play.batteryTotal, 1)
        XCTAssertEqual(play.bandsTotal, 1)
        XCTAssertEqual(play.bands.count, 1)
        XCTAssertEqual(play.bands.first?.dest.left, 264)
    }

    func testHeldItemsRefillBeforeSpendingAndRespectAnAirborneBand() throws {
        let bounds = QDRect(x: 210, y: 160, width: 36, height: 35)
        let play = try fixture([
            .init(objectIs: 20, bounds: bounds, amount: 1),
            .init(objectIs: 21, bounds: bounds, amount: 5),
        ])
        play.batteryTotal = 1
        play.bandsTotal = 1
        var airborne = BandState()
        airborne.dest = QDRect(x: 320, y: 100, width: 16, height: 7)
        airborne.hVel = 16
        play.bands = [airborne]
        var energy: [Int] = []
        play.onScoreChanged = { [weak play] in
            if let play { energy.append(play.batteryTotal) }
        }
        play.input.rightHeld = true
        play.input.batteryHeld = true
        play.input.bandHeld = true
        play.stepFrame()
        XCTAssertFalse(energy.contains(0), "A refill must not briefly show an empty battery")
        XCTAssertEqual(play.batteryTotal, 1)
        XCTAssertEqual(play.theGlider.dest.left, 216)
        XCTAssertEqual(play.bandsTotal, 6)
        XCTAssertEqual(play.bands.map(\.dest.left), [336])
    }

    func testPickupInputUsesFlightModeAtStartOfSearch() throws {
        let bounds = QDRect(x: 210, y: 160, width: 36, height: 35)
        let battery = Glider4Importer.G4Object(objectIs: 20, bounds: bounds, amount: 3)
        let box = Glider4Importer.G4Object(objectIs: 21, bounds: bounds, amount: 2)
        let turning = try fixture([
            battery, box,
            .init(objectIs: 12, bounds: QDRect(x: 400, y: 150, width: 32, height: 40), amount: 0, isOn: true),
        ])
        turning.input.rightHeld = true
        turning.input.batteryHeld = true
        turning.input.bandHeld = true
        turning.stepFrame()
        XCTAssertEqual(turning.theGlider.mode, GC.gliderFaceLeft)
        XCTAssertEqual(turning.theGlider.hVel, 16 - 7, "The incoming thrust still applies on the first fan frame")
        XCTAssertEqual(turning.bandsTotal, 1)
        turning.stepFrame()
        XCTAssertEqual(turning.theGlider.hVel, -7)
        XCTAssertEqual(turning.batteryTotal, 2, "DoSpecial turns do not use Energize")

        let burning = try fixture([battery, box])
        burning.flagGliderBurning(burning.theGlider)
        burning.input.batteryHeld = true
        burning.input.bandHeld = true
        burning.stepFrame()
        XCTAssertEqual(burning.batteryTotal, 3, "DoSpecial collects items but does not call GetInput")
        XCTAssertEqual(burning.bandsTotal, 2)
        XCTAssertTrue(burning.bands.isEmpty)
    }

    func testSavedCollectedTrickStaysSpentAfterUpgrade() throws {
        let play = try fixture([.init(objectIs: 19,
            bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 175)])
        let original = play.rt.house
        let spot = try XCTUnwrap(play.hotSpots.first { $0.action == GC.rewardIt })
        let slot = play.masterObjects[spot.who].objectNum
        XCTAssertTrue(play.setObjectState(room: 0, object: slot, action: 0, local: spot.who))
        play.rt.house = SavedGameStore.upgradeHouseState(play.rt.house, using: original)
        play.readyLevel()
        play.stepFrame()
        XCTAssertEqual(play.theScore, 0)
    }

    func testLightSwitchUsesTheHouseRectangleAndStaysOnAfterReturning() throws {
        let play = try fixture([
            .init(objectIs: 24, bounds: QDRect(x: 150, y: 163, width: 90, height: 30)),
        ], condition: 2)
        XCTAssertEqual(play.numLights, 0)
        play.stepFrame()
        XCTAssertEqual(play.numLights, 1)
        play.drawLocale()
        XCTAssertEqual(play.numLights, 1)
    }

    func testShredderCatchesPartialOverlapButNotTouchingEdges() throws {
        let play = try fixture([.init(objectIs: 27,
            bounds: QDRect(x: 238, y: 170, width: 72, height: 32), isOn: true)])
        // Inset touch rect's right edge equals the left edge of the blades.
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
        play.theGlider.dest.offset(dh: 1, dv: 0)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderShredding)
    }

    func testGuitarRepeatDelayIsPerInstrument() throws {
        let play = try fixture([
            .init(objectIs: 29, bounds: QDRect(x: 180, y: 120, width: 72, height: 160)),
            .init(objectIs: 29, bounds: QDRect(x: 290, y: 120, width: 72, height: 160)),
        ])
        var sounds: [Int] = []
        play.playSound = { sound, _ in sounds.append(sound) }
        play.stepFrame()
        play.stepFrame()
        play.theGlider.dest.offset(dh: 110, dv: 0)
        play.stepFrame()
        XCTAssertEqual(sounds.filter { $0 == Snd.chord }.count, 2)
    }

    func testFanTurnsForTwelveFramesWithoutKeyThrustOrGravity() throws {
        let play = try fixture([
            .init(objectIs: 12, bounds: QDRect(x: 400, y: 150, width: 32, height: 40), amount: 0, isOn: true),
            .init(objectIs: 12, bounds: QDRect(x: 420, y: 150, width: 32, height: 40), amount: 0, isOn: true),
        ])
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderFaceLeft)
        let start = play.theGlider.dest
        play.input.rightHeld = true
        play.input.batteryHeld = true
        play.batteryTotal = 9
        for _ in 0..<11 { play.stepFrame() }
        XCTAssertEqual(play.theGlider.dest.top, start.top)
        XCTAssertEqual(Int(play.theGlider.dest.left), Int(start.left) - 77)
        XCTAssertEqual(play.theGlider.mode, GC.gliderFaceLeft)
        XCTAssertEqual(play.batteryTotal, 9)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
        XCTAssertFalse(play.theGlider.facingRight)
    }

    func testShredderUsesTheOriginalChuteAndDropsBelowTheRoom() throws {
        let play = try fixture([.init(objectIs: 27,
            bounds: QDRect(x: 215, y: 170, width: 72, height: 32), isOn: true)])
        play.stepFrame()
        let mouth = try XCTUnwrap(play.hotSpots.first { $0.action == GC.shredIt })
        let first = play.theGlider.dest
        XCTAssertEqual(first.left, mouth.bounds.left + 12)
        XCTAssertEqual(first.top, mouth.bounds.bottom)
        XCTAssertEqual(first.height, 1)
        for _ in 0..<35 { play.stepFrame() }
        XCTAssertEqual(play.theGlider.dest.height, 36)
        XCTAssertEqual(play.theGlider.dest.top, first.top)
        let lives = play.mortals
        play.stepFrame()
        XCTAssertEqual(play.theGlider.dest.top, first.top + 8)
        for _ in 0..<40 where play.theGlider.mode == GC.gliderShredding { play.stepFrame() }
        XCTAssertEqual(play.mortals, lives - 1)
    }

    func testChangingShowAirDoesNotFinishASpreadingGreaseSpill() throws {
        let play = try fixture([.init(objectIs: 18,
            bounds: QDRect(x: 210, y: 163, width: 32, height: 29), amount: 400, isOn: true)])
        play.stepFrame()
        for _ in 0..<10 { play.stepFrame() }
        let grease = try XCTUnwrap(play.grease.first)
        let spill = play.hotSpots[grease.hotNum].bounds
        XCTAssertEqual(grease.mode, 2)
        XCTAssertLessThan(spill.right, 370)
        func unspilledPixels() throws -> [UInt8] {
            let bytes = try XCTUnwrap(play.backMap.context.data).assumingMemoryBound(to: UInt8.self)
            let offset = (Int(spill.bottom) - 1) * play.backMap.context.bytesPerRow + 370 * 4
            return Array(UnsafeBufferPointer(start: bytes + offset, count: 16 * 4))
        }
        let before = try unspilledPixels()
        play.showAirflow.toggle()
        XCTAssertEqual(try unspilledPixels(), before)
        XCTAssertEqual(play.hotSpots[grease.hotNum].bounds, spill)
    }

    func testRepaintingKeepsExactlyOneMirror() throws {
        let play = try fixture([.init(objectIs: 41,
            bounds: QDRect(x: 20, y: 100, width: 120, height: 80))])
        let glass = play.mirrorRects
        XCTAssertEqual(glass.count, 1)
        play.showAirflow.toggle()
        XCTAssertEqual(play.mirrorRects, glass)
        play.showAirflow.toggle()
        XCTAssertEqual(play.mirrorRects, glass)
    }

    func testFadingGliderCannotCollectAPrizeOrRetriggerAHazard() throws {
        let play = try fixture([.init(objectIs: 17,
            bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 250)])
        play.startGliderFadingOut(play.theGlider)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderFadingOut)
        XCTAssertEqual(play.theScore, 0)
        XCTAssertTrue(play.getObjectState(room: 0, object: 1))
        play.startGliderFadingIn(play.theGlider)
        play.stepFrame()
        XCTAssertEqual(play.theScore, 0)
    }

    func testLeavingThroughOpenWallPrecedesOldRoomHazards() throws {
        let play = try fixture([.init(objectIs: 2,
            bounds: QDRect(x: 510, y: 150, width: 30, height: 48))])
        var next = play.rt.house.rooms[0]
        next.suite = 1
        play.rt.house.rooms.append(next)
        play.rt.house.rooms[0].bounds = 40
        play.determineRoomOpenings()
        play.drawLocale()
        play.theGlider.dest = QDRect(x: 501, y: 150, width: 48, height: 20)
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 1)
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
    }

    func testSwitchedOffShredderIsSafeAndKeepsOriginalMouth() throws {
        let play = try fixture([.init(objectIs: 27,
            bounds: QDRect(x: 200, y: 170, width: 72, height: 32), isOn: false)])
        let mouth = try XCTUnwrap(play.hotSpots.first { $0.action == GC.shredIt })
        XCTAssertEqual(mouth.bounds, QDRect(x: 200, y: 153, width: 72, height: 24))
        XCTAssertFalse(mouth.isOn)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
    }

    func testFanBodyDoesNotGainPROCollision() throws {
        let play = try fixture([.init(objectIs: 13,
            bounds: QDRect(x: 200, y: 150, width: 32, height: 40), amount: 450, isOn: true)])
        XCTAssertFalse(play.hotSpots.contains { $0.action == GC.dissolveIt })
        let air = try XCTUnwrap(play.hotSpots.first { $0.action == GC.pushItRight })
        XCTAssertEqual(air.bounds, QDRect(x: 232, y: 147, width: 218, height: 20))
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
    }

    func testEnemiesStartOffscreenAndUseOriginalTiming() throws {
        let play = try fixture([])
        play.rt.glider4Rooms[0].animateDelay = 121
        for type in [ObjectWhat.dartLf, ObjectWhat.copterLf, ObjectWhat.balloon] {
            var enemy = Dinah()
            enemy.type = type
            enemy.active = true
            play.resetGlider4Enemy(&enemy, firstAppearance: true)
            XCTAssertFalse(enemy.dest.intersects(QDRect(x: 0, y: -13, width: 512, height: 342)))
            XCTAssertGreaterThanOrEqual(enemy.timer, 30)
            XCTAssertLessThanOrEqual(enemy.timer, 150)
            play.resetGlider4Enemy(&enemy, firstAppearance: false)
            XCTAssertEqual(enemy.timer, 60)
        }
    }

    func testBandHitsSeventhRowBeforeEnemyMovesAndReloadsWithoutBlankFrame() throws {
        let play = try fixture([])
        play.theGlider.facingRight = false
        play.bandsTotal = 2
        play.input.bandHeld = true
        play.stepFrame()
        let launch = try XCTUnwrap(play.bands.first)
        XCTAssertEqual(launch.dest, QDRect(x: 184, y: 156, width: 16, height: 7))
        var dart = Dinah()
        dart.type = ObjectWhat.dartLf
        dart.dest = QDRect(x: 180, y: 162, width: 64, height: 22)
        dart.active = true
        dart.moving = true
        dart.hVel = -8
        dart.vVel = 1
        play.dinahs = [dart]
        play.stepFrame()
        XCTAssertEqual(play.theScore, 300, "HandleBand tests the current enemy rectangle before MoveAnimates")
        XCTAssertEqual(play.dinahs[0].dest.left, 180)
        XCTAssertEqual(play.dinahs[0].dest.top, 174)
        for _ in 0..<18 where play.bandsTotal > 0 {
            play.stepFrame()
            XCTAssertEqual(play.bands.count, 1)
        }
        XCTAssertEqual(play.bandsTotal, 0)
        XCTAssertEqual(play.bands.first?.dest.left, 184)
    }

    func testOneBandCanDownTwoEnemiesAndTheyFallAtTwelve() throws {
        let play = try fixture([])
        var first = Dinah()
        first.type = ObjectWhat.dartLf
        first.dest = QDRect(x: 300, y: 100, width: 64, height: 22)
        first.active = true
        first.moving = true
        first.hVel = -8
        first.vVel = 1
        var second = first
        second.type = ObjectWhat.copterLf
        second.dest = QDRect(x: 308, y: 100, width: 32, height: 32)
        play.dinahs = [first, second]
        var band = BandState()
        band.dest = QDRect(x: 284, y: 106, width: 16, height: 6)
        band.hVel = 16
        play.bands = [band]
        play.stepFrame()
        XCTAssertEqual(play.theScore, 500)
        XCTAssertEqual(play.bands.count, 1)
        XCTAssertEqual(play.dinahs.map(\.vVel), [12, 12])
        let top = play.dinahs[0].dest.top
        play.stepFrame()
        XCTAssertEqual(play.dinahs[0].dest.top - top, 12)
        XCTAssertEqual(play.theScore, 500)
    }

    func testShowAirDoesNotRestartEnemiesOrRemoveBands() throws {
        let play = try fixture([])
        var enemy = Dinah()
        enemy.type = ObjectWhat.dartLf
        enemy.dest = QDRect(x: 300, y: 120, width: 64, height: 22)
        enemy.timer = 17
        enemy.moving = true
        enemy.active = true
        play.dinahs = [enemy]
        play.bandsTotal = 2
        XCTAssertTrue(play.addBand(play.theGlider, h: 0, v: 0, facingRight: true))
        let band = play.bands[0].dest
        play.showAirflow = true
        XCTAssertEqual(play.dinahs.count, 1)
        XCTAssertEqual(play.dinahs[0].dest, enemy.dest)
        XCTAssertEqual(play.dinahs[0].timer, 17)
        XCTAssertEqual(play.bands.count, 1)
        XCTAssertEqual(play.bands[0].dest, band)
    }

    func testPowerSwitchRepeatsOnlyAfterNinetyTicks() throws {
        let play = try fixture([
            .init(objectIs: 12, bounds: QDRect(x: 400, y: 50, width: 32, height: 40), amount: 200, isOn: true),
            .init(objectIs: 28, bounds: QDRect(x: 215, y: 163, width: 18, height: 26), amount: 1),
        ])
        play.stepFrame()
        XCTAssertFalse(play.getObjectState(room: 0, object: 1))
        for _ in 0..<44 {
            play.theGlider.dest = QDRect(x: 200, y: 150, width: 48, height: 20)
            play.stepFrame()
        }
        XCTAssertFalse(play.getObjectState(room: 0, object: 1))
        play.theGlider.dest = QDRect(x: 200, y: 150, width: 48, height: 20)
        play.stepFrame()
        XCTAssertTrue(play.getObjectState(room: 0, object: 1))
    }

    func testRoomCanHaveSixteenEnemiesAlongsideItsObjects() throws {
        let play = try fixture([])
        play.rt.glider4Rooms[0].animateKind = 0
        play.rt.glider4Rooms[0].animateNumber = 16
        play.drawLocale()
        XCTAssertEqual(play.dinahs.filter { $0.type == ObjectWhat.dartLf }.count, 16)
    }

    func testFloorAllowsOriginalFivePixelMargin() throws {
        let play = try fixture([])
        play.theGlider.dest = QDRect(x: 200, y: 294, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
        play.theGlider.dest = QDRect(x: 200, y: 299, width: 48, height: 20)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderFadingOut)
    }

    func testRoomExitWaitsForTailAndKeepsFanDirection() throws {
        let play = try fixture([])
        var next = play.rt.house.rooms[0]
        next.suite = 1
        play.rt.house.rooms.append(next)
        play.rt.house.rooms[0].bounds = 40  // right open, structure
        play.determineRoomOpenings()
        play.drawLocale()
        play.theGlider.facingRight = false
        play.theGlider.dest = QDRect(x: 490, y: 100, width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 0)
        play.theGlider.dest = QDRect(x: 501, y: 100, width: 48, height: 20)
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 1)
        XCTAssertEqual(play.theGlider.dest.left, 0)
        XCTAssertFalse(play.theGlider.facingRight, "Crossing a room must not undo a fan's direction")
    }

    func testSaveUpgradeKeepsCollectedPrizesAndCorrectsOldDefaults() throws {
        let play = try fixture([
            .init(objectIs: 20, bounds: QDRect(x: 100, y: 100, width: 32, height: 26), amount: 80),
            .init(objectIs: 27, bounds: QDRect(x: 300, y: 170, width: 72, height: 32), isOn: false),
        ])
        let current = play.rt.house
        var saved = current
        saved.rooms[0].visited = 1
        if case let .bonus(p, l, points, _, initial) = saved.rooms[0].objects[1]!.data {
            saved.rooms[0].objects[1]!.data = .bonus(topLeft: p, length: l, points: points, state: 0, initial: initial)
        }
        if case let .appliance(p, h, b, d, _, _) = saved.rooms[0].objects[2]!.data {
            saved.rooms[0].objects[2]!.data = .appliance(topLeft: p, height: h, byte0: b, delay: d, initial: 1, state: 1)
        }
        let upgraded = SavedGameStore.upgradeHouseState(saved, using: current)
        XCTAssertEqual(upgraded.rooms[0].visited, 1)
        guard case let .bonus(_, _, _, state, _) = upgraded.rooms[0].objects[1]!.data,
              case let .appliance(_, _, _, _, initial, shredderState) = upgraded.rooms[0].objects[2]!.data else {
            return XCTFail("Save upgrade lost object types")
        }
        XCTAssertEqual(state, 0)
        XCTAssertEqual(initial, 0)
        XCTAssertEqual(shredderState, 0)
    }

    func testNativeGlider4ToasterBallAndFishHaveNoLethalBaseAndRespectExtraDelays() throws {
        // Toaster (33): launches immediately, no dissolveIt base, waits extra/2 frames after landing.
        let toastPlay = try fixture([
            .init(objectIs: 33, bounds: QDRect(x: 200, y: 280, width: 38, height: 27), amount: 140, extra: 40),
        ])
        XCTAssertFalse(toastPlay.hotSpots.contains { $0.action == GC.dissolveIt },
                       "G4 toaster must not create a lethal static base hotspot")
        let toastIdx = try XCTUnwrap(toastPlay.dinahs.indices.first { toastPlay.dinahs[$0].type == ObjectWhat.toaster })
        XCTAssertTrue(toastPlay.dinahs[toastIdx].isG4Native)
        XCTAssertTrue(toastPlay.dinahs[toastIdx].moving, "G4 toaster must launch immediately on room entry")
        let initialVel = toastPlay.dinahs[toastIdx].g4Velocity
        XCTAssertLessThan(initialVel, 0)
        toastPlay.stepFrame()
        XCTAssertEqual(toastPlay.dinahs[toastIdx].g4Velocity - initialVel, 8,
                       "G4 toaster acceleration must be 8/32 (0.25 px/f^2)")
        // Step until toast lands and enters its rest delay.
        var rested = false
        for _ in 0..<120 {
            toastPlay.stepFrame()
            if !toastPlay.dinahs[toastIdx].moving, toastPlay.dinahs[toastIdx].timer > 0 {
                XCTAssertEqual(toastPlay.dinahs[toastIdx].timer, 20, "extra=40 ticks must wait 20 frames")
                rested = true
                break
            }
        }
        XCTAssertTrue(rested, "G4 toaster never completed its launch and entered rest delay")

        // Ball (34): no dissolveIt base, launches immediately, 8/32 accel.
        let ballPlay = try fixture([
            .init(objectIs: 34, bounds: QDRect(x: 200, y: 280, width: 32, height: 32), amount: 120, extra: 0),
        ])
        XCTAssertFalse(ballPlay.hotSpots.contains { $0.action == GC.dissolveIt },
                       "G4 ball must not create a lethal static base hotspot")
        let ballIdx = try XCTUnwrap(ballPlay.dinahs.indices.first { ballPlay.dinahs[$0].type == ObjectWhat.ball })
        XCTAssertTrue(ballPlay.dinahs[ballIdx].isG4Native)
        XCTAssertTrue(ballPlay.dinahs[ballIdx].moving)
        let ballVel0 = ballPlay.dinahs[ballIdx].g4Velocity
        ballPlay.stepFrame()
        XCTAssertEqual(ballPlay.dinahs[ballIdx].g4Velocity - ballVel0, 8, "G4 ball accel must be 8/32")

        // Fish (35): no dissolveIt base, launches immediately, plays a single Snd.drop per leap.
        let fishPlay = try fixture([
            .init(objectIs: 35, bounds: QDRect(x: 200, y: 280, width: 32, height: 29), amount: 160, extra: 40),
        ])
        XCTAssertFalse(fishPlay.hotSpots.contains { $0.action == GC.dissolveIt },
                       "G4 fish bowl must not create a lethal static base hotspot")
        var fishSounds: [Int] = []
        fishPlay.playSound = { snd, _ in fishSounds.append(snd) }
        let fishIdx = try XCTUnwrap(fishPlay.dinahs.indices.first { fishPlay.dinahs[$0].type == ObjectWhat.fish })
        XCTAssertTrue(fishPlay.dinahs[fishIdx].isG4Native)
        XCTAssertTrue(fishPlay.dinahs[fishIdx].moving)
        // Wait through one full leap + landing + rest delay + second launch.
        var landed = false
        for _ in 0..<120 {
            fishPlay.stepFrame()
            if !fishPlay.dinahs[fishIdx].moving {
                landed = true
                break
            }
        }
        XCTAssertTrue(landed)
        fishSounds.removeAll()
        for _ in 0..<30 {
            fishPlay.stepFrame()
            if fishPlay.dinahs[fishIdx].moving {
                break
            }
        }
        XCTAssertTrue(fishPlay.dinahs[fishIdx].moving)
        XCTAssertEqual(fishSounds.filter { $0 == Snd.drop }.count, 1, "G4 fish leap must play Snd.drop once")
        XCTAssertFalse(fishSounds.contains(Snd.fishOut), "G4 fish must not play PRO fishOut")
        XCTAssertFalse(fishSounds.contains(Snd.fishIn), "G4 fish must not play PRO fishIn")
    }

    func testGlider4CandleExactThresholdUpdraftColumnAndEdgeFlame() throws {
        // Candle at left=200 (plus one at left=0 to test edge flame survival).
        let play = try fixture([
            .init(objectIs: 11, bounds: QDRect(x: 200, y: 204, width: 32, height: 21), amount: 80),
            .init(objectIs: 11, bounds: QDRect(x: 0, y: 204, width: 32, height: 21), amount: 80),
        ])
        XCTAssertFalse(play.hotSpots.contains { $0.action == GC.dissolveIt },
                       "G4 candle must not have a lethal static body hotspot")
        XCTAssertEqual(play.flames.count, 2, "Edge candle at left=0 must keep its flame")
        XCTAssertEqual(play.flames[0].dest, QDRect(x: 205, y: 179, width: 16, height: 12))
        XCTAssertEqual(play.flames[1].dest, QDRect(x: 5, y: 179, width: 16, height: 12))

        // Pascal FrameCandle event rect is 16 px wide: (mid - 12, amount, mid + 4, boundRect.top).
        // For bounds x=200..232 (mid=216), shifted top=191, far=67 -> x=204..220, y=67..191.
        let burn = try XCTUnwrap(play.hotSpots.first { $0.action == GC.burnIt && $0.bounds.left > 100 })
        XCTAssertEqual(burn.bounds, QDRect(top: 67, left: 204, bottom: 191, right: 220))
        // Burn threshold is shifted bottom (212) - 48 = 164 (= shifted top 191 - 27).
        XCTAssertEqual(burn.g4BurnThreshold, 164)

        // MoveGlider adds one pixel of gravity to Collision's -7 lift.
        play.theGlider.dest = QDRect(x: 190, y: 144, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal, "Glider at exact threshold (top - 27) must not burn")
        XCTAssertEqual(play.theGlider.vVel, -6)
        XCTAssertEqual(play.theGlider.dest.bottom, 158)

        // 1 px lower (dest.bottom == 165, y=145): ignites and still rises.
        play.theGlider.dest = QDRect(x: 190, y: 145, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderBurning, "Glider 1 px below threshold must ignite")
        XCTAssertEqual(play.theGlider.vVel, -6)
        XCTAssertEqual(play.theGlider.dest.bottom, 159)
    }

    func testFlamesDoNotEnlargeGlider4TouchRect() throws {
        let play = try fixture([.init(objectIs: 2, bounds: QDRect(x: 210, y: 150, width: 40, height: 18))])
        // The obstacle ends at y=155. The glider touches it, but the 16 pixels
        // of additional flame artwork above the paper overlap it.
        play.flagGliderBurning(play.theGlider)
        XCTAssertEqual(play.theGlider.dest.height, 36)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderBurning)
        play.theGlider.dest = QDRect(x: 200, y: 133, width: 48, height: 36)
        play.stepFrame()
        XCTAssertEqual(play.theGlider.mode, GC.gliderFadingOut)
    }

    func testGlider4DripSwellReleaseAccelAndLandingSoundOnly() throws {
        let play = try fixture([
            .init(objectIs: 32, bounds: QDRect(x: 200, y: 60, width: 16, height: 13), amount: 260, extra: 40),
        ])
        XCTAssertFalse(play.hotSpots.contains { $0.action == GC.dissolveIt })
        var sounds: [Int] = []
        play.playSound = { snd, _ in sounds.append(snd) }
        let idx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.drip })
        XCTAssertTrue(play.dinahs[idx].isG4Native)
        // Step through the 8-frame swell phase (g4Phase 53 -> 57); no sound should play on swell or release.
        let holdBottomFixed = Int(play.dinahs[idx].g4HoldRect.bottom) * 32
        var released = false
        for _ in 0..<20 {
            play.stepFrame()
            if play.dinahs[idx].g4Phase == 57 && play.dinahs[idx].moving {
                released = true
                break
            }
        }
        XCTAssertTrue(released, "Drip never transitioned from swell to falling")
        XCTAssertEqual(play.dinahs[idx].g4Position, holdBottomFixed + 160, "G4 drip must release with +5 px offset")
        XCTAssertTrue(sounds.isEmpty, "G4 drip must not play sound on release")
        let velAtRelease = play.dinahs[idx].g4Velocity
        play.stepFrame()
        XCTAssertEqual(play.dinahs[idx].g4Velocity - velAtRelease, 12, "G4 drip accel must be 12/32")

        // Continue until landing: resets g4Phase to 53 and plays Snd.drop once on landing.
        var landed = false
        for _ in 0..<80 {
            play.stepFrame()
            if play.dinahs[idx].g4Phase == 53 && !play.dinahs[idx].moving {
                landed = true
                break
            }
        }
        XCTAssertTrue(landed)
        XCTAssertEqual(sounds.filter { $0 == Snd.drop }.count, 1, "G4 drip must play Snd.drop once on landing")
    }

    func testGlider4DarkRoomHidesStaticToasterDripFishWhilePRODrawsThem() throws {
        let g4Play = try fixture([
            .init(objectIs: 33, bounds: QDRect(x: 100, y: 260, width: 38, height: 27), amount: 120, extra: 120),
            .init(objectIs: 32, bounds: QDRect(x: 220, y: 60, width: 16, height: 13), amount: 260, extra: 120),
            .init(objectIs: 35, bounds: QDRect(x: 340, y: 260, width: 32, height: 29), amount: 140, extra: 120),
        ], condition: 2)
        XCTAssertEqual(g4Play.numLights, 0)

        func hasNonBlackPixels(_ map: PixelMap, in rect: QDRect) throws -> Bool {
            let ptr = try XCTUnwrap(map.context.data).assumingMemoryBound(to: UInt8.self)
            for y in max(0, Int(rect.top))..<min(map.height, Int(rect.bottom)) {
                for x in max(0, Int(rect.left))..<min(map.width, Int(rect.right)) {
                    let o = y * map.context.bytesPerRow + x * 4
                    if ptr[o + 1] > 0 || ptr[o + 2] > 0 || ptr[o + 3] > 0 {
                        return true
                    }
                }
            }
            return false
        }

        XCTAssertFalse(try hasNonBlackPixels(g4Play.backMap, in: QDRect(x: 100, y: 247, width: 38, height: 27)),
                       "G4 dark room must hide static toaster")
        XCTAssertFalse(try hasNonBlackPixels(g4Play.backMap, in: QDRect(x: 220, y: 47, width: 16, height: 13)),
                       "G4 dark room must hide static drip faucet")
        XCTAssertFalse(try hasNonBlackPixels(g4Play.backMap, in: QDRect(x: 340, y: 247, width: 32, height: 29)),
                       "G4 dark room must hide static fish bowl")

        // Guardrail #1: PRO dark rooms STILL draw toaster/drip/fish!
        var proRoom = Room(
            name: PascalString("PRODark", capacity: 28),
            bounds: 0, leftStart: 0, rightStart: 0, unusedByte: 0, visited: 0,
            background: Int16(GC.simpleRoom), tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: 0, suite: 0, openings: 0, numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: Room.maxObjects),
            rawObjectSlots: []
        )
        proRoom.objects[0] = HouseObject(
            what: ObjectWhat.toaster,
            data: .appliance(topLeft: QDPoint(v: 220, h: 120), height: 100, byte0: 0, delay: 4, initial: 1, state: 1)
        )
        proRoom.objectsDidChange()
        var proHouse = House.empty(name: "PRODark")
        proHouse.rooms = [proRoom]
        let proSprites = SpriteStore(resolve: { id in
            Bundle.main.resourceURL?.appendingPathComponent("GameAssets/Images/\(id).png")
        })
        let proPlay = GamePlay(rt: HouseRuntime(house: proHouse), sprites: proSprites)
        proPlay.newGame()
        XCTAssertEqual(proPlay.numLights, 0)
        XCTAssertTrue(try hasNonBlackPixels(proPlay.backMap, in: QDRect(x: 120, y: 220, width: 48, height: 32)),
                      "PRO dark room must still draw toaster per ObjectDrawAll.c")
    }

    func testGlider4BurningGliderCanEscapeViaDuctAndStairs() throws {
        // Suction duct (10, isOn: false) jumping to room 1 (same room) lets burning glider escape.
        let ductPlay = try fixture([
            .init(objectIs: 10, bounds: QDRect(x: 200, y: 24, width: 48, height: 13), amount: 180, extra: 1, isOn: false),
            .init(objectIs: 10, bounds: QDRect(x: 380, y: 24, width: 48, height: 13), amount: 180, extra: 0, isOn: true),
        ])
        ductPlay.flagGliderBurning(ductPlay.theGlider)
        ductPlay.theGlider.dest = QDRect(x: 200, y: -12, width: GC.gliderWide, height: 36)
        ductPlay.theGlider.whole = ductPlay.theGlider.dest
        ductPlay.stepFrame()
        ductPlay.stepFrame()
        XCTAssertTrue(ductPlay.lastTransitionWasSameRoom)
        XCTAssertEqual(ductPlay.theGlider.mode, GC.gliderNormal, "Burning G4 glider should escape through suction duct")
        XCTAssertGreaterThan(Int(ductPlay.theGlider.dest.left), 340)

        // Up-stair (44) exiting house (amount == 0) lets burning glider win instead of burning out.
        let stairPlay = try fixture([
            .init(objectIs: 44, bounds: QDRect(x: 180, y: 54, width: 161, height: 254), amount: 0),
        ])
        stairPlay.onGameOver = { _, _ in }
        stairPlay.flagGliderBurning(stairPlay.theGlider)
        let spot = try XCTUnwrap(stairPlay.hotSpots.first { $0.action == GC.transportIt })
        stairPlay.theGlider.dest = QDRect(
            x: Int(spot.bounds.left) + 10, y: Int(spot.bounds.top) - 26,
            width: GC.gliderWide, height: 36)
        stairPlay.theGlider.whole = stairPlay.theGlider.dest
        stairPlay.stepFrame()
        XCTAssertTrue(stairPlay.gameOver)
        if case .wonHouse = stairPlay.outcome {} else {
            XCTFail("Burning G4 glider taking exit stair should win house")
        }
    }

    func testGlider4MultiStairLastMatchSameRoomAndAntiFarm() throws {
        // Build a 2-room G4 file: Room 1 has an up-stair to Room 2 AND a same-room stair (amount=1).
        // Room 2 has TWO down-stairs (45) at left=60 and left=300; ascending from Room 1 must land at the LAST (left=300).
        var data = Data(repeating: 0, count: Glider4Importer.fileSize)
        data.replaceSubrange(0..<4, with: [1, 0, 0, 2])

        func writeRoom(at index: Int, name: String, objects: [Glider4Importer.G4Object]) {
            var w = BinaryWriter()
            PascalString(name, capacity: 26).write(&w)
            w.s16(Int16(objects.count))
            w.s16(200)
            for i in 0..<8 { w.s16(Int16(i)) }
            w.u8(0); w.u8(0); w.s16(-1); w.s16(0); w.s32(0); w.s16(0)
            for i in 0..<16 {
                var o = Glider4Importer.G4Object()
                if i < objects.count { o = objects[i] }
                w.s16(Int16(o.objectIs))
                o.bounds.write(&w)
                w.s16(Int16(o.amount))
                w.s16(Int16(o.extra))
                var state: UInt8 = 0
                if o.isOn { state = 1 }
                w.u8(state); w.u8(0)
            }
            let start = 1270 + index * 314
            data.replaceSubrange(start..<(start + 314), with: w.data)
        }

        writeRoom(at: 0, name: "Bottom", objects: [
            .init(objectIs: 44, bounds: QDRect(x: 40, y: 54, width: 161, height: 254), amount: 2),
            .init(objectIs: 44, bounds: QDRect(x: 260, y: 54, width: 161, height: 254), amount: 1),
        ])
        writeRoom(at: 1, name: "Top", objects: [
            .init(objectIs: 45, bounds: QDRect(x: 60, y: 54, width: 161, height: 254), amount: 1),
            .init(objectIs: 45, bounds: QDRect(x: 300, y: 54, width: 161, height: 254), amount: 1),
        ])

        let bundle = try Glider4Bundle.makeBundle(from: data, name: "StairsTest")
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let play = session.play
        play.newGame()
        play.flagGliderNormal(play.theGlider)

        // Same-room stair (second stair in room 0, amount == 1):
        let stairSpots = play.hotSpots.filter { $0.action == GC.transportIt }.sorted { $0.bounds.left < $1.bounds.left }
        XCTAssertEqual(stairSpots.count, 2)
        play.theGlider.dest = QDRect(x: Int(stairSpots[1].bounds.left) + 10, y: Int(stairSpots[1].bounds.top) - 4,
                                     width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 0)
        XCTAssertTrue(play.lastTransitionWasSameRoom, "Same-room stair must set lastTransitionWasSameRoom")

        // Ascending into Room 2 must pick the LAST down-stair (x=300), not the first (x=60).
        play.flagGliderNormal(play.theGlider)
        play.g4BonusPauseFrames = 0
        play.g4EntranceSide = 0
        let firstSpot = try XCTUnwrap(play.hotSpots.filter { $0.action == GC.transportIt }.sorted { $0.bounds.left < $1.bounds.left }.first)
        play.theGlider.dest = QDRect(x: Int(firstSpot.bounds.left) + 10, y: Int(firstSpot.bounds.top) - 4,
                                     width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 1)
        XCTAssertFalse(play.lastTransitionWasSameRoom)
        XCTAssertGreaterThan(Int(play.theGlider.dest.left), 250,
                             "Multi-stair room must spawn at the LAST matching staircase (x=300)")

        // Anti-farm: returning down-stairs to Room 1 does NOT re-pay Room 2's bonus when entering via side 1 and leaving side 2.
        let scoreAfterAscent = play.theScore
        XCTAssertGreaterThan(scoreAfterAscent, 0)
        play.g4BonusPauseFrames = 0
        play.glider4RoomExit(side: 2)
        XCTAssertEqual(play.theScore, scoreAfterAscent, "Stair anti-farm must block exiting via opposite stair side")
    }

    func testGlider4MultiFileLocalRoomScoringAndMirrorOffset() throws {
        // Test Part 2 scoring multiplier uses localRoomNumber (1) in The House (room index 40 = Part 2 Room 1).
        guard let theHouse = AssetStore.bundledGlider4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let bundle = try Glider4Bundle.makeBundle(from: theHouse.url, name: "The House")
        let session = try XCTUnwrap(GameSession(bundle: bundle))
        let play = session.play
        play.newGame()
        XCTAssertEqual(play.rt.glider4Rooms[40].localRoomNumber, 1, "Part 2 room 1 must carry localRoomNumber == 1")

        // Leave room 40 immediately (0 loops -> max time bonus = 256 * multiplier).
        // With localRoomNumber == 1, multiplier is 1 -> 500 + 256 = 756 (NOT 500 + 256 * 9 = 2804!).
        play.forceThisRoom(40)
        play.rt.house.rooms[40].visited = 0
        play.theScore = 0
        play.g4LoopsThruRoom = 0
        play.g4EntranceSide = 0
        play.glider4RoomExit(side: 0)
        XCTAssertEqual(play.theScore, 756, "Part 2 Room 1 must use localRoomNumber multiplier 1 (500 + 256)")
        XCTAssertEqual(play.g4BonusPauseFrames, 16)

        // Mirror inset 5 and reflection offset (-32, -32) in a synthetic G4 room.
        let mirrorPlay = try fixture([
            .init(objectIs: 41, bounds: QDRect(x: 40, y: 100, width: 120, height: 80)),
        ])
        XCTAssertEqual(mirrorPlay.mirrorRects, [QDRect(x: 45, y: 92, width: 110, height: 70)],
                       "G4 mirror glass must inset by 5 px on all sides")
    }
}
