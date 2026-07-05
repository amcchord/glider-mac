import ImageIO
import XCTest

@testable import Glider

final class Glider4ImportTests: XCTestCase {
    private func glider4HouseURL(_ name: String) -> URL? {
        // The original Glider 4 houses live in the reference checkout during
        // development; skip gracefully if they are not present.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // GliderApp
            .deletingLastPathComponent()  // workspace root
            .appendingPathComponent("Reference/Glider4/Houses")
            .appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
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
        // Room 13: "Power station..." (outlets); room 1: painting on the wall.
        for (room, name) in [(13, "outlet"), (1, "painting")] {
            play.forceThisRoom(room)
            play.determineRoomOpenings()
            play.drawLocale()
            for _ in 0..<40 {
                play.stepFrame()
            }
            dumpFrame(play, "/tmp/glider4-\(name).png")
        }
    }

    func testImportTheHouse() throws {
        guard let url = glider4HouseURL("The House") else {
            throw XCTSkip("Reference Glider 4 houses not available")
        }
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
}
