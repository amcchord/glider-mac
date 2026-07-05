import Foundation

/// Imports an original Glider 4.0 house file (fixed 13,830-byte format,
/// THINK Pascal record layout) and converts it into a Glider PRO house.
///
/// Glider 4 houses are a linear strip of up to 40 rooms; objects are mapped
/// onto their closest Glider PRO equivalents.
enum Glider4Importer {
    static let fileSize = 13830

    struct G4Object {
        var objectIs = 0
        var bounds = QDRect.zero
        var amount = 0
        var extra = 0
        var isOn = false
    }

    struct G4Room {
        var name = ""
        var numberOfObjects = 0
        var backPictID = 0
        var tileOrder = [Int](repeating: 0, count: 8)
        var leftOpen = false
        var rightOpen = false
        var objects: [G4Object] = []
    }

    static func looksLikeGlider4House(_ data: Data) -> Bool {
        guard data.count == fileSize else { return false }
        var r = BinaryReader(data)
        guard let version = try? r.s16() else { return false }
        return version == 0x0100
    }

    static func importHouse(_ data: Data, name: String) throws -> House {
        guard data.count == fileSize else {
            throw HouseFileError.truncated
        }
        var r = BinaryReader(data)
        _ = try r.s16()  // version
        let numberOfRooms = Int(try r.s16())
        _ = try r.s32()  // timeStamp
        for _ in 0..<20 { _ = try r.s32() }  // hiScores
        for _ in 0..<20 { _ = try r.s16() }  // hiLevel
        for _ in 0..<20 { _ = try r.bytes(26) }  // hiName (string[24] padded)
        for _ in 0..<20 { _ = try r.bytes(26) }  // hiRoom
        _ = try r.bytes(34)  // pictFile (string[32] padded)
        _ = try r.bytes(34)  // nextFile
        _ = try r.bytes(34)  // firstFile

        var rooms: [G4Room] = []
        for _ in 0..<40 {
            var room = G4Room()
            let nameBytes = try r.bytes(26)
            let len = min(Int(nameBytes[0]), 24)
            if len > 0 {
                room.name = String(bytes: nameBytes[1...len], encoding: .macOSRoman) ?? ""
            }
            room.numberOfObjects = Int(try r.s16())
            room.backPictID = Int(try r.s16())
            for i in 0..<8 {
                room.tileOrder[i] = Int(try r.s16())
            }
            room.leftOpen = try r.u8() != 0
            room.rightOpen = try r.u8() != 0
            _ = try r.s16()  // animateKind
            _ = try r.s16()  // animateNumber
            _ = try r.s32()  // animateDelay
            _ = try r.s16()  // conditionCode
            for _ in 0..<16 {
                var obj = G4Object()
                obj.objectIs = Int(try r.s16())
                obj.bounds = try QDRect.read(&r)
                obj.amount = Int(try r.s16())
                obj.extra = Int(try r.s16())
                obj.isOn = try r.u8() != 0
                _ = try r.u8()  // record padding
                room.objects.append(obj)
            }
            rooms.append(room)
        }

        // Build the PRO house: a single-floor strip of rooms.
        var house = House.empty(name: name)
        house.banner = PascalString("Welcome to \(name)! (imported from Glider 4.0)", capacity: 256)
        house.trailer = PascalString("You made it through \(name)!", capacity: 256)
        house.firstRoom = 0
        house.initial = QDPoint(v: 50, h: 24)

        for (index, g4Room) in rooms.prefix(max(1, numberOfRooms)).enumerated() {
            house.rooms.append(convertRoom(g4Room, suite: index))
        }
        house.timeStamp = Int32(Date().timeIntervalSinceReferenceDate)
        return house
    }

    private static func convertRoom(_ g4: G4Room, suite: Int) -> Room {
        // Glider 4 draws rooms on the full 342-tall screen (floor at 325);
        // PRO rooms are 322 tall (floor at 312). Shift objects up to match.
        let vShift = -13

        var tiles: [Int16] = [0, 1, 1, 1, 1, 1, 1, 7]
        if g4.leftOpen {
            tiles[0] = 1
        }
        if g4.rightOpen {
            tiles[7] = 1
        }

        var room = Room(
            name: PascalString(g4.name.isEmpty ? "Room \(suite + 1)" : g4.name, capacity: 28),
            bounds: 0, leftStart: 32, rightStart: 32, unusedByte: 0, visited: 0,
            background: Int16(background(for: g4.backPictID)),
            tiles: tiles,
            floor: 0, suite: Int16(suite), openings: 0, numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: [])

        var slot = 0
        for g4Obj in g4.objects where g4Obj.objectIs != 0 && slot < GC.maxRoomObs {
            if let converted = convertObject(g4Obj, suite: suite, vShift: vShift) {
                room.objects[slot] = converted
                slot += 1
            }
        }
        room.objectsDidChange()
        return room
    }

    private static func background(for backPictID: Int) -> Int {
        // Glider 4's handful of backgrounds mapped onto PRO equivalents.
        switch backPictID {
        case 130:  // farm / outdoors
            return GC.meadow
        case 140, 141:
            return GC.paneledRoom
        default:
            return GC.simpleRoom
        }
    }

    private static func convertObject(_ g4: G4Object, suite: Int, vShift: Int) -> HouseObject? {
        let bounds = g4.bounds.offsetBy(dh: 0, dv: vShift)
        let topLeft = QDPoint(v: bounds.top, h: bounds.left)
        let amount = Int16(clamping: g4.amount)

        func blower(_ what: Int16, distance: Int16, vector: UInt8 = 1) -> HouseObject {
            HouseObject(
                what: what,
                data: .blower(topLeft: topLeft, distance: max(16, distance), initial: g4.isOn ? 1 : 0,
                              state: g4.isOn ? 1 : 0, vector: vector, tall: 8))
        }
        func bonus(_ what: Int16, length: Int16 = 64, points: Int16 = 0) -> HouseObject {
            HouseObject(
                what: what,
                data: .bonus(topLeft: topLeft, length: length, points: points, state: 1, initial: 1))
        }
        func furniture(_ what: Int16) -> HouseObject {
            HouseObject(what: what, data: .furniture(bounds: bounds, pict: 0))
        }
        func appliance(_ what: Int16, height: Int16 = 64, delay: UInt8 = 10) -> HouseObject {
            HouseObject(
                what: what,
                data: .appliance(topLeft: topLeft, height: height, byte0: 0, delay: delay,
                                 initial: g4.isOn ? 1 : 0, state: g4.isOn ? 1 : 0))
        }
        func enemy(_ what: Int16, length: Int16 = 64, delay: UInt8 = 10) -> HouseObject {
            HouseObject(
                what: what,
                data: .enemy(topLeft: topLeft, length: length, delay: delay, byte0: 0,
                             initial: g4.isOn ? 1 : 0, state: g4.isOn ? 1 : 0))
        }

        switch g4.objectIs {
        // Furniture
        case 1: return furniture(ObjectWhat.table)
        case 2: return furniture(ObjectWhat.shelf)
        case 3: return furniture(ObjectWhat.books)
        case 4: return furniture(ObjectWhat.cabinet)
        case 5: return nil  // exit rect: openings handled via tiles
        case 6: return furniture(ObjectWhat.invisObstacle)
        // Blowers
        case 8: return blower(ObjectWhat.floorVent, distance: amount)
        case 9: return blower(ObjectWhat.ceilingVent, distance: amount)
        case 10: return blower(ObjectWhat.ceilingBlower, distance: amount)
        case 11: return blower(ObjectWhat.stubby, distance: amount)
        case 12: return blower(ObjectWhat.leftFan, distance: amount, vector: 8)
        case 13: return blower(ObjectWhat.rightFan, distance: amount, vector: 2)
        // Table objects
        case 16: return bonus(ObjectWhat.redClock)
        case 17: return bonus(ObjectWhat.paper)
        case 18:
            return HouseObject(
                what: ObjectWhat.greaseRt,
                data: .bonus(topLeft: topLeft, length: max(32, amount), points: 0, state: 1, initial: 1))
        case 19: return bonus(ObjectWhat.invisBonus, points: max(100, amount))
        case 20: return bonus(ObjectWhat.battery)
        case 21: return bonus(ObjectWhat.bands)
        // Wall objects
        case 24:
            return HouseObject(
                what: ObjectWhat.lightSwitch,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle)))
        case 25: return appliance(ObjectWhat.outlet, delay: UInt8(clamping: max(1, g4.amount / 6)))
        case 26:
            return HouseObject(
                what: ObjectWhat.thermostat,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle)))
        case 27: return appliance(ObjectWhat.shredder)
        case 28:
            return HouseObject(
                what: ObjectWhat.powerSwitch,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle)))
        case 29: return appliance(ObjectWhat.guitar)
        // Animated objects
        case 32: return enemy(ObjectWhat.drip, length: max(32, amount))
        case 33: return appliance(ObjectWhat.toaster, height: max(16, amount))
        case 34: return enemy(ObjectWhat.ball, length: max(32, amount))
        case 35: return enemy(ObjectWhat.fish, length: max(32, amount))
        case 36: return appliance(ObjectWhat.coffee)  // tea kettle
        case 37:
            return HouseObject(what: ObjectWhat.wallWindow, data: .clutter(bounds: bounds, pict: 0))
        // Decor
        case 40:
            return HouseObject(what: ObjectWhat.calendar, data: .clutter(bounds: bounds, pict: 0))
        case 41:
            return HouseObject(what: ObjectWhat.mirror, data: .clutter(bounds: bounds, pict: 0))
        case 42: return furniture(ObjectWhat.wasteBasket)
        case 43: return appliance(ObjectWhat.macPlus)
        case 44:
            return HouseObject(
                what: ObjectWhat.upStairs,
                data: .transport(topLeft: topLeft, tall: 0, where_: -1, who: 255, wide: 0))
        case 45:
            return HouseObject(
                what: ObjectWhat.downStairs,
                data: .transport(topLeft: topLeft, tall: 0, where_: -1, who: 255, wide: 0))
        default:
            return nil
        }
    }
}
