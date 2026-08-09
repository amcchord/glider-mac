import Foundation

enum HouseExplorerConnectionKind: String, CaseIterable {
    case stairs
    case duct
    case airControl
    case passage

    var title: String {
        switch self {
        case .stairs: return "Stairs"
        case .duct: return "Ducts / vents"
        case .airControl: return "Vent controls"
        case .passage: return "Other passages"
        }
    }
}

struct HouseExplorerRoom: Identifiable {
    let id: Int
    let name: String
    let floor: Int
    let suite: Int
    let isFirstRoom: Bool
    let isStructure: Bool
    let leftOpen: Bool
    let rightOpen: Bool
    let topOpen: Bool
    let bottomOpen: Bool
}

struct HouseExplorerConnection: Identifiable {
    let id: String
    let sourceRoom: Int
    let destinationRoom: Int
    let kind: HouseExplorerConnectionKind
    var bidirectional: Bool
}

/// A platform-neutral, read-only projection of a house for the overview map.
/// It intentionally derives links from HouseRuntime so legacy floor/suite
/// packing and imported Glider 4 transports use the same rules as gameplay.
struct HouseExplorerMap {
    let name: String
    let isGlider4: Bool
    let rooms: [HouseExplorerRoom]
    let connections: [HouseExplorerConnection]

    var firstRoomNumber: Int? {
        rooms.first(where: { $0.isFirstRoom })?.id
    }

    init(name: String, runtime: HouseRuntime, isGlider4: Bool) {
        self.name = name
        self.isGlider4 = isGlider4

        let firstRoom = runtime.firstRoomNumber()
        var mappedRooms: [HouseExplorerRoom] = []
        for (index, room) in runtime.house.rooms.enumerated() {
            if Int(room.suite) == GC.roomIsEmpty {
                continue
            }
            let openings = runtime.openings(for: room)
            var roomName = room.name.string
            if roomName.isEmpty {
                roomName = "Room \(index + 1)"
            }
            mappedRooms.append(HouseExplorerRoom(
                id: index,
                name: roomName,
                floor: Int(room.floor),
                suite: Int(room.suite),
                isFirstRoom: index == firstRoom,
                isStructure: runtime.isRoomAStructure(index),
                leftOpen: openings.leftOpen,
                rightOpen: openings.rightOpen,
                topOpen: openings.topOpen,
                bottomOpen: openings.bottomOpen))
        }
        rooms = mappedRooms

        let includedRooms = Set(mappedRooms.map(\.id))
        var collected: [HouseExplorerConnection] = []
        var connectionIndex: [String: Int] = [:]

        for sourceRoom in mappedRooms {
            let room = runtime.house.rooms[sourceRoom.id]
            for objectIndex in room.objects.indices {
                guard let object = room.objects[objectIndex] else {
                    continue
                }
                guard let kind = Self.connectionKind(
                    object: object, index: objectIndex, room: room, runtime: runtime) else {
                    continue
                }

                let destinationRoom = runtime.roomLinked(object)
                if !includedRooms.contains(destinationRoom) {
                    continue
                }
                if case let .transport(_, _, _, who, _) = object.data,
                   who == Glider4Importer.exitHouseWho {
                    continue
                }

                let lowRoom = min(sourceRoom.id, destinationRoom)
                let highRoom = max(sourceRoom.id, destinationRoom)
                let key = "\(kind.rawValue)-\(lowRoom)-\(highRoom)"
                if let existingIndex = connectionIndex[key] {
                    let existing = collected[existingIndex]
                    if existing.sourceRoom == destinationRoom,
                       existing.destinationRoom == sourceRoom.id {
                        collected[existingIndex].bidirectional = true
                    }
                    continue
                }

                let id = "\(key)-\(sourceRoom.id)-\(objectIndex)"
                connectionIndex[key] = collected.count
                collected.append(HouseExplorerConnection(
                    id: id,
                    sourceRoom: sourceRoom.id,
                    destinationRoom: destinationRoom,
                    kind: kind,
                    bidirectional: false))
            }
        }
        connections = collected
    }

    private static func connectionKind(
        object: HouseObject, index: Int, room: Room, runtime: HouseRuntime
    ) -> HouseExplorerConnectionKind? {
        switch object.what {
        case ObjectWhat.upStairs, ObjectWhat.downStairs:
            return .stairs
        case ObjectWhat.floorTrans, ObjectWhat.ceilingTrans:
            return .duct
        case ObjectWhat.invisTrans:
            // Glider 4 staircase art is followed by its invisible trigger.
            // Preserve that meaning in the explorer after import.
            if index > 0,
               let previous = room.objects[index - 1],
               previous.what == ObjectWhat.customPict,
               case let .appliance(_, pictID, _, _, _, _) = previous.data,
               pictID == 3102 || pictID == 3103 {
                return .stairs
            }
            return .passage
        case ObjectWhat.mailboxLf, ObjectWhat.mailboxRt, ObjectWhat.deluxeTrans:
            return .passage
        default:
            break
        }

        guard object.category == .switchObj else {
            return nil
        }
        let destinationRoom = runtime.roomLinked(object)
        let destinationObject = runtime.objectLinked(object)
        guard destinationRoom >= 0,
              destinationRoom < runtime.house.rooms.count,
              destinationObject >= 0,
              destinationObject < runtime.house.rooms[destinationRoom].objects.count,
              let target = runtime.house.rooms[destinationRoom].objects[destinationObject],
              target.category == .blower else {
            return nil
        }
        return .airControl
    }
}

struct HouseExplorerDocument: Identifiable {
    let id = UUID()
    let bundle: HouseBundle
    let map: HouseExplorerMap
    let initiallySelectedRoom: Int?

    init(bundle: HouseBundle, runtime: HouseRuntime, isGlider4: Bool, currentRoom: Int? = nil) {
        self.bundle = bundle
        map = HouseExplorerMap(name: bundle.name, runtime: runtime, isGlider4: isGlider4)
        initiallySelectedRoom = currentRoom
    }

    static func load(bundle originalBundle: HouseBundle) -> HouseExplorerDocument? {
        let bundle = originalBundle.resolvingGlider4()
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        let runtime = HouseRuntime(
            house: house,
            boundsResource: bundle.loadBoundsResource())
        let music = bundle.url.appendingPathComponent("g4music.wav")
        let isGlider4 = FileManager.default.fileExists(atPath: music.path)
        if isGlider4 {
            applyGlider4Overrides(runtime)
        }
        return HouseExplorerDocument(
            bundle: bundle, runtime: runtime, isGlider4: isGlider4)
    }
}
