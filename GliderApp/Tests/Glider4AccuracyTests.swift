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

    func testThermostatRestoresOnlyThisVisitsAirAndSoundsOnce() throws {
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
        play.stepFrame()
        XCTAssertEqual(vents(), [true, true])
        XCTAssertEqual(sounds.filter { $0 == Snd.blowerOn }.count, 1)
        play.showAirflow = true
        XCTAssertEqual(vents(), [true, true], "Changing Show Air must not reset the room")
        play.drawLocale()
        XCTAssertEqual(vents(), [false, false], "Entering the room again restores its air-out condition")
    }

    func testReturningRearmsTrickButNotPaper() throws {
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
        XCTAssertEqual(play.theScore, 550)
        XCTAssertEqual(sounds.filter { $0 == Snd.bird }.count, 2)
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

    func testLegacyCollectedTrickRearmsFromOriginalRoomRecord() throws {
        let play = try fixture([.init(objectIs: 19,
            bounds: QDRect(x: 210, y: 160, width: 36, height: 35), amount: 175)])
        // Old releases persisted this visit-only bonus as a collected PRO prize.
        let spot = try XCTUnwrap(play.hotSpots.first { $0.action == GC.rewardIt })
        let slot = play.masterObjects[spot.who].objectNum
        XCTAssertTrue(play.setObjectState(room: 0, object: slot, action: 0, local: spot.who))
        play.readyLevel()
        play.stepFrame()
        XCTAssertEqual(play.theScore, 175)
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
}
