import Combine
import CoreGraphics
import Foundation

enum HouseMapZoom {
    /// Screen coordinates relative to the viewport center. Preserve the
    /// same logical point under a pinch (or the center for zoom buttons).
    static func pan(_ pan: CGSize, from old: CGFloat, to new: CGFloat, around anchor: CGPoint) -> CGSize {
        guard old > 0 else { return pan }
        let ratio = new / old
        return CGSize(width: anchor.x + (pan.width - anchor.x) * ratio,
                      height: anchor.y + (pan.height - anchor.y) * ratio)
    }
}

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
    let sourceTrigger: CGPoint
    let destinationTrigger: CGPoint?
    var bidirectional: Bool
}

struct HouseExplorerDestination: Identifiable, Hashable {
    let id: String
    let roomID: Int
    let roomName: String
    let kind: HouseExplorerConnectionKind
    let isOutgoing: Bool
    let isBidirectional: Bool
}

/// A platform-neutral, read-only projection of a house for the overview map.
/// It intentionally derives links from HouseRuntime so legacy floor/suite
/// packing and imported Glider 4 transports use the same rules as gameplay.
struct HouseExplorerMap {
    let name: String
    let isGlider4: Bool
    let rooms: [HouseExplorerRoom]
    let connections: [HouseExplorerConnection]
    let roomByID: [Int: HouseExplorerRoom]
    let floorLeaders: [HouseExplorerRoom]
    let extents: (minFloor: Int, maxFloor: Int, minSuite: Int, maxSuite: Int)
    let linkCounts: [Int: [HouseExplorerConnectionKind: Int]]

    var firstRoomNumber: Int? {
        rooms.first(where: { $0.isFirstRoom })?.id
    }

    init(
        name: String,
        runtime: HouseRuntime,
        isGlider4: Bool,
        customPictSize: (Int) -> QDRect? = { _ in nil }
    ) {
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

                let destinationRoom: Int
                let destinationObject: Int
                if object.what == ObjectWhat.upStairs {
                    destinationRoom = runtime.neighborRoomNumber(
                        of: sourceRoom.id, which: GC.northRoom)
                    if includedRooms.contains(destinationRoom) {
                        destinationObject = runtime.house.rooms[destinationRoom].objects.firstIndex(where: {
                            $0?.what == ObjectWhat.downStairs
                        }) ?? -1
                    } else {
                        destinationObject = -1
                    }
                } else if object.what == ObjectWhat.downStairs {
                    destinationRoom = runtime.neighborRoomNumber(
                        of: sourceRoom.id, which: GC.southRoom)
                    if includedRooms.contains(destinationRoom) {
                        destinationObject = runtime.house.rooms[destinationRoom].objects.firstIndex(where: {
                            $0?.what == ObjectWhat.upStairs
                        }) ?? -1
                    } else {
                        destinationObject = -1
                    }
                } else {
                    destinationRoom = runtime.roomLinked(object)
                    destinationObject = runtime.objectLinked(object)
                }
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

                let sourceEndpoint = "\(sourceRoom.id)-\(objectIndex)"
                let destinationEndpoint = "\(destinationRoom)-\(destinationObject)"
                var firstEndpoint = sourceEndpoint
                var secondEndpoint = destinationEndpoint
                if firstEndpoint > secondEndpoint {
                    swap(&firstEndpoint, &secondEndpoint)
                }
                let key = "\(kind.rawValue)-\(firstEndpoint)-\(secondEndpoint)"
                if let existingIndex = connectionIndex[key] {
                    let existing = collected[existingIndex]
                    if existing.sourceRoom == destinationRoom,
                       existing.destinationRoom == sourceRoom.id {
                        collected[existingIndex].bidirectional = true
                    }
                    continue
                }

                let id = "\(key)-\(sourceRoom.id)-\(objectIndex)"
                let sourceTrigger = Self.triggerPoint(
                    objectIndex: objectIndex,
                    room: room,
                    kind: kind,
                    runtime: runtime,
                    customPictSize: customPictSize)
                var destinationTrigger: CGPoint?
                if destinationObject >= 0,
                   destinationObject < runtime.house.rooms[destinationRoom].objects.count,
                   runtime.house.rooms[destinationRoom].objects[destinationObject] != nil {
                    destinationTrigger = Self.triggerPoint(
                        objectIndex: destinationObject,
                        room: runtime.house.rooms[destinationRoom],
                        kind: kind,
                        runtime: runtime,
                        customPictSize: customPictSize)
                }
                connectionIndex[key] = collected.count
                collected.append(HouseExplorerConnection(
                    id: id,
                    sourceRoom: sourceRoom.id,
                    destinationRoom: destinationRoom,
                    kind: kind,
                    sourceTrigger: sourceTrigger,
                    destinationTrigger: destinationTrigger,
                    bidirectional: false))
            }
        }
        if isGlider4 {
            mappedRooms = Self.layOutGlider4Rooms(
                mappedRooms, edges: layoutEdges, firstRoom: firstRoom)
        }
        rooms = mappedRooms
        connections = collected
        roomByID = Dictionary(uniqueKeysWithValues: mappedRooms.map { ($0.id, $0) })
        floorLeaders = Dictionary(grouping: mappedRooms, by: \.floor).values.compactMap {
            $0.min(by: { $0.suite < $1.suite })
        }
        extents = (mappedRooms.map(\.floor).min() ?? 0, mappedRooms.map(\.floor).max() ?? 0,
                   mappedRooms.map(\.suite).min() ?? 0, mappedRooms.map(\.suite).max() ?? 0)
        var counts: [Int: [HouseExplorerConnectionKind: Int]] = [:]
        for connection in collected {
            counts[connection.sourceRoom, default: [:]][connection.kind, default: 0] += 1
            if connection.sourceRoom != connection.destinationRoom {
                counts[connection.destinationRoom, default: [:]][connection.kind, default: 0] += 1
            }
        }
        linkCounts = counts
    }

    func rooms(matching text: String) -> [HouseExplorerRoom] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return rooms }
        let number = Int(query.trimmingCharacters(in: CharacterSet(charactersIn: "#")))
        return rooms.filter { $0.id + 1 == number || $0.name.localizedCaseInsensitiveContains(query) }
    }

    /// Returns deduplicated connected rooms for inspector navigation and VoiceOver.
    func connectedDestinations(for roomID: Int) -> [HouseExplorerDestination] {
        var result: [HouseExplorerDestination] = []
        var seen = Set<String>()
        for connection in connections {
            let targetID: Int
            let isOutgoing: Bool
            if connection.sourceRoom == roomID && connection.destinationRoom != roomID {
                targetID = connection.destinationRoom
                isOutgoing = true
            } else if connection.destinationRoom == roomID && connection.sourceRoom != roomID {
                targetID = connection.sourceRoom
                isOutgoing = false
            } else {
                continue
            }
            guard let target = roomByID[targetID] else { continue }
            let dedupKey = "\(connection.kind.rawValue)-\(targetID)-\(isOutgoing)-\(connection.bidirectional)"
            if seen.insert(dedupKey).inserted {
                result.append(HouseExplorerDestination(
                    id: dedupKey,
                    roomID: targetID,
                    roomName: target.name,
                    kind: connection.kind,
                    isOutgoing: isOutgoing,
                    isBidirectional: connection.bidirectional))
            }
        }
        return result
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
    /// one floor up or down. Tracks occupied cells and shifts each component
    /// by its own leftmost suite so rooms never stack on top of each other.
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
        var globalOccupied = Set<Glider4Position>()
        var rightmostSuite = -2
        var seeds = input.map(\.id)
        if let firstIndex = seeds.firstIndex(of: firstRoom) {
            seeds.remove(at: firstIndex)
            seeds.insert(firstRoom, at: 0)
        }

        for seed in seeds where positions[seed] == nil {
            var localPositions: [Int: Glider4Position] = [seed: Glider4Position(floor: 0, suite: 0)]
            var localOccupied: Set<Glider4Position> = [Glider4Position(floor: 0, suite: 0)]
            var queue = [seed]
            var cursor = 0

            while cursor < queue.count {
                let roomID = queue[cursor]
                cursor += 1
                guard let position = localPositions[roomID] else {
                    continue
                }
                for neighbor in neighbors[roomID] ?? [] where roomIDs.contains(neighbor.room) {
                    if localPositions[neighbor.room] != nil || positions[neighbor.room] != nil {
                        continue
                    }
                    let desired = Glider4Position(
                        floor: position.floor + neighbor.floor,
                        suite: position.suite + neighbor.suite)
                    let chosen = nearestUnoccupied(around: desired, occupied: localOccupied)
                    localPositions[neighbor.room] = chosen
                    localOccupied.insert(chosen)
                    queue.append(neighbor.room)
                }
            }

            let componentMinSuite = localPositions.values.map(\.suite).min() ?? 0
            let targetLeft: Int
            if globalOccupied.isEmpty {
                targetLeft = 0
            } else {
                targetLeft = rightmostSuite + 2
            }
            let shift = targetLeft - componentMinSuite
            var componentRight = targetLeft

            for roomID in queue {
                guard let local = localPositions[roomID] else { continue }
                let desired = Glider4Position(floor: local.floor, suite: local.suite + shift)
                let placed = nearestUnoccupied(around: desired, occupied: globalOccupied)
                positions[roomID] = placed
                globalOccupied.insert(placed)
                componentRight = max(componentRight, placed.suite)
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

    private static func nearestUnoccupied(
        around target: Glider4Position,
        occupied: Set<Glider4Position>
    ) -> Glider4Position {
        if !occupied.contains(target) {
            return target
        }
        var radius = 1
        while true {
            for dFloor in [0, 1, -1] {
                for dSuite in [radius, -radius] {
                    let candidate = Glider4Position(
                        floor: target.floor + dFloor,
                        suite: target.suite + dSuite)
                    if !occupied.contains(candidate) {
                        return candidate
                    }
                }
            }
            for dFloor in [radius, -radius] {
                for dSuite in (-radius)...radius {
                    let candidate = Glider4Position(
                        floor: target.floor + dFloor,
                        suite: target.suite + dSuite)
                    if !occupied.contains(candidate) {
                        return candidate
                    }
                }
            }
            for dSuite in [radius, -radius] {
                for dFloor in (-radius)...radius {
                    let candidate = Glider4Position(
                        floor: target.floor + dFloor,
                        suite: target.suite + dSuite)
                    if !occupied.contains(candidate) {
                        return candidate
                    }
                }
            }
            radius += 1
        }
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

    /// The overview uses the same authored object geometry as rendering so
    /// link lines can identify the exact control or passage inside a room.
    /// Imported Glider 4 stairs use an invisible transport immediately after
    /// their visible custom PICT, so point at that artwork instead.
    private static func triggerPoint(
        objectIndex: Int,
        room: Room,
        kind: HouseExplorerConnectionKind,
        runtime: HouseRuntime,
        customPictSize: (Int) -> QDRect?
    ) -> CGPoint {
        var anchorIndex = objectIndex
        if kind == .stairs,
           objectIndex > 0,
           let object = room.objects[objectIndex],
           object.what == ObjectWhat.invisTrans,
           let previous = room.objects[objectIndex - 1],
           previous.what == ObjectWhat.customPict,
           case let .appliance(_, pictID, _, _, _, _) = previous.data,
           pictID == 3102 || pictID == 3103 {
            anchorIndex = objectIndex - 1
        }
        guard let anchor = room.objects[anchorIndex] else {
            return CGPoint(x: CGFloat(GC.roomWide) / 2, y: CGFloat(GC.tileHigh) / 2)
        }
        let rect = runtime.objectRect(anchor, customPictSize: customPictSize)
        var x = CGFloat(Int(rect.left) + rect.width / 2)
        var y = CGFloat(Int(rect.top) + rect.height / 2)
        if rect.width <= 0 || rect.height <= 0 {
            let topLeft = objectTopLeft(anchor)
            x = CGFloat(topLeft.h)
            y = CGFloat(topLeft.v)
        }
        x = min(CGFloat(GC.roomWide), max(0, x))
        y = min(CGFloat(GC.tileHigh), max(0, y))
        return CGPoint(x: x, y: y)
    }

    private static func objectTopLeft(_ object: HouseObject) -> QDPoint {
        switch object.data {
        case let .blower(topLeft, _, _, _, _, _),
             let .bonus(topLeft, _, _, _, _),
             let .transport(topLeft, _, _, _, _),
             let .switchObj(topLeft, _, _, _, _),
             let .light(topLeft, _, _, _, _, _),
             let .appliance(topLeft, _, _, _, _, _),
             let .enemy(topLeft, _, _, _, _, _):
            return topLeft
        case let .furniture(bounds, _), let .clutter(bounds, _):
            return QDPoint(v: bounds.top, h: bounds.left)
        }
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

/// Computes the house topology immediately and renders room thumbnails
/// progressively on a background serial queue so opening huge houses
/// (like Teddy World's 531 rooms) never stalls the main thread.
final class HouseExplorerDocument: ObservableObject, Identifiable {
    private struct RenderSnapshot {
        let house: House
        let boundsResource: [Int: [Int]]
        let glider4Rooms: [Glider4Importer.RoomMetadata]
        let objectRectOverrides: [Int16: QDRect]
        let outletFrames: [QDRect]?
        let resolveSprite: (Int) -> URL?
        let isGlider4: Bool
    }

    let id = UUID()
    let bundle: HouseBundle
    let map: HouseExplorerMap
    let initiallySelectedRoom: Int?
    @Published private(set) var thumbnails: [Int: CGImage] = [:]
    @Published private(set) var isRenderingThumbnails = false

    private let renderSnapshot: RenderSnapshot
    private let renderQueue = DispatchQueue(
        label: "com.mcchord.glider.house-explorer.thumbnails",
        qos: .userInitiated)
    private let stateLock = NSLock()
    private var pendingRoomIDs: [Int] = []
    private var renderedRoomIDs = Set<Int>()
    private var hasStartedRendering = false
    private var isCancelled = false

    init(
        bundle: HouseBundle,
        runtime: HouseRuntime,
        sprites: SpriteStore,
        isGlider4: Bool,
        currentRoom: Int? = nil
    ) {
        self.bundle = bundle
        self.initiallySelectedRoom = currentRoom
        self.map = HouseExplorerMap(
            name: bundle.name,
            runtime: runtime,
            isGlider4: isGlider4,
            customPictSize: { id in
                guard let image = sprites.image(id) else {
                    return nil
                }
                return QDRect(x: 0, y: 0, width: image.width, height: image.height)
            })
        self.renderSnapshot = RenderSnapshot(
            house: runtime.house,
            boundsResource: runtime.boundsResource,
            glider4Rooms: runtime.glider4Rooms,
            objectRectOverrides: runtime.objectRectOverrides,
            outletFrames: runtime.outletFrames,
            resolveSprite: sprites.resolve,
            isGlider4: isGlider4)
    }

    deinit {
        cancelThumbnailRendering()
    }

    static func load(bundle originalBundle: HouseBundle) -> HouseExplorerDocument? {
        let bundle = originalBundle.resolvingGlider4()
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        guard let sprites = makeSpriteStore(bundle: bundle) else {
            return nil
        }
        let runtime = HouseRuntime(
            house: house,
            boundsResource: bundle.loadBoundsResource(),
            pictExists: { id in sprites.pictExists(id) })
        let music = bundle.url.appendingPathComponent("g4music.wav")
        let isGlider4 = FileManager.default.fileExists(atPath: music.path)
        if isGlider4 {
            applyGlider4Overrides(runtime, bundle: bundle)
        }
        return HouseExplorerDocument(
            bundle: bundle, runtime: runtime, sprites: sprites, isGlider4: isGlider4)
    }

    /// Starts progressive off-main-thread rendering, prioritizing the visible
    /// neighborhood first so cards fill in immediately without blocking UI.
    func startThumbnailRendering(prioritizing prioritizedIDs: [Int] = [], onComplete: (() -> Void)? = nil) {
        stateLock.lock()
        if hasStartedRendering {
            stateLock.unlock()
            if !prioritizedIDs.isEmpty {
                prioritizeRooms(prioritizedIDs)
            }
            return
        }
        hasStartedRendering = true
        isCancelled = false
        let ordered = initialRenderOrder(prioritizing: prioritizedIDs)
        pendingRoomIDs = ordered.filter { !renderedRoomIDs.contains($0) }
        let empty = pendingRoomIDs.isEmpty
        stateLock.unlock()

        if empty {
            DispatchQueue.main.async { [weak self] in
                self?.isRenderingThumbnails = false
                onComplete?()
            }
            return
        }

        DispatchQueue.main.async { [weak self] in
            self?.isRenderingThumbnails = true
        }

        let snapshot = renderSnapshot
        renderQueue.async { [weak self] in
            guard let self else { return }
            let renderer = HouseExplorerThumbnailRenderer(snapshot: snapshot)
            var isFirstBatch = true

            while true {
                self.stateLock.lock()
                if self.isCancelled || self.pendingRoomIDs.isEmpty {
                    let finished = !self.isCancelled && self.pendingRoomIDs.isEmpty
                    self.stateLock.unlock()
                    DispatchQueue.main.async { [weak self] in
                        self?.isRenderingThumbnails = false
                        if finished {
                            onComplete?()
                        }
                    }
                    return
                }
                let batchSize: Int
                if isFirstBatch {
                    batchSize = 6
                } else {
                    batchSize = 14
                }
                isFirstBatch = false
                let count = min(batchSize, self.pendingRoomIDs.count)
                let batchIDs = Array(self.pendingRoomIDs.prefix(count))
                self.pendingRoomIDs.removeFirst(count)
                self.stateLock.unlock()

                var renderedBatch: [Int: CGImage] = [:]
                for roomID in batchIDs {
                    self.stateLock.lock()
                    let cancelled = self.isCancelled
                    let alreadyRendered = self.renderedRoomIDs.contains(roomID)
                    self.stateLock.unlock()
                    if cancelled {
                        return
                    }
                    if alreadyRendered {
                        continue
                    }
                    if let image = renderer.render(roomID: roomID) {
                        renderedBatch[roomID] = image
                        self.stateLock.lock()
                        self.renderedRoomIDs.insert(roomID)
                        self.stateLock.unlock()
                    }
                }

                if !renderedBatch.isEmpty {
                    let batch = renderedBatch
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        for (roomID, image) in batch {
                            self.thumbnails[roomID] = image
                        }
                    }
                }
            }
        }
    }

    /// Moves rooms currently intersecting the viewport to the front of the
    /// background thumbnail queue.
    func prioritizeRooms(_ roomIDs: [Int]) {
        guard !roomIDs.isEmpty else { return }
        stateLock.lock()
        defer { stateLock.unlock() }
        guard !pendingRoomIDs.isEmpty else { return }
        var front: [Int] = []
        var frontSet = Set<Int>()
        for id in roomIDs {
            if !renderedRoomIDs.contains(id) && frontSet.insert(id).inserted {
                front.append(id)
            }
        }
        guard !front.isEmpty else { return }
        let remaining = pendingRoomIDs.filter { !frontSet.contains($0) }
        let validFront = front.filter { map.roomByID[$0] != nil }
        pendingRoomIDs = validFront + remaining
    }

    func cancelThumbnailRendering() {
        stateLock.lock()
        isCancelled = true
        pendingRoomIDs.removeAll()
        stateLock.unlock()
    }

    /// Renders all thumbnails synchronously (primarily for deterministic unit tests).
    func renderAllThumbnailsSynchronously() {
        cancelThumbnailRendering()
        let renderer = HouseExplorerThumbnailRenderer(snapshot: renderSnapshot)
        var result: [Int: CGImage] = [:]
        for room in map.rooms {
            if let image = renderer.render(roomID: room.id) {
                result[room.id] = image
            }
        }
        stateLock.lock()
        renderedRoomIDs = Set(result.keys)
        hasStartedRendering = true
        stateLock.unlock()
        thumbnails = result
        isRenderingThumbnails = false
    }

    private func initialRenderOrder(prioritizing prioritizedIDs: [Int]) -> [Int] {
        var result: [Int] = []
        var seen = Set<Int>()
        for id in prioritizedIDs {
            if map.roomByID[id] != nil && seen.insert(id).inserted {
                result.append(id)
            }
        }
        let anchorID = initiallySelectedRoom ?? map.firstRoomNumber ?? map.rooms.first?.id
        if let anchorID, let anchorRoom = map.roomByID[anchorID] {
            let sortedByDistance = map.rooms.sorted { lhs, rhs in
                let dl = abs(lhs.suite - anchorRoom.suite) + abs(lhs.floor - anchorRoom.floor)
                let dr = abs(rhs.suite - anchorRoom.suite) + abs(rhs.floor - anchorRoom.floor)
                if dl != dr { return dl < dr }
                return lhs.id < rhs.id
            }
            for room in sortedByDistance where seen.insert(room.id).inserted {
                result.append(room.id)
            }
        } else {
            for room in map.rooms where seen.insert(room.id).inserted {
                result.append(room.id)
            }
        }
        return result
    }

    private static func makeSpriteStore(bundle: HouseBundle) -> SpriteStore? {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let mainImages = resources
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

    /// Private per-worker renderer with its own `SpriteStore`, `HouseRuntime`,
    /// and `GamePlay` so background rendering never shares mutable state with
    /// an active gameplay session.
    private final class HouseExplorerThumbnailRenderer {
        static let width = 210
        static let height = 132

        private let play: GamePlay
        private let thumbnailMap: PixelMap
        private let roomSource = QDRect(
            x: 0, y: GC.scoreboardTall,
            width: GC.roomWide, height: GC.tileHigh)
        private let thumbnailDestination = QDRect(x: 0, y: 0, width: width, height: height)

        init(snapshot: RenderSnapshot) {
            let privateSprites = SpriteStore(resolve: snapshot.resolveSprite)
            let runtime = HouseRuntime(
                house: snapshot.house,
                boundsResource: snapshot.boundsResource,
                pictExists: { id in privateSprites.pictExists(id) })
            if snapshot.isGlider4 {
                applyGlider4Overrides(runtime)
                runtime.glider4Rooms = snapshot.glider4Rooms
            } else {
                runtime.objectRectOverrides = snapshot.objectRectOverrides
                runtime.outletFrames = snapshot.outletFrames
            }
            Self.illuminateRooms(runtime)

            let game = GamePlay(rt: runtime, sprites: privateSprites)
            game.isGlider4Era = snapshot.isGlider4
            game.skipScoreboardRender = true
            game.newGame(isMusicEnabled: false)
            game.theGlider.dontDraw = true
            self.play = game
            self.thumbnailMap = PixelMap(width: Self.width, height: Self.height)
        }

        func render(roomID: Int) -> CGImage? {
            play.forceThisRoom(roomID)
            play.readyLevel()
            play.renderFrame()
            guard let frame = play.currentFrameImage() else {
                return nil
            }
            thumbnailMap.copyBits(
                from: frame,
                srcRect: roomSource,
                destRect: thumbnailDestination)
            return thumbnailMap.makeImage()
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
}
