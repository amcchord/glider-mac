import CoreGraphics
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
    var floor: Int
    var suite: Int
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
        let includedRooms = Set(mappedRooms.map(\.id))
        var collected: [HouseExplorerConnection] = []
        var connectionIndex: [String: Int] = [:]
        var layoutEdges: [Glider4LayoutEdge] = []

        if isGlider4 {
            for room in mappedRooms {
                if room.rightOpen, includedRooms.contains(room.id + 1) {
                    layoutEdges.append(Glider4LayoutEdge(
                        sourceRoom: room.id, destinationRoom: room.id + 1,
                        floorDelta: 0, suiteDelta: 1))
                }
                if room.leftOpen, includedRooms.contains(room.id - 1) {
                    layoutEdges.append(Glider4LayoutEdge(
                        sourceRoom: room.id, destinationRoom: room.id - 1,
                        floorDelta: 0, suiteDelta: -1))
                }
            }
        }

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

                if isGlider4,
                   kind == .stairs,
                   let floorDelta = Self.glider4StairFloorDelta(
                       index: objectIndex, room: room) {
                    layoutEdges.append(Glider4LayoutEdge(
                        sourceRoom: sourceRoom.id,
                        destinationRoom: destinationRoom,
                        floorDelta: floorDelta,
                        suiteDelta: 0))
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
        if isGlider4 {
            mappedRooms = Self.layOutGlider4Rooms(
                mappedRooms, edges: layoutEdges, firstRoom: firstRoom)
        }
        rooms = mappedRooms
        connections = collected
    }

    private struct Glider4LayoutEdge {
        let sourceRoom: Int
        let destinationRoom: Int
        let floorDelta: Int
        let suiteDelta: Int
    }

    private struct Glider4Position: Hashable {
        let floor: Int
        let suite: Int
    }

    /// Glider 4 stores rooms in one numeric strip because the game only
    /// needs previous/next room lookup. The explorer reconstructs a useful
    /// floor plan from the relationships that carried spatial meaning in
    /// the original: open side walls stay adjacent and stairs move exactly
    /// one floor up or down.
    private static func layOutGlider4Rooms(
        _ input: [HouseExplorerRoom],
        edges: [Glider4LayoutEdge],
        firstRoom: Int
    ) -> [HouseExplorerRoom] {
        guard !input.isEmpty else {
            return input
        }

        var neighbors: [Int: [(room: Int, floor: Int, suite: Int)]] = [:]
        for edge in edges {
            neighbors[edge.sourceRoom, default: []].append((
                room: edge.destinationRoom,
                floor: edge.floorDelta,
                suite: edge.suiteDelta))
            neighbors[edge.destinationRoom, default: []].append((
                room: edge.sourceRoom,
                floor: -edge.floorDelta,
                suite: -edge.suiteDelta))
        }

        let roomIDs = Set(input.map(\.id))
        var positions: [Int: Glider4Position] = [:]
        var rightmostSuite = -2
        var seeds = input.map(\.id)
        if let firstIndex = seeds.firstIndex(of: firstRoom) {
            seeds.remove(at: firstIndex)
            seeds.insert(firstRoom, at: 0)
        }

        for seed in seeds where positions[seed] == nil {
            let seedSuite = rightmostSuite + 2
            positions[seed] = Glider4Position(floor: 0, suite: seedSuite)
            var queue = [seed]
            var cursor = 0
            var componentRight = seedSuite

            while cursor < queue.count {
                let roomID = queue[cursor]
                cursor += 1
                guard let position = positions[roomID] else {
                    continue
                }
                componentRight = max(componentRight, position.suite)
                for neighbor in neighbors[roomID] ?? [] where roomIDs.contains(neighbor.room) {
                    if positions[neighbor.room] != nil {
                        continue
                    }
                    positions[neighbor.room] = Glider4Position(
                        floor: position.floor + neighbor.floor,
                        suite: position.suite + neighbor.suite)
                    queue.append(neighbor.room)
                }
            }
            rightmostSuite = max(rightmostSuite, componentRight)
        }

        var rooms = input
        for index in rooms.indices {
            guard let position = positions[rooms[index].id] else {
                continue
            }
            rooms[index].floor = position.floor
            rooms[index].suite = position.suite
        }
        return rooms
    }

    private static func glider4StairFloorDelta(index: Int, room: Room) -> Int? {
        guard index > 0,
              let previous = room.objects[index - 1],
              previous.what == ObjectWhat.customPict,
              case let .appliance(_, pictID, _, _, _, _) = previous.data else {
            return nil
        }
        if pictID == 3102 {
            return 1
        }
        if pictID == 3103 {
            return -1
        }
        return nil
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
    let thumbnails: [Int: CGImage]
    let initiallySelectedRoom: Int?

    init(
        bundle: HouseBundle,
        runtime: HouseRuntime,
        sprites: SpriteStore,
        isGlider4: Bool,
        currentRoom: Int? = nil
    ) {
        self.bundle = bundle
        map = HouseExplorerMap(name: bundle.name, runtime: runtime, isGlider4: isGlider4)
        thumbnails = HouseExplorerThumbnailRenderer.render(
            rooms: map.rooms, runtime: runtime, sprites: sprites, isGlider4: isGlider4)
        initiallySelectedRoom = currentRoom
    }

    static func load(bundle originalBundle: HouseBundle) -> HouseExplorerDocument? {
        let bundle = originalBundle.resolvingGlider4()
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        let sprites = makeSpriteStore(bundle: bundle)
        let runtime = HouseRuntime(
            house: house,
            boundsResource: bundle.loadBoundsResource(),
            pictExists: { id in sprites.pictExists(id) })
        let music = bundle.url.appendingPathComponent("g4music.wav")
        let isGlider4 = FileManager.default.fileExists(atPath: music.path)
        if isGlider4 {
            applyGlider4Overrides(runtime)
        }
        return HouseExplorerDocument(
            bundle: bundle, runtime: runtime, sprites: sprites, isGlider4: isGlider4)
    }

    private static func makeSpriteStore(bundle: HouseBundle) -> SpriteStore {
        let mainImages = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
        let houseImages = bundle.imagesURL
        return SpriteStore(resolve: { id in
            if let houseImages {
                let customURL = houseImages.appendingPathComponent("\(id).png")
                if FileManager.default.fileExists(atPath: customURL.path) {
                    return customURL
                }
            }
            let mainURL = mainImages.appendingPathComponent("\(id).png")
            if FileManager.default.fileExists(atPath: mainURL.path) {
                return mainURL
            }
            return nil
        })
    }
}

private enum HouseExplorerThumbnailRenderer {
    static let width = 210
    static let height = 132

    static func render(
        rooms: [HouseExplorerRoom],
        runtime sourceRuntime: HouseRuntime,
        sprites: SpriteStore,
        isGlider4: Bool
    ) -> [Int: CGImage] {
        let runtime = HouseRuntime(
            house: sourceRuntime.house,
            boundsResource: sourceRuntime.boundsResource,
            pictExists: { id in sprites.pictExists(id) })
        if isGlider4 {
            applyGlider4Overrides(runtime)
        } else {
            runtime.objectRectOverrides = sourceRuntime.objectRectOverrides
            runtime.outletFrames = sourceRuntime.outletFrames
        }
        illuminateRooms(runtime)

        let play = GamePlay(rt: runtime, sprites: sprites)
        play.isGlider4Era = isGlider4
        play.newGame()
        play.theGlider.dontDraw = true
        let thumbnailMap = PixelMap(width: width, height: height)
        let roomSource = QDRect(
            x: 0, y: GC.scoreboardTall,
            width: GC.roomWide, height: GC.tileHigh)
        let thumbnailDestination = QDRect(x: 0, y: 0, width: width, height: height)
        var result: [Int: CGImage] = [:]

        for room in rooms {
            play.forceThisRoom(room.id)
            play.readyLevel()
            play.renderFrame()
            guard let frame = play.currentFrameImage() else {
                continue
            }
            thumbnailMap.copyBits(
                from: frame,
                srcRect: roomSource,
                destRect: thumbnailDestination)
            if let thumbnail = thumbnailMap.makeImage() {
                result[room.id] = thumbnail
            }
        }
        return result
    }

    /// A floor plan should reveal room contents even when gameplay starts
    /// that room dark. This operates on a private runtime clone, so saved and
    /// in-progress light states remain untouched.
    private static func illuminateRooms(_ runtime: HouseRuntime) {
        for roomIndex in runtime.house.rooms.indices {
            var sawLitObject = false
            for objectIndex in runtime.house.rooms[roomIndex].objects.indices {
                guard var object = runtime.house.rooms[roomIndex].objects[objectIndex] else {
                    continue
                }
                if case let .light(topLeft, length, byte0, byte1, _, _) = object.data {
                    object.data = .light(
                        topLeft: topLeft, length: length, byte0: byte0, byte1: byte1,
                        initial: 1, state: 1)
                    runtime.house.rooms[roomIndex].objects[objectIndex] = object
                    sawLitObject = true
                }
            }
            if sawLitObject || runtime.numberOfLights(roomIndex) > 0 {
                continue
            }
            guard let emptySlot = runtime.house.rooms[roomIndex].objects.firstIndex(where: { $0 == nil }) else {
                continue
            }
            runtime.house.rooms[roomIndex].objects[emptySlot] = HouseObject(
                what: ObjectWhat.invisLight,
                data: .light(
                    topLeft: QDPoint(v: 0, h: 0), length: 0,
                    byte0: 0, byte1: 0, initial: 1, state: 1))
            runtime.house.rooms[roomIndex].objectsDidChange()
        }
    }
}
