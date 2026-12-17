import XCTest

@testable import Glider

/// Exercises the simulation: gravity, thrust, room transitions, and a
/// long random-input fuzz across several classic houses.
final class GameplayTests: XCTestCase {
    private func makePlay(_ houseName: String) throws -> GamePlay {
        guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == houseName }),
              let session = GameSession(bundle: bundle) else {
            throw XCTSkip("\(houseName) missing")
        }
        return session.play
    }

    func testGliderFadesInAndFliesRight() throws {
        let play = try makePlay("Slumberland")
        play.newGame()
        let startRoom = play.thisRoomNumber

        // Let the fade-in finish.
        for _ in 0..<20 {
            play.stepFrame()
        }
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)

        // Hold right; the glider should leave the first room eventually.
        play.input.rightHeld = true
        var roomChanged = false
        for _ in 0..<600 {
            play.stepFrame()
            if play.thisRoomNumber != startRoom {
                roomChanged = true
                break
            }
            if play.gameOver {
                break
            }
        }
        XCTAssertTrue(roomChanged, "Glider never left the first room while flying right")
    }

    func testGravityPullsGliderDown() throws {
        let play = try makePlay("The Asylum Pro")
        play.newGame()
        for _ in 0..<20 {
            play.stepFrame()
        }
        let startBottom = Int(play.theGlider.dest.bottom)
        for _ in 0..<10 {
            play.stepFrame()
            if play.theGlider.mode != GC.gliderNormal {
                break
            }
        }
        // Without lift the glider should not be above where it started.
        XCTAssertGreaterThanOrEqual(Int(play.theGlider.dest.bottom), startBottom)
    }

    func testLongRandomFuzzDoesNotCrash() throws {
        for name in ["Slumberland", "The Asylum Pro", "Demo House", "Castle o' the Air", "In The Mirror"] {
            guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == name }),
                  let session = GameSession(bundle: bundle) else { continue }
            let play = session.play
            play.onGameOver = { _, _ in }
            play.newGame()
            for frame in 0..<900 {
                if frame % 30 == 0 {
                    play.input.leftHeld = Bool.random()
                    play.input.rightHeld = Bool.random()
                    play.input.batteryHeld = Bool.random()
                    play.input.bandHeld = Bool.random()
                }
                if !play.stepFrame() {
                    break
                }
            }
        }
    }

    func testPROFlightRetainsOriginalAccelerationAndRelease() throws {
        let play = try makePlay("Slumberland")
        play.newGame()
        // An empty room from the bundled house: no fan, vent or pickup can
        // change the reference Player.c acceleration sequence.
        let room = try XCTUnwrap(play.rt.house.rooms.firstIndex { Int($0.background) == GC.sky && $0.numObjects == 0 })
        play.forceThisRoom(room)
        play.readyLevel()
        let glider = play.theGlider
        play.flagGliderNormal(glider)
        glider.dest = QDRect(x: 200, y: 100, width: 48, height: 20)
        glider.whole = glider.dest
        var horizontal: [Int] = []
        var vertical: [Int] = []
        for tick in 0..<6 {
            play.input.rightHeld = tick < 3
            play.stepFrame()
            horizontal.append(glider.hVel)
            vertical.append(glider.vVel)
        }
        XCTAssertEqual(horizontal, [2, 4, 5, 3, 1, 0])
        XCTAssertEqual(vertical, [0, 2, 3, 3, 3, 3])
        XCTAssertEqual(glider.dest.left, 215)
        XCTAssertEqual(glider.dest.top, 114)
    }

    func testPROOutletReturnsToDarkBackgroundAfterTheLightSwitch() throws {
        let play = try makePlay("Slumberland")
        play.newGame()
        let room = try XCTUnwrap(play.rt.house.rooms.firstIndex { $0.name.string == "Death Becomes You" })
        play.forceThisRoom(room)
        play.readyLevel()
        XCTAssertEqual(play.numLights, 1)
        let outlets = play.dinahs.indices.filter { play.dinahs[$0].type == ObjectWhat.outlet }
        XCTAssertEqual(outlets.count, 2)
        let outlet = try XCTUnwrap(outlets.last)
        let control = try XCTUnwrap(play.hotSpots.first {
            $0.action == GC.switchIt && play.masterObjects[$0.who].objectLink == 0
        })
        play.flagGliderNormal(play.theGlider)
        play.theGlider.dest = QDRect(x: Int(control.bounds.left) - 8, y: Int(control.bounds.top),
                                     width: 48, height: 20)
        play.theGlider.whole = play.theGlider.dest
        play.stepFrame()
        XCTAssertEqual(play.numLights, 0)
        XCTAssertTrue(outlets.allSatisfy { play.dinahs[$0].hVel == 0 })
        // The last zap tick must show the unlit wall, not the lit frame of
        // the outlet cached when the room was entered.
        play.dinahs[outlet].position = 1
        play.dinahs[outlet].timer = 1
        play.stepFrame()
        let bounds = play.dinahs[outlet].dest
        func pixels(_ map: PixelMap, offset: Int) throws -> Data {
            let bytes = try XCTUnwrap(map.context.data).assumingMemoryBound(to: UInt8.self)
            var result = Data()
            for y in Int(bounds.top)..<Int(bounds.bottom) {
                result.append(bytes + (y + offset) * map.context.bytesPerRow + Int(bounds.left) * 4,
                              count: bounds.width * 4)
            }
            return result
        }
        XCTAssertEqual(try pixels(play.finalMap, offset: GC.scoreboardTall), try pixels(play.backMap, offset: 0))
    }

    private func makeSyntheticPROPlay(rooms: [Room], flags: Int32 = 0, useAssets: Bool = true) -> GamePlay {
        var house = House.empty(name: "SyntheticPRO")
        house.flags = flags
        house.rooms = rooms
        let rt = HouseRuntime(house: house)
        let sprites: SpriteStore
        if useAssets {
            sprites = SpriteStore(resolve: { id in
                Bundle.main.resourceURL?.appendingPathComponent("GameAssets/Images/\(id).png")
            })
        } else {
            sprites = SpriteStore(resolve: { _ in nil })
        }
        return GamePlay(rt: rt, sprites: sprites)
    }

    private func makeEmptyPRORoom(name: String, floor: Int16 = 0, suite: Int16 = 0, objects: [(Int, HouseObject)]) -> Room {
        var slots = [HouseObject?](repeating: nil, count: Room.maxObjects)
        for (slot, obj) in objects {
            slots[slot] = obj
        }
        var room = Room(
            name: PascalString(name, capacity: 28),
            bounds: 0,
            leftStart: 0,
            rightStart: 0,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: floor,
            suite: suite,
            openings: 0,
            numObjects: 0,
            objects: slots,
            rawObjectSlots: []
        )
        room.objectsDidChange()
        return room
    }

    func testTriggerToInvisSwitchAndRemoteGreaseFireCleanly() throws {
        let room0Combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: 0))
        let room1Combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: 1))

        let room0 = makeEmptyPRORoom(name: "Puzzle", floor: 0, suite: 0, objects: [
            (0, HouseObject(
                what: ObjectWhat.floorVent,
                data: .blower(topLeft: QDPoint(v: 310, h: 80), distance: 120, initial: 0, state: 0, vector: 0x01, tall: 0)
            )),
            (1, HouseObject(
                what: ObjectWhat.invisSwitch,
                data: .switchObj(topLeft: QDPoint(v: 60, h: 60), delay: 0, where_: room0Combo, who: 0, type: UInt8(GC.forceOn))
            )),
            (2, HouseObject(
                what: ObjectWhat.trigger,
                data: .switchObj(topLeft: QDPoint(v: 140, h: 160), delay: 1, where_: room0Combo, who: 1, type: 0)
            )),
            (3, HouseObject(
                what: ObjectWhat.trigger,
                data: .switchObj(topLeft: QDPoint(v: 140, h: 280), delay: 1, where_: room1Combo, who: 0, type: 0)
            )),
        ])
        let room1 = makeEmptyPRORoom(name: "Remote", floor: 0, suite: 1, objects: [
            (0, HouseObject(
                what: ObjectWhat.greaseRt,
                data: .bonus(topLeft: QDPoint(v: 200, h: 120), length: 80, points: 0, state: 1, initial: 1)
            )),
        ])

        let play = makeSyntheticPROPlay(rooms: [room0, room1])
        play.newGame()
        play.flagGliderNormal(play.theGlider)

        // Trigger -> invisSwitch -> floorVent ON.
        let triggerToSwitch = try XCTUnwrap(play.hotSpots.indices.first { idx in
            play.hotSpots[idx].action == GC.triggerIt && play.masterObjects[play.hotSpots[idx].who].objectNum == 2
        })
        XCTAssertFalse(play.getObjectState(room: 0, object: 0))
        play.armTrigger(triggerToSwitch)
        for _ in 0..<3 {
            play.handleTriggers()
        }
        XCTAssertTrue(play.getObjectState(room: 0, object: 0), "Trigger -> invisSwitch must flip linked vent ON")
        let ventSpot = try XCTUnwrap(play.hotSpots.first { $0.action == GC.liftIt })
        XCTAssertTrue(ventSpot.isOn, "Linked vent hotspot must activate when triggered via invisSwitch")

        // Trigger -> remote room grease (localLink == -1) must mark remote grease spilled without crashing.
        let triggerToRemote = try XCTUnwrap(play.hotSpots.indices.first { idx in
            play.hotSpots[idx].action == GC.triggerIt && play.masterObjects[play.hotSpots[idx].who].objectNum == 3
        })
        XCTAssertTrue(play.getObjectState(room: 1, object: 0))
        play.armTrigger(triggerToRemote)
        for _ in 0..<3 {
            play.handleTriggers()
        }
        XCTAssertFalse(play.getObjectState(room: 1, object: 0), "Remote grease trigger must set remote grease state to 0")
    }

    func testTripTriggerSemanticsPreserveActiveAndMatchOriginalTiming() throws {
        let room = makeEmptyPRORoom(name: "Trip", floor: 0, suite: 0, objects: [
            (0, HouseObject(
                what: ObjectWhat.toaster,
                data: .appliance(topLeft: QDPoint(v: 200, h: 60), height: 100, byte0: 0, delay: 4, initial: 0, state: 0)
            )),
            (1, HouseObject(
                what: ObjectWhat.toaster,
                data: .appliance(topLeft: QDPoint(v: 200, h: 140), height: 100, byte0: 0, delay: 4, initial: 1, state: 1)
            )),
            (2, HouseObject(
                what: ObjectWhat.outlet,
                data: .appliance(topLeft: QDPoint(v: 180, h: 220), height: 0, byte0: 0, delay: 4, initial: 0, state: 0)
            )),
            (3, HouseObject(
                what: ObjectWhat.drip,
                data: .enemy(topLeft: QDPoint(v: 80, h: 300), length: 180, delay: 8, byte0: 0, initial: 1, state: 1)
            )),
            (4, HouseObject(
                what: ObjectWhat.fish,
                data: .enemy(topLeft: QDPoint(v: 240, h: 360), length: 100, delay: 8, byte0: 0, initial: 1, state: 1)
            )),
            (5, HouseObject(
                what: ObjectWhat.balloon,
                data: .enemy(topLeft: QDPoint(v: 260, h: 420), length: 0, delay: 8, byte0: 0, initial: 0, state: 0)
            )),
        ])

        let play = makeSyntheticPROPlay(rooms: [room])
        var sounds: [Int] = []
        play.playSound = { snd, _ in sounds.append(snd) }
        play.newGame()

        let offToastIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.toaster && !play.dinahs[$0].active })
        let onToastIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.toaster && play.dinahs[$0].active })
        let outletIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.outlet })
        let dripIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.drip })
        let fishIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.fish })
        let balloonIdx = try XCTUnwrap(play.dinahs.indices.first { play.dinahs[$0].type == ObjectWhat.balloon })

        // Inactive toaster must NOT become active or launch.
        play.triggerToast(offToastIdx)
        XCTAssertFalse(play.dinahs[offToastIdx].active)
        XCTAssertFalse(play.dinahs[offToastIdx].moving)

        // Active toaster launches immediately with vVel == -count and toastLaunch sound.
        let expectedVel = -play.dinahs[onToastIdx].count
        play.triggerToast(onToastIdx)
        XCTAssertTrue(play.dinahs[onToastIdx].moving)
        XCTAssertEqual(play.dinahs[onToastIdx].vVel, expectedVel)
        XCTAssertTrue(sounds.contains(Snd.toastLaunch))

        // Inactive outlet must NOT become active or zap.
        play.dinahs[outletIdx].position = 0
        play.triggerOutlet(outletIdx)
        XCTAssertFalse(play.dinahs[outletIdx].active)
        XCTAssertEqual(play.dinahs[outletIdx].position, 0)

        // Active idle outlet zaps immediately.
        play.dinahs[outletIdx].active = true
        play.triggerOutlet(outletIdx)
        XCTAssertEqual(play.dinahs[outletIdx].position, 1)
        XCTAssertTrue(sounds.contains(Snd.zap))

        // Drip sets timer = 7 so next frame reaches timer == 6 (droplet forming stage).
        play.dinahs[dripIdx].moving = false
        play.dinahs[dripIdx].timer = 50
        play.triggerDrip(dripIdx)
        XCTAssertEqual(play.dinahs[dripIdx].timer, 7)

        // Fish launches immediately with frame == 4 and fishOut sound.
        play.dinahs[fishIdx].moving = false
        play.triggerFish(fishIdx)
        XCTAssertTrue(play.dinahs[fishIdx].moving)
        XCTAssertEqual(play.dinahs[fishIdx].frame, 4)
        XCTAssertTrue(sounds.contains(Snd.fishOut))

        // Inactive balloon must NOT become active on triggerDinah.
        play.triggerDinah(balloonIdx)
        XCTAssertFalse(play.dinahs[balloonIdx].active)
    }

    func testSoundTriggerInvokesCustomSoundDirectlyViaSwitchAndViaTrigger() throws {
        let room0Combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: 0))

        let room = makeEmptyPRORoom(name: "Audio", floor: 0, suite: 0, objects: [
            (0, HouseObject(
                what: ObjectWhat.soundTrigger,
                data: .switchObj(topLeft: QDPoint(v: 120, h: 120), delay: 0, where_: 3042, who: 0, type: 0)
            )),
            (1, HouseObject(
                what: ObjectWhat.lightSwitch,
                data: .switchObj(topLeft: QDPoint(v: 120, h: 240), delay: 0, where_: room0Combo, who: 0, type: UInt8(GC.toggle))
            )),
            (2, HouseObject(
                what: ObjectWhat.trigger,
                data: .switchObj(topLeft: QDPoint(v: 120, h: 340), delay: 1, where_: room0Combo, who: 0, type: 0)
            )),
        ])

        let play = makeSyntheticPROPlay(rooms: [room])
        var customSounds: [(id: Int, priority: Int)] = []
        play.playCustomSound = { id, priority in
            customSounds.append((id, priority))
        }
        play.newGame()
        play.flagGliderNormal(play.theGlider)

        let soundHot = try XCTUnwrap(play.hotSpots.indices.first { play.hotSpots[$0].action == GC.soundIt })
        play.handleHotSpotCollision(play.theGlider, soundHot)
        XCTAssertEqual(customSounds.count, 1)
        XCTAssertEqual(customSounds[0].id, 3042)

        let switchHot = try XCTUnwrap(play.hotSpots.indices.first { play.hotSpots[$0].action == GC.switchIt })
        play.handleSwitches(switchHot)
        XCTAssertEqual(customSounds.count, 2, "Switch linked to soundTrigger must play custom sound")
        XCTAssertEqual(customSounds[1].id, 3042)

        let triggerHot = try XCTUnwrap(play.hotSpots.indices.first { play.hotSpots[$0].action == GC.triggerIt })
        play.armTrigger(triggerHot)
        for _ in 0..<3 {
            play.handleTriggers()
        }
        XCTAssertEqual(customSounds.count, 3, "Timer trigger linked to soundTrigger must play custom sound")
        XCTAssertEqual(customSounds[2].id, 3042)
    }

    func testResumeSavedGameRestoresFoilShadowDestStereoAndSafeToSave() throws {
        let room0 = makeEmptyPRORoom(name: "Entry", floor: 0, suite: 0, objects: [])
        let room1 = makeEmptyPRORoom(name: "SavedRoom", floor: 0, suite: 1, objects: [
            (0, HouseObject(
                what: ObjectWhat.stereo,
                data: .appliance(topLeft: QDPoint(v: 200, h: 120), height: 0, byte0: 0, delay: 0, initial: 0, state: 0)
            )),
        ])
        let play = makeSyntheticPROPlay(rooms: [room0, room1])
        let savedHouse = play.rt.house
        let clippedBurningRect = QDRect(x: 310, y: 140, width: 24, height: 26)

        play.resumeSavedGame(
            house: savedHouse,
            roomNumber: 1,
            gliderDest: clippedBurningRect,
            facingLeft: true,
            mortals: 4,
            score: 1250,
            bands: 7,
            battery: 18,
            foil: 6,
            isMusicEnabled: true
        )

        XCTAssertEqual(play.thisRoomNumber, 1)
        XCTAssertTrue(play.showFoil, "Resuming with foil > 0 must enable showFoil")
        XCTAssertEqual(play.foilTotal, 6)
        XCTAssertEqual(play.theGlider.dest.width, GC.gliderWide)
        XCTAssertEqual(play.theGlider.dest.height, GC.gliderHigh)
        XCTAssertEqual(play.theGlider.destShadow.left, play.theGlider.dest.left)
        XCTAssertEqual(play.theGlider.wholeShadow.left, play.theGlider.dest.left)
        XCTAssertEqual(play.displayedScore, 1250)
        XCTAssertEqual(play.theScore, 1250)
        XCTAssertFalse(play.theGlider.facingRight)
        XCTAssertTrue(play.isMusicPlaying)
        XCTAssertTrue(play.getObjectState(room: 1, object: 0))
        XCTAssertTrue(play.isSafeToSave)

        for unsafeMode in [GC.gliderBurning, GC.gliderShredding, GC.gliderFadingOut, GC.gliderLosingFoil, GC.gliderInLimbo] {
            play.theGlider.mode = unsafeMode
            XCTAssertFalse(play.isSafeToSave, "Mode \(unsafeMode) must not be safe to save")
        }
        play.theGlider.mode = GC.gliderNormal
        XCTAssertTrue(play.isSafeToSave)
        play.flagGameOver(.died)
        XCTAssertFalse(play.isSafeToSave)
    }

    func testNewGameMusicSyncAndPhoneBitSetSuppression() {
        let room = makeEmptyPRORoom(name: "Stereo", floor: 0, suite: 0, objects: [
            (0, HouseObject(
                what: ObjectWhat.stereo,
                data: .appliance(topLeft: QDPoint(v: 200, h: 120), height: 0, byte0: 0, delay: 0, initial: 0, state: 0)
            )),
            (1, HouseObject(
                what: ObjectWhat.chimes,
                data: .clutter(bounds: QDRect(x: 80, y: 40, width: 28, height: 60), pict: 0)
            )),
        ])
        let play = makeSyntheticPROPlay(rooms: [room], flags: 0x0000_0002)
        var sounds: [Int] = []
        play.playSound = { snd, _ in sounds.append(snd) }
        play.newGame(isMusicEnabled: true)

        XCTAssertTrue(play.isMusicPlaying)
        XCTAssertTrue(play.getObjectState(room: 0, object: 0), "Stereo state must reflect initial isMusicEnabled")

        play.phoneNextRing = 0
        play.phoneDelay = 0
        play.phoneRings = 3
        play.chimesNextRing = 0
        play.handleTelephone()
        XCTAssertFalse(sounds.contains(Snd.phoneRing), "phoneBitSet (flags & 0x02) must silence telephone rings")
        XCTAssertTrue(sounds.contains(Snd.chime1) || sounds.contains(Snd.chime2), "Chimes must still ring when phoneBitSet is set")

        // Clearing phoneBitSet restores telephone rings.
        sounds.removeAll()
        play.rt.house.flags = 0
        play.phoneNextRing = 0
        play.phoneDelay = 0
        play.phoneRings = 3
        play.handleTelephone()
        XCTAssertTrue(sounds.contains(Snd.phoneRing), "Telephone should ring when phoneBitSet is clear")
    }

    func testBrokenBundledTransportLinksDoNotTeleportGlider() throws {
        let cases: [(house: String, room: Int, slot: Int)] = [
            ("CD Demo House", 72, 22),
            ("ImagineHouse PRO II", 48, 9),
        ]
        for entry in cases {
            let play = try makePlay(entry.house)
            play.newGame()
            guard entry.room < play.rt.numberOfRooms else {
                XCTFail("\(entry.house) missing room \(entry.room)")
                continue
            }
            play.forceThisRoom(entry.room)
            play.readyLevel()
            play.flagGliderNormal(play.theGlider)
            let startRect = QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh)
            play.theGlider.dest = startRect
            play.theGlider.whole = startRect

            if let spot = play.hotSpots.first(where: {
                play.masterObjects[$0.who].roomNum == entry.room
                    && play.masterObjects[$0.who].objectNum == entry.slot
            }) {
                XCTAssertFalse(spot.isOn, "Broken transport in \(entry.house) R\(entry.room) slot \(entry.slot) must be inactive")
                play.startGliderMailingIn(play.theGlider, bounds: spot.bounds, who: spot)
                XCTAssertEqual(play.theGlider.mode, GC.gliderNormal)
                XCTAssertEqual(play.thisRoomNumber, entry.room)
                XCTAssertEqual(play.theGlider.dest, startRect)
            }
        }
    }

    func testMissingApplianceSpriteSheetDoesNotCrash() {
        let room = makeEmptyPRORoom(name: "Appliances", floor: 0, suite: 0, objects: [
            (0, HouseObject(what: ObjectWhat.macPlus, data: .appliance(topLeft: QDPoint(v: 180, h: 40), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
            (1, HouseObject(what: ObjectWhat.tv, data: .appliance(topLeft: QDPoint(v: 180, h: 120), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
            (2, HouseObject(what: ObjectWhat.coffee, data: .appliance(topLeft: QDPoint(v: 180, h: 200), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
            (3, HouseObject(what: ObjectWhat.vcr, data: .appliance(topLeft: QDPoint(v: 180, h: 280), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
            (4, HouseObject(what: ObjectWhat.stereo, data: .appliance(topLeft: QDPoint(v: 180, h: 360), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
            (5, HouseObject(what: ObjectWhat.microwave, data: .appliance(topLeft: QDPoint(v: 180, h: 440), height: 0, byte0: 0, delay: 0, initial: 1, state: 1))),
        ])
        let play = makeSyntheticPROPlay(rooms: [room], useAssets: false)
        play.newGame()
        for idx in play.dinahs.indices {
            switch play.dinahs[idx].type {
            case ObjectWhat.macPlus: play.toggleMacPlus(idx)
            case ObjectWhat.tv: play.toggleTV(idx)
            case ObjectWhat.coffee: play.toggleCoffee(idx)
            case ObjectWhat.vcr: play.toggleVCR(idx)
            case ObjectWhat.stereo: play.toggleStereos(idx)
            case ObjectWhat.microwave: play.toggleMicrowave(idx)
            default: break
            }
        }
        for _ in 0..<60 {
            play.stepFrame()
        }
        XCTAssertTrue(play.playing)
    }

    func testFoilHitNotifiesScoreChangedAndWinSnapsDisplayedScore() {
        let room = makeEmptyPRORoom(name: "Foil", floor: 0, suite: 0, objects: [])
        let play = makeSyntheticPROPlay(rooms: [room])
        var scoreNotifications = 0
        play.onScoreChanged = { scoreNotifications += 1 }
        play.newGame()
        play.flagGliderNormal(play.theGlider)
        play.theGlider.dest = QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.foilTotal = 3
        play.showFoil = true

        var dart = Dinah()
        dart.type = ObjectWhat.dartLf
        dart.dest = QDRect(x: 210, y: 150, width: 64, height: 22)
        dart.active = true
        dart.moving = true
        dart.hVel = -8
        play.dinahs = [dart]

        scoreNotifications = 0
        play.evenFrame = true
        play.checkDynamicCollision(0, play.theGlider)
        XCTAssertEqual(play.foilTotal, 2)
        XCTAssertGreaterThan(scoreNotifications, 0, "Foil hit must call onScoreChanged")

        play.theScore = 9000
        play.displayedScore = 1000
        play.flagGameOver(.wonHouse)
        XCTAssertEqual(play.displayedScore, 9000, "Winning must snap displayedScore to theScore")
    }

    func testWinningStarIsIncludedInTheLastDisplayedScore() {
        let star = HouseObject(what: ObjectWhat.star, data: .bonus(
            topLeft: QDPoint(v: 150, h: 210), length: 0, points: 0, state: 1, initial: 1))
        let play = makeSyntheticPROPlay(rooms: [makeEmptyPRORoom(name: "Finish", objects: [(0, star)])])
        play.newGame()
        play.theScore = 1500
        play.displayedScore = 500
        play.flagGliderNormal(play.theGlider)
        play.theGlider.dest = QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        var finalScore: Int?
        play.onGameOver = { _, score in finalScore = score }
        play.stepFrame()
        XCTAssertTrue(play.gameOver)
        XCTAssertEqual(play.numStarsRemaining, 0)
        XCTAssertEqual(play.theScore, 6500)
        XCTAssertEqual(play.displayedScore, 6500)
        XCTAssertEqual(play.scoreboardSignature?.displayedScore, 6500)
        for _ in 0..<16 { play.stepFrame() }
        XCTAssertEqual(finalScore, 6500)
        XCTAssertEqual(play.displayedScore, finalScore)
    }

    func testPROSwitchTogglingVentRefreshesShowAirOverlay() throws {
        let room0Combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: 0))
        let room = makeEmptyPRORoom(name: "AirRefresh", floor: 0, suite: 0, objects: [
            (0, HouseObject(
                what: ObjectWhat.floorVent,
                data: .blower(topLeft: QDPoint(v: 310, h: 160), distance: 120, initial: 0, state: 0, vector: 0x01, tall: 0)
            )),
            (1, HouseObject(
                what: ObjectWhat.lightSwitch,
                data: .switchObj(topLeft: QDPoint(v: 120, h: 300), delay: 0, where_: room0Combo, who: 0, type: UInt8(GC.toggle))
            )),
        ])
        let play = makeSyntheticPROPlay(rooms: [room])
        play.showAirflow = true
        play.newGame()
        let ventSpot = try XCTUnwrap(play.hotSpots.first { $0.action == GC.liftIt })
        XCTAssertFalse(ventSpot.isOn)

        func snapshot(_ rect: QDRect) throws -> Data {
            let bytes = try XCTUnwrap(play.backMap.context.data).assumingMemoryBound(to: UInt8.self)
            var out = Data()
            for y in Int(rect.top)..<Int(rect.bottom) {
                out.append(bytes + y * play.backMap.context.bytesPerRow + Int(rect.left) * 4,
                           count: rect.width * 4)
            }
            return out
        }

        let before = try snapshot(ventSpot.bounds)
        let switchHot = try XCTUnwrap(play.hotSpots.indices.first { play.hotSpots[$0].action == GC.switchIt })
        play.handleSwitches(switchHot)
        let after = try snapshot(ventSpot.bounds)
        XCTAssertNotEqual(before, after, "Toggling a local PRO vent must redraw Show Air in backMap")
    }
}
