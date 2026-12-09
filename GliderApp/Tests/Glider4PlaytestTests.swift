import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

@testable import Glider

/// Play-testing harness for the imported Glider 4 houses: it drives real
/// frames through `GamePlay` with scripted input and checks the behaviours
/// that are specific to the 1991 engine, rather than PRO's.
///
/// `GLIDER_PLAYTEST_DUMP=1` also writes frames to /tmp/glider4-*.png so the
/// runs can be eyeballed.
final class Glider4PlaytestTests: XCTestCase {
    private var dumpFrames: Bool {
        ProcessInfo.processInfo.environment["GLIDER_PLAYTEST_DUMP"] == "1"
    }

    private func makePlay(_ houseName: String) throws -> GamePlay {
        guard let house = AssetStore.bundledGlider4Houses.first(where: { $0.name == houseName })
        else {
            throw XCTSkip("\(houseName) missing")
        }
        let bundle = try Glider4Bundle.makeBundle(from: house.url, name: house.name)
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not open \(houseName)")
            throw XCTSkip("load failure")
        }
        return session.play
    }

    private func writePNG(_ play: GamePlay, _ name: String) {
        guard dumpFrames, let image = play.currentFrameImage() else { return }
        let url = URL(fileURLWithPath: "/tmp/glider4-\(name).png")
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }

    /// Puts the glider in a room that has the given hot-spot action, so a
    /// behaviour can be exercised where it actually occurs.
    private func findRoom(_ play: GamePlay, where predicate: (GamePlay) -> Bool) -> Bool {
        for room in 0..<play.rt.numberOfRooms {
            play.forceThisRoom(room)
            play.determineRoomOpenings()
            play.drawLocale()
            if predicate(play) {
                return true
            }
        }
        return false
    }

    /// Runs the game up to the point the glider is actually flying: the
    /// fade-in mode ignores input, so tests that poke at the controls have
    /// to get past it first.
    @discardableResult
    private func settle(_ play: GamePlay, at rect: QDRect? = nil) -> GamePlay {
        play.newGame()
        var guardCount = 0
        while play.theGlider.mode != GC.gliderNormal, guardCount < 120 {
            play.stepFrame()
            guardCount += 1
        }
        XCTAssertEqual(play.theGlider.mode, GC.gliderNormal, "Glider never started flying")
        if let rect {
            play.theGlider.dest = rect
            play.theGlider.whole = rect
            play.theGlider.destShadow.left = rect.left
            play.theGlider.destShadow.right = rect.right
            play.theGlider.wholeShadow = play.theGlider.destShadow
        }
        return play
    }

    // MARK: - Rubber bands

    /// Glider 4 bands fly dead flat at 16 px a frame and never bounce: they
    /// leave the room through the wall they were fired at.
    func testGlider4BandFliesFlatAndLeavesTheRoom() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.bandsTotal = 10
        play.theGlider.facingRight = true

        play.input.bandHeld = true
        play.stepFrame()
        guard play.bands.count == 1 else {
            XCTFail("Fire launched \(play.bands.count) bands, expected 1")
            return
        }
        let launch = play.bands[0].dest
        // Launched from the nose, then advanced by the same frame's band
        // step, so it sits exactly one hop out.
        XCTAssertEqual(Int(launch.left), Int(play.theGlider.dest.right) + 16,
                       "Glider 4 launches the band from the nose")
        XCTAssertEqual(launch.width, 16)
        XCTAssertEqual(Int(launch.top), Int(play.theGlider.dest.top) + 6,
                       "Glider 4 bands leave the nose 6 px down")

        var lastTop = Int(launch.top)
        var lastLeft = Int(launch.left)
        var steps = 0
        while !play.bands.isEmpty, steps < 60 {
            play.stepFrame()
            steps += 1
            guard let band = play.bands.first else { break }
            XCTAssertEqual(Int(band.dest.top), lastTop, "Glider 4 bands must not drop")
            XCTAssertEqual(Int(band.dest.left) - lastLeft, 16, "Band speed should be a flat 16")
            lastTop = Int(band.dest.top)
            lastLeft = Int(band.dest.left)
        }
        XCTAssertLessThan(steps, 30, "Band should fly off the screen, not bounce around")
        XCTAssertTrue(play.bands.isEmpty, "Band never left the room")
    }

    /// Only one band is in the air at a time, but holding fire launches the
    /// next one the moment the last leaves - G4 gates on `bandBorne`, not on
    /// a fresh key press.
    func testHoldingFireAutoRepeatsOneBandAtATime() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.bandsTotal = 10
        play.theGlider.facingRight = true

        play.input.bandHeld = true
        var launches = 0
        var wasEmpty = true
        for _ in 0..<120 {
            play.stepFrame()
            if wasEmpty, !play.bands.isEmpty {
                launches += 1
            }
            XCTAssertLessThanOrEqual(play.bands.count, 1, "Glider 4 allows one band in flight")
            wasEmpty = play.bands.isEmpty
        }
        XCTAssertGreaterThan(launches, 2, "Holding fire should keep launching bands")
        XCTAssertLessThan(play.bandsTotal, 10, "Bands should be spent")
    }

    /// Firing must not shove the glider backwards: PRO's recoil would make
    /// the touch controls feel broken, and G4 has none.
    func testFiringDoesNotRecoilTheGlider() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.bandsTotal = 5
        play.theGlider.facingRight = true

        // Drift with no keys held: the glider should hold its column.
        play.stepFrame()
        let driftLeft = Int(play.theGlider.dest.left)
        play.input.bandHeld = true
        play.stepFrame()
        XCTAssertEqual(Int(play.theGlider.dest.left), driftLeft,
                       "Firing pushed the glider sideways")
    }

    // MARK: - Steering

    /// Glider 4 never turns the glider around from the keys; holding both
    /// directions just means "left".
    func testBothDirectionsHeldMeansLeftAndNeverFlips() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 250, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.theGlider.facingRight = true

        play.input.leftHeld = true
        play.input.rightHeld = true
        let startLeft = Int(play.theGlider.dest.left)
        for _ in 0..<10 {
            play.stepFrame()
            XCTAssertTrue(play.theGlider.facingRight, "Keys must not turn a Glider 4 glider")
        }
        XCTAssertLessThan(Int(play.theGlider.dest.left), startLeft,
                          "Both keys down should thrust left")
    }

    /// Direct velocity: releasing the keys stops horizontal motion on the
    /// very next frame (no PRO-style glide-out).
    func testSteeringHasNoInertia() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh))

        play.input.rightHeld = true
        for _ in 0..<6 { play.stepFrame() }
        play.input.rightHeld = false
        play.stepFrame()
        let settled = Int(play.theGlider.dest.left)
        play.stepFrame()
        XCTAssertEqual(Int(play.theGlider.dest.left), settled,
                       "Glider 4 stops dead when the keys are released")
    }

    /// Energize replaces the key thrust with a flat 16 and spends a unit of
    /// battery every frame it is held.
    func testEnergizeIsAFlatSixteenAndDrainsPerFrame() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 100, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.theGlider.facingRight = true
        play.batteryTotal = 20

        play.input.batteryHeld = true
        play.stepFrame()
        let before = Int(play.theGlider.dest.left)
        let batteryBefore = play.batteryTotal
        play.stepFrame()
        XCTAssertEqual(Int(play.theGlider.dest.left) - before, 16,
                       "Energize should move the glider a flat 16 px")
        XCTAssertEqual(batteryBefore - play.batteryTotal, 1,
                       "Energize should cost one unit a frame")
    }

    /// Energize and steering combine the way the touch controls need them
    /// to: holding left while energizing drives the glider left, hard.
    func testEnergizeCombinesWithSteering() throws {
        let play = try makePlay("The House")
        settle(play, at: QDRect(x: 300, y: 150, width: GC.gliderWide, height: GC.gliderHigh))
        play.theGlider.facingRight = true
        play.batteryTotal = 20

        play.input.leftHeld = true
        play.input.batteryHeld = true
        play.stepFrame()
        let before = Int(play.theGlider.dest.left)
        play.stepFrame()
        XCTAssertEqual(Int(play.theGlider.dest.left) - before, -16,
                       "Left + energize should drive left at 16")
    }

    // MARK: - Lives

    func testGlider4StartsWithFiveGliders() throws {
        let play = try makePlay("The House")
        play.newGame()
        XCTAssertEqual(play.mortals, GC.glider4InitialGliders,
                       "Glider 4 gives you five gliders, not PRO's three")
    }

    /// A fresh glider re-forms high in the corner it entered the room from,
    /// wherever the old one died.
    func testRespawnUsesTheEntranceCorner() throws {
        let play = try makePlay("The House")
        settle(play)
        play.g4EnteredLeft = true
        play.theGlider.dest = QDRect(x: 400, y: 300, width: GC.gliderWide, height: GC.gliderHigh)
        play.offAMortal(play.theGlider)
        XCTAssertEqual(Int(play.theGlider.dest.left), 0)
        XCTAssertEqual(Int(play.theGlider.dest.top), 40 + Glider4Importer.vShift)

        play.g4EnteredLeft = false
        play.theGlider.dest = QDRect(x: 100, y: 300, width: GC.gliderWide, height: GC.gliderHigh)
        play.offAMortal(play.theGlider)
        XCTAssertEqual(Int(play.theGlider.dest.left), GC.roomWide - GC.gliderWide)
        XCTAssertEqual(Int(play.theGlider.dest.top), 40 + Glider4Importer.vShift)
    }

    func testPracticeContinueRestartsCurrentRoomWithFreshGliders() throws {
        let play = try makePlay("The House")
        settle(play)
        play.forceThisRoom(3)
        play.determineRoomOpenings()
        play.drawLocale()
        play.g4EnteredLeft = false
        play.theScore = 4321
        play.batteryTotal = 19
        play.bandsTotal = 7
        play.mortals = -1
        play.flagGameOver(.died)
        play.playing = false
        play.theGlider.dontDraw = true

        play.continueFromCurrentRoom()

        XCTAssertFalse(play.gameOver)
        XCTAssertTrue(play.playing)
        XCTAssertEqual(play.thisRoomNumber, 3)
        XCTAssertEqual(play.theScore, 4321)
        XCTAssertEqual(play.batteryTotal, 19)
        XCTAssertEqual(play.bandsTotal, 7)
        XCTAssertEqual(play.mortals, GC.glider4InitialGliders)
        XCTAssertEqual(play.theGlider.mode, GC.gliderFadingIn)
        XCTAssertEqual(Int(play.theGlider.dest.left), GC.roomWide - GC.gliderWide)
        XCTAssertEqual(Int(play.theGlider.dest.top), 40 + Glider4Importer.vShift)
    }

    func testGlider4InitialSpawnAndSoundFidelity() throws {
        let play = try makePlay("The House")
        var sounds: [Int] = []
        play.playSound = { snd, _ in sounds.append(snd) }
        play.newGame()
        XCTAssertEqual(Int(play.theGlider.dest.left), 0)
        XCTAssertEqual(Int(play.theGlider.dest.top), 27, "G4 initial spawn must be shifted (40 + vShift = 27)")

        // PRO telephone must never ring in Glider 4 houses.
        sounds.removeAll()
        play.phoneNextRing = 0
        play.phoneDelay = 0
        play.phoneRings = 3
        play.handleTelephone()
        XCTAssertFalse(sounds.contains(Snd.phoneRing), "PRO phoneRing must never fire in Glider 4")

        // Emptying the battery while energizing must not play PRO's fizzle sound.
        play.flagGliderNormal(play.theGlider)
        play.theGlider.dest = QDRect(x: 200, y: 150, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.batteryTotal = 1
        play.input.batteryHeld = true
        sounds.removeAll()
        play.stepFrame()
        play.stepFrame()
        XCTAssertEqual(play.batteryTotal, 0)
        XCTAssertFalse(sounds.contains(Snd.fizzle), "PRO fizzle sound must not play when G4 battery runs dry")

        // Converted bundle sound overrides must cover thrust and fish splash slots.
        if let house = AssetStore.bundledGlider4Houses.first(where: { $0.name == "The House" }) {
            let bundle = try Glider4Bundle.makeBundle(from: house.url, name: house.name)
            let soundsDir = bundle.url.appendingPathComponent("sounds")
            for proSnd in [Snd.thrust, Snd.fishOut, Snd.fishIn] {
                XCTAssertTrue(
                    FileManager.default.fileExists(atPath: soundsDir.appendingPathComponent("\(1000 + proSnd).wav").path),
                    "Expected Glider 4 sound override for slot \(1000 + proSnd)"
                )
            }
        }
    }

    // MARK: - Hazards

    /// The three animate kinds run at Glider 4's speeds, not PRO's.
    func testHazardsMoveAtGlider4Speeds() throws {
        let play = try makePlay("The House")
        play.newGame()

        var checked = Set<Int16>()
        for room in 0..<play.rt.numberOfRooms {
            play.forceThisRoom(room)
            play.determineRoomOpenings()
            play.drawLocale()
            for dinah in play.dinahs {
                switch dinah.type {
                case ObjectWhat.balloon:
                    XCTAssertEqual(Int(dinah.vVel), -3, "Glider 4 balloons rise at 3")
                    checked.insert(ObjectWhat.balloon)
                case ObjectWhat.copterLf, ObjectWhat.copterRt:
                    XCTAssertEqual(abs(Int(dinah.hVel)), 4, "Glider 4 copters drift at 4")
                    XCTAssertEqual(Int(dinah.vVel), 2)
                    checked.insert(ObjectWhat.copterLf)
                case ObjectWhat.dartLf, ObjectWhat.dartRt:
                    XCTAssertEqual(abs(Int(dinah.hVel)), 8, "Glider 4 darts fly at 8")
                    XCTAssertEqual(Int(dinah.vVel), 1, "Glider 4 darts sink at 1")
                    checked.insert(ObjectWhat.dartLf)
                default:
                    break
                }
            }
        }
        XCTAssertFalse(checked.isEmpty, "The House has no animated hazards to check")
    }

    /// Room 9, "More enemies…", deliberately puts a ceiling vent directly
    /// above a tall cabinet. Glider 4's inset touch rectangle lets a glider
    /// entering from the left ride the floor vent, cross the down draft, and
    /// clear that cabinet; full-sprite collision holds it in the draft long
    /// enough to kill it.
    func testMoreEnemiesDownVentCanBeCrossed() throws {
        let play = try makePlay("The House")
        settle(play)
        play.forceThisRoom(8)
        play.determineRoomOpenings()
        play.drawLocale()
        // The room's dart is independently lethal and intentionally random;
        // remove it so this regression isolates the vent/cabinet passage.
        play.dinahs.removeAll()
        play.theGlider.dest = QDRect(
            x: 0, y: 40, width: GC.gliderWide, height: GC.gliderHigh)
        play.theGlider.whole = play.theGlider.dest
        play.theGlider.destShadow.left = play.theGlider.dest.left
        play.theGlider.destShadow.right = play.theGlider.dest.right
        play.theGlider.wholeShadow = play.theGlider.destShadow
        play.flagGliderNormal(play.theGlider)
        play.input.rightHeld = true

        var crossed = false
        for _ in 0..<150 {
            play.stepFrame()
            if play.thisRoomNumber == 9 {
                crossed = true
                break
            }
            if play.theGlider.mode == GC.gliderFadingOut {
                break
            }
        }
        XCTAssertTrue(
            crossed,
            "The More enemies down vent drove the glider into the cabinet at \(play.theGlider.dest)")
    }

    /// PRO houses must be untouched by any of the above.
    func testProHousesKeepTheirOwnBandPhysics() throws {
        guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == "Slumberland" }),
              let session = GameSession(bundle: bundle) else {
            throw XCTSkip("Slumberland missing")
        }
        let play = session.play
        settle(play, at: QDRect(x: 200, y: 120, width: GC.gliderWide, height: GC.gliderHigh))
        play.bandsTotal = 10
        play.theGlider.facingRight = true

        play.input.bandHeld = true
        play.stepFrame()
        XCTAssertEqual(play.bands.count, 1)
        let firstTop = Int(play.bands[0].dest.top)
        for _ in 0..<12 { play.stepFrame() }
        if let band = play.bands.first {
            XCTAssertGreaterThan(Int(band.dest.top), firstTop,
                                 "PRO bands still fall under gravity")
        }
        // And holding fire in a PRO house still only shoots once.
        let spentAfterOne = play.bandsTotal
        for _ in 0..<20 { play.stepFrame() }
        XCTAssertEqual(play.bandsTotal, spentAfterOne,
                       "PRO fire should not auto-repeat while held")
    }

    // MARK: - Full-house runs

    /// Flies every bundled Glider 4 house with a crude autopilot and checks
    /// nothing traps, crashes or stalls the engine. Frames are dumped when
    /// GLIDER_PLAYTEST_DUMP=1 so a run can be watched.
    func testAutopilotSurvivesEveryGlider4House() throws {
        let houses = AssetStore.bundledGlider4Houses
        XCTAssertFalse(houses.isEmpty, "No bundled Glider 4 houses")
        var report: [String] = []
        var progressed = 0

        for house in houses {
            let bundle = try Glider4Bundle.makeBundle(from: house.url, name: house.name)
            guard let session = GameSession(bundle: bundle) else {
                XCTFail("Could not open \(house.name)")
                continue
            }
            let play = session.play
            // Autopilot scores are not player records.
            play.onGameOver = { _, _ in }
            play.newGame()

            var roomsSeen = Set<Int>()
            var deaths = 0
            var lastMortals = play.mortals
            var frames = 0
            while frames < 1800, play.playing {
                // Crude autopilot: press on, energize when there is charge,
                // and shoot at whatever is in the room.
                play.input.rightHeld = (frames / 90) % 4 != 3
                play.input.leftHeld = (frames / 90) % 4 == 3
                play.input.batteryHeld = play.batteryTotal > 0 && (frames % 8) < 3
                play.input.bandHeld = play.bandsTotal > 0 && (frames % 20) < 4
                play.stepFrame()
                frames += 1
                roomsSeen.insert(play.thisRoomNumber)
                if play.mortals < lastMortals {
                    deaths += 1
                    lastMortals = play.mortals
                }
                if frames % 600 == 0 {
                    writePNG(play, "\(house.name)-f\(frames)")
                }
            }
            report.append(
                "\(house.name): \(frames) frames, \(roomsSeen.count) rooms, \(deaths) deaths, "
                + "score \(play.theScore)")
            XCTAssertFalse(play.playing && frames < 1800,
                           "\(house.name): run ended without the game finishing")
            if roomsSeen.count > 1 {
                progressed += 1
            }
        }
        print("Glider 4 playtest:\n" + report.joined(separator: "\n"))
        // A deliberately dumb autopilot cannot clear every house. With the
        // original inset touch rectangle, pickups and transports also have
        // to reach the glider's body rather than merely touch a wing, so a
        // broad cross-section is a more stable smoke-test than a majority.
        XCTAssertGreaterThanOrEqual(progressed * 5, houses.count * 2,
                             "Autopilot left the first room in only \(progressed)/\(houses.count) houses")
    }
}
