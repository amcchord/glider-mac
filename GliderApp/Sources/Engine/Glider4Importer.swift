import Foundation

/// Imports an original Glider 4.0 house file (fixed 13,830-byte format,
/// THINK Pascal record layout) and converts it into a Glider PRO house.
///
/// Glider 4 houses are a linear strip of up to 40 rooms. Object semantics
/// are translated faithfully: vent/fan `amount` fields are absolute screen
/// coordinates for the far end of the air column, ducts / exit rects /
/// stairs carry destination room numbers, and clocks award their `amount`
/// as points.
enum Glider4Importer {
    static let fileSize = 13830
    // A converted room's own switch links must fit in a signed 16-bit
    // PRO floor/suite field: (roomIndex * 100) + underground floors.
    static let maximumLinkedRooms = (Int(Int16.max) - GC.numUndergroundFloors) / 100 + 1

    /// Sentinel `who` value marking a transport that exits (wins) the house.
    static let exitHouseWho: UInt8 = 254
    /// Sentinel `who` value marking Glider 4's default ceiling arrival pad
    /// (232, 11) when a destination room has no ON ceiling duct.
    static let defaultArrivalWho: UInt8 = 253
    static let metadataSchemaVersion = 2

    // Glider 4 vertical geometry: rooms use the full 342-tall screen
    // (ceiling 24, floor 325); PRO rooms are 322 tall. The imported
    // backgrounds are cropped 13 px off the top, and objects shift to match.
    static let vShift = -13

    struct G4Object: Codable {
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
        var animateKind = -1  // 0 = darts, 1 = copters, 2 = balloons
        var animateNumber = 0
        var animateDelay = 0
        var conditionCode = 0  // 1 = air is off, 2 = lights are out
        var objects: [G4Object] = []
    }

    struct G4FileInfo {
        var numberOfRooms: Int
        var nextFile = ""
        var firstFile = ""
        var pictFile = ""
    }

    /// Original per-object geometry cannot always be represented by PRO's
    /// fixed sprite sizes. Keep it beside the converted binary house.
    struct RoomMetadata: Codable {
        var objects: [Int: G4Object] = [:]
        // Optional so previously converted houses still decode.
        var conditionCode: Int?
        var localRoomNumber: Int?
        var animateDelay: Int = 0
        var animateKind: Int = -1
        var animateNumber: Int = 0
    }

    /// Versioned container written to `glider4.json` alongside converted houses.
    struct HouseMetadata: Codable {
        var schemaVersion: Int = Glider4Importer.metadataSchemaVersion
        var pictFile: String = ""
        var rooms: [RoomMetadata]
    }

    private struct Segment {
        var rooms: [G4Room]
        var count: Int
        var base: Int
    }

    private struct PendingTransport {
        var roomIndex: Int  // converted room index
        var slot: Int  // converted object slot of the transport
        var destRoom: Int  // 1-based Glider 4 room number (0/out of range = exit)
        var isStair: Bool = false
    }

    private struct ConvertedRoom {
        var room: Room
        var arrivalSlot: Int  // preferred landing object (duct or pad)
        var pending: [PendingTransport] = []
        var metadata = RoomMetadata()
    }

    static func looksLikeGlider4House(_ data: Data) -> Bool {
        guard data.count == fileSize else { return false }
        var r = BinaryReader(data)
        guard let version = try? r.s16(),
              let numberOfRooms = try? r.s16() else { return false }
        return version == 0x0100 && numberOfRooms >= 1 && numberOfRooms <= 40
    }

    static func fileInfo(_ data: Data) throws -> G4FileInfo {
        var r = BinaryReader(data)
        _ = try r.s16()  // version
        let numberOfRooms = Int(try r.s16())
        _ = try r.s32()  // timeStamp
        for _ in 0..<20 { _ = try r.s32() }
        for _ in 0..<20 { _ = try r.s16() }
        for _ in 0..<20 { _ = try r.bytes(26) }
        for _ in 0..<20 { _ = try r.bytes(26) }
        let pictFile = decodeFileName(try r.bytes(34))
        let nextFile = decodeFileName(try r.bytes(34))
        let firstFile = decodeFileName(try r.bytes(34))
        return G4FileInfo(numberOfRooms: numberOfRooms, nextFile: nextFile, firstFile: firstFile, pictFile: pictFile)
    }

    private static func decodeFileName(_ bytes: [UInt8]) -> String {
        guard !bytes.isEmpty else { return "" }
        let length = min(Int(bytes[0]), bytes.count - 1)
        guard length > 0 else { return "" }
        return String(bytes: bytes[1...length], encoding: .macOSRoman) ?? ""
    }

    static func parseRooms(_ data: Data) throws -> (rooms: [G4Room], count: Int) {
        var r = BinaryReader(data)
        let version = try r.s16()
        guard version == 0x0100 else {
            throw HouseFileError.badVersion(version)
        }
        let numberOfRooms = Int(try r.s16())
        guard numberOfRooms >= 1, numberOfRooms <= 40 else {
            throw HouseFileError.corruptHeader("Invalid Glider 4 room count \(numberOfRooms)")
        }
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
            room.animateKind = Int(try r.s16())
            room.animateNumber = Int(try r.s16())
            room.animateDelay = Int(try r.s32())
            room.conditionCode = Int(try r.s16())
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
        return (rooms, numberOfRooms)
    }

    static func importHouse(_ data: Data, name: String) throws -> House {
        try importHouse([data], name: name)
    }

    /// Joins the linked files that Glider 4 treated as one long house.
    /// Destinations above a segment's room count address its next file;
    /// for example, room 40's destination 41 means room 1 of part two.
    static func importHouse(_ files: [Data], name: String) throws -> House {
        try importHouseWithMetadata(files, name: name).house
    }

    static func importHouseWithMetadata(
        _ files: [Data], name: String
    ) throws -> (house: House, metadata: [RoomMetadata]) {
        guard !files.isEmpty else {
            throw HouseFileError.truncated
        }

        var segments: [Segment] = []
        var nextBase = 0
        for data in files {
            guard data.count == fileSize else {
                throw HouseFileError.truncated
            }
            let (rooms, numberOfRooms) = try parseRooms(data)
            guard nextBase + numberOfRooms <= maximumLinkedRooms else {
                throw HouseFileError.corruptHeader("Linked Glider 4 house exceeds \(maximumLinkedRooms) rooms")
            }
            segments.append(Segment(rooms: rooms, count: numberOfRooms, base: nextBase))
            nextBase += numberOfRooms
        }

        var house = House.empty(name: name)
        house.banner = PascalString("Welcome to \(name)! (imported from Glider 4.0)", capacity: 256)
        house.trailer = PascalString("You made it through \(name)!", capacity: 256)
        house.firstRoom = 0
        // G-PlayUtils.p ResetGlider starts at (0, 40) -> (0, 27) after vShift = -13.
        house.initial = QDPoint(v: Int16(40 + vShift), h: 0)

        var converted: [ConvertedRoom] = []
        for (segmentIndex, segment) in segments.enumerated() {
            for (localIndex, g4Room) in segment.rooms.prefix(segment.count).enumerated() {
                let globalIndex = segment.base + localIndex
                // Only the last room of the last linked file wins through
                // its right wall. Earlier file boundaries continue forward.
                var isExitRight = false
                if segmentIndex == segments.count - 1,
                   localIndex == segment.count - 1,
                   g4Room.rightOpen {
                    isExitRight = true
                }
                converted.append(convertRoom(
                    g4Room, suite: globalIndex, localRoomNumber: localIndex + 1,
                    exitRight: isExitRight))
            }
        }

        // Resolve duct / exit rect / stair destinations now that all rooms
        // and their arrival slots exist.
        for convertedRoom in converted {
            for pending in convertedRoom.pending {
                var combo = Int16(-1)
                var who: UInt8 = 255
                if let destIndex = destinationIndex(
                    pending.destRoom, fromRoom: pending.roomIndex,
                    isStair: pending.isStair, segments: segments) {
                    combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: destIndex))
                    who = UInt8(clamping: converted[destIndex].arrivalSlot)
                } else {
                    // Out-of-range destination: leaving the house (a win).
                    combo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: pending.roomIndex))
                    who = exitHouseWho
                }
                if var obj = converted[pending.roomIndex].room.objects[pending.slot],
                   case let .transport(topLeft, tall, _, _, wide) = obj.data {
                    obj.data = .transport(topLeft: topLeft, tall: tall, where_: combo, who: who, wide: wide)
                    converted[pending.roomIndex].room.objects[pending.slot] = obj
                }
            }
        }

        house.rooms = converted.map(\.room)
        house.timeStamp = Int32(Date().timeIntervalSinceReferenceDate)
        return (house, converted.map(\.metadata))
    }

    private static func destinationIndex(
        _ destination: Int, fromRoom roomIndex: Int, isStair: Bool, segments: [Segment]
    ) -> Int? {
        guard destination > 0,
              let segmentIndex = segments.firstIndex(where: { segment in
                  roomIndex >= segment.base && roomIndex < segment.base + segment.count
              }) else {
            return nil
        }
        let segment = segments[segmentIndex]
        if destination <= segment.count {
            return segment.base + destination - 1
        }
        guard segmentIndex + 1 < segments.count else { return nil }
        let nextSegment = segments[segmentIndex + 1]
        // Pascal UpAFlight/DownAFlight subtract 40 across file boundaries,
        // while Transport subtracts thisHouse.numberORooms.
        let crossFileOffset: Int
        if isStair {
            crossFileOffset = 40
        } else {
            crossFileOffset = segment.count
        }
        let nextRoom = destination - crossFileOffset
        guard nextRoom >= 1, nextRoom <= nextSegment.count else { return nil }
        return nextSegment.base + nextRoom - 1
    }

    private static func convertRoom(
        _ g4: G4Room, suite: Int, localRoomNumber: Int, exitRight: Bool
    ) -> ConvertedRoom {
        // The Glider 4 room backgrounds (PICTs 200-209) travel with the
        // imported house as custom backgrounds 3000-3009, so the original
        // tile order applies directly.
        let background = 3000 + max(0, min(9, g4.backPictID - 200))
        let tiles = g4.tileOrder.map { Int16(max(0, min(7, $0))) }

        // Custom backgrounds take wall openings from room.bounds
        // (version 2.0 behavior): bounds >> 1 = code, 1 = left, 4 = right.
        var boundsCode = 0
        if g4.leftOpen {
            boundsCode |= 1
        }
        if g4.rightOpen {
            boundsCode |= 4
        }
        let bounds = Int16((boundsCode << 1) | 32)  // 32 = "is a structure"

        // conditionCode 2 = the room starts with the lights out;
        // conditionCode 1 = the room starts with the air (vents) off.
        let lightsOut = g4.conditionCode == 2
        let airOut = g4.conditionCode == 1

        let roomNameText: String
        if g4.name.isEmpty {
            roomNameText = "Room \(suite + 1)"
        } else {
            roomNameText = g4.name
        }
        var room = Room(
            name: PascalString(roomNameText, capacity: 28),
            bounds: bounds, leftStart: 32, rightStart: 32, unusedByte: 0, visited: 0,
            background: Int16(background),
            tiles: tiles,
            floor: 0, suite: Int16(suite), openings: 0, numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: [])

        // Glider 4 rooms are lit implicitly; give each room an invisible
        // light in slot 0 so the PRO lighting model matches. Light switches
        // in the room are wired to it (rooms marked lights-out start dark).
        var lightState: UInt8 = 1
        if lightsOut {
            lightState = 0
        }
        room.objects[0] = HouseObject(
            what: ObjectWhat.invisLight,
            data: .light(topLeft: QDPoint(v: 8, h: 8), length: 0, byte0: 0, byte1: 0,
                         initial: lightState, state: lightState))
        let lightCombo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: suite))

        var pending: [PendingTransport] = []
        var metadata = RoomMetadata(
            conditionCode: g4.conditionCode,
            localRoomNumber: localRoomNumber,
            animateDelay: max(0, g4.animateDelay),
            animateKind: g4.animateKind,
            animateNumber: max(0, g4.animateNumber))
        var pendingPowerSwitches: [(slot: Int, target: Int)] = []
        var g4IndexToSlot: [Int: Int] = [:]
        var arrivalSlot = -1  // last ON ceiling duct, if any
        // Reserve the last slot only when the final room needs an exitRight marker.
        let objectSlotLimit: Int
        if exitRight {
            objectSlotLimit = GC.maxRoomObs - 1
        } else {
            objectSlotLimit = GC.maxRoomObs
        }
        var slot = 1
        for (position, g4Obj) in g4.objects.prefix(max(0, min(16, g4.numberOfObjects))).enumerated()
            where g4Obj.objectIs != 0 && slot < objectSlotLimit {
            let results = convertObject(g4Obj, lightCombo: lightCombo, airOut: airOut)
            guard slot + results.count <= objectSlotLimit else { continue }
            var isFirstResult = true
            for result in results {
                room.objects[slot] = result.object
                metadata.objects[slot] = g4Obj
                if isFirstResult {
                    g4IndexToSlot[position + 1] = slot
                    isFirstResult = false
                }
                if let dest = result.transportDest {
                    pending.append(PendingTransport(
                        roomIndex: suite, slot: slot, destRoom: dest, isStair: result.isStair))
                }
                // Transport scans all 16 objects; the last ON duct wins.
                if result.isArrivalDuct {
                    arrivalSlot = slot
                }
                if result.isPowerSwitch {
                    pendingPowerSwitches.append((slot: slot, target: g4Obj.amount))
                }
                slot += 1
            }
        }

        // Glider 4 power switches (toggleIt) flip a fan or shredder in the
        // same room, identified by 1-based object index in `amount`. Other
        // targets (or index 0) do nothing in the original - leave unwired.
        let ownCombo = Int16(HouseRuntime.mergeFloorSuite(floor: GC.numUndergroundFloors, suite: suite))
        for pendingSwitch in pendingPowerSwitches {
            guard pendingSwitch.target >= 1, pendingSwitch.target <= g4.objects.count else { continue }
            let targetKind = g4.objects[pendingSwitch.target - 1].objectIs
            let togglable = targetKind == 12 || targetKind == 13 || targetKind == 27
            guard togglable,
                  let targetSlot = g4IndexToSlot[pendingSwitch.target],
                  var obj = room.objects[pendingSwitch.slot],
                  case let .switchObj(topLeft, delay, _, _, type) = obj.data else { continue }
            obj.data = .switchObj(topLeft: topLeft, delay: delay, where_: ownCombo,
                                  who: UInt8(clamping: targetSlot), type: type)
            room.objects[pendingSwitch.slot] = obj
        }

        // Flying out the open right wall of the final room wins the house
        // (AdvanceARoom exits when destRect.left > 500): an invisible exit
        // transport sits just past the wall plane.
        if exitRight, slot < GC.maxRoomObs {
            room.objects[slot] = HouseObject(
                what: ObjectWhat.invisTrans,
                data: .transport(topLeft: QDPoint(v: 0, h: 500), tall: Int16(GC.tileHigh),
                                 where_: -1, who: 255, wide: 0))
            pending.append(PendingTransport(roomIndex: suite, slot: slot, destRoom: 0))
            slot += 1
        }

        // Room-level animated hazards are spawned directly from glider4.json
        // metadata by completeGlider4RoomEnemies() so they never consume PRO's
        // 24-slot object budget. Likewise, rooms without an ON ceiling duct use
        // sentinel `defaultArrivalWho` (253) for default (232, 11) arrivals
        // instead of occupying an extra slot or falling back to slot 0.
        if arrivalSlot == -1 {
            arrivalSlot = Int(defaultArrivalWho)
        }

        room.objectsDidChange()
        return ConvertedRoom(room: room, arrivalSlot: arrivalSlot, pending: pending, metadata: metadata)
    }

    private struct ConvertedObject {
        var object: HouseObject
        var transportDest: Int? = nil
        var isArrivalDuct = false
        var isPowerSwitch = false
        var isStair = false
    }

    private static func convertObject(_ g4: G4Object, lightCombo: Int16, airOut: Bool) -> [ConvertedObject] {
        let bounds = g4.bounds.offsetBy(dh: 0, dv: vShift).normalized
        let topLeft = QDPoint(v: bounds.top, h: bounds.left)

        func one(_ obj: HouseObject) -> [ConvertedObject] {
            [ConvertedObject(object: obj)]
        }
        func blower(_ what: Int16, distance: Int, vector: UInt8 = 1, on: Bool = true) -> [ConvertedObject] {
            let stateByte: UInt8
            if on {
                stateByte = 1
            } else {
                stateByte = 0
            }
            return one(HouseObject(
                what: what,
                data: .blower(
                    topLeft: topLeft, distance: Int16(clamping: max(8, distance)),
                    initial: stateByte, state: stateByte, vector: vector, tall: 8)))
        }
        func bonus(_ what: Int16, length: Int16 = 64, points: Int16 = 0) -> [ConvertedObject] {
            one(HouseObject(
                what: what,
                data: .bonus(topLeft: topLeft, length: length, points: points, state: 1, initial: 1)))
        }
        func furniture(_ what: Int16) -> [ConvertedObject] {
            one(HouseObject(what: what, data: .furniture(bounds: bounds, pict: 0)))
        }
        func appliance(_ what: Int16, height: Int16 = 64, delay: UInt8 = 10) -> [ConvertedObject] {
            one(HouseObject(
                what: what,
                data: .appliance(topLeft: topLeft, height: height, byte0: 0, delay: delay,
                                 initial: 1, state: 1)))
        }
        func enemy(_ what: Int16, length: Int16 = 64, delay: UInt8 = 10) -> [ConvertedObject] {
            one(HouseObject(
                what: what,
                data: .enemy(topLeft: topLeft, length: length, delay: delay, byte0: 0,
                             initial: 1, state: 1)))
        }
        func customPict(_ pictID: Int, at point: QDPoint) -> HouseObject {
            HouseObject(
                what: ObjectWhat.customPict,
                data: .appliance(topLeft: point, height: Int16(pictID), byte0: 0, delay: 0, initial: 1, state: 1))
        }
        func invisTransport(_ rect: QDRect, dest: Int, isStair: Bool = false) -> ConvertedObject {
            let safeRect = rect.normalized
            return ConvertedObject(
                object: HouseObject(
                    what: ObjectWhat.invisTrans,
                    data: .transport(
                        topLeft: QDPoint(v: safeRect.top, h: safeRect.left),
                        tall: Int16(clamping: max(8, safeRect.height)),
                        where_: -1, who: 255,
                        wide: UInt8(clamping: max(0, safeRect.width - 64)))),
                transportDest: dest,
                isStair: isStair)
        }

        switch g4.objectIs {
        // Furniture
        case 1: return furniture(ObjectWhat.table)
        case 2: return furniture(ObjectWhat.shelf)
        case 3: return furniture(ObjectWhat.books)
        case 4: return furniture(ObjectWhat.cabinet)
        case 5:
            // extRct: invisible exit rect transporting to room `amount`.
            return [invisTransport(bounds, dest: g4.amount)]
        case 6: return furniture(ObjectWhat.invisObstacle)

        // Blowers: `amount` is the absolute far coordinate of the air column.
        // Rooms marked "air out" start with their vents and ducts inert;
        // a thermostat in the room turns them all back on.
        case 8:  // floor vent: column from y=amount down to the vent
            return blower(ObjectWhat.floorVent, distance: Int(g4.bounds.top) - g4.amount, on: !airOut)
        case 9:  // ceiling vent: column from the vent down to y=amount
            return blower(ObjectWhat.ceilingVent, distance: g4.amount - Int(g4.bounds.top), on: !airOut)
        case 10:  // ceiling duct: blows when on; suction transport when off
            if g4.isOn {
                var result = blower(ObjectWhat.ceilingBlower, distance: g4.amount - Int(g4.bounds.top), on: !airOut)
                result[0].isArrivalDuct = true
                return result
            }
            // An off duct sucks the glider up and drops it out of the duct
            // in room `extra`: a visible ceiling transport in PRO terms.
            return [ConvertedObject(
                object: HouseObject(
                    what: ObjectWhat.ceilingTrans,
                    data: .transport(topLeft: topLeft, tall: Int16(clamping: bounds.height),
                                     where_: -1, who: 255, wide: 0)),
                transportDest: g4.extra)]
        case 11:  // candle: lift column from y=amount to the flame, burns low
            return blower(ObjectWhat.candle, distance: Int(g4.bounds.top) - g4.amount)
        case 12:  // left fan: wind from x=amount to the fan
            return blower(ObjectWhat.leftFan, distance: Int(g4.bounds.left) - g4.amount, vector: 8, on: g4.isOn)
        case 13:  // right fan: wind from the fan to x=amount
            return blower(ObjectWhat.rightFan, distance: g4.amount - Int(g4.bounds.right), vector: 2, on: g4.isOn)

        // Table objects. Collectibles with `amount` < 1 are dead in
        // Glider 4 (not drawn, no reward) - drop them entirely.
        case 16:
            // Alarm clock: the yellow-clock slot carries the Glider 4 art;
            // the clock's own point value rides in the points field.
            guard g4.amount >= 1 else { return [] }
            return bonus(ObjectWhat.yellowClock, points: Int16(clamping: g4.amount))
        case 17:
            // Folded paper: an extra glider plus `amount` points.
            guard g4.amount >= 1 else { return [] }
            return bonus(ObjectWhat.paper, points: Int16(clamping: g4.amount))
        case 18:
            // Grease: `amount` is the absolute x coordinate the spill
            // reaches; PRO carries a spill distance. Preserve whether a
            // house saved it standing or already spilled.
            var greaseState: UInt8 = 0
            if g4.isOn {
                greaseState = 1
            }
            return one(HouseObject(
                what: ObjectWhat.greaseRt,
                data: .bonus(
                    topLeft: topLeft,
                    length: Int16(clamping: max(8, g4.amount - Int(g4.bounds.right))),
                    points: 0, state: greaseState, initial: greaseState)))
        case 19:
            guard g4.amount >= 1 else { return [] }
            return bonus(ObjectWhat.invisBonus, points: Int16(clamping: g4.amount))
        case 20:
            // Battery: `amount` is the energy supplied.
            guard g4.amount >= 1 else { return [] }
            return bonus(ObjectWhat.battery, points: Int16(clamping: g4.amount))
        case 21:
            // Rubber bands: `amount` is the number of bands supplied.
            guard g4.amount >= 1 else { return [] }
            return bonus(ObjectWhat.bands, points: Int16(clamping: g4.amount))

        // Wall objects
        case 24:
            // Wired to the room's implicit light (object slot 0). Glider 4
            // light switches only ever turn the lights ON (lightIt).
            return one(HouseObject(
                what: ObjectWhat.lightSwitch,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: lightCombo, who: 0, type: UInt8(GC.forceOn))))
        case 25: return appliance(ObjectWhat.outlet, delay: UInt8(clamping: max(1, g4.amount / 6)))
        case 26:
            // Glider 4 thermostats (airOnIt) turn the room's air back on;
            // the engine special-cases the unwired thermostat in G4 houses.
            return one(HouseObject(
                what: ObjectWhat.thermostat,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: -1, who: 255, type: UInt8(GC.forceOn))))
        case 27:
            var state: UInt8 = 0
            if g4.isOn { state = 1 }
            return one(HouseObject(
                what: ObjectWhat.shredder,
                data: .appliance(topLeft: topLeft, height: 64, byte0: 0, delay: 10,
                                 initial: state, state: state)))
        case 28:
            // Wired to a fan or shredder by convertRoom once slots are known.
            var result = one(HouseObject(
                what: ObjectWhat.powerSwitch,
                data: .switchObj(topLeft: topLeft, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle))))
            result[0].isPowerSwitch = true
            return result
        case 29: return appliance(ObjectWhat.guitar)

        // Animated objects (amounts are absolute screen coordinates for
        // the travel apex/end, mostly offset by the art's own size).
        case 32: return enemy(ObjectWhat.drip, length: Int16(clamping: max(16, g4.amount - Int(g4.bounds.top))))
        case 33: return appliance(ObjectWhat.toaster, height: Int16(clamping: max(16, Int(g4.bounds.top) - g4.amount)))
        case 34: return enemy(ObjectWhat.ball, length: Int16(clamping: max(16, Int(g4.bounds.top) - g4.amount)))
        case 35: return enemy(ObjectWhat.fish, length: Int16(clamping: max(16, Int(g4.bounds.top) - g4.amount - 8)))
        case 36:
            // Tea kettle: periodic steam bursts; `amount` is the delay in
            // ticks between bursts (the engine handles the steam physics).
            return appliance(ObjectWhat.coffee, delay: UInt8(clamping: max(1, g4.amount / 6)))
        case 37:
            // Wall window; `pict` carries the open/closed state and the
            // engine draws it procedurally with the Glider 4 storm.
            var openFlag: Int16 = 0
            if g4.isOn {
                openFlag = 1
            }
            return one(HouseObject(what: ObjectWhat.wallWindow, data: .clutter(bounds: bounds, pict: openFlag)))

        // Decor
        case 40:
            // The Glider 4 painting, carried along as custom art (pict 3100).
            return one(customPict(3100, at: topLeft))
        case 41:
            return one(HouseObject(what: ObjectWhat.mirror, data: .clutter(bounds: bounds, pict: 0)))
        case 42: return furniture(ObjectWhat.wasteBasket)
        case 43: return appliance(ObjectWhat.macPlus)

        // Stairs: era art plus an invisible transport on the trigger zone,
        // destination room in `amount`.
        case 44:
            let trigger = QDRect(
                top: bounds.top,
                left: Int16(clamping: Int(bounds.left) + 32),
                bottom: Int16(clamping: Int(bounds.top) + 8),
                right: Int16(clamping: Int(bounds.right) - 32)
            ).normalized
            return [
                ConvertedObject(object: customPict(3102, at: topLeft)),
                invisTransport(trigger, dest: g4.amount, isStair: true),
            ]
        case 45:
            let trigger = QDRect(
                top: Int16(clamping: Int(bounds.bottom) - 8),
                left: Int16(clamping: Int(bounds.left) + 32),
                bottom: bounds.bottom,
                right: Int16(clamping: Int(bounds.right) - 32)
            ).normalized
            return [
                ConvertedObject(object: customPict(3103, at: topLeft)),
                invisTransport(trigger, dest: g4.amount, isStair: true),
            ]
        default:
            return []
        }
    }
}
