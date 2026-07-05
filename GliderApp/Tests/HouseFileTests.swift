import XCTest

@testable import Glider

/// Round-trips every bundled classic house through the reader/writer and
/// verifies the output is byte-identical to the original file.
final class HouseFileTests: XCTestCase {
    func testRoundTripAllBundledHouses() throws {
        let houses = AssetStore.bundledHouses
        XCTAssertFalse(houses.isEmpty, "No bundled houses found")
        for bundle in houses {
            let data = try Data(contentsOf: bundle.houseDataURL)
            let house = try HouseFile.read(data)
            let written = HouseFile.write(house)
            XCTAssertEqual(written, data, "Round trip failed for \(bundle.name)")
        }
    }

    func testSlumberlandStructure() throws {
        guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == "Slumberland" }) else {
            XCTFail("Slumberland missing")
            return
        }
        let data = try Data(contentsOf: bundle.houseDataURL)
        let house = try HouseFile.read(data)
        XCTAssertGreaterThan(house.rooms.count, 10)
        XCTAssertGreaterThanOrEqual(Int(house.firstRoom), 0)
        let rt = HouseRuntime(house: house)
        XCTAssertGreaterThan(rt.countStars(), 0)
    }
}
