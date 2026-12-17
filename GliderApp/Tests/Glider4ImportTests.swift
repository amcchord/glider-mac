import ImageIO
import XCTest

@testable import Glider

final class Glider4ImportTests: XCTestCase {
    private func glider4HouseURL(_ name: String) throws -> URL {
        try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == name }?.url)
    }

    func testBundledGlider4HousesPlayWithEraAssets() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        XCTAssertFalse(g4Houses.isEmpty, "No bundled Glider 4 houses")
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            XCTFail("The House missing")
            return
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)

        // Era artwork and sounds must be in the bundle.
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: bundle.url.appendingPathComponent("images/3000.png").path),
            "Glider 4 room backgrounds missing")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: bundle.url.appendingPathComponent("images/4000.png").path),
            "Glider 4 object sheet override missing")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: bundle.url.appendingPathComponent("sounds/\(1000 + Snd.fadeOut).wav").path),
            "Glider 4 sound overrides missing")

        // And the house must be playable with them.
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open converted bundle")
            return
        }
        let play = session.play
        play.newGame()

        // The floor vents in the first room must have working air columns
        // (Glider 4 amount fields are absolute coordinates).
        let vents = play.hotSpots.filter { $0.action == GC.liftIt && $0.isOn }
        XCTAssertFalse(vents.isEmpty, "First room's floor vents are not lifting")
        if let vent = vents.first {
            XCTAssertGreaterThan(vent.bounds.height, 100, "Vent air column too short: \(vent.bounds)")
        }

        play.input.rightHeld = true
        var reachedAnotherRoom = false
        for frame in 0..<600 {
            if !play.stepFrame() {
                break
            }
            if play.thisRoomNumber != 0 {
                reachedAnotherRoom = true
            }
            if frame == 40 || frame == 150 || frame == 290 {
                dumpFrame(play, "/tmp/glider4-thehouse-\(frame).png")
            }
        }
        XCTAssertTrue(reachedAnotherRoom, "Glider never left the first room")
        XCTAssertNotNil(play.currentFrameImage())
    }

    private func dumpFrame(_ play: GamePlay, _ path: String) {
        guard let img = play.currentFrameImage(),
              let dest = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) else {
            return
        }
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
    }

    private func pixels(_ map: PixelMap, in rect: QDRect) -> [UInt8] {
        guard let data = map.context.data else { return [] }
        let left = max(0, Int(rect.left))
        let top = max(0, Int(rect.top))
        let right = min(map.width, Int(rect.right))
        let bottom = min(map.height, Int(rect.bottom))
        guard left < right, top < bottom else { return [] }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let rowBytes = map.context.bytesPerRow
        var result: [UInt8] = []
        result.reserveCapacity((right - left) * (bottom - top) * 4)
        for y in top..<bottom {
            let start = y * rowBytes + left * 4
            result.append(contentsOf: UnsafeBufferPointer(start: bytes + start, count: (right - left) * 4))
        }
        return result
    }

    func testCandleRoomWithAirflow() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.showAirflow = false
        play.newGame()
        // Room 37: "Love these Candles..."
        play.forceThisRoom(37)
        play.determineRoomOpenings()
        play.showAirflow = true
        play.drawLocale()
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-candles.png")

        // Candles must have lift columns in addition to burn zones.
        let lifts = play.hotSpots.filter { $0.action == GC.liftIt && $0.isOn }
        let burns = play.hotSpots.filter { $0.action == GC.burnIt && $0.isOn }
        XCTAssertFalse(burns.isEmpty, "Candle room has no burn zones")
        XCTAssertFalse(lifts.isEmpty, "Candles are not lifting")
    }

    func testBalloonRoomHasAnimatedHazards() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()
        // Room 4: "You're invited..." has balloons via the room animation.
        play.forceThisRoom(4)
        play.determineRoomOpenings()
        play.drawLocale()
        let balloons = play.dinahs.filter { $0.type == ObjectWhat.balloon && $0.active }
        XCTAssertFalse(balloons.isEmpty, "Balloon room has no active balloons")

        // Let them fly and verify one starts moving.
        var anyMoving = false
        for _ in 0..<400 {
            play.stepFrame()
            if play.dinahs.contains(where: { $0.type == ObjectWhat.balloon && $0.moving }) {
                anyMoving = true
                break
            }
        }
        XCTAssertTrue(anyMoving, "Balloons never launched")
        dumpFrame(play, "/tmp/glider4-balloons.png")
    }

    func testBalloonSpawnsAreRandomized() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()
        // Room 4: "You're invited..." has balloons.
        play.forceThisRoom(4)
        play.determineRoomOpenings()
        play.drawLocale()

        // Watch several respawn cycles: spawn positions must vary.
        var spawnLefts = Set<Int>()
        var lastMoving = false
        for _ in 0..<3000 {
            play.stepFrame()
            if let balloon = play.dinahs.first(where: { $0.type == ObjectWhat.balloon }) {
                if balloon.moving, !lastMoving {
                    spawnLefts.insert(Int(balloon.dest.left))
                }
                lastMoving = balloon.moving
            }
            if spawnLefts.count >= 3 {
                break
            }
        }
        XCTAssertGreaterThanOrEqual(spawnLefts.count, 2, "Balloon spawn position never varied: \(spawnLefts)")
    }

    func testOutletAndPaintingRooms() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()
        // Room 8 (index 7): outlet on a lit wall - Glider 4 outlets zap
        // immediately on room entry, spark for a second, then go idle
        // without leaving a mark behind (the spark frames are masked).
        play.forceThisRoom(7)
        play.determineRoomOpenings()
        play.drawLocale()
        for _ in 0..<10 {
            play.stepFrame()
        }
        dumpFrame(play, "/tmp/glider4-outlet-sparking.png")
        let sparking = play.dinahs.first { $0.type == ObjectWhat.outlet }
        XCTAssertEqual(sparking?.position, 1, "Outlet should zap on room entry")
        for _ in 0..<40 {
            play.stepFrame()
        }
        dumpFrame(play, "/tmp/glider4-outlet-idle.png")
        let idle = play.dinahs.first { $0.type == ObjectWhat.outlet }
        XCTAssertEqual(idle?.position, 0, "Outlet zap should have ended")

        // The wall around the idle outlet must be untouched - the spark
        // glow must not linger once the zap ends (the outlet plate itself
        // legitimately has a yellow-checkered face).
        if let dinah = idle, let frame = play.currentFrameImage() {
            let check = dinah.dest.insetBy(dh: -8, dv: -8)
            var leftoverGlow = 0
            if let crop = frame.cropping(to: CGRect(
                x: Int(check.left), y: Int(check.top) + GC.scoreboardTall,
                width: check.width, height: check.height)) {
                let map = PixelMap(width: crop.width, height: crop.height)
                map.copyBits(from: crop, srcRect: QDRect(x: 0, y: 0, width: crop.width, height: crop.height),
                             destRect: QDRect(x: 0, y: 0, width: crop.width, height: crop.height))
                if let data = map.context.data {
                    // ARGB byte order (premultipliedFirst, big-endian).
                    let buf = data.assumingMemoryBound(to: UInt8.self)
                    for y in 0..<crop.height {
                        for x in 0..<crop.width {
                            let roomX = Int(check.left) + x
                            let roomY = Int(check.top) + y
                            let insidePlate = roomX >= Int(dinah.dest.left) && roomX < Int(dinah.dest.right)
                                && roomY >= Int(dinah.dest.top) && roomY < Int(dinah.dest.bottom)
                            if insidePlate {
                                continue
                            }
                            let i = y * crop.width + x
                            let r = buf[i * 4 + 1]
                            let g = buf[i * 4 + 2]
                            if r > 240, g > 240 {
                                leftoverGlow += 1
                            }
                        }
                    }
                }
            }
            XCTAssertEqual(leftoverGlow, 0, "Spark glow left behind around the outlet")
        }

        // Room 1 (index 1... room 2 in Glider 4 terms) painting sanity dump.
        play.forceThisRoom(1)
        play.determineRoomOpenings()
        play.drawLocale()
        for _ in 0..<10 {
            play.stepFrame()
        }
        dumpFrame(play, "/tmp/glider4-painting.png")
    }

    func testTimeBonusAwardedOnRoomExit() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()
        XCTAssertTrue(play.isGlider4Era)

        play.input.rightHeld = true
        var scoreAtExit = -1
        let outgoingName = play.displayedRoomName
        let roomSample = QDRect(x: 0, y: 140, width: GC.roomWide, height: 150)
        var outgoing: [UInt8] = []
        for _ in 0..<900 {
            if play.theGlider.dest.left > 500 {
                outgoing = pixels(play.finalMap, in: roomSample)
            }
            play.stepFrame()
            if play.thisRoomNumber != 0 {
                scoreAtExit = play.theScore
                break
            }
        }
        XCTAssertNotEqual(scoreAtExit, -1, "Glider never left the first room")
        // Room 1 pays 500 (CalcRoomScore) plus a time bonus of
        // (256 - loops) x 1; crossing takes well under 256 frames.
        XCTAssertGreaterThan(scoreAtExit, 500, "Time bonus was not awarded")
        XCTAssertEqual(play.g4BonusPauseFrames, 16)
        XCTAssertNotEqual(play.thisRoom.name.string, outgoingName)
        XCTAssertEqual(play.displayedRoomName, outgoingName)
        XCTAssertFalse(outgoing.isEmpty)
        XCTAssertTrue(pixels(play.finalMap, in: roomSample) == outgoing,
                      "CheckForTimeBonus draws over the departing room")
        dumpFrame(play, "/tmp/glider4-timebonus.png")
        play.showAirflow.toggle()
        for _ in 0..<15 { play.stepFrame() }
        XCTAssertEqual(play.displayedRoomName, outgoingName)
        XCTAssertTrue(pixels(play.finalMap, in: roomSample) == outgoing,
                      "The frame must stay frozen even if Show Air changes")
        play.stepFrame()
        XCTAssertEqual(play.displayedRoomName, play.thisRoom.name.string)
        XCTAssertFalse(pixels(play.finalMap, in: roomSample) == outgoing)
        XCTAssertEqual(play.theScore, scoreAtExit)

        // Re-entering and leaving the first room again must not pay twice.
        play.forceThisRoom(0)
        let after = play.theScore
        play.glider4RoomExit(side: 0)
        XCTAssertEqual(play.theScore, after, "Room paid its visit score twice")
    }

    func testTimeBonusPreservesLastClockPickupFrameAndScore() throws {
        let play = try makeTheHouseSession().play
        play.newGame()
        play.flagGliderNormal(play.theGlider)
        let clock = try XCTUnwrap(play.hotSpots.first {
            play.masterObjects[$0.who].theObject?.what == ObjectWhat.yellowClock
        })
        let glider = play.theGlider
        glider.dest = QDRect(x: Int(clock.bounds.left), y: Int(clock.bounds.top),
                             width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest
        play.stepFrame()
        let pickup = try XCTUnwrap(play.g4PickupCaption)
        XCTAssertGreaterThan(pickup.amount, 0)
        let sample = QDRect(x: Int(glider.dest.left) - 10, y: Int(glider.dest.top),
                            width: 90, height: 90)
        let lastFrame = pixels(play.finalMap, in: sample)
        XCTAssertFalse(lastFrame.isEmpty)

        glider.dest.offset(dh: 501 - Int(glider.dest.left), dv: 0)
        glider.whole = glider.dest
        play.stepFrame()
        XCTAssertEqual(play.thisRoomNumber, 1)
        XCTAssertTrue(pixels(play.finalMap, in: sample) == lastFrame)
        XCTAssertEqual(play.displayedScore, pickup.amount + 500 + 254)
        for _ in 0..<16 { play.stepFrame() }
        XCTAssertEqual(play.theScore, pickup.amount + 500 + 254)
        play.forceThisRoom(0)
        play.readyLevel()
        XCTAssertFalse(play.hotSpots.contains {
            $0.isOn && play.masterObjects[$0.who].theObject?.what == ObjectWhat.yellowClock
        })
    }

    func testDarkRoomsAndAirOutRooms() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()
        play.showAirflow = true

        // Room 11 (index 10) starts with the lights out; its light switch
        // (forceOn) brings them back.
        play.forceThisRoom(10)
        play.determineRoomOpenings()
        play.drawLocale()
        play.renderFrame()
        XCTAssertEqual(play.numLights, 0, "Lights-out room is not dark")
        dumpFrame(play, "/tmp/glider4-darkroom.png")
        guard let darkVent = play.hotSpots.first(where: {
            ($0.action == GC.liftIt || $0.action == GC.dropIt) && $0.isOn
        }) else {
            XCTFail("Dark room has no air column")
            return
        }
        guard let lightSwitch = play.hotSpots.indices.first(where: { index in
            let who = play.hotSpots[index].who
            return play.masterObjects[who].theObject?.what == ObjectWhat.lightSwitch
        }) else {
            XCTFail("Dark room has no light switch")
            return
        }
        play.handleHotSpotCollision(play.theGlider, lightSwitch)
        XCTAssertGreaterThan(play.numLights, 0, "Light switch did not illuminate the room")
        let litWithAir = pixels(play.backMap, in: darkVent.bounds)
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-lit-air.png")
        play.showAirflow = false
        let litWithoutAir = pixels(play.backMap, in: darkVent.bounds)
        XCTAssertNotEqual(litWithAir, litWithoutAir, "Air was not redrawn when the lights came on")

        // Room 29 (index 28) starts with the air off; the thermostat is
        // there to turn it back on.
        play.forceThisRoom(28)
        play.determineRoomOpenings()
        play.showAirflow = true
        play.drawLocale()
        let liftsBefore = play.hotSpots.filter { $0.action == GC.liftIt && $0.isOn }
        XCTAssertTrue(liftsBefore.isEmpty, "Air-out room's vents are blowing")
        XCTAssertGreaterThan(play.numLights, 0, "Air-out room should still be lit")
        guard let dormantAir = play.hotSpots.first(where: {
            ($0.action == GC.liftIt || $0.action == GC.dropIt) && !$0.isOn
        }) else {
            XCTFail("Air-out room has no dormant air column")
            return
        }
        guard let thermostat = play.hotSpots.indices.first(where: { index in
            let who = play.hotSpots[index].who
            return play.masterObjects[who].theObject?.what == ObjectWhat.thermostat
        }) else {
            XCTFail("Air-out room has no thermostat")
            return
        }
        play.handleHotSpotCollision(play.theGlider, thermostat)
        XCTAssertTrue(play.hotSpots.contains(where: {
            ($0.action == GC.liftIt || $0.action == GC.dropIt) && $0.isOn
        }), "Thermostat did not restore the room's air")
        let thermostatWithAir = pixels(play.backMap, in: dormantAir.bounds)
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-thermostat-air.png")
        play.showAirflow = false
        let thermostatWithoutAir = pixels(play.backMap, in: dormantAir.bounds)
        XCTAssertNotEqual(
            thermostatWithAir, thermostatWithoutAir,
            "Air was not drawn when the thermostat restored it")
        play.forceThisRoom(0)
        play.readyLevel()
        play.forceThisRoom(28)
        play.readyLevel()
        play.showAirflow = true
        XCTAssertTrue(play.hotSpots.contains { $0.bounds == dormantAir.bounds && $0.isOn })
        XCTAssertTrue(pixels(play.backMap, in: dormantAir.bounds) == thermostatWithAir,
                      "Room 29 must still have air after returning")
    }

    func testGlider4GreaseUsesPascalGeometryAndRestsWithoutJitter() throws {
        let url = try glider4HouseURL("Glass House")
        let data = try Data(contentsOf: url)
        let parsed = try Glider4Importer.parseRooms(data)
        if let spilledRoom = parsed.rooms.firstIndex(where: { room in
            room.objects.contains(where: { $0.objectIs == 18 && !$0.isOn })
        }) {
            let imported = try Glider4Importer.importHouse(data, name: "Glass House")
            let state = imported.rooms[spilledRoom].objects.compactMap { object -> UInt8? in
                guard let object, object.what == ObjectWhat.greaseRt,
                      case let .bonus(_, _, _, state, _) = object.data else { return nil }
                return state
            }.first
            XCTAssertEqual(state, 0, "A grease spill saved as fallen was reset upright")
        }
        guard let roomIndex = parsed.rooms.firstIndex(where: { room in
            room.objects.contains(where: { $0.objectIs == 18 && $0.isOn })
        }), let original = parsed.rooms[roomIndex].objects.first(where: {
            $0.objectIs == 18 && $0.isOn
        }) else {
            XCTFail("Glass House has no standing grease")
            return
        }
        let bundle = try Glider4Bundle.makeBundle(from: data, name: "Glass House")
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open Glass House")
            return
        }
        let play = session.play
        play.newGame()
        play.forceThisRoom(roomIndex)
        play.determineRoomOpenings()
        play.drawLocale()

        guard let masterIndex = play.masterObjects.firstIndex(where: {
            $0.roomNum == roomIndex && $0.theObject?.what == ObjectWhat.greaseRt
        }), let greaseObject = play.masterObjects[masterIndex].theObject else {
            XCTFail("Imported room has no grease")
            return
        }
        let expectedArt = original.bounds.offsetBy(dh: 0, dv: Glider4Importer.vShift)
        XCTAssertEqual(play.rt.objectRect(greaseObject), expectedArt, "Grease art moved from its Pascal bounds")

        let hotIndex = play.masterObjects[masterIndex].hotNum
        XCTAssertGreaterThanOrEqual(hotIndex, 0)
        play.handleHotSpotCollision(play.theGlider, hotIndex)
        for _ in 0..<600 where play.grease[play.masterObjects[masterIndex].dynaNum].mode != 3 {
            play.handleGrease()
        }

        let slideIndex = play.masterObjects[masterIndex].hotNum
        let slide = play.hotSpots[slideIndex]
        let expectedSlide = QDRect(
            top: Int16(Int(expectedArt.bottom) - 5), left: expectedArt.right,
            bottom: expectedArt.bottom, right: Int16(original.amount))
        XCTAssertEqual(slide.action, GC.slideIt)
        XCTAssertEqual(slide.bounds, expectedSlide, "Spill does not match SetUpGrease")
        XCTAssertEqual(
            play.grease[play.masterObjects[masterIndex].dynaNum].dest, expectedArt,
            "Fallen grease art shifted away from its original bounds")

        let glider = play.theGlider
        play.flagGliderNormal(glider)
        let restingBottom = Int(expectedSlide.top) + 6
        glider.dest = QDRect(
            x: Int(expectedSlide.left) + 12, y: restingBottom - GC.gliderHigh,
            width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest
        var bottoms: [Int16] = []
        for _ in 0..<20 {
            XCTAssertTrue(play.sectGlider(glider, expectedSlide, false))
            glider.vDesiredVel = 3
            play.handleHotSpotCollision(glider, slideIndex)
            play.moveGliderNormal(glider)
            bottoms.append(glider.dest.bottom)
        }
        XCTAssertEqual(Set(bottoms), [Int16(restingBottom)], "Glider jitters instead of resting on grease")
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-grease.png")
    }

    func testWindowStormAndKettle() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let data = try Data(contentsOf: theHouse.url)
        let bundle = try Glider4Bundle.makeBundle(from: data, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open bundle")
            return
        }
        let play = session.play
        play.newGame()

        // Room 5 (index 4) has a wall window: a storm must be registered
        // and its bolts confined to the panes.
        play.forceThisRoom(4)
        play.determineRoomOpenings()
        play.drawLocale()
        XCTAssertFalse(play.g4Storms.isEmpty, "Window room has no storm")
        play.g4Storms[0].phase = 1
        play.stepFrame()
        dumpFrame(play, "/tmp/glider4-window-storm.png")

        // Room 36 (index 35) has the tea kettle: its dinah carries the
        // 128x128 steam zone up-left of the spout.
        play.forceThisRoom(35)
        play.determineRoomOpenings()
        play.drawLocale()
        play.renderFrame()
        let kettles = play.dinahs.filter { $0.type == ObjectWhat.coffee }
        XCTAssertEqual(kettles.count, 1, "Kettle room has no kettle dinah")
        XCTAssertFalse(
            play.hotSpots.contains { $0.action == GC.dissolveIt && $0.bounds.left >= 430 && $0.bounds.top >= 150 },
            "Glider 4 tea kettle body must not register a lethal dissolveIt hotspot"
        )
        if let kettle = kettles.first,
           let idx = play.dinahs.firstIndex(where: { $0.type == ObjectWhat.coffee }) {
            XCTAssertEqual(kettle.dest.width, 128, "Steam zone is not 128 wide")
            // Position inside the unobstructed lower-left portion of the 128x128
            // steam zone (below the overhead cabinet and left of the floor vent).
            let safeSteamRect = QDRect(
                x: Int(kettle.dest.left) + 2, y: Int(kettle.dest.top) + 84,
                width: GC.gliderWide, height: GC.gliderHigh)

            // Non-flight modes (gliderFadingIn) must NOT be pushed by kettle steam.
            play.theGlider.mode = GC.gliderFadingIn
            play.theGlider.dest = safeSteamRect
            play.theGlider.whole = safeSteamRect
            play.dinahs[idx].timer = 1
            play.stepFrame()
            XCTAssertEqual(play.dinahs[idx].position, 10, "Kettle steam must last exactly 10 frames")
            XCTAssertEqual(play.theGlider.dest, safeSteamRect, "Kettle steam must not push a fading-in glider")

            // MoveGlider adds one pixel of gravity to steamIt's (-7, -7).
            play.flagGliderNormal(play.theGlider)
            play.theGlider.dest = safeSteamRect
            play.theGlider.whole = safeSteamRect
            play.stepFrame()
            XCTAssertEqual(play.theGlider.vVel, -6, "Steam must lift six pixels after gravity")
            XCTAssertEqual(play.theGlider.hVel, -7, "Steam did not push the glider left at -7")

            // Energize right (+16) composes additively with steam (-7) -> hVel == +9.
            play.theGlider.dest = safeSteamRect
            play.theGlider.whole = safeSteamRect
            play.theGlider.facingRight = true
            play.batteryTotal = 10
            play.input.rightHeld = true
            play.input.batteryHeld = true
            play.stepFrame()
            XCTAssertEqual(play.theGlider.hVel, 9, "Energize must compose additively with kettle steam (16 - 7 = 9)")
            XCTAssertEqual(play.theGlider.vVel, -6)
            play.input.rightHeld = false
            play.input.batteryHeld = false

            // Frames 4..9 advance through the middle of the 10-frame burst without leaving the safe zone.
            for _ in 0..<6 {
                play.flagGliderNormal(play.theGlider)
                play.theGlider.dest = safeSteamRect
                play.theGlider.whole = safeSteamRect
                play.stepFrame()
            }

            // Frame 10 is the final active steam frame (position == 1).
            play.flagGliderNormal(play.theGlider)
            play.theGlider.dest = safeSteamRect
            play.theGlider.whole = safeSteamRect
            play.stepFrame()
            XCTAssertEqual(play.dinahs[idx].position, 1, "Frame 10 must be the final active steam frame")
            XCTAssertEqual(play.theGlider.vVel, -6, "Frame 10 must still apply kettle steam lift")
            XCTAssertEqual(play.theGlider.hVel, -7, "Frame 10 must still apply kettle steam push")

            // Frame 11 ends the burst (position -> 0) and no longer pushes the glider.
            play.theGlider.dest = safeSteamRect
            play.theGlider.whole = safeSteamRect
            play.stepFrame()
            XCTAssertEqual(play.dinahs[idx].position, 0)
            XCTAssertEqual(play.theGlider.vVel, 3, "Steam burst must stop lifting after 10 frames")
            XCTAssertEqual(play.theGlider.hVel, 0, "Steam burst must stop pushing horizontally after 10 frames")
        }
        dumpFrame(play, "/tmp/glider4-kettle.png")
    }

    private func makeTheHouseSession() throws -> GameSession {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let bundle = try Glider4Bundle.makeBundle(from: theHouse.url, name: theHouse.name)
        guard let session = GameSession(bundle: bundle) else {
            throw XCTSkip("Could not open bundle")
        }
        return session
    }

    func testMontyHallThirdIntakeContinuesIntoPartTwo() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        XCTAssertEqual(play.rt.numberOfRooms, 63, "The House did not include its 23-room sequel file")
        XCTAssertEqual(play.rt.house.rooms[39].name.string, "Monty Hall")
        XCTAssertEqual(play.rt.house.rooms[40].name.string, "Welcome to Part 2!")

        play.forceThisRoom(39)
        play.determineRoomOpenings()
        play.drawLocale()
        let intakeSpots = play.hotSpots.filter { spot in
            spot.action == GC.ductItUp
        }.sorted { left, right in
            left.bounds.left < right.bounds.left
        }
        XCTAssertEqual(intakeSpots.count, 4, "Monty Hall should have four selectable intake ducts")
        guard intakeSpots.count >= 3 else { return }

        // The third suction duct carries destination 41 in the original.
        // In a linked house that is part two, room 1 (global room index 40).
        let thirdIntake = intakeSpots[2]
        let master = play.masterObjects[thirdIntake.who]
        guard let object = play.rt.house.rooms[39].objects[master.objectNum],
              case let .transport(_, _, where_, who, _) = object.data else {
            XCTFail("Third intake did not import as a transport")
            return
        }
        let (_, suite) = play.rt.extractFloorSuite(Int(where_))
        XCTAssertEqual(suite, 40)
        XCTAssertNotEqual(who, Glider4Importer.exitHouseWho)

        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(
            x: Int(thirdIntake.bounds.left)
                + (thirdIntake.bounds.width - GC.gliderWide) / 2,
            y: Int(thirdIntake.bounds.top)
                + (thirdIntake.bounds.height - GC.gliderHigh) / 2,
            width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest

        for _ in 0..<12 where play.thisRoomNumber == 39 {
            play.stepFrame()
        }
        XCTAssertEqual(play.thisRoomNumber, 40)
        XCTAssertFalse(play.gameOver, "Third Monty Hall intake incorrectly finished the house")
    }

    func testOldTheHouseSaveUpgradesToLinkedTopology() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        guard let theHouse = g4Houses.first(where: { $0.name == "The House" }) else {
            throw XCTSkip("The House missing")
        }
        let firstPart = try Data(contentsOf: theHouse.url)
        var savedHouse = try Glider4Importer.importHouse(firstPart, name: theHouse.name)
        savedHouse.rooms[0].visited = 1

        let bundle = try Glider4Bundle.makeBundle(from: theHouse.url, name: theHouse.name)
        let currentData = try Data(contentsOf: bundle.houseDataURL)
        let currentHouse = try HouseFile.read(currentData)
        let upgraded = SavedGameStore.upgradeHouseState(savedHouse, using: currentHouse)

        XCTAssertEqual(upgraded.rooms.count, 63)
        XCTAssertEqual(upgraded.rooms[0].visited, 1)
        let montyIntakes = upgraded.rooms[39].objects.compactMap { object -> HouseObject? in
            guard let object, object.what == ObjectWhat.ceilingTrans else { return nil }
            return object
        }.sorted { left, right in
            guard case let .transport(leftPoint, _, _, _, _) = left.data,
                  case let .transport(rightPoint, _, _, _, _) = right.data else {
                return false
            }
            return leftPoint.h < rightPoint.h
        }
        XCTAssertEqual(montyIntakes.count, 4)
        guard montyIntakes.count >= 3,
              case let .transport(_, _, where_, who, _) = montyIntakes[2].data else {
            return
        }
        let (_, suite) = HouseRuntime(house: upgraded).extractFloorSuite(Int(where_))
        XCTAssertEqual(suite, 40)
        XCTAssertNotEqual(who, Glider4Importer.exitHouseWho)
    }

    func testUpStaircaseTransports() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 10 (index 9) "Up a Down Staircase": flying to the top of
        // the stairs (trigger zone y 41-49, x 256-353) ascends to room 18.
        play.forceThisRoom(9)
        play.determineRoomOpenings()
        play.drawLocale()
        play.theGlider.dest = QDRect(x: 280, y: 28, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        var reached = false
        for _ in 0..<120 {
            play.stepFrame()
            if play.thisRoomNumber == 17 {
                reached = true
                break
            }
        }
        XCTAssertTrue(reached, "Glider never ascended the staircase (still in room \(play.thisRoomNumber))")
    }

    func testVentHoverStaysBelowTable() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 3 (index 2) "Under Me!": the middle floor vent's column tops
        // out 21 px below the table above it - the hovering glider must not
        // clip the table (Glider 4 vertical motion has no inertia).
        play.forceThisRoom(2)
        play.determineRoomOpenings()
        play.drawLocale()
        play.theGlider.dest = QDRect(x: 345, y: 230, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.flagGliderNormal(play.theGlider)
        var minTop = Int.max
        for _ in 0..<400 {
            play.stepFrame()
            XCTAssertTrue(play.playing)
            minTop = min(minTop, Int(play.theGlider.dest.top))
            if play.theGlider.mode == GC.gliderFadingOut {
                break
            }
        }
        XCTAssertNotEqual(play.theGlider.mode, GC.gliderFadingOut, "Glider died hovering on the vent")
        // The table bottom sits at y=174 (shifted); the glider's touch rect
        // (top + 5) must stay below it.
        XCTAssertGreaterThan(minTop + 5, 174, "Glider hovered into the table (min top \(minTop))")
    }

    func testSuctionDuctIsVisibleAndTransports() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 7 (index 6): the left ceiling duct is off (a suction duct)
        // and jumps to this same room's blowing duct on the right.
        play.forceThisRoom(6)
        play.determineRoomOpenings()
        play.drawLocale()
        let suctionDucts = play.thisRoom.objects.compactMap { $0 }.filter { $0.what == ObjectWhat.ceilingTrans }
        XCTAssertEqual(suctionDucts.count, 1, "Off duct did not import as a visible ceiling transport")
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-suction-duct.png")

        // Touch the actual 8px opening, not PRO's former 48px suction area.
        play.theGlider.dest = QDRect(x: 38, y: 8, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.flagGliderNormal(play.theGlider)
        var travelled = false
        for _ in 0..<200 {
            play.stepFrame()
            if Int(play.theGlider.dest.left) > 300 {
                travelled = true
                break
            }
        }
        XCTAssertTrue(travelled, "Suction duct never carried the glider across the room")
    }

    func testSuctionDuctOnlyHeySoundAndNoRegenerate() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 7 (index 6): suction duct on the left, blowing duct on the
        // right. Glider 4's moveIt plays only the "Hey!" sound and the
        // glider appears at the destination instantly - no suck-up on the
        // way in, no regenerate on the way out.
        play.forceThisRoom(6)
        play.determineRoomOpenings()
        play.drawLocale()

        guard let hot = play.hotSpots.first(where: { $0.action == GC.ductItUp }) else {
            XCTFail("Suction duct has no hot spot")
            return
        }
        var sounds: [Int] = []
        play.playSound = { index, _ in sounds.append(index) }

        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(
            x: Int(hot.bounds.left) + (hot.bounds.width - GC.gliderWide) / 2,
            y: Int(hot.bounds.top) + (hot.bounds.height - GC.gliderHigh) / 2,
            width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest

        var modes = Set<Int>()
        var arrived = false
        for _ in 0..<10 {
            play.stepFrame()
            modes.insert(glider.mode)
            if glider.mode == GC.gliderNormal, Int(glider.dest.left) > 300 {
                arrived = true
                break
            }
        }
        XCTAssertTrue(arrived, "Suction duct never dropped the glider at the far duct")
        XCTAssertFalse(modes.contains(GC.gliderDuctingUp), "Duct played the PRO suck-up animation")
        XCTAssertFalse(modes.contains(GC.gliderDuctingIn), "Duct played the PRO duct-in animation")
        XCTAssertFalse(modes.contains(GC.gliderTransportingIn), "Duct arrival regenerated the glider")
        XCTAssertTrue(sounds.contains(Snd.dontExit), "The Hey! sound did not play")
        XCTAssertFalse(sounds.contains(Snd.transIn), "The beam-in sound played")
        XCTAssertFalse(sounds.contains(Snd.transOut), "The beam-out sound played")
    }

    func testStairsTravelSilentlyAndKeepGliderPosition() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Find an up-stair transport (imported as custom pict 3102 followed
        // by an invisible transport in the next slot).
        var stair: (room: Int, slot: Int)? = nil
        outer: for roomIndex in 0..<play.rt.house.rooms.count {
            for slot in 1..<GC.maxRoomObs {
                if play.glider4StairDirection(room: roomIndex, slot: slot) == 1 {
                    stair = (roomIndex, slot)
                    break outer
                }
            }
        }
        guard let stair else {
            XCTFail("The House has no up stairs")
            return
        }
        play.forceThisRoom(stair.room)
        play.determineRoomOpenings()
        play.drawLocale()

        guard let hot = play.hotSpots.first(where: { spot in
            spot.action == GC.transportIt
                && play.masterObjects[spot.who].roomNum == stair.room
                && play.masterObjects[spot.who].objectNum == stair.slot
        }) else {
            XCTFail("Stair transport has no hot spot")
            return
        }
        var sounds: [Int] = []
        play.playSound = { index, _ in sounds.append(index) }

        // Park the glider on the trigger zone at the top of the stairs.
        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(
            x: Int(hot.bounds.left) + (hot.bounds.width - GC.gliderWide) / 2,
            y: Int(hot.bounds.top) - 6, width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest

        var modes = Set<Int>()
        var arrivedRoom = -1
        for _ in 0..<40 {
            play.stepFrame()
            modes.insert(glider.mode)
            if play.thisRoomNumber != stair.room, glider.mode == GC.gliderNormal {
                arrivedRoom = play.thisRoomNumber
                break
            }
        }
        XCTAssertNotEqual(arrivedRoom, -1, "Stairs never took the glider to the next room")
        dumpFrame(play, "/tmp/glider4-stair-arrival.png")
        XCTAssertFalse(modes.contains(GC.gliderTransportingIn), "Stair arrival regenerated the glider")
        XCTAssertTrue(modes.contains(GC.gliderG4Ascending), "Glider never climbed after the stair trip")
        XCTAssertFalse(sounds.contains(Snd.dontExit), "Stairs played the Hey! sound")
        XCTAssertFalse(sounds.contains(Snd.transIn), "Stairs played the beam-in sound")
        XCTAssertFalse(sounds.contains(Snd.transOut), "Stairs played the beam-out sound")
        // ScrollUp spawns the glider at the foot of the destination room's
        // down staircase; it climbs until its top passes y=220 (G4 coords),
        // ending in the lower middle of the room - never at the ceiling.
        let finalTop = Int(glider.dest.top)
        XCTAssertGreaterThan(finalTop, 150, "Glider arrived near the ceiling (top \(finalTop))")
        XCTAssertLessThan(finalTop, 250, "Glider never climbed from the stair base (top \(finalTop))")
    }

    func testMirrorReflectsGlider() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 4 (index 3), "Looking at you...": a large wall mirror.
        play.forceThisRoom(3)
        play.determineRoomOpenings()
        play.drawLocale()
        XCTAssertFalse(play.mirrorRects.isEmpty, "Mirror room built no mirror region")

        // Park the glider so its reflection offset (-16, -32) lands inside
        // the mirror glass, then compare the glass pixels with and without
        // the glider present.
        let glass = play.mirrorRects[0]
        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(
            x: Int(glass.left) + glass.width / 2, y: Int(glass.top) + glass.height / 2 + 32,
            width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest
        glider.destShadow.left = glider.dest.left
        glider.destShadow.right = glider.dest.right

        func glassPixels() -> [UInt8] {
            play.renderFrame()
            guard let img = play.currentFrameImage(),
                  let cropped = img.cropping(to: CGRect(
                    x: Int(glass.left), y: Int(glass.top) + GC.scoreboardTall,
                    width: glass.width, height: glass.height)),
                  let data = cropped.dataProvider?.data as Data? else {
                return []
            }
            return [UInt8](data)
        }

        let withGlider = glassPixels()
        glider.dontDraw = true
        let withoutGlider = glassPixels()
        XCTAssertFalse(withGlider.isEmpty)
        XCTAssertNotEqual(withGlider, withoutGlider, "No reflection appears in the mirror")
        glider.dontDraw = false
        play.renderFrame()
        dumpFrame(play, "/tmp/glider4-mirror.png")
    }

    func testTheHouseRendersItsPlaneFromTheOriginalObjectSheet() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()
        let g = play.theGlider
        play.flagGliderNormal(g)
        g.dest = QDRect(x: 145, y: 100, width: 48, height: 20)
        g.whole = g.dest
        // Compare the presented room pixels with an independent composition
        // from the original 48×20 art and silhouette, including transparency.
        let body = QDRect(x: 0, y: 0, width: 48, height: 20)
        let art = try XCTUnwrap(play.sprites.image(Glider4FlightArt.sheetID)?.cropping(to: CGRect(x: 0, y: 0, width: 48, height: 20)))
        let mask = try XCTUnwrap(play.sprites.image(Glider4FlightArt.maskID)?.cropping(to: CGRect(x: 0, y: 0, width: 48, height: 20)))
        let expected = PixelMap(body)
        expected.copyBits(from: play.backMap, srcRect: g.dest, destRect: body)
        expected.copyBits(from: try XCTUnwrap(SpriteStore.applyMask(art, mask: mask)), srcRect: body, destRect: body)
        play.renderFrame()
        XCTAssertEqual(pixels(play.finalMap, in: g.dest.offsetBy(dh: 0, dv: GC.scoreboardTall)), pixels(expected, in: body))
        dumpFrame(play, "/tmp/glider4-original-player.png")
    }

    func testOpenWindowBuffetsGlider() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()

        // Room 5 (index 4), "You're invited...": has a wall window. Force
        // it open, then confirm the drifting glider gets random shoves.
        play.forceThisRoom(4)
        for (slot, objOpt) in play.rt.house.rooms[4].objects.enumerated() {
            guard var obj = objOpt, obj.what == ObjectWhat.wallWindow,
                  case let .clutter(bounds, _) = obj.data else { continue }
            obj.data = .clutter(bounds: bounds, pict: 1)
            play.rt.house.rooms[4].objects[slot] = obj
        }
        play.rt.house.rooms[4].objectsDidChange()
        play.determineRoomOpenings()
        play.drawLocale()
        XCTAssertTrue(play.g4WindowOpen, "Open window not detected")

        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(x: 232, y: 100, width: GC.gliderWide, height: GC.gliderHigh)
        glider.whole = glider.dest
        var horizontalMoves = Set<Int>()
        for _ in 0..<60 {
            play.stepFrame()
            horizontalMoves.insert(Int(glider.dest.left))
            if glider.mode != GC.gliderNormal {
                break
            }
        }
        XCTAssertGreaterThan(horizontalMoves.count, 1, "Turbulence never moved the glider sideways")
    }

    func testGlider4BurnLastsFiveSeconds() throws {
        let session = try makeTheHouseSession()
        let play = session.play
        play.newGame()
        let glider = play.theGlider
        play.flagGliderBurning(glider)
        XCTAssertEqual(glider.wasMode, 150, "Glider 4 burn should last 300 ticks (150 frames)")
    }

    func testPowerSwitchWiredToFan() throws {
        let url = try glider4HouseURL("The House")
        let data = try Data(contentsOf: url)
        let house = try Glider4Importer.importHouse(data, name: "The House")
        // Room 21 (index 20) has a power switch wired to object 5 (a fan);
        // room 22 (index 21) one wired to object 4.
        var found = false
        for room in [house.rooms[20], house.rooms[21]] {
            for objOpt in room.objects {
                guard let obj = objOpt, obj.what == ObjectWhat.powerSwitch else { continue }
                if case let .switchObj(_, _, where_, who, _) = obj.data {
                    XCTAssertNotEqual(where_, -1, "Power switch left unwired")
                    let (_, suite) = HouseRuntime(house: house).extractFloorSuite(Int(where_))
                    XCTAssertEqual(Int16(suite), room.suite)
                    let target = room.objects[Int(who)]
                    XCTAssertNotNil(target, "Power switch wired to an empty slot")
                    found = true
                }
            }
        }
        XCTAssertTrue(found, "No wired power switches found")
    }

    func testImportAllBundledGlider4Houses() throws {
        let g4Houses = AssetStore.bundledGlider4Houses
        XCTAssertFalse(g4Houses.isEmpty)
        for houseRef in g4Houses {
            let data = try Data(contentsOf: houseRef.url)
            XCTAssertTrue(Glider4Importer.looksLikeGlider4House(data), houseRef.name)
            let house = try Glider4Importer.importHouse(data, name: houseRef.name)
            // Round-trip through the PRO format.
            let written = HouseFile.write(house)
            let reread = try HouseFile.read(written)
            XCTAssertEqual(reread.rooms.count, house.rooms.count, houseRef.name)
        }
    }

    func testImportTheHouse() throws {
        let url = try glider4HouseURL("The House")
        let data = try Data(contentsOf: url)
        XCTAssertTrue(Glider4Importer.looksLikeGlider4House(data))
        let house = try Glider4Importer.importHouse(data, name: "The House")
        XCTAssertGreaterThanOrEqual(house.rooms.count, 10)
        // Imported houses must round-trip through the PRO format.
        let written = HouseFile.write(house)
        let reread = try HouseFile.read(written)
        XCTAssertEqual(reread.rooms.count, house.rooms.count)

        // And must be playable.
        let rt = HouseRuntime(house: house)
        let sprites = SpriteStore(resolve: { id in
            Bundle.main.resourceURL?
                .appendingPathComponent("GameAssets/Images/\(id).png")
        })
        let play = GamePlay(rt: rt, sprites: sprites)
        play.newGame()
        play.input.rightHeld = true
        for _ in 0..<300 {
            if !play.stepFrame() {
                break
            }
        }
    }

    func testNativeGlider4ArtOverridesPresentAndNoDuplicateHouse() throws {
        let files = AssetStore.bundledGlider4Houses
        XCTAssertFalse(
            files.contains { $0.name == "House of the Rising Sun 1" },
            "Duplicate House of the Rising Sun 1.glider4 must be removed"
        )
        let starting = AssetStore.startingGlider4Houses(from: files)
        let risingSunEntries = starting.filter { $0.name.lowercased().contains("rising sun") }
        XCTAssertEqual(risingSunEntries.count, 1, "House of the Rising Sun should appear only once in starting houses")

        let theHouse = try glider4HouseURL("The House")
        let bundle = try Glider4Bundle.makeBundle(from: theHouse, name: "The House")
        let imagesDir = bundle.url.appendingPathComponent("images")
        for id in [4007, 5007, 4011, 5011, 4012, 5012, 4013, 5013] {
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: imagesDir.appendingPathComponent("\(id).png").path),
                "Expected native Glider 4 override \(id).png in converted bundle"
            )
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: imagesDir.appendingPathComponent("3101.png").path),
            "Orphan 3101.png must not be bundled"
        )
    }

    func testImporterHardeningFullRoomAndMetadataSchema() throws {
        // Corrupt room counts (0 and 41) must throw HouseFileError.corruptHeader.
        for badCount: Int16 in [0, 41] {
            var bad = Data(repeating: 0, count: Glider4Importer.fileSize)
            bad[0] = 0x01
            bad[1] = 0x00
            bad[2] = UInt8((UInt16(bitPattern: badCount) >> 8) & 0xFF)
            bad[3] = UInt8(UInt16(bitPattern: badCount) & 0xFF)
            XCTAssertThrowsError(try Glider4Importer.parseRooms(bad)) { error in
                guard case HouseFileError.corruptHeader = error else {
                    XCTFail("Expected corruptHeader for count \(badCount), got \(error)")
                    return
                }
            }
        }

        // Full 16-object room with 7 stairs + room enemies must not drop exitRight or fall back arrivalSlot to 0.
        var fullData = Data(repeating: 0, count: Glider4Importer.fileSize)
        fullData.replaceSubrange(0..<4, with: [1, 0, 0, 1])
        var writer = BinaryWriter()
        PascalString("Packed", capacity: 26).write(&writer)
        writer.s16(16)
        writer.s16(200)
        for i in 0..<8 { writer.s16(Int16(i)) }
        writer.u8(0)  // leftOpen
        writer.u8(1)  // rightOpen
        writer.s16(0) // animateKind = dart
        writer.s16(5) // animateNumber = 5 (must NOT consume PRO object slots)
        writer.s32(60)
        writer.s16(0)
        for i in 0..<16 {
            if i < 7 {
                writer.s16(44) // upStairs (takes 2 PRO slots: visual + invisTrans)
                QDRect(x: i * 40, y: 54, width: 161, height: 254).write(&writer)
                writer.s16(1)
                writer.s16(0)
                writer.u8(0)
                writer.u8(0)
            } else {
                writer.s16(1) // table
                QDRect(x: 20 + i * 20, y: 200, width: 32, height: 10).write(&writer)
                writer.s16(0)
                writer.s16(0)
                writer.u8(0)
                writer.u8(0)
            }
        }
        fullData.replaceSubrange(1270..<1584, with: writer.data)
        let imported = try Glider4Importer.importHouse(fullData, name: "Packed")
        XCTAssertEqual(imported.rooms[0].bounds & 8, 8, "exitRight must be preserved")
        let allInvisTrans = imported.rooms[0].objects.compactMap { $0 }.filter { $0.what == ObjectWhat.invisTrans }
        let exitTransports = allInvisTrans.filter { obj in
            if case let .transport(_, _, _, who, _) = obj.data {
                return who == Glider4Importer.exitHouseWho
            }
            return false
        }
        XCTAssertEqual(exitTransports.count, 1, "exitRight win transport must not be dropped on a full room")
        let stairTransports = allInvisTrans.filter { obj in
            if case let .transport(_, _, _, who, _) = obj.data {
                return who != Glider4Importer.exitHouseWho
            }
            return false
        }
        XCTAssertEqual(stairTransports.count, 7, "All 7 stairs must fit without enemy slot waste")
        for transport in stairTransports {
            if case let .transport(_, _, _, who, _) = transport.data {
                XCTAssertEqual(who, Glider4Importer.defaultArrivalWho,
                               "Stair destination must use defaultArrivalWho sentinel instead of slot 0")
            }
        }

        // Extreme Int16 coordinates must not trap during import or drawLocale.
        var extreme = Data(repeating: 0, count: Glider4Importer.fileSize)
        extreme.replaceSubrange(0..<4, with: [1, 0, 0, 1])
        var ew = BinaryWriter()
        PascalString("Extreme", capacity: 26).write(&ew)
        ew.s16(2)
        ew.s16(200)
        for i in 0..<8 { ew.s16(Int16(i)) }
        ew.u8(0); ew.u8(0); ew.s16(-1); ew.s16(0); ew.s32(0); ew.s16(0)
        ew.s16(8)
        QDRect(top: Int16.min, left: Int16.min, bottom: Int16.max, right: Int16.max).write(&ew)
        ew.s16(Int16.min); ew.s16(Int16.max); ew.u8(1); ew.u8(0)
        ew.s16(11)
        QDRect(top: Int16.max, left: Int16.min, bottom: Int16.min, right: Int16.max).write(&ew)
        ew.s16(Int16.max); ew.s16(0); ew.u8(1); ew.u8(0)
        for _ in 2..<16 {
            ew.s16(0); QDRect.zero.write(&ew); ew.s16(0); ew.s16(0); ew.u8(0); ew.u8(0)
        }
        extreme.replaceSubrange(1270..<1584, with: ew.data)
        let extremeBundle = try Glider4Bundle.makeBundle(from: extreme, name: "Extreme")
        let extremeSession = try XCTUnwrap(GameSession(bundle: extremeBundle))
        extremeSession.play.newGame()
        XCTAssertTrue(extremeSession.play.playing)

        // Versioned glider4.json and legacy array fallback both decode cleanly.
        let versionedRT = HouseRuntime(house: House.empty())
        applyGlider4Overrides(versionedRT, bundle: extremeBundle)
        XCTAssertEqual(versionedRT.glider4Rooms.count, 1)
        let sidecarData = try Data(contentsOf: extremeBundle.url.appendingPathComponent("glider4.json"))
        let decodedEnvelope = try JSONDecoder().decode(Glider4Importer.HouseMetadata.self, from: sidecarData)
        XCTAssertEqual(decodedEnvelope.schemaVersion, Glider4Importer.metadataSchemaVersion)

        let legacyDir = FileManager.default.temporaryDirectory.appendingPathComponent("g4-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: legacyDir) }
        let legacyData = try JSONEncoder().encode(decodedEnvelope.rooms)
        try legacyData.write(to: legacyDir.appendingPathComponent("glider4.json"))
        let legacyRT = HouseRuntime(house: House.empty())
        applyGlider4Overrides(legacyRT, bundle: HouseBundle(name: "Legacy", url: legacyDir))
        XCTAssertEqual(legacyRT.glider4Rooms.count, 1)

        // Opening Part 2 redirects via firstFile to Part 1 ("The House").
        if let part2 = AssetStore.bundledGlider4Houses.first(where: { $0.name == "The House 2" }) {
            let chain = try Glider4Bundle.sourceFiles(startingAt: part2.url)
            XCTAssertEqual(chain.count, 2)
            XCTAssertEqual(chain[0].url.deletingPathExtension().lastPathComponent, "The House")
            XCTAssertEqual(chain[1].url.deletingPathExtension().lastPathComponent, "The House 2")
        }

        // Strict continuationURL must ignore bogus non-Glider4 sibling files (e.g. Part2.txt).
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("g4-cont-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        if let realPart1 = AssetStore.bundledGlider4Houses.first(where: { $0.name == "The House" }) {
            let realBytes = try Data(contentsOf: realPart1.url)
            let p1URL = tempDir.appendingPathComponent("The House.glider4")
            try realBytes.write(to: p1URL)
            // Create a bogus text file matching the continuation base name "The House 2".
            try Data("not a glider 4 house".utf8).write(to: tempDir.appendingPathComponent("The House 2.txt"))
            let files = try Glider4Bundle.sourceFiles(startingAt: p1URL)
            XCTAssertEqual(files.count, 1, "Strict continuation lookup must ignore non-Glider4 sibling .txt files")
        }
    }
}
