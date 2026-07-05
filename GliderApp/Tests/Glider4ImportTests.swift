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
