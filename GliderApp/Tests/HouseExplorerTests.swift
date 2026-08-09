import XCTest
@testable import Glider

final class HouseExplorerTests: XCTestCase {
    func testEveryBundledHouseBuildsAnExplorerMap() throws {
        let proHouses = AssetStore.bundledHouses
        let glider4Houses = AssetStore.bundledGlider4Houses
        XCTAssertFalse(proHouses.isEmpty)
        XCTAssertFalse(glider4Houses.isEmpty)

        for bundle in proHouses + glider4Houses {
            let document = try XCTUnwrap(
                HouseExplorerDocument.load(bundle: bundle),
                "Explorer failed to load \(bundle.name)")
            XCTAssertFalse(document.map.rooms.isEmpty, bundle.name)
            let roomIDs = Set(document.map.rooms.map(\.id))
            for connection in document.map.connections {
                XCTAssertTrue(roomIDs.contains(connection.sourceRoom), bundle.name)
                XCTAssertTrue(roomIDs.contains(connection.destinationRoom), bundle.name)
            }
        }
    }

    func testBundledGlider4HousesAreMarkedAsTheirEra() throws {
        var sawMappedStairs = false
        for bundle in AssetStore.bundledGlider4Houses {
            let document = try XCTUnwrap(HouseExplorerDocument.load(bundle: bundle))
            XCTAssertTrue(document.map.isGlider4, bundle.name)
            if document.map.connections.contains(where: { $0.kind == .stairs }) {
                sawMappedStairs = true
            }
        }
        XCTAssertTrue(sawMappedStairs, "Expected imported Glider 4 staircase links")
    }

    func testPROStairsAndDuctsUseDistinctConnectionKinds() {
        var house = House.empty(name: "Explorer Links")
        let destination = Int16(HouseRuntime.mergeFloorSuite(
            floor: GC.numUndergroundFloors, suite: 1))
        var first = room(name: "First", suite: 0)
        first.objects[0] = HouseObject(
            what: ObjectWhat.upStairs,
            data: .transport(
                topLeft: QDPoint(v: 40, h: 20), tall: 0,
                where_: destination, who: 0, wide: 0))
        first.objects[1] = HouseObject(
            what: ObjectWhat.floorTrans,
            data: .transport(
                topLeft: QDPoint(v: 280, h: 220), tall: 0,
                where_: destination, who: 0, wide: 0))
        first.objectsDidChange()
        let second = room(name: "Second", suite: 1)
        house.rooms = [first, second]

        let map = HouseExplorerMap(
            name: "Explorer Links",
            runtime: HouseRuntime(house: house),
            isGlider4: false)
        XCTAssertEqual(map.rooms.count, 2)
        XCTAssertTrue(map.connections.contains(where: { $0.kind == .stairs }))
        XCTAssertTrue(map.connections.contains(where: { $0.kind == .duct }))
    }

    private func room(name: String, suite: Int) -> Room {
        Room(
            name: PascalString(name, capacity: 28),
            bounds: 0,
            leftStart: 32,
            rightStart: 32,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: (0..<GC.numTiles).map { Int16($0) },
            floor: 0,
            suite: Int16(suite),
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: [])
    }
}
