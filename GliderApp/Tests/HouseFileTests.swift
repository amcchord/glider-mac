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

    func testCaliforniaOrBustDecodesSparseSlotsAndRoundTrips() throws {
        guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == "California or Bust!" }) else {
            throw XCTSkip("California or Bust! missing")
        }
        let data = try Data(contentsOf: bundle.houseDataURL)
        let house = try HouseFile.read(data)
        let expected: [(room: Int, slot: Int, what: Int16)] = [
            (3, 23, ObjectWhat.customPict),
            (4, 22, ObjectWhat.customPict),
            (5, 23, ObjectWhat.customPict),
            (7, 23, ObjectWhat.cobweb),
            (9, 23, ObjectWhat.customPict),
            (13, 23, ObjectWhat.customPict),
        ]
        for entry in expected {
            XCTAssertLessThan(entry.room, house.rooms.count)
            let obj = house.rooms[entry.room].objects[entry.slot]
            XCTAssertEqual(obj?.what, entry.what,
                           "Expected sparse slot \(entry.slot) in room \(entry.room) to decode as \(entry.what)")
        }
        XCTAssertEqual(HouseFile.write(house), data, "Sparse slot decoding must keep round-trip byte-exact")
    }

    func testEditedRoomCountsNonNilObjectsAndWritesEmptySentinel() throws {
        var room = Room(
            name: PascalString("Edited", capacity: 28),
            bounds: 0,
            leftStart: 0,
            rightStart: 0,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: 0,
            suite: 0,
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: Room.maxObjects),
            rawObjectSlots: []
        )
        room.objects[0] = HouseObject(
            what: ObjectWhat.floorVent,
            data: .blower(topLeft: QDPoint(v: 310, h: 100), distance: 60, initial: 1, state: 1, vector: 0x01, tall: 0)
        )
        room.objects[5] = HouseObject(
            what: ObjectWhat.star,
            data: .bonus(topLeft: QDPoint(v: 120, h: 200), length: 0, points: 0, state: 1, initial: 1)
        )
        room.objectsDidChange()
        XCTAssertEqual(room.numObjects, 2, "numObjects must count non-nil objects, not highestIndex + 1")

        var house = House.empty(name: "Edited")
        house.rooms = [room]
        let bytes = HouseFile.write(house)
        // Check that empty slot 1 in room 0 starts with kObjectIsEmpty (-1 = 0xFF 0xFF).
        let room0Offset = bytes.count - Room.diskSize
        let slot1Offset = room0Offset + 60 + 12
        XCTAssertEqual(bytes[slot1Offset], 0xFF)
        XCTAssertEqual(bytes[slot1Offset + 1], 0xFF)

        let reread = try HouseFile.read(bytes)
        XCTAssertEqual(reread.rooms[0].numObjects, 2)
        XCTAssertEqual(reread.rooms[0].objects[0]?.what, ObjectWhat.floorVent)
        XCTAssertEqual(reread.rooms[0].objects[5]?.what, ObjectWhat.star)
        for emptySlot in [1, 2, 3, 4, 6, 23] {
            XCTAssertNil(reread.rooms[0].objects[emptySlot])
        }
    }

    func testHouseFileRejectsInvalidVersions() throws {
        var house = House.empty(name: "VersionCheck")
        let validBytes = HouseFile.write(house)
        for badVersion: UInt16 in [0x0000, 0x00FF, 0x0300, 0x7FFF] {
            var bad = validBytes
            bad[0] = UInt8((badVersion >> 8) & 0xFF)
            bad[1] = UInt8(badVersion & 0xFF)
            XCTAssertThrowsError(try HouseFile.read(bad), "Version \(badVersion) should be rejected") { error in
                guard case HouseFileError.badVersion = error else {
                    XCTFail("Expected HouseFileError.badVersion, got \(error)")
                    return
                }
            }
        }
        house.version = 0x0100
        let v1 = HouseFile.write(house)
        XCTAssertEqual(try HouseFile.read(v1).version, 0x0100)
    }

    func testRoomNumberIgnoresDeletedEmptySuiteAndBoundsChecksIndexes() {
        let baseRoom = Room(
            name: PascalString("Start", capacity: 28),
            bounds: 0,
            leftStart: 0,
            rightStart: 0,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: 0,
            suite: 0,
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: Room.maxObjects),
            rawObjectSlots: []
        )
        var deleted = baseRoom
        deleted.name = PascalString("Deleted", capacity: 28)
        deleted.suite = Int16(GC.roomIsEmpty)

        var house = House.empty(name: "ZombieCheck")
        house.rooms = [baseRoom, deleted]
        let rt = HouseRuntime(house: house)

        XCTAssertEqual(rt.roomNumber(floor: 0, suite: 0), 0)
        XCTAssertEqual(rt.roomNumber(floor: 0, suite: GC.roomIsEmpty), GC.roomIsEmpty)
        XCTAssertEqual(rt.neighborRoomNumber(of: 0, which: GC.westRoom), GC.roomIsEmpty,
                       "Flying west from suite 0 must never match a deleted suite == -1 room")
        XCTAssertEqual(rt.neighborRoomNumber(of: 0, which: 99), GC.roomIsEmpty)
        XCTAssertFalse(rt.isValid(room: 0, index: -1))
        XCTAssertFalse(rt.isValid(room: 0, index: 35))
        XCTAssertFalse(rt.isValid(room: 99, index: 0))
    }

    func testRoomLinkedExcludesSoundTrigger() {
        var room = Room(
            name: PascalString("Sound", capacity: 28),
            bounds: 0,
            leftStart: 0,
            rightStart: 0,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: Int16(-GC.numUndergroundFloors),
            suite: 30,
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: Room.maxObjects),
            rawObjectSlots: []
        )
        let soundObj = HouseObject(
            what: ObjectWhat.soundTrigger,
            data: .switchObj(topLeft: QDPoint(v: 100, h: 100), delay: 0, where_: 3000, who: 0, type: 0)
        )
        let switchObj = HouseObject(
            what: ObjectWhat.lightSwitch,
            data: .switchObj(topLeft: QDPoint(v: 100, h: 120), delay: 0, where_: 3000, who: 1, type: 0)
        )
        room.objects[0] = soundObj
        room.objects[1] = switchObj
        room.objectsDidChange()

        var house = House.empty(name: "SoundLink")
        house.rooms = [room]
        let rt = HouseRuntime(house: house)

        XCTAssertEqual(rt.roomLinked(soundObj), GC.roomIsEmpty, "soundTrigger must not link to a room")
        XCTAssertEqual(rt.objectLinked(soundObj), -1, "soundTrigger must not expose an object link")
        XCTAssertEqual(rt.roomLinked(switchObj), 0, "lightSwitch must still resolve its linked room")
        XCTAssertEqual(rt.objectLinked(switchObj), 1)
    }

    func testQDRectSaturatingArithmeticAndPascalStringLossyEncoding() {
        let big = QDRect(x: 32000, y: 32000, width: 2000, height: 2000)
        XCTAssertEqual(big.right, Int16.max)
        XCTAssertEqual(big.bottom, Int16.max)

        var low = QDRect(top: Int16.min, left: Int16.min, bottom: Int16.min, right: Int16.min)
        low.offset(dh: -5000, dv: -5000)
        XCTAssertEqual(low.left, Int16.min)
        XCTAssertEqual(low.top, Int16.min)

        let inset = QDRect(x: 100, y: 100, width: 50, height: 50).insetBy(dh: 40000, dv: -40000)
        XCTAssertEqual(inset.left, Int16.max)
        XCTAssertEqual(inset.top, Int16.min)

        var mixed = PascalString("Room 🚀 1", capacity: 28)
        XCTAssertFalse(mixed.string.isEmpty, "Non-MacRoman character must not erase the string")
        XCTAssertTrue(mixed.string.contains("Room"))
        mixed.string = "🚀"
        XCTAssertFalse(mixed.string.isEmpty, "All-non-MacRoman input must keep a non-empty fallback")

        var zeroCap = PascalString(capacity: 0)
        XCTAssertEqual(zeroCap.string, "")
        zeroCap.string = "Ignored"
        XCTAssertEqual(zeroCap.string, "")
    }
}
