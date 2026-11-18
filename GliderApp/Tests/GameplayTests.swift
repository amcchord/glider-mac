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
}
