import CoreGraphics
import XCTest
@testable import Glider

final class HouseExplorerTests: XCTestCase {
    func testZoomPreservesThePointUnderTheFingerOrToolbarAnchor() {
        let pan = CGSize(width: -211, height: 73)
        for anchor in [CGPoint.zero, CGPoint(x: 47, y: -21)] {
            let logical = CGPoint(x: (anchor.x - pan.width) / 0.5, y: (anchor.y - pan.height) / 0.5)
            let zoomed = HouseMapZoom.pan(pan, from: 0.5, to: 1.25, around: anchor)
            XCTAssertEqual(logical.x * 1.25 + zoomed.width, anchor.x, accuracy: 0.0001)
            XCTAssertEqual(logical.y * 1.25 + zoomed.height, anchor.y, accuracy: 0.0001)
        }
    }

    func testRoomSearchMatchesDisplayNumberAndName() {
        var house = House.empty()
        house.rooms = [room(name: "Front Room 2", suite: 3), room(name: "Monty Hall", suite: 5)]
        let map = HouseExplorerMap(name: "Test", runtime: HouseRuntime(house: house), isGlider4: false)
        XCTAssertEqual(map.rooms(matching: "  monty ").map(\.id), [1])
        XCTAssertEqual(map.rooms(matching: "#2").map(\.id), [1])
        XCTAssertEqual(map.rooms(matching: "2").map(\.id), [1, 0])
        XCTAssertEqual(map.rooms(matching: "# 2").map(\.id), [1])
        XCTAssertTrue(map.rooms(matching: "missing").isEmpty)
        XCTAssertEqual(map.roomByID[1]?.name, "Monty Hall")
        XCTAssertEqual(map.floorLeaders.map(\.id), [0])
        XCTAssertEqual(map.extents.maxSuite, 5)
    }

    func testHouseSearchAcceptsNamesWithAccentsAndPastedWhitespace() {
        let house = HouseBundle(name: "Café 12", url: URL(fileURLWithPath: "/sample"))
        XCTAssertTrue(house.matchesHouseSearch("  cafe\n"))
        XCTAssertTrue(house.matchesHouseSearch("12"))
        XCTAssertTrue(house.matchesHouseSearch(" "))
        XCTAssertFalse(house.matchesHouseSearch("14"))
    }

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
            XCTAssertTrue(document.thumbnails.isEmpty, "Thumbnails must not render synchronously during load")
            let roomIDs = Set(document.map.rooms.map(\.id))
            for connection in document.map.connections {
                XCTAssertTrue(roomIDs.contains(connection.sourceRoom), bundle.name)
                XCTAssertTrue(roomIDs.contains(connection.destinationRoom), bundle.name)
            }
        }
    }

    func testAllBundledGlider4HousesHaveZeroOverlappingRooms() throws {
        let glider4Houses = AssetStore.bundledGlider4Houses
        XCTAssertFalse(glider4Houses.isEmpty)
        for bundle in glider4Houses {
            let document = try XCTUnwrap(
                HouseExplorerDocument.load(bundle: bundle),
                "Explorer failed to load \(bundle.name)")
            var occupied = Set<String>()
            for room in document.map.rooms {
                let key = "\(room.floor),\(room.suite)"
                XCTAssertTrue(
                    occupied.insert(key).inserted,
                    "Duplicate room coordinate (\(key)) in \(bundle.name) for room #\(room.id + 1) \(room.name)")
            }
        }
    }

    func testBundledGlider4HousesAreMarkedAsTheirEra() throws {
        var sawMappedStairs = false
        var sawMultipleFloors = false
        for bundle in AssetStore.bundledGlider4Houses {
            let document = try XCTUnwrap(HouseExplorerDocument.load(bundle: bundle))
            XCTAssertTrue(document.map.isGlider4, bundle.name)
            if document.map.connections.contains(where: { $0.kind == .stairs }) {
                sawMappedStairs = true
            }
            if Set(document.map.rooms.map(\.floor)).count > 1 {
                sawMultipleFloors = true
            }
        }
        XCTAssertTrue(sawMappedStairs, "Expected imported Glider 4 staircase links")
        XCTAssertTrue(sawMultipleFloors, "Expected Glider 4 stairs to produce multiple floors")
    }

    func testGlider4DisplayTopologyUsesOpenWallsAndStairDirection() {
        var house = House.empty(name: "Glider 4 Topology")
        let upstairsDestination = Int16(HouseRuntime.mergeFloorSuite(
            floor: GC.numUndergroundFloors, suite: 2))
        let downstairsDestination = Int16(HouseRuntime.mergeFloorSuite(
            floor: GC.numUndergroundFloors, suite: 1))
        var first = glider4Room(name: "First", suite: 0, leftOpen: false, rightOpen: true)
        var stairsUp = glider4Room(name: "Stairs Up", suite: 1, leftOpen: true, rightOpen: false)
        stairsUp.objects[1] = stairPict(3102)
        stairsUp.objects[2] = stairTransport(destination: upstairsDestination)
        stairsUp.objectsDidChange()
        var stairsDown = glider4Room(name: "Stairs Down", suite: 2, leftOpen: false, rightOpen: true)
        stairsDown.objects[1] = stairPict(3103)
        stairsDown.objects[2] = stairTransport(destination: downstairsDestination)
        stairsDown.objectsDidChange()
        let last = glider4Room(name: "Last", suite: 3, leftOpen: true, rightOpen: false)
        first.objectsDidChange()
        house.rooms = [first, stairsUp, stairsDown, last]

        let map = HouseExplorerMap(
            name: "Glider 4 Topology",
            runtime: HouseRuntime(house: house),
            isGlider4: true)
        let positions = Dictionary(uniqueKeysWithValues: map.rooms.map {
            ($0.id, (floor: $0.floor, suite: $0.suite))
        })
        XCTAssertEqual(positions[0]?.floor, positions[1]?.floor)
        XCTAssertEqual(positions[0]?.suite, (positions[1]?.suite ?? 0) - 1)
        XCTAssertEqual(positions[2]?.floor, (positions[1]?.floor ?? 0) + 1)
        XCTAssertEqual(positions[2]?.suite, positions[1]?.suite)
        XCTAssertEqual(positions[3]?.floor, positions[2]?.floor)
        XCTAssertEqual(positions[3]?.suite, (positions[2]?.suite ?? 0) + 1)

        let upwardLink = map.connections.first(where: {
            $0.sourceRoom == 1 && $0.destinationRoom == 2
        })
        XCTAssertEqual(upwardLink?.sourceTrigger.x, 196)
        XCTAssertEqual(upwardLink?.sourceTrigger.y, 57)

        let destinations = map.connectedDestinations(for: 1)
        XCTAssertTrue(destinations.contains(where: { $0.roomID == 2 && $0.kind == .stairs }))
    }

    func testExplorerBuildsRoomContentThumbnails() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledGlider4Houses.first(where: {
            $0.name == "House Full of Stuff"
        }))
        let document = try XCTUnwrap(HouseExplorerDocument.load(bundle: bundle))
        XCTAssertTrue(document.thumbnails.isEmpty)
        document.renderAllThumbnailsSynchronously()
        XCTAssertEqual(document.thumbnails.count, document.map.rooms.count)
        let thumbnail = try XCTUnwrap(document.thumbnails[document.map.rooms[0].id])
        XCTAssertEqual(thumbnail.width, 210)
        XCTAssertEqual(thumbnail.height, 132)

        let darkRoom = try XCTUnwrap(document.map.rooms.first(where: {
            $0.name == "Use the Force"
        }))
        let darkRoomThumbnail = try XCTUnwrap(document.thumbnails[darkRoom.id])
        XCTAssertTrue(
            containsVisiblePixels(darkRoomThumbnail),
            "Explorer previews should reveal rooms that begin with the lights off")
    }

    func testCancelledMapCanResumeWithoutLosingThumbnails() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first { $0.name == "Fun House" })
        let document = try XCTUnwrap(HouseExplorerDocument.load(bundle: bundle))
        let finished = expectation(description: "Reopened map finished")
        document.startThumbnailRendering()
        document.cancelThumbnailRendering()
        document.startThumbnailRendering { finished.fulfill() }
        wait(for: [finished], timeout: 5)
        XCTAssertEqual(Set(document.thumbnails.keys), Set(document.map.rooms.map(\.id)))
        XCTAssertFalse(document.isRenderingThumbnails)
    }

    func testAsyncThumbnailRenderingPopulatesOffMainThread() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first(where: {
            $0.name == "Fun House"
        }) ?? AssetStore.bundledHouses.first)
        let document = try XCTUnwrap(HouseExplorerDocument.load(bundle: bundle))
        XCTAssertTrue(document.thumbnails.isEmpty)

        let finished = expectation(description: "Async thumbnails complete")
        let priority = [document.map.firstRoomNumber ?? 0]
        document.startThumbnailRendering(prioritizing: priority) {
            finished.fulfill()
        }
        wait(for: [finished], timeout: 30)

        XCTAssertFalse(document.isRenderingThumbnails)
        XCTAssertEqual(document.thumbnails.count, document.map.rooms.count)
        let firstThumb = try XCTUnwrap(document.thumbnails[priority[0]])
        XCTAssertEqual(firstThumb.width, 210)
        XCTAssertEqual(firstThumb.height, 132)
    }

    func testPROStairsAndDuctsUseDistinctConnectionKinds() {
        var house = House.empty(name: "Explorer Links")
        let destination = Int16(HouseRuntime.mergeFloorSuite(
            floor: 1 + GC.numUndergroundFloors, suite: 0))
        var first = room(name: "First", suite: 0)
        first.objects[0] = HouseObject(
            what: ObjectWhat.upStairs,
            data: .transport(
                topLeft: QDPoint(v: 40, h: 20), tall: 0,
                where_: -1, who: 255, wide: 0))
        first.objects[1] = HouseObject(
            what: ObjectWhat.floorTrans,
            data: .transport(
                topLeft: QDPoint(v: 280, h: 220), tall: 0,
                where_: destination, who: 0, wide: 0))
        first.objectsDidChange()
        var second = room(name: "Second", suite: 0)
        second.floor = 1
        house.rooms = [first, second]

        let map = HouseExplorerMap(
            name: "Explorer Links",
            runtime: HouseRuntime(house: house),
            isGlider4: false)
        XCTAssertEqual(map.rooms.count, 2)
        let stairs = map.connections.first(where: { $0.kind == .stairs })
        let duct = map.connections.first(where: { $0.kind == .duct })
        XCTAssertNotNil(stairs)
        XCTAssertNotNil(duct)
        XCTAssertEqual(stairs?.sourceTrigger.x, 100)
        XCTAssertEqual(stairs?.sourceTrigger.y, 173)
        XCTAssertEqual(duct?.sourceTrigger.x, 248)
        XCTAssertEqual(duct?.sourceTrigger.y, 287)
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

    private func glider4Room(
        name: String,
        suite: Int,
        leftOpen: Bool,
        rightOpen: Bool
    ) -> Room {
        var code = 0
        if leftOpen {
            code |= 1
        }
        if rightOpen {
            code |= 4
        }
        return Room(
            name: PascalString(name, capacity: 28),
            bounds: Int16((code << 1) | 32),
            leftStart: 32,
            rightStart: 32,
            unusedByte: 0,
            visited: 0,
            background: 3000,
            tiles: (0..<GC.numTiles).map { Int16($0) },
            floor: 0,
            suite: Int16(suite),
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: [])
    }

    private func stairPict(_ pictID: Int16) -> HouseObject {
        HouseObject(
            what: ObjectWhat.customPict,
            data: .appliance(
                topLeft: QDPoint(v: 40, h: 160),
                height: pictID,
                byte0: 0,
                delay: 0,
                initial: 1,
                state: 1))
    }

    private func stairTransport(destination: Int16) -> HouseObject {
        HouseObject(
            what: ObjectWhat.invisTrans,
            data: .transport(
                topLeft: QDPoint(v: 40, h: 190),
                tall: 8,
                where_: destination,
                who: 0,
                wide: 0))
    }

    private func containsVisiblePixels(_ image: CGImage) -> Bool {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = pixels.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for index in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[index] > 24 || pixels[index + 1] > 24 || pixels[index + 2] > 24 {
                return true
            }
        }
        return false
    }
}
