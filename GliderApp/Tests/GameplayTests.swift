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
}
