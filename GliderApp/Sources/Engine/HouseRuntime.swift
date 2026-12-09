import Foundation

/// Mutable runtime wrapper around a `House` during play: room lookups,
/// object geometry, room openings, and lighting - ported from Room.c,
/// House.c, Objects.c and ObjectRects.c.
final class HouseRuntime {
    var house: House
    /// Room-edge open flags from the house's 'bnds' resources
    /// (background pict ID -> [left, top, right, bottom]).
    var boundsResource: [Int: [Int]]
    /// Per-house replacements for object source rects (imported Glider 4
    /// houses enlarge the yellow-clock slot to fit the era art).
    var objectRectOverrides: [Int16: QDRect] = [:]
    /// Replacement outlet animation frames (Glider 4 outlets are 32x25).
    var outletFrames: [QDRect]? = nil
    /// Imported Glider 4 house: windows are not daylight sources, so rooms
    /// marked lights-out stay dark until their light switch is hit.
    var isGlider4Era = false
    var glider4Rooms: [Glider4Importer.RoomMetadata] = []
    /// IDs of PICT resources available (used by custom backgrounds).
    var pictExists: (Int) -> Bool

    init(house: House, boundsResource: [Int: [Int]] = [:], pictExists: @escaping (Int) -> Bool = { _ in false }) {
        self.house = house
        self.boundsResource = boundsResource
        self.pictExists = pictExists
    }

    var numberOfRooms: Int { house.rooms.count }

    // MARK: - Room lookup

    func firstRoomNumber() -> Int {
        if house.rooms.isEmpty {
            return -1
        }
        let first = Int(house.firstRoom)
        if !house.rooms.indices.contains(first) || Int(house.rooms[first].suite) == GC.roomIsEmpty {
            return house.rooms.firstIndex { Int($0.suite) != GC.roomIsEmpty } ?? -1
        }
        return first
    }

    func roomNumber(floor: Int, suite: Int) -> Int {
        guard suite != GC.roomIsEmpty else { return GC.roomIsEmpty }
        for (i, room) in house.rooms.enumerated() {
            if Int(room.suite) == suite && Int(room.floor) == floor {
                return i
            }
        }
        return GC.roomIsEmpty
    }

    /// GetNeighborRoomNumber: neighbor index (kCentralRoom..kNorthWestRoom).
    func neighborRoomNumber(of roomNum: Int, which: Int) -> Int {
        guard roomNum >= 0, roomNum < house.rooms.count else { return GC.roomIsEmpty }
        let deltas: [(h: Int, v: Int)] = [
            (0, 0), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1),
        ]
        guard deltas.indices.contains(which) else { return GC.roomIsEmpty }
        let currentSuite = Int(house.rooms[roomNum].suite)
        guard currentSuite != GC.roomIsEmpty else { return GC.roomIsEmpty }
        let d = deltas[which]
        let suite = currentSuite + d.h
        let floor = Int(house.rooms[roomNum].floor) + d.v
        return roomNumber(floor: floor, suite: suite)
    }

    /// ExtractFloorSuite (Link.c).
    func extractFloorSuite(_ combo: Int) -> (floor: Int, suite: Int) {
        if house.version < 0x0200 {
            return (combo / 100 - GC.numUndergroundFloors, combo % 100)
        }
        return (combo % 100 - GC.numUndergroundFloors, combo / 100)
    }

    static func mergeFloorSuite(floor: Int, suite: Int) -> Int {
        suite * 100 + floor
    }

    // MARK: - Structural queries (Room.c)

    /// GetOriginalBounding: bounds code from the house 'bnds' resource.
    func originalBounding(_ pictID: Int) -> Int {
        guard let b = boundsResource[pictID] else { return 0 }
        // bnds resource layout is {left, top, right, bottom} Booleans.
        var code = 0
        if b.count >= 4 {
            if b[0] != 0 { code += 1 }  // left
            if b[1] != 0 { code += 2 }  // top
            if b[2] != 0 { code += 4 }  // right
            if b[3] != 0 { code += 8 }  // bottom
        }
        return code
    }

    func boundsCode(for room: Room) -> Int {
        if room.bounds != 0 {
            return Int(room.bounds) >> 1
        }
        return originalBounding(Int(room.background))
    }

    func isRoomAStructure(_ roomNum: Int) -> Bool {
        guard roomNum != GC.roomIsEmpty, roomNum >= 0, roomNum < house.rooms.count else {
            return false
        }
        let room = house.rooms[roomNum]
        let background = Int(room.background)
        if background >= GC.userBackground {
            if room.bounds != 0 {
                return (Int(room.bounds) & 32) == 32
            }
            return background < GC.userStructureRange
        }
        switch background {
        case GC.paneledRoom, GC.simpleRoom, GC.childsRoom, GC.asianRoom,
             GC.unfinishedRoom, GC.swingersRoom, GC.bathroom, GC.library,
             GC.skywalk, GC.roof:
            return true
        default:
            return false
        }
    }

    struct Openings {
        var leftThresh = GC.leftWallLimit
        var rightThresh = GC.rightWallLimit
        var leftOpen = false
        var rightOpen = false
        var topOpen = false
        var bottomOpen = false
    }

    /// DetermineRoomOpenings.
    func openings(for room: Room) -> Openings {
        var o = Openings()
        let whichBack = Int(room.background)
        let leftTile: Int
        if room.tiles.isEmpty {
            leftTile = 0
        } else {
            leftTile = Int(room.tiles[0])
        }
        let rightTile: Int
        if room.tiles.count >= GC.numTiles {
            rightTile = Int(room.tiles[GC.numTiles - 1])
        } else {
            rightTile = GC.numTiles - 1
        }

        if whichBack >= GC.userBackground {
            let code = boundsCode(for: room)
            o.leftOpen = (code & 0x0001) == 0x0001
            o.rightOpen = (code & 0x0004) == 0x0004
            if o.leftOpen {
                o.leftThresh = GC.noLeftWallLimit
            } else {
                o.leftThresh = GC.leftWallLimit
            }
            if o.rightOpen {
                o.rightThresh = GC.noRightWallLimit
            } else {
                o.rightThresh = GC.rightWallLimit
            }
        } else {
            switch whichBack {
            case GC.simpleRoom, GC.paneledRoom, GC.basement, GC.childsRoom,
                 GC.asianRoom, GC.unfinishedRoom, GC.swingersRoom, GC.bathroom,
                 GC.library, GC.sky:
                if leftTile == 0 {
                    o.leftThresh = GC.leftWallLimit
                } else {
                    o.leftThresh = GC.noLeftWallLimit
                }
                if rightTile == GC.numTiles - 1 {
                    o.rightThresh = GC.rightWallLimit
                } else {
                    o.rightThresh = GC.noRightWallLimit
                }
                o.leftOpen = leftTile != 0
                o.rightOpen = rightTile != GC.numTiles - 1
            case GC.dirt:
                if leftTile == 1 {
                    o.leftThresh = GC.leftWallLimit
                } else {
                    o.leftThresh = GC.noLeftWallLimit
                }
                if rightTile == GC.numTiles - 1 {
                    o.rightThresh = GC.rightWallLimit
                } else {
                    o.rightThresh = GC.noRightWallLimit
                }
                o.leftOpen = leftTile != 0
                o.rightOpen = rightTile != GC.numTiles - 1
            case GC.meadow:
                if leftTile == 6 {
                    o.leftThresh = GC.leftWallLimit
                } else {
                    o.leftThresh = GC.noLeftWallLimit
                }
                if rightTile == 7 {
                    o.rightThresh = GC.rightWallLimit
                } else {
                    o.rightThresh = GC.noRightWallLimit
                }
                o.leftOpen = leftTile != 6
                o.rightOpen = rightTile != 7
            case GC.garden, GC.skywalk, GC.field, GC.stratosphere, GC.stars:
                o.leftThresh = GC.noLeftWallLimit
                o.rightThresh = GC.noRightWallLimit
                o.leftOpen = true
                o.rightOpen = true
            default:
                if leftTile == 0 {
                    o.leftThresh = GC.leftWallLimit
                } else {
                    o.leftThresh = GC.noLeftWallLimit
                }
                if rightTile == GC.numTiles - 1 {
                    o.rightThresh = GC.rightWallLimit
                } else {
                    o.rightThresh = GC.noRightWallLimit
                }
                o.leftOpen = leftTile != 0
                o.rightOpen = rightTile != GC.numTiles - 1
            }
        }

        o.bottomOpen = !roomHasFloor(room)
        o.topOpen = !roomHasCeiling(room)
        return o
    }

    func roomHasFloor(_ room: Room) -> Bool {
        if Int(room.background) >= GC.userBackground {
            return (boundsCode(for: room) & 0x0008) != 0x0008
        }
        switch Int(room.background) {
        case GC.sky, GC.stratosphere, GC.stars:
            return false
        default:
            return true
        }
    }

    func roomHasCeiling(_ room: Room) -> Bool {
        if Int(room.background) >= GC.userBackground {
            return (boundsCode(for: room) & 0x0002) != 0x0002
        }
        switch Int(room.background) {
        case GC.garden, GC.meadow, GC.field, GC.roof, GC.sky, GC.stratosphere, GC.stars:
            return false
        default:
            return true
        }
    }

    /// IsShadowVisible: does the room's floor cast the glider shadow.
    func shadowVisible(_ room: Room) -> Bool {
        if Int(room.background) >= GC.userBackground {
            return (boundsCode(for: room) & 0x0008) != 0x0008
        }
        switch Int(room.background) {
        case GC.roof, GC.sky, GC.stratosphere, GC.stars:
            return false
        default:
            return true
        }
    }

    /// GetNumberOfLights (play mode variant, using current object state).
    func numberOfLights(_ roomNum: Int) -> Int {
        guard roomNum != GC.roomIsEmpty, roomNum >= 0, roomNum < house.rooms.count else {
            return 0
        }
        let room = house.rooms[roomNum]
        var count = 0
        switch Int(room.background) {
        case GC.garden, GC.skywalk, GC.meadow, GC.field, GC.roof, GC.sky,
             GC.stratosphere, GC.stars:
            count = 1
        case GC.dirt:
            if room.tiles.allSatisfy({ $0 == 0 }) {
                count = 1
            }
        default:
            count = 0
        }
        if count == 0 {
            for objOpt in room.objects {
                guard let obj = objOpt else { continue }
                switch obj.what {
                case ObjectWhat.doorInLf, ObjectWhat.doorInRt, ObjectWhat.windowInLf,
                     ObjectWhat.windowInRt, ObjectWhat.wallWindow:
                    if !isGlider4Era {
                        count += 1
                    }
                case ObjectWhat.ceilingLight, ObjectWhat.lightBulb, ObjectWhat.tableLamp,
                     ObjectWhat.hipLamp, ObjectWhat.decoLamp, ObjectWhat.flourescent,
                     ObjectWhat.trackLight, ObjectWhat.invisLight:
                    if case let .light(_, _, _, _, _, state) = obj.data, state != 0 {
                        count += 1
                    }
                default:
                    break
                }
            }
        }
        return count
    }

    // MARK: - Object geometry (ObjectRects.c GetObjectRect)

    func objectRect(_ obj: HouseObject, customPictSize: (Int) -> QDRect? = { _ in nil }) -> QDRect {
        let what = obj.what
        func srcSized(_ topLeft: QDPoint) -> QDRect {
            var r = objectRectOverrides[what] ?? SrcRects.object[what] ?? .zero
            r = QDRect(x: 0, y: 0, width: r.width, height: r.height)
            return r.offsetBy(dh: Int(topLeft.h), dv: Int(topLeft.v))
        }

        switch obj.data {
        case let .blower(topLeft, distance, _, _, _, tall):
            if what == ObjectWhat.liftArea {
                var r = QDRect(x: 0, y: 0, width: Int(distance), height: Int(tall) * 2)
                r.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                return r
            }
            return srcSized(topLeft)
        case let .furniture(bounds, _):
            return bounds
        case let .bonus(topLeft, length, _, _, _):
            var r = srcSized(topLeft)
            if what == ObjectWhat.slider {
                r.right = Int16(clamping: Int(r.left) + Int(length))
            }
            return r
        case let .transport(topLeft, tall, _, _, wide):
            if what == ObjectWhat.invisTrans {
                var r = srcSized(topLeft)
                r.bottom = Int16(clamping: Int(r.top) + Int(tall))
                r.right = Int16(clamping: Int(r.right) + Int(wide))
                return r
            }
            if what == ObjectWhat.deluxeTrans {
                let w = (Int(tall) & 0xFF00) >> 8
                let t = Int(tall) & 0x00FF
                var r = QDRect(x: 0, y: 0, width: w * 4, height: t * 4)
                r.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                return r
            }
            return srcSized(topLeft)
        case let .switchObj(topLeft, _, _, _, _):
            return srcSized(topLeft)
        case let .light(topLeft, length, _, _, _, _):
            if what == ObjectWhat.flourescent || what == ObjectWhat.trackLight {
                var r = SrcRects.object[what] ?? .zero
                r = QDRect(x: 0, y: 0, width: Int(length), height: r.height)
                return r.offsetBy(dh: Int(topLeft.h), dv: Int(topLeft.v))
            }
            return srcSized(topLeft)
        case let .appliance(topLeft, height, _, _, _, _):
            if what == ObjectWhat.customPict {
                if let pictRect = customPictSize(Int(height)) {
                    var r = QDRect(x: 0, y: 0, width: pictRect.width, height: pictRect.height)
                    r.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    return r
                }
                return srcSized(topLeft)
            }
            return srcSized(topLeft)
        case let .enemy(topLeft, _, _, _, _, _):
            return srcSized(topLeft)
        case let .clutter(bounds, _):
            return bounds
        }
    }

    // MARK: - Object state (Objects.c)

    /// IsThisValid: bonus objects with state==0 have been collected.
    func isValid(room: Int, index: Int) -> Bool {
        guard room >= 0, room < house.rooms.count,
              index >= 0, index < house.rooms[room].objects.count,
              let obj = house.rooms[room].objects[index] else { return false }
        switch obj.what {
        case ObjectWhat.redClock, ObjectWhat.blueClock, ObjectWhat.yellowClock,
             ObjectWhat.cuckoo, ObjectWhat.paper, ObjectWhat.battery, ObjectWhat.bands,
             ObjectWhat.foil, ObjectWhat.invisBonus, ObjectWhat.star, ObjectWhat.sparkle,
             ObjectWhat.helium:
            if case let .bonus(_, _, _, state, _) = obj.data {
                return state != 0
            }
            return true
        default:
            return true
        }
    }

    /// GetRoomLinked (Objects.c:126-171).
    func roomLinked(_ obj: HouseObject) -> Int {
        switch obj.what {
        case ObjectWhat.mailboxLf, ObjectWhat.mailboxRt,
             ObjectWhat.floorTrans, ObjectWhat.ceilingTrans,
             ObjectWhat.invisTrans, ObjectWhat.deluxeTrans:
            if case let .transport(_, _, where_, _, _) = obj.data, where_ != -1 {
                let (floor, suite) = extractFloorSuite(Int(where_))
                return roomNumber(floor: floor, suite: suite)
            }
            return -1
        case ObjectWhat.lightSwitch, ObjectWhat.machineSwitch,
             ObjectWhat.thermostat, ObjectWhat.powerSwitch,
             ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch,
             ObjectWhat.trigger, ObjectWhat.lgTrigger:
            if case let .switchObj(_, _, where_, _, _) = obj.data, where_ != -1 {
                let (floor, suite) = extractFloorSuite(Int(where_))
                return roomNumber(floor: floor, suite: suite)
            }
            return -1
        default:
            return -1
        }
    }

    /// GetObjectLinked (Objects.c:175-215).
    func objectLinked(_ obj: HouseObject) -> Int {
        switch obj.what {
        case ObjectWhat.mailboxLf, ObjectWhat.mailboxRt,
             ObjectWhat.floorTrans, ObjectWhat.ceilingTrans,
             ObjectWhat.invisTrans, ObjectWhat.deluxeTrans:
            if case let .transport(_, _, _, who, _) = obj.data, who != 255 {
                return Int(who)
            }
            return -1
        case ObjectWhat.lightSwitch, ObjectWhat.machineSwitch,
             ObjectWhat.thermostat, ObjectWhat.powerSwitch,
             ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch,
             ObjectWhat.trigger, ObjectWhat.lgTrigger:
            if case let .switchObj(_, _, _, who, _) = obj.data, who != 255 {
                return Int(who)
            }
            return -1
        default:
            return -1
        }
    }

    /// SetObjectsToDefaults (Play.c): reset all object states from initial.
    func setObjectsToDefaults(isPlayMusicGame: Bool) {
        for r in house.rooms.indices {
            house.rooms[r].visited = 0
            for i in house.rooms[r].objects.indices {
                guard var obj = house.rooms[r].objects[i] else { continue }
                switch obj.data {
                case let .blower(topLeft, distance, initial, _, vector, tall):
                    obj.data = .blower(
                        topLeft: topLeft, distance: distance, initial: initial,
                        state: initial, vector: vector, tall: tall)
                case let .bonus(topLeft, length, points, _, initial):
                    obj.data = .bonus(
                        topLeft: topLeft, length: length, points: points,
                        state: initial, initial: initial)
                case let .transport(topLeft, tall, where_, who, wide) where obj.what == ObjectWhat.deluxeTrans:
                    let initState = (Int(wide) & 0xF0) >> 4
                    let newWide = UInt8((Int(wide) & 0xF0) + initState)
                    obj.data = .transport(topLeft: topLeft, tall: tall, where_: where_, who: who, wide: newWide)
                case let .light(topLeft, length, byte0, byte1, initial, _):
                    obj.data = .light(
                        topLeft: topLeft, length: length, byte0: byte0, byte1: byte1,
                        initial: initial, state: initial)
                case let .appliance(topLeft, height, byte0, delay, initial, _):
                    var state = initial
                    if obj.what == ObjectWhat.stereo {
                        if isPlayMusicGame {
                            state = 1
                        } else {
                            state = 0
                        }
                    }
                    obj.data = .appliance(
                        topLeft: topLeft, height: height, byte0: byte0, delay: delay,
                        initial: initial, state: state)
                case let .enemy(topLeft, length, delay, byte0, initial, _):
                    obj.data = .enemy(
                        topLeft: topLeft, length: length, delay: delay, byte0: byte0,
                        initial: initial, state: initial)
                default:
                    break
                }
                house.rooms[r].objects[i] = obj
            }
        }
    }

    /// CountStarsInHouse.
    func countStars() -> Int {
        var count = 0
        for room in house.rooms {
            guard room.suite != Int16(GC.roomIsEmpty) else { continue }
            for objOpt in room.objects {
                if let obj = objOpt, obj.what == ObjectWhat.star {
                    count += 1
                }
            }
        }
        return count
    }

    /// WhatAreWeLinkedTo (Transit.c).
    func whatAreWeLinkedTo(room: Int, object: Int) -> Int {
        guard room >= 0, room < house.rooms.count,
              object >= 0, object < GC.maxRoomObs,
              let obj = house.rooms[room].objects[object] else {
            return GC.linkedToOther
        }
        switch obj.what {
        case ObjectWhat.mailboxLf: return GC.linkedToLeftMailbox
        case ObjectWhat.mailboxRt: return GC.linkedToRightMailbox
        case ObjectWhat.ceilingTrans: return GC.linkedToCeilingDuct
        case ObjectWhat.ceilingBlower where isGlider4Era:
            // Glider 4 duct trips drop the glider out of the destination
            // (blowing) duct rather than beaming it in.
            return GC.linkedToCeilingDuct
        default: return GC.linkedToOther
        }
    }
}
