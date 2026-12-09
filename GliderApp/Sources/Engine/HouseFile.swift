import Foundation

/// Reader/writer for the original Glider PRO house binary format
/// (the data fork of a classic house file), byte-exact on round trip.
enum HouseFile {
    // MARK: - Reading

    static func read(_ data: Data) throws -> House {
        var r = BinaryReader(data)
        let version = try r.s16()
        guard version >= 0x0100, version < 0x0300 else {
            throw HouseFileError.badVersion(version)
        }
        let unusedShort = try r.s16()
        let timeStamp = try r.s32()
        let flags = try r.s32()
        let initial = try QDPoint.read(&r)
        let banner = try PascalString.read(&r, capacity: 256)
        let trailer = try PascalString.read(&r, capacity: 256)
        let highScores = try readScores(&r)
        let savedGame = try readSavedGame(&r)
        let hasGame = try r.u8()
        let unusedBoolean = try r.u8()
        let firstRoom = try r.s16()
        let nRooms = try r.s16()
        guard nRooms >= 0, Int(nRooms) <= r.remaining / 348 else { throw HouseFileError.truncated }

        var rooms: [Room] = []
        rooms.reserveCapacity(Int(nRooms))
        for _ in 0..<max(0, Int(nRooms)) {
            rooms.append(try readRoom(&r))
        }
        let trailing = try r.bytes(r.remaining)

        return House(
            version: version,
            unusedShort: unusedShort,
            timeStamp: timeStamp,
            flags: flags,
            initial: initial,
            banner: banner,
            trailer: trailer,
            highScores: highScores,
            savedGame: savedGame,
            hasGame: hasGame,
            unusedBoolean: unusedBoolean,
            firstRoom: firstRoom,
            rooms: rooms,
            trailingBytes: trailing
        )
    }

    private static func readScores(_ r: inout BinaryReader) throws -> HighScores {
        let banner = try PascalString.read(&r, capacity: 32)
        var names: [PascalString] = []
        for _ in 0..<HighScores.maxScores {
            names.append(try PascalString.read(&r, capacity: 16))
        }
        var scores: [Int32] = []
        for _ in 0..<HighScores.maxScores { scores.append(try r.s32()) }
        var stamps: [UInt32] = []
        for _ in 0..<HighScores.maxScores { stamps.append(try r.u32()) }
        var levels: [Int16] = []
        for _ in 0..<HighScores.maxScores { levels.append(try r.s16()) }
        return HighScores(banner: banner, names: names, scores: scores, timeStamps: stamps, levels: levels)
    }

    private static func readSavedGame(_ r: inout BinaryReader) throws -> SavedGame {
        SavedGame(
            version: try r.s16(),
            wasStarsLeft: try r.s16(),
            timeStamp: try r.s32(),
            where_: try QDPoint.read(&r),
            score: try r.s32(),
            unusedLong: try r.s32(),
            unusedLong2: try r.s32(),
            energy: try r.s16(),
            bands: try r.s16(),
            roomNumber: try r.s16(),
            gliderState: try r.s16(),
            numGliders: try r.s16(),
            foil: try r.s16(),
            unusedShort: try r.s16(),
            facing: try r.u8(),
            showFoil: try r.u8()
        )
    }

    private static func readRoom(_ r: inout BinaryReader) throws -> Room {
        let name = try PascalString.read(&r, capacity: 28)
        let bounds = try r.s16()
        let leftStart = try r.u8()
        let rightStart = try r.u8()
        let unusedByte = try r.u8()
        let visited = try r.u8()
        let background = try r.s16()
        var tiles: [Int16] = []
        for _ in 0..<Room.numTiles { tiles.append(try r.s16()) }
        let floor = try r.s16()
        let suite = try r.s16()
        let openings = try r.s16()
        let numObjects = try r.s16()

        var objects: [HouseObject?] = []
        var rawSlots: [[UInt8]] = []
        for i in 0..<Room.maxObjects {
            let slotBytes = try r.bytes(12)
            rawSlots.append(slotBytes)
            if i < Int(numObjects) {
                objects.append(try decodeObject(slotBytes))
            } else {
                // Classic Glider PRO stores numObjects as the count of occupied
                // slots rather than the highest slot index, so valid objects
                // may appear at i >= numObjects after deletions in the editor.
                let decoded = try? decodeObject(slotBytes)
                objects.append(decoded ?? nil)
            }
        }

        return Room(
            name: name,
            bounds: bounds,
            leftStart: leftStart,
            rightStart: rightStart,
            unusedByte: unusedByte,
            visited: visited,
            background: background,
            tiles: tiles,
            floor: floor,
            suite: suite,
            openings: openings,
            numObjects: numObjects,
            objects: objects,
            rawObjectSlots: rawSlots
        )
    }

    static func decodeObject(_ bytes: [UInt8]) throws -> HouseObject? {
        var r = BinaryReader(Data(bytes))
        let what = try r.s16()
        if what <= 0 {
            // 0 or kObjectIsEmpty (-1): an empty slot
            return nil
        }
        guard let category = ObjectCategory(what: what) else {
            throw HouseFileError.badObjectKind(what)
        }
        let data: ObjectData
        switch category {
        case .blower:
            data = .blower(
                topLeft: try QDPoint.read(&r),
                distance: try r.s16(),
                initial: try r.u8(),
                state: try r.u8(),
                vector: try r.u8(),
                tall: try r.u8()
            )
        case .furniture:
            data = .furniture(bounds: try QDRect.read(&r), pict: try r.s16())
        case .bonus:
            data = .bonus(
                topLeft: try QDPoint.read(&r),
                length: try r.s16(),
                points: try r.s16(),
                state: try r.u8(),
                initial: try r.u8()
            )
        case .transport:
            data = .transport(
                topLeft: try QDPoint.read(&r),
                tall: try r.s16(),
                where_: try r.s16(),
                who: try r.u8(),
                wide: try r.u8()
            )
        case .switchObj:
            data = .switchObj(
                topLeft: try QDPoint.read(&r),
                delay: try r.s16(),
                where_: try r.s16(),
                who: try r.u8(),
                type: try r.u8()
            )
        case .light:
            data = .light(
                topLeft: try QDPoint.read(&r),
                length: try r.s16(),
                byte0: try r.u8(),
                byte1: try r.u8(),
                initial: try r.u8(),
                state: try r.u8()
            )
        case .appliance:
            data = .appliance(
                topLeft: try QDPoint.read(&r),
                height: try r.s16(),
                byte0: try r.u8(),
                delay: try r.u8(),
                initial: try r.u8(),
                state: try r.u8()
            )
        case .enemy:
            data = .enemy(
                topLeft: try QDPoint.read(&r),
                length: try r.s16(),
                delay: try r.u8(),
                byte0: try r.u8(),
                initial: try r.u8(),
                state: try r.u8()
            )
        case .clutter:
            data = .clutter(bounds: try QDRect.read(&r), pict: try r.s16())
        }
        return HouseObject(what: what, data: data)
    }

    // MARK: - Writing

    static func write(_ house: House) -> Data {
        var w = BinaryWriter()
        w.s16(house.version)
        w.s16(house.unusedShort)
        w.s32(house.timeStamp)
        w.s32(house.flags)
        house.initial.write(&w)
        house.banner.write(&w)
        house.trailer.write(&w)
        writeScores(house.highScores, &w)
        writeSavedGame(house.savedGame, &w)
        w.u8(house.hasGame)
        w.u8(house.unusedBoolean)
        w.s16(house.firstRoom)
        w.s16(Int16(house.rooms.count))
        for room in house.rooms {
            writeRoom(room, &w)
        }
        w.bytes(house.trailingBytes)
        return Data(w.data)
    }

    private static func writeScores(_ s: HighScores, _ w: inout BinaryWriter) {
        s.banner.write(&w)
        for n in s.names { n.write(&w) }
        for v in s.scores { w.s32(v) }
        for v in s.timeStamps { w.u32(v) }
        for v in s.levels { w.s16(v) }
    }

    private static func writeSavedGame(_ g: SavedGame, _ w: inout BinaryWriter) {
        w.s16(g.version)
        w.s16(g.wasStarsLeft)
        w.s32(g.timeStamp)
        g.where_.write(&w)
        w.s32(g.score)
        w.s32(g.unusedLong)
        w.s32(g.unusedLong2)
        w.s16(g.energy)
        w.s16(g.bands)
        w.s16(g.roomNumber)
        w.s16(g.gliderState)
        w.s16(g.numGliders)
        w.s16(g.foil)
        w.s16(g.unusedShort)
        w.u8(g.facing)
        w.u8(g.showFoil)
    }

    private static func writeRoom(_ room: Room, _ w: inout BinaryWriter) {
        room.name.write(&w)
        w.s16(room.bounds)
        w.u8(room.leftStart)
        w.u8(room.rightStart)
        w.u8(room.unusedByte)
        w.u8(room.visited)
        w.s16(room.background)
        for t in room.tiles { w.s16(t) }
        w.s16(room.floor)
        w.s16(room.suite)
        w.s16(room.openings)
        w.s16(room.numObjects)
        precondition(room.objects.count == Room.maxObjects)
        for i in 0..<Room.maxObjects {
            if i < room.objects.count, let obj = room.objects[i] {
                writeObject(obj, &w)
            } else if i < room.rawObjectSlots.count {
                // Preserve original bytes of unused slots for byte-exact saves.
                w.bytes(room.rawObjectSlots[i])
            } else {
                w.s16(ObjectWhat.empty)
                w.bytes([UInt8](repeating: 0, count: 10))
            }
        }
    }

    static func encodeObject(_ obj: HouseObject) -> [UInt8] {
        var w = BinaryWriter()
        writeObject(obj, &w)
        return w.data
    }

    private static func writeObject(_ obj: HouseObject, _ w: inout BinaryWriter) {
        w.s16(obj.what)
        switch obj.data {
        case let .blower(topLeft, distance, initial, state, vector, tall):
            topLeft.write(&w)
            w.s16(distance)
            w.u8(initial)
            w.u8(state)
            w.u8(vector)
            w.u8(tall)
        case let .furniture(bounds, pict):
            bounds.write(&w)
            w.s16(pict)
        case let .bonus(topLeft, length, points, state, initial):
            topLeft.write(&w)
            w.s16(length)
            w.s16(points)
            w.u8(state)
            w.u8(initial)
        case let .transport(topLeft, tall, where_, who, wide):
            topLeft.write(&w)
            w.s16(tall)
            w.s16(where_)
            w.u8(who)
            w.u8(wide)
        case let .switchObj(topLeft, delay, where_, who, type):
            topLeft.write(&w)
            w.s16(delay)
            w.s16(where_)
            w.u8(who)
            w.u8(type)
        case let .light(topLeft, length, byte0, byte1, initial, state):
            topLeft.write(&w)
            w.s16(length)
            w.u8(byte0)
            w.u8(byte1)
            w.u8(initial)
            w.u8(state)
        case let .appliance(topLeft, height, byte0, delay, initial, state):
            topLeft.write(&w)
            w.s16(height)
            w.u8(byte0)
            w.u8(delay)
            w.u8(initial)
            w.u8(state)
        case let .enemy(topLeft, length, delay, byte0, initial, state):
            topLeft.write(&w)
            w.s16(length)
            w.u8(delay)
            w.u8(byte0)
            w.u8(initial)
            w.u8(state)
        case let .clutter(bounds, pict):
            bounds.write(&w)
            w.s16(pict)
        }
    }
}
