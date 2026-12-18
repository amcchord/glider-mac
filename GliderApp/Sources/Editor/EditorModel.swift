import Foundation
#if !os(WASI)
import AppKit
import Combine
import CoreGraphics
import UniformTypeIdentifiers
#endif

/// Model for the house editor: an editable house, a current room, a selected
/// object, an undo/redo history, O(1) room lookup, and a live room preview
/// rendered by a single reused engine renderer.
final class EditorModel: ObservableObject {
    /// Classic Glider PRO valid grid limits (`GliderDefines.h`).
    static let minSuite = 0
    static let maxSuite = 127
    static let minFloor = -GC.numUndergroundFloors  // -8
    static let maxFloor = 55

    struct RoomGridCoord: Hashable {
        let floor: Int
        let suite: Int
    }

    struct IncomingLink: Identifiable, Equatable {
        let id: String
        let roomIndex: Int
        let roomName: String
        let slot: Int
        let objectName: String
    }

    /// Separate frame + object-geometry publisher so dragging an object updates
    /// the canvas and inspector smoothly without re-rendering `MapStrip`.
    final class PreviewStore: ObservableObject {
        @Published var image: CGImage?
        @Published var revision = 0
    }

    /// Separate topology publisher observed by `MapStrip` so it only updates
    /// when rooms are added, deleted, renamed, switched, or marked first room.
    final class MapStore: ObservableObject {
        @Published var floors: [Int] = [0]
        @Published var suites: [Int] = [0]
        @Published var currentRoomIndex: Int = 0
        @Published var firstRoomIndex: Int = 0
        @Published var revision: Int = 0
    }

    private struct EditorSnapshot {
        let revision: UUID
        let house: House
        let glider4Rooms: [Glider4Importer.RoomMetadata]
        let roomIndex: Int
        let selectedObject: Int?
    }

    private static let maxUndoDepth = 50
    private struct CopiedObject {
        let object: HouseObject
        let classic: Glider4Importer.G4Object?
    }
    private static var clipboardObject: CopiedObject?

    #if !os(WASI)
    let bundle: HouseBundle
    private var statusClearWorkItem: DispatchWorkItem?
    @Published private(set) var saveURL: URL?
    #endif
    let sprites: SpriteStore
    var rt: HouseRuntime
    let previewStore = PreviewStore()
    let mapStore = MapStore()

    @Published var roomIndex: Int = 0
    @Published var selectedObject: Int? = nil
    @Published var isDirty = false
    @Published var statusMessage = ""
    @Published var isStatusError = false
    @Published private(set) var mapRevision = 0
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var displayName: String
    @Published var showAirflow: Bool {
        didSet {
            refreshPreview()
        }
    }
    @Published var previewDarkLighting = false {
        didSet {
            refreshPreview()
        }
    }

    private(set) var roomLookup: [RoomGridCoord: Int] = [:]
    private(set) var mapFloors: [Int] = [0]
    private(set) var mapSuites: [Int] = [0]
    private(set) var availableCustomBackgrounds: [Int] = []

    var preview: CGImage? { previewStore.image }

    private var renderer: GamePlay
    private var undoStack: [EditorSnapshot] = []
    private var redoStack: [EditorSnapshot] = []
    // Identify the saved snapshot without comparing every room on each drag.
    private var revision = UUID()
    private var savedRevision: UUID?

    #if os(WASI)
    init(newHouse house: House, name: String, bounds: [Int: [Int]] = [:],
         metadata: [Glider4Importer.RoomMetadata] = []) {
        displayName = name
        showAirflow = false
        let store = SpriteStore()
        sprites = store
        rt = HouseRuntime(house: house, boundsResource: bounds, pictExists: store.pictExists)
        if !metadata.isEmpty {
            rt.isGlider4Era = true
            rt.glider4Rooms = metadata
            applyGlider4Art(rt)
        }
        renderer = GamePlay(rt: rt, sprites: store)
        roomIndex = rt.firstRoomNumber()
        rebuildRoomLookup()
        refreshAvailableCustomBackgrounds()
        refreshPreview()
    }
    #else
    init?(bundle: HouseBundle) {
        self.bundle = bundle
        self.displayName = bundle.name
        self.showAirflow = AppSettings.shared.showAirflow
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        let boundsRes = bundle.loadBoundsResource()
        let sprites = Self.makeSpriteStore(for: bundle)
        self.sprites = sprites
        let runtime = HouseRuntime(house: house, boundsResource: boundsRes) { id in
            sprites.pictExists(id)
        }
        if FileManager.default.fileExists(atPath: bundle.url.appendingPathComponent("g4music.wav").path) {
            applyGlider4Overrides(runtime, bundle: bundle)
        }
        self.rt = runtime
        self.renderer = GamePlay(rt: runtime, sprites: sprites)
        self.saveURL = Self.detectWritableSaveURL(for: bundle)
        savedRevision = revision

        roomIndex = runtime.firstRoomNumber()
        if roomIndex < 0 {
            roomIndex = 0
        }
        rebuildRoomLookup()
        refreshAvailableCustomBackgrounds()
        refreshPreview()
    }

    private init(newHouse house: House, name: String) {
        let placeholderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name).gliderhouse")
        let bundle = HouseBundle(name: name, url: placeholderURL)
        self.bundle = bundle
        self.displayName = name
        self.showAirflow = AppSettings.shared.showAirflow
        let sprites = Self.makeSpriteStore(for: bundle)
        self.sprites = sprites
        let runtime = HouseRuntime(house: house, boundsResource: [:]) { id in
            sprites.pictExists(id)
        }
        self.rt = runtime
        self.renderer = GamePlay(rt: runtime, sprites: sprites)
        self.saveURL = nil
        self.roomIndex = 0
        self.isDirty = true
        rebuildRoomLookup()
        refreshAvailableCustomBackgrounds()
        refreshPreview()
    }

    #endif

    /// Creates a blank editable house with one starter lit room ready to build on.
    static func newHouse(name: String = "Untitled House", openRight: Bool = false, vents: Bool = false) -> EditorModel {
        var house = House.empty(name: name)
        house.initial = QDPoint(v: 64, h: 64)
        house.firstRoom = 0
        var room = blankRoom(name: "Entryway", floor: 0, suite: 0, lit: true, vents: vents)
        if openRight { room.tiles[GC.numTiles - 1] = 1 }
        house.rooms = [room]
        return EditorModel(newHouse: house, name: name)
    }

    private static func blankRoom(name: String, floor: Int, suite: Int, lit: Bool, vents: Bool) -> Room {
        var room = Room(
            name: PascalString(name, capacity: 28),
            bounds: 0,
            leftStart: 32,
            rightStart: 32,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: initialTiles(for: GC.simpleRoom),
            floor: Int16(floor),
            suite: Int16(suite),
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: []
        )
        if lit {
            room.objects[0] = HouseObject(
                what: ObjectWhat.ceilingLight,
                data: .light(topLeft: QDPoint(v: 8, h: 224), length: 64, byte0: 0, byte1: 0, initial: 1, state: 1)
            )
        }
        if vents {
            for (slot, x) in [112, 340].enumerated() {
                room.objects[slot + 1] = HouseObject(
                    what: ObjectWhat.floorVent,
                    data: .blower(topLeft: QDPoint(v: 295, h: Int16(x)), distance: 240,
                                  initial: 1, state: 1, vector: 1, tall: 8)
                )
            }
        }
        room.objectsDidChange()
        return room
    }

    #if !os(WASI)
    private static func makeSpriteStore(for bundle: HouseBundle) -> SpriteStore {
        let mainImages = Bundle.main.resourceURL?
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
        let houseImages = bundle.imagesURL
        return SpriteStore(resolve: { id in
            if let houseImages {
                let url = houseImages.appendingPathComponent("\(id).png")
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
            if let mainImages {
                let url = mainImages.appendingPathComponent("\(id).png")
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
            return nil
        })
    }

    private static func detectWritableSaveURL(for bundle: HouseBundle) -> URL? {
        // Library originals are content-addressed and own saves and scores.
        // Edit a copy so re-importing the original can never return an edit.
        if bundle.temporaryOwner != nil || bundle.persistenceID != nil {
            return nil
        }
        let appBundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        let targetPath = bundle.url.standardizedFileURL.path
        if targetPath.hasPrefix(appBundlePath) {
            return nil
        }
        let parentPath = bundle.url.deletingLastPathComponent().path
        if FileManager.default.isWritableFile(atPath: parentPath) {
            return bundle.url
        }
        return nil
    }

    #endif
    // MARK: - Basic Properties & Lookup

    var house: House {
        get { rt.house }
        set {
            rt.house = newValue
            markDirty()
        }
    }

    var currentRoom: Room? {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return nil }
        return rt.house.rooms[roomIndex]
    }

    var canPaste: Bool {
        Self.clipboardObject != nil
    }

    static func isValidCoordinates(floor: Int, suite: Int) -> Bool {
        floor >= minFloor && floor <= maxFloor && suite >= minSuite && suite <= maxSuite
    }

    func roomIndex(floor: Int, suite: Int) -> Int {
        guard suite != GC.roomIsEmpty else { return GC.roomIsEmpty }
        return roomLookup[RoomGridCoord(floor: floor, suite: suite)] ?? GC.roomIsEmpty
    }

    /// Computes padded map grid axes clamped strictly to classic PRO valid bounds.
    static func clampedMapBounds(for rooms: [Room]) -> (floors: [Int], suites: [Int]) {
        var minF = 0
        var maxF = 0
        var minS = 0
        var maxS = 0
        var found = false
        for room in rooms where Int(room.suite) != GC.roomIsEmpty {
            let f = max(minFloor, min(maxFloor, Int(room.floor)))
            let s = max(minSuite, min(maxSuite, Int(room.suite)))
            if !found {
                minF = f
                maxF = f
                minS = s
                maxS = s
                found = true
            } else {
                minF = min(minF, f)
                maxF = max(maxF, f)
                minS = min(minS, s)
                maxS = max(maxS, s)
            }
        }
        let loFloor = max(minFloor, minF - 1)
        let hiFloor = min(maxFloor, maxF + 1)
        let loSuite = max(minSuite, minS - 1)
        let hiSuite = min(maxSuite, maxS + 1)
        let floors = Array((loFloor...hiFloor).reversed())
        let suites = Array(loSuite...hiSuite)
        return (floors, suites)
    }

    func rebuildRoomLookup() {
        var lookup: [RoomGridCoord: Int] = [:]
        lookup.reserveCapacity(rt.house.rooms.count)
        for (i, room) in rt.house.rooms.enumerated() where Int(room.suite) != GC.roomIsEmpty {
            let coord = RoomGridCoord(floor: Int(room.floor), suite: Int(room.suite))
            if lookup[coord] == nil {
                lookup[coord] = i
            }
        }
        roomLookup = lookup
        let bounds = Self.clampedMapBounds(for: rt.house.rooms)
        mapFloors = bounds.floors
        mapSuites = bounds.suites
        mapRevision += 1
        syncMapStore()
    }

    private func syncMapStore() {
        mapStore.floors = mapFloors
        mapStore.suites = mapSuites
        mapStore.currentRoomIndex = roomIndex
        mapStore.firstRoomIndex = Int(rt.house.firstRoom)
        mapStore.revision = mapRevision
    }

    private func refreshAvailableCustomBackgrounds() {
        var ids = Set<Int>()
        for room in rt.house.rooms where Int(room.suite) != GC.roomIsEmpty {
            let bg = Int(room.background)
            if bg >= GC.userBackground {
                ids.insert(bg)
            }
        }
        #if !os(WASI)
        if let imagesDir = bundle.imagesURL,
           let entries = try? FileManager.default.contentsOfDirectory(
               at: imagesDir,
               includingPropertiesForKeys: nil,
               options: .skipsHiddenFiles
           ) {
            for entry in entries where entry.pathExtension.lowercased() == "png" {
                let stem = entry.deletingPathExtension().lastPathComponent
                if let id = Int(stem), id >= GC.userBackground {
                    ids.insert(id)
                }
            }
        }
        #endif
        availableCustomBackgrounds = ids.sorted()
    }

    func setRoom(_ index: Int) {
        guard index >= 0, index < rt.numberOfRooms,
              Int(rt.house.rooms[index].suite) != GC.roomIsEmpty else { return }
        roomIndex = index
        selectedObject = nil
        if !isStatusError {
            clearStatus()
        }
        syncMapStore()
        refreshPreview()
    }

    func jumpToObject(room targetRoom: Int, slot targetSlot: Int) {
        guard targetRoom >= 0, targetRoom < rt.numberOfRooms,
              Int(rt.house.rooms[targetRoom].suite) != GC.roomIsEmpty else { return }
        roomIndex = targetRoom
        if targetSlot >= 0, targetSlot < GC.maxRoomObs,
           rt.house.rooms[targetRoom].objects[targetSlot] != nil {
            selectedObject = targetSlot
        } else {
            selectedObject = nil
        }
        syncMapStore()
        refreshPreview()
    }

    // MARK: - Status Toast

    func setStatus(_ message: String, isError: Bool = false) {
        statusMessage = message
        isStatusError = isError
        #if !os(WASI)
        statusClearWorkItem?.cancel()
        guard !message.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.statusMessage = ""
            self?.isStatusError = false
        }
        statusClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
        #endif
    }

    func clearStatus() {
        #if !os(WASI)
        statusClearWorkItem?.cancel()
        statusClearWorkItem = nil
        #endif
        statusMessage = ""
        isStatusError = false
    }

    private func markDirty() {
        revision = UUID()
        if !isDirty {
            isDirty = true
        }
    }

    func discardDirtyStateForClose() {
        isDirty = false
    }

    // MARK: - Undo / Redo

    private func makeSnapshot() -> EditorSnapshot {
        EditorSnapshot(
            revision: revision,
            house: rt.house,
            glider4Rooms: rt.glider4Rooms,
            roomIndex: roomIndex,
            selectedObject: selectedObject
        )
    }

    /// Captures a single undo point before a mutation or continuous drag gesture.
    func beginUndoGroup() {
        undoStack.append(makeSnapshot())
        if undoStack.count > Self.maxUndoDepth {
            undoStack.removeFirst(undoStack.count - Self.maxUndoDepth)
        }
        redoStack.removeAll()
        syncUndoFlags()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(makeSnapshot())
        restore(previous)
        syncUndoFlags()
        setStatus("Undid change")
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(makeSnapshot())
        restore(next)
        syncUndoFlags()
        setStatus("Redid change")
    }

    private func restore(_ snapshot: EditorSnapshot) {
        rt.house = snapshot.house
        rt.glider4Rooms = snapshot.glider4Rooms
        roomIndex = min(max(0, snapshot.roomIndex), max(0, rt.numberOfRooms - 1))
        selectedObject = snapshot.selectedObject
        revision = snapshot.revision
        isDirty = revision != savedRevision
        rebuildRoomLookup()
        refreshAvailableCustomBackgrounds()
        refreshPreview()
    }

    private func syncUndoFlags() {
        let nextUndo = !undoStack.isEmpty
        let nextRedo = !redoStack.isEmpty
        if canUndo != nextUndo {
            canUndo = nextUndo
        }
        if canRedo != nextRedo {
            canRedo = nextRedo
        }
    }

    // MARK: - Preview Rendering (Single Reused Engine Buffer)

    func refreshPreview() {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              Int(rt.house.rooms[roomIndex].suite) != GC.roomIsEmpty else {
            previewStore.image = nil
            return
        }
        renderer.isGlider4Era = rt.isGlider4Era || !rt.objectRectOverrides.isEmpty
        renderer.showAirflow = showAirflow
        renderer.nilSavedMaps()
        renderer.initGarbageRects()
        renderer.forceThisRoom(roomIndex)
        renderer.determineRoomOpenings()
        renderer.drawLocale()

        if !previewDarkLighting && renderer.numLights == 0 {
            renderer.nilSavedMaps()
            renderer.zeroFlamesAndTheLike()
            renderer.zeroDinahs()
            renderer.killAllBands()
            renderer.zeroTriggers()
            renderer.g4Storms.removeAll()
            renderer.numLights = 1
            renderer.drawRoomBackground(renderer.localNumbers[GC.centralRoom])
            renderer.mirrorRects.removeAll()
            renderer.g4WindowOpen = false
            renderer.drawARoomsObjects(redraw: false)
            renderer.completeGlider4RoomEnemies()
            renderer.drawAirflowIfVisible()
            renderer.restoreWorkMap()
        }

        drawEditorDynamicOverlays()
        previewStore.image = renderer.workMap.makeImage()
        previewStore.revision += 1
    }

    /// Paints static representative frames for dynamic enemies and sparkles
    /// that `drawARoomsObjects` only registers into `dinahs`.
    private func drawEditorDynamicOverlays() {
        guard let room = currentRoom else { return }
        for i in 0..<GC.maxRoomObs {
            guard let obj = room.objects[i], let dest = objectRect(i) else { continue }
            switch obj.what {
            case ObjectWhat.balloon:
                if let sheet = sprites.maskedSheet(GC.balloonPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.balloonSrc[0], destRect: dest)
                }
            case ObjectWhat.copterLf, ObjectWhat.copterRt:
                if let sheet = sprites.maskedSheet(GC.copterPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.copterSrc[0], destRect: dest)
                }
            case ObjectWhat.dartLf:
                if let sheet = sprites.maskedSheet(GC.dartPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.dartSrc[0], destRect: dest)
                }
            case ObjectWhat.dartRt:
                if let sheet = sprites.maskedSheet(GC.dartPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.dartSrc[2], destRect: dest)
                }
            case ObjectWhat.ball:
                if let sheet = sprites.maskedSheet(GC.ballPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.ballSrc[0], destRect: dest)
                }
            case ObjectWhat.sparkle:
                if let sheet = sprites.maskedSheet(GC.bonusPictID) {
                    renderer.workMap.copyBits(from: sheet, srcRect: SrcRects.sparkleSrc[2], destRect: dest)
                }
            default:
                break
            }
        }
    }

    /// The on-screen rect for an object (for selection handles).
    func objectRect(_ index: Int) -> QDRect? {
        guard let room = currentRoom, index >= 0, index < GC.maxRoomObs,
              let obj = room.objects[index] else { return nil }
        return rt.objectRect(obj) { [weak self] pictID in
            guard let img = self?.sprites.image(pictID) else { return nil }
            return QDRect(x: 0, y: 0, width: img.width, height: img.height)
        }
    }

    func objectName(_ obj: HouseObject) -> String {
        ObjectCatalog.name(for: obj.what)
    }

    // MARK: - Link Helpers & Integrity

    func packFloorSuite(floor: Int, suite: Int) -> Int {
        let shiftedFloor = floor + GC.numUndergroundFloors
        if rt.house.version < 0x0200 {
            return shiftedFloor * 100 + suite
        }
        return HouseRuntime.mergeFloorSuite(floor: shiftedFloor, suite: suite)
    }

    static func isLinkSource(_ obj: HouseObject) -> Bool {
        switch obj.what {
        case ObjectWhat.upStairs, ObjectWhat.downStairs,
             ObjectWhat.mailboxLf, ObjectWhat.mailboxRt,
             ObjectWhat.floorTrans, ObjectWhat.ceilingTrans,
             ObjectWhat.invisTrans, ObjectWhat.deluxeTrans,
             ObjectWhat.lightSwitch, ObjectWhat.machineSwitch,
             ObjectWhat.thermostat, ObjectWhat.powerSwitch,
             ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch,
             ObjectWhat.trigger, ObjectWhat.lgTrigger:
            return true
        default:
            return false
        }
    }

    /// Valid link destination object kinds per classic `Link.c:63-192`.
    static func validTargetKinds(for sourceWhat: Int16, sameRoom: Bool) -> Set<Int16> {
        switch sourceWhat {
        case ObjectWhat.lightSwitch, ObjectWhat.machineSwitch, ObjectWhat.thermostat,
             ObjectWhat.powerSwitch, ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch:
            return [
                ObjectWhat.floorVent, ObjectWhat.ceilingVent, ObjectWhat.floorBlower,
                ObjectWhat.ceilingBlower, ObjectWhat.sewerGrate, ObjectWhat.leftFan,
                ObjectWhat.rightFan, ObjectWhat.invisBlower, ObjectWhat.grecoVent,
                ObjectWhat.sewerBlower, ObjectWhat.liftArea,
                ObjectWhat.redClock, ObjectWhat.blueClock, ObjectWhat.yellowClock,
                ObjectWhat.cuckoo, ObjectWhat.paper, ObjectWhat.battery, ObjectWhat.bands,
                ObjectWhat.foil, ObjectWhat.invisBonus, ObjectWhat.helium,
                ObjectWhat.deluxeTrans,
                ObjectWhat.ceilingLight, ObjectWhat.lightBulb, ObjectWhat.tableLamp,
                ObjectWhat.hipLamp, ObjectWhat.decoLamp, ObjectWhat.flourescent,
                ObjectWhat.trackLight, ObjectWhat.invisLight,
                ObjectWhat.shredder, ObjectWhat.toaster, ObjectWhat.macPlus,
                ObjectWhat.tv, ObjectWhat.coffee, ObjectWhat.outlet, ObjectWhat.vcr,
                ObjectWhat.stereo, ObjectWhat.microwave,
                ObjectWhat.balloon, ObjectWhat.copterLf, ObjectWhat.copterRt,
                ObjectWhat.dartLf, ObjectWhat.dartRt, ObjectWhat.ball,
                ObjectWhat.drip, ObjectWhat.fish, ObjectWhat.soundTrigger,
            ]
        case ObjectWhat.trigger, ObjectWhat.lgTrigger:
            var targets: Set<Int16> = [
                ObjectWhat.greaseRt, ObjectWhat.greaseLf, ObjectWhat.toaster,
                ObjectWhat.guitar, ObjectWhat.coffee, ObjectWhat.outlet,
                ObjectWhat.balloon, ObjectWhat.copterLf, ObjectWhat.copterRt,
                ObjectWhat.dartLf, ObjectWhat.dartRt, ObjectWhat.drip,
                ObjectWhat.fish, ObjectWhat.soundTrigger,
            ]
            if sameRoom {
                targets.formUnion([
                    ObjectWhat.lightSwitch, ObjectWhat.machineSwitch,
                    ObjectWhat.thermostat, ObjectWhat.powerSwitch,
                    ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch,
                ])
            }
            return targets
        default:
            return [
                ObjectWhat.mailboxLf, ObjectWhat.mailboxRt, ObjectWhat.ceilingTrans,
                ObjectWhat.ceilingBlower, ObjectWhat.floorTrans,
                ObjectWhat.invisTrans, ObjectWhat.deluxeTrans, ObjectWhat.invisLight,
                ObjectWhat.ozma, ObjectWhat.mirror, ObjectWhat.fireplace,
                ObjectWhat.wallWindow, ObjectWhat.calendar, ObjectWhat.bulletin,
                ObjectWhat.cloud,
            ]
        }
    }

    func incomingLinks(toRoom targetRoom: Int, object targetSlot: Int? = nil) -> [IncomingLink] {
        guard targetRoom >= 0, targetRoom < rt.numberOfRooms else { return [] }
        let targetFloor = Int(rt.house.rooms[targetRoom].floor)
        let targetSuite = Int(rt.house.rooms[targetRoom].suite)
        guard targetSuite != GC.roomIsEmpty else { return [] }

        var results: [IncomingLink] = []
        for r in rt.house.rooms.indices {
            let room = rt.house.rooms[r]
            guard Int(room.suite) != GC.roomIsEmpty else { continue }
            for o in 0..<GC.maxRoomObs {
                guard let obj = room.objects[o], Self.isLinkSource(obj) else { continue }
                let linkWhere: Int16
                let linkWho: UInt8
                switch obj.data {
                case let .transport(_, _, where_, who, _):
                    linkWhere = where_
                    linkWho = who
                case let .switchObj(_, _, where_, who, _):
                    linkWhere = where_
                    linkWho = who
                default:
                    continue
                }
                guard linkWhere != -1, linkWho != 255, linkWho != Glider4Importer.exitHouseWho else { continue }
                let (f, s) = rt.extractFloorSuite(Int(linkWhere))
                if f == targetFloor && s == targetSuite {
                    if let targetSlot, Int(linkWho) != targetSlot {
                        continue
                    }
                    let roomTitle: String
                    if room.name.string.isEmpty {
                        roomTitle = "Room \(r)"
                    } else {
                        roomTitle = room.name.string
                    }
                    results.append(IncomingLink(
                        id: "\(r)-\(o)",
                        roomIndex: r,
                        roomName: roomTitle,
                        slot: o,
                        objectName: ObjectCatalog.name(for: obj.what)
                    ))
                }
            }
        }
        return results
    }

    @discardableResult
    private func unlinkReferences(toRoom targetRoom: Int, object targetSlot: Int? = nil) -> Int {
        guard targetRoom >= 0, targetRoom < rt.numberOfRooms else { return 0 }
        let targetFloor = Int(rt.house.rooms[targetRoom].floor)
        let targetSuite = Int(rt.house.rooms[targetRoom].suite)
        guard targetSuite != GC.roomIsEmpty else { return 0 }

        var unlinked = 0
        for r in rt.house.rooms.indices {
            guard Int(rt.house.rooms[r].suite) != GC.roomIsEmpty else { continue }
            var roomChanged = false
            for o in 0..<GC.maxRoomObs {
                guard var obj = rt.house.rooms[r].objects[o], Self.isLinkSource(obj) else { continue }
                switch obj.data {
                case let .transport(topLeft, tall, where_, who, wide):
                    guard where_ != -1, who != 255, who != Glider4Importer.exitHouseWho else { continue }
                    let (f, s) = rt.extractFloorSuite(Int(where_))
                    if f == targetFloor && s == targetSuite {
                        if targetSlot == nil || Int(who) == targetSlot {
                            obj.data = .transport(topLeft: topLeft, tall: tall, where_: -1, who: 255, wide: wide)
                            rt.house.rooms[r].objects[o] = obj
                            roomChanged = true
                            unlinked += 1
                        }
                    }
                case let .switchObj(topLeft, delay, where_, who, type):
                    guard where_ != -1, who != 255 else { continue }
                    let (f, s) = rt.extractFloorSuite(Int(where_))
                    if f == targetFloor && s == targetSuite {
                        if targetSlot == nil || Int(who) == targetSlot {
                            obj.data = .switchObj(topLeft: topLeft, delay: delay, where_: -1, who: 255, type: type)
                            rt.house.rooms[r].objects[o] = obj
                            roomChanged = true
                            unlinked += 1
                        }
                    }
                default:
                    break
                }
            }
            if roomChanged {
                rt.house.rooms[r].objectsDidChange()
            }
        }
        return unlinked
    }

    // MARK: - Object Edits

    func updateObject(_ index: Int, recordUndo: Bool = true, _ mutate: (inout HouseObject) -> Void) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              index >= 0, index < GC.maxRoomObs,
              var obj = rt.house.rooms[roomIndex].objects[index] else { return }
        let old = obj
        let oldRect = objectRect(index)
        mutate(&obj)
        guard obj != old else { return }
        if recordUndo {
            beginUndoGroup()
        }
        rt.house.rooms[roomIndex].objects[index] = obj
        syncGlider4Metadata(room: roomIndex, slot: index, old: old, new: obj, oldRect: oldRect)
        rt.house.rooms[roomIndex].objectsDidChange()
        markDirty()
        refreshPreview()
    }

    private func syncGlider4Metadata(
        room: Int,
        slot: Int,
        old: HouseObject,
        new: HouseObject,
        oldRect: QDRect?
    ) {
        guard rt.glider4Rooms.indices.contains(room),
              var original = rt.glider4Rooms[room].objects[slot] else { return }

        var dx = 0
        var dy = 0
        if let oldRect, let newRect = objectRect(slot) {
            dx = Int(newRect.left) - Int(oldRect.left)
            dy = Int(newRect.top) - Int(oldRect.top)
            original.bounds = QDRect(
                top: Int16(clamping: Int(original.bounds.top) + dy),
                left: Int16(clamping: Int(original.bounds.left) + dx),
                bottom: Int16(clamping: Int(original.bounds.bottom) + dy + newRect.height - oldRect.height),
                right: Int16(clamping: Int(original.bounds.right) + dx + newRect.width - oldRect.width)
            )
        }

        switch (old.data, new.data) {
        case let (.blower(_, beforeDist, beforeInit, _, _, _), .blower(_, afterDist, afterInit, _, _, _)):
            let change = Int(afterDist) - Int(beforeDist)
            switch original.objectIs {
            case 8, 11: original.amount += dy - change
            case 9, 10: original.amount += dy + change
            case 12: original.amount += dx - change
            case 13: original.amount += dx + change
            default: break
            }
            // An outlet duct remains an outlet when a thermostat turns
            // off the room's air. Its Pascal flag determines the duct kind.
            if original.objectIs != 10 { original.isOn = afterInit != 0 }
            if beforeInit != afterInit, [8, 9, 10].contains(original.objectIs) {
                if afterInit == 0 {
                    rt.glider4Rooms[room].conditionCode = 1
                } else if rt.glider4Rooms[room].conditionCode == 1 {
                    rt.glider4Rooms[room].conditionCode = 0
                }
            }
        case let (.bonus, .bonus(_, length, points, _, initial)):
            if [16, 17, 19, 20, 21].contains(original.objectIs) {
                original.amount = Int(points)
            } else if original.objectIs == 18 {
                original.amount = Int(original.bounds.right) + Int(length)
                original.isOn = initial != 0
            }
        case let (.appliance(_, oldHeight, _, oldDelay, oldInitial, _),
                  .appliance(_, height, _, delay, initial, _)):
            if original.objectIs == 33 {
                original.amount += dy - (Int(height) - Int(oldHeight))
            }
            if oldDelay != delay && [25, 36].contains(original.objectIs) {
                original.amount = Int(delay) * 6
            }
            if oldInitial != initial { original.isOn = initial != 0 }
        case let (.enemy(_, oldLength, oldDelay, _, _, _), .enemy(_, length, delay, _, _, _)):
            // Classic amounts are absolute coordinates, not distances.
            let change = Int(length) - Int(oldLength)
            switch original.objectIs {
            case 32: original.amount += dy + change
            case 34, 35: original.amount += dy - change
            default: break
            }
            if original.objectIs == 35 && delay != oldDelay { original.extra = Int(delay) * 2 }
        case let (.clutter, .clutter(_, pict)):
            if original.objectIs == 37 {
                original.isOn = pict != 0
            }
        default:
            break
        }

        rt.glider4Rooms[room].objects[slot] = original
    }

    func moveObject(_ index: Int, dh: Int, dv: Int, recordUndo: Bool = true) {
        updateObject(index, recordUndo: recordUndo) { obj in
            obj.data = Self.offsetData(obj.data, dh: dh, dv: dv)
        }
    }

    static func offsetData(_ data: ObjectData, dh: Int, dv: Int) -> ObjectData {
        let minCoord = -64
        let maxH = GC.roomWide - 4
        let maxV = GC.tileHigh - 4
        func movedPoint(_ p: QDPoint) -> QDPoint {
            let clampedH = max(minCoord, min(maxH, Int(p.h) + dh))
            let clampedV = max(minCoord, min(maxV, Int(p.v) + dv))
            return QDPoint(v: Int16(clamping: clampedV), h: Int16(clamping: clampedH))
        }
        func movedRect(_ r: QDRect) -> QDRect {
            let w = max(4, r.width)
            let h = max(4, r.height)
            let clampedLeft = max(minCoord, min(maxH, Int(r.left) + dh))
            let clampedTop = max(minCoord, min(maxV, Int(r.top) + dv))
            return QDRect(
                top: Int16(clamping: clampedTop),
                left: Int16(clamping: clampedLeft),
                bottom: Int16(clamping: clampedTop + h),
                right: Int16(clamping: clampedLeft + w)
            )
        }
        switch data {
        case let .blower(topLeft, distance, initial, state, vector, tall):
            return .blower(topLeft: movedPoint(topLeft), distance: distance, initial: initial, state: state, vector: vector, tall: tall)
        case let .furniture(bounds, pict):
            return .furniture(bounds: movedRect(bounds), pict: pict)
        case let .bonus(topLeft, length, points, state, initial):
            return .bonus(topLeft: movedPoint(topLeft), length: length, points: points, state: state, initial: initial)
        case let .transport(topLeft, tall, where_, who, wide):
            return .transport(topLeft: movedPoint(topLeft), tall: tall, where_: where_, who: who, wide: wide)
        case let .switchObj(topLeft, delay, where_, who, type):
            return .switchObj(topLeft: movedPoint(topLeft), delay: delay, where_: where_, who: who, type: type)
        case let .light(topLeft, length, byte0, byte1, initial, state):
            return .light(topLeft: movedPoint(topLeft), length: length, byte0: byte0, byte1: byte1, initial: initial, state: state)
        case let .appliance(topLeft, height, byte0, delay, initial, state):
            return .appliance(topLeft: movedPoint(topLeft), height: height, byte0: byte0, delay: delay, initial: initial, state: state)
        case let .enemy(topLeft, length, delay, byte0, initial, state):
            return .enemy(topLeft: movedPoint(topLeft), length: length, delay: delay, byte0: byte0, initial: initial, state: state)
        case let .clutter(bounds, pict):
            return .clutter(bounds: movedRect(bounds), pict: pict)
        }
    }

    func deleteObject(_ index: Int) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              index >= 0, index < GC.maxRoomObs,
              rt.house.rooms[roomIndex].objects[index] != nil else { return }
        beginUndoGroup()
        let unlinked = unlinkReferences(toRoom: roomIndex, object: index)
        rt.house.rooms[roomIndex].objects[index] = nil
        if rt.glider4Rooms.indices.contains(roomIndex) {
            rt.glider4Rooms[roomIndex].objects[index] = nil
        }
        rt.house.rooms[roomIndex].objectsDidChange()
        selectedObject = nil
        markDirty()
        refreshPreview()
        if unlinked > 0 {
            setStatus("Deleted object and cleared \(unlinked) link(s)")
        }
    }

    /// Add a new object of the given kind at a default location.
    func addObject(what: Int16) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        guard let slot = rt.house.rooms[roomIndex].objects.firstIndex(where: { $0 == nil }) else {
            setStatus("This room already has \(GC.maxRoomObs) objects.", isError: true)
            return
        }
        beginUndoGroup()
        let obj = ObjectCatalog.defaultObject(what: what)
        rt.house.rooms[roomIndex].objects[slot] = obj
        rt.house.rooms[roomIndex].objectsDidChange()
        selectedObject = slot
        markDirty()
        refreshPreview()
    }

    private var selectedCopy: CopiedObject? {
        guard let slot = selectedObject, let room = currentRoom,
              room.objects.indices.contains(slot), let object = room.objects[slot] else { return nil }
        var classic: Glider4Importer.G4Object?
        if rt.glider4Rooms.indices.contains(roomIndex) {
            classic = rt.glider4Rooms[roomIndex].objects[slot]
        }
        return CopiedObject(object: object, classic: classic)
    }

    func copySelectedObject() {
        guard let copy = selectedCopy else { return }
        Self.clipboardObject = copy
        setStatus("Copied \(objectName(copy.object))")
    }

    func pasteObject() {
        guard let copied = Self.clipboardObject else { return }
        insertClonedObject(copied, statusPrefix: "Pasted")
    }

    func duplicateSelectedObject() {
        guard let copy = selectedCopy else { return }
        insertClonedObject(copy, statusPrefix: "Duplicated")
    }

    private func insertClonedObject(_ copy: CopiedObject, statusPrefix: String) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        guard let slot = rt.house.rooms[roomIndex].objects.firstIndex(where: { $0 == nil }) else {
            setStatus("This room already has \(GC.maxRoomObs) objects.", isError: true)
            return
        }
        beginUndoGroup()
        rt.house.rooms[roomIndex].objects[slot] = copy.object
        if rt.glider4Rooms.indices.contains(roomIndex) {
            rt.glider4Rooms[roomIndex].objects[slot] = copy.classic
        }
        let oldRect = objectRect(slot)
        var clone = copy.object
        clone.data = Self.offsetData(copy.object.data, dh: 12, dv: 12)
        rt.house.rooms[roomIndex].objects[slot] = clone
        syncGlider4Metadata(room: roomIndex, slot: slot, old: copy.object, new: clone, oldRect: oldRect)
        rt.house.rooms[roomIndex].objectsDidChange()
        selectedObject = slot
        markDirty()
        refreshPreview()
        setStatus("\(statusPrefix) \(objectName(clone))")
    }

    // MARK: - Room & House Property Edits

    /// Classic `Room.c:SetInitialTiles` tile presets for every built-in background.
    static func initialTiles(for background: Int) -> [Int16] {
        if background >= GC.userBackground {
            return [0, 1, 2, 3, 4, 5, 6, 7]
        }
        switch background {
        case GC.simpleRoom, GC.paneledRoom, GC.basement, GC.childsRoom,
             GC.asianRoom, GC.unfinishedRoom, GC.swingersRoom, GC.bathroom,
             GC.library:
            return [0, 1, 1, 1, 1, 1, 1, 7]
        case GC.skywalk, GC.stratosphere, GC.stars:
            return [0, 1, 2, 3, 4, 5, 6, 7]
        case GC.field, GC.garden, GC.dirt:
            return [0, 0, 0, 0, 0, 0, 0, 0]
        case GC.meadow:
            return [1, 1, 1, 1, 1, 1, 1, 1]
        case GC.roof:
            return [3, 3, 3, 3, 3, 3, 3, 3]
        case GC.sky:
            return [2, 2, 2, 2, 2, 2, 2, 2]
        default:
            return [0, 1, 1, 1, 1, 1, 1, 7]
        }
    }

    static func sanitizeMacRoman(_ text: String, maxBytes: Int) -> String {
        #if os(WASI)
        return MacRoman.decode(MacRoman.encode(text).prefix(maxBytes))
        #else
        var result = ""
        var byteCount = 0
        for scalar in text.unicodeScalars {
            let chunk = String(scalar)
            if let encoded = chunk.data(using: .macOSRoman) {
                if byteCount + encoded.count > maxBytes {
                    break
                }
                result.append(chunk)
                byteCount += encoded.count
            }
        }
        return result
        #endif
    }

    func setRoomName(_ rawName: String) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        let safe = Self.sanitizeMacRoman(rawName, maxBytes: 27)
        if rt.house.rooms[roomIndex].name.string == safe {
            return
        }
        beginUndoGroup()
        rt.house.rooms[roomIndex].name = PascalString(safe, capacity: 28)
        markDirty()
        mapRevision += 1
        syncMapStore()
    }

    func setRoomBackground(_ background: Int) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        let current = rt.house.rooms[roomIndex]
        if Int(current.background) == background {
            return
        }
        let previousOpenings = rt.openings(for: current)
        beginUndoGroup()
        rt.house.rooms[roomIndex].background = Int16(clamping: background)
        rt.house.rooms[roomIndex].tiles = Self.initialTiles(for: background)
        if background >= GC.userBackground {
            applyCustomWallFlags(
                leftOpen: previousOpenings.leftOpen,
                topOpen: previousOpenings.topOpen,
                rightOpen: previousOpenings.rightOpen,
                bottomOpen: previousOpenings.bottomOpen
            )
        } else {
            applyBuiltInWall(isLeft: true, open: previousOpenings.leftOpen)
            applyBuiltInWall(isLeft: false, open: previousOpenings.rightOpen)
        }
        markDirty()
        refreshAvailableCustomBackgrounds()
        refreshPreview()
    }

    func setLeftWallOpen(_ open: Bool) { setSide(isLeft: true, open: open) }
    func setRightWallOpen(_ open: Bool) { setSide(isLeft: false, open: open) }

    private func setSide(isLeft: Bool, open: Bool) {
        guard currentRoom != nil else { return }
        beginUndoGroup()
        applySide(isLeft: isLeft, open: open)
        markDirty()
        refreshPreview()
    }

    private func applySide(isLeft: Bool, open: Bool) {
        guard let room = currentRoom else { return }
        if Int(room.background) >= GC.userBackground {
            var o = rt.openings(for: room)
            if isLeft { o.leftOpen = open } else { o.rightOpen = open }
            applyCustomWallFlags(leftOpen: o.leftOpen, topOpen: o.topOpen, rightOpen: o.rightOpen, bottomOpen: o.bottomOpen)
        } else {
            applyBuiltInWall(isLeft: isLeft, open: open)
        }
    }

    func setTopOpen(_ open: Bool) {
        guard let room = currentRoom, Int(room.background) >= GC.userBackground else { return }
        let o = rt.openings(for: room)
        beginUndoGroup()
        applyCustomWallFlags(leftOpen: o.leftOpen, topOpen: open, rightOpen: o.rightOpen, bottomOpen: o.bottomOpen)
        markDirty()
        refreshPreview()
    }

    func setBottomOpen(_ open: Bool) {
        guard let room = currentRoom, Int(room.background) >= GC.userBackground else { return }
        let o = rt.openings(for: room)
        beginUndoGroup()
        applyCustomWallFlags(leftOpen: o.leftOpen, topOpen: o.topOpen, rightOpen: o.rightOpen, bottomOpen: open)
        markDirty()
        refreshPreview()
    }

    private func applyBuiltInWall(isLeft: Bool, open: Bool) {
        let bg = Int(rt.house.rooms[roomIndex].background)
        switch bg {
        case GC.garden, GC.skywalk, GC.field, GC.stratosphere, GC.stars:
            return
        case GC.meadow:
            if isLeft {
                if open { rt.house.rooms[roomIndex].tiles[0] = 1 } else { rt.house.rooms[roomIndex].tiles[0] = 6 }
            } else {
                if open { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 1 } else { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 7 }
            }
        case GC.dirt:
            if isLeft {
                if open { rt.house.rooms[roomIndex].tiles[0] = 2 } else { rt.house.rooms[roomIndex].tiles[0] = 0 }
            } else {
                if open { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 0 } else { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 7 }
            }
        case GC.roof:
            if isLeft {
                if open { rt.house.rooms[roomIndex].tiles[0] = 3 } else { rt.house.rooms[roomIndex].tiles[0] = 0 }
            } else {
                if open { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 3 } else { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 7 }
            }
        case GC.sky:
            if isLeft {
                if open { rt.house.rooms[roomIndex].tiles[0] = 2 } else { rt.house.rooms[roomIndex].tiles[0] = 0 }
            } else {
                if open { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 2 } else { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 7 }
            }
        default:
            if isLeft {
                if open { rt.house.rooms[roomIndex].tiles[0] = 1 } else { rt.house.rooms[roomIndex].tiles[0] = 0 }
            } else {
                if open { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 1 } else { rt.house.rooms[roomIndex].tiles[GC.numTiles - 1] = 7 }
            }
        }
    }

    private func applyCustomWallFlags(leftOpen: Bool, topOpen: Bool, rightOpen: Bool, bottomOpen: Bool) {
        var code = 0
        if leftOpen { code |= 0x0001 }
        if topOpen { code |= 0x0002 }
        if rightOpen { code |= 0x0004 }
        if bottomOpen { code |= 0x0008 }
        let existingStructure = Int(rt.house.rooms[roomIndex].bounds) & 32
        let structureBit: Int
        if rt.house.rooms[roomIndex].bounds == 0 {
            if Int(rt.house.rooms[roomIndex].background) < GC.userStructureRange {
                structureBit = 32
            } else {
                structureBit = 0
            }
        } else {
            structureBit = existingStructure
        }
        rt.house.rooms[roomIndex].bounds = Int16((code << 1) | structureBit | 1)
    }

    func setTile(column: Int, value: Int) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              column >= 0, column < GC.numTiles else { return }
        let clamped = max(0, min(7, value))
        if Int(rt.house.rooms[roomIndex].tiles[column]) == clamped {
            return
        }
        beginUndoGroup()
        rt.house.rooms[roomIndex].tiles[column] = Int16(clamped)
        markDirty()
        refreshPreview()
    }

    func setEntryStarts(left: Int, right: Int) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        let newLeft = UInt8(clamping: max(0, min(255, left)))
        let newRight = UInt8(clamping: max(0, min(255, right)))
        if rt.house.rooms[roomIndex].leftStart == newLeft && rt.house.rooms[roomIndex].rightStart == newRight {
            return
        }
        beginUndoGroup()
        rt.house.rooms[roomIndex].leftStart = newLeft
        rt.house.rooms[roomIndex].rightStart = newRight
        markDirty()
    }

    func setFirstRoom(_ index: Int) {
        guard index >= 0, index < rt.numberOfRooms,
              Int(rt.house.rooms[index].suite) != GC.roomIsEmpty else { return }
        if Int(rt.house.firstRoom) == index { return }
        beginUndoGroup()
        rt.house.firstRoom = Int16(index)
        markDirty()
        mapRevision += 1
        syncMapStore()
        setStatus("Set first room to “\(rt.house.rooms[index].name.string)”")
    }

    func setHouseInfo(banner: String, trailer: String, initialH: Int, initialV: Int) {
        beginUndoGroup()
        let safeBanner = Self.sanitizeMacRoman(banner, maxBytes: 255)
        let safeTrailer = Self.sanitizeMacRoman(trailer, maxBytes: 255)
        rt.house.banner = PascalString(safeBanner, capacity: 256)
        rt.house.trailer = PascalString(safeTrailer, capacity: 256)
        let clampedH = max(0, min(GC.roomWide - GC.gliderWide, initialH))
        let clampedV = max(0, min(GC.tileHigh - GC.gliderHigh, initialV))
        rt.house.initial = QDPoint(v: Int16(clamping: clampedV), h: Int16(clamping: clampedH))
        markDirty()
        refreshPreview()
        setStatus("Updated house settings")
    }

    // MARK: - Rooms

    @discardableResult
    func addRoom(floor: Int, suite: Int, name: String = "Untitled Room",
                 lit: Bool = false, vents: Bool = false, connect: Bool = false) -> Bool {
        guard Self.isValidCoordinates(floor: floor, suite: suite) else {
            setStatus("Valid room range is floor \(Self.minFloor)…\(Self.maxFloor), suite \(Self.minSuite)…\(Self.maxSuite).", isError: true)
            return false
        }
        guard roomIndex(floor: floor, suite: suite) == GC.roomIsEmpty else {
            setStatus("A room already exists at floor \(floor), suite \(suite).", isError: true)
            return false
        }
        beginUndoGroup()
        // Opening both sides belongs to the same undo step as the new room.
        var joinLeft = false, joinRight = false
        if connect, let from = currentRoom, Int(from.floor) == floor {
            joinLeft = suite == Int(from.suite) + 1
            joinRight = suite == Int(from.suite) - 1
            if joinLeft || joinRight { applySide(isLeft: joinRight, open: true) }
        }
        let title = Self.sanitizeMacRoman(name, maxBytes: 27)
        var room = Self.blankRoom(name: title, floor: floor, suite: suite, lit: lit, vents: vents)
        if joinLeft { room.tiles[0] = 1 }
        if joinRight { room.tiles[GC.numTiles - 1] = 1 }
        // Reuse an empty slot if one exists.
        if let empty = rt.house.rooms.firstIndex(where: { Int($0.suite) == GC.roomIsEmpty }) {
            rt.house.rooms[empty] = room
            roomIndex = empty
        } else {
            rt.house.rooms.append(room)
            roomIndex = rt.house.rooms.count - 1
        }
        if rt.house.rooms.count == 1 {
            rt.house.firstRoom = Int16(roomIndex)
        }
        if rt.isGlider4Era {
            while rt.glider4Rooms.count <= roomIndex {
                rt.glider4Rooms.append(.init())
            }
            rt.glider4Rooms[roomIndex] = .init()
        }
        selectedObject = nil
        markDirty()
        rebuildRoomLookup()
        refreshPreview()
        return true
    }

    func deleteCurrentRoom() {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        guard rt.house.rooms.indices.contains(where: { $0 != roomIndex && Int(rt.house.rooms[$0].suite) != GC.roomIsEmpty }) else {
            setStatus("Keep at least one room in the house.", isError: true)
            return
        }
        beginUndoGroup()
        let unlinked = unlinkReferences(toRoom: roomIndex)
        rt.house.rooms[roomIndex].suite = Int16(GC.roomIsEmpty)
        rt.house.rooms[roomIndex].floor = 0
        rt.house.rooms[roomIndex].name = PascalString("", capacity: 28)
        rt.house.rooms[roomIndex].objects = [HouseObject?](repeating: nil, count: GC.maxRoomObs)
        rt.house.rooms[roomIndex].objectsDidChange()
        if rt.glider4Rooms.indices.contains(roomIndex) {
            rt.glider4Rooms[roomIndex] = .init()
        }
        if Int(rt.house.firstRoom) == roomIndex {
            rt.house.firstRoom = Int16(rt.house.rooms.firstIndex { Int($0.suite) != GC.roomIsEmpty } ?? 0)
        }
        if let next = rt.house.rooms.firstIndex(where: { Int($0.suite) != GC.roomIsEmpty }) {
            roomIndex = next
        }
        selectedObject = nil
        markDirty()
        rebuildRoomLookup()
        refreshPreview()
        if unlinked > 0 {
            setStatus("Deleted room and cleared \(unlinked) incoming link(s)")
        } else {
            setStatus("Deleted room")
        }
    }

    // MARK: - Saving
    #if !os(WASI)

    private var usesPackage: Bool {
        bundle.houseDataURL != bundle.url || saveURL?.pathExtension == "glider-house"
    }

    @discardableResult
    func save(to url: URL) -> Bool {
        let data = HouseFile.write(rt.house)
        do {
            let writeAsPackage = usesPackage || url.pathExtension == "glider-house"
            if writeAsPackage {
                // Save As becomes the source of subsequent edits. Carry all
                // companion files forward, including author-supplied extras.
                var items: [String: FileWrapper] = [:]
                if usesPackage {
                    let source = saveURL ?? bundle.url
                    let package = try FileWrapper(url: source, options: .immediate)
                    guard package.isDirectory, let contents = package.fileWrappers else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    items = contents
                }
                items["house.dat"] = FileWrapper(regularFileWithContents: data)
                if !rt.glider4Rooms.isEmpty {
                    var metadata = Glider4Importer.HouseMetadata(rooms: rt.glider4Rooms)
                    if let file = items["glider4.json"] {
                        guard file.isRegularFile, let raw = file.regularFileContents else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        let existing = try JSONDecoder().decode(Glider4Importer.HouseMetadata.self, from: raw)
                        metadata.pictFile = existing.pictFile
                    }
                    items["glider4.json"] = FileWrapper(regularFileWithContents: try JSONEncoder().encode(metadata))
                }
                try FileWrapper(directoryWithFileWrappers: items).write(
                    to: url,
                    options: .atomic,
                    originalContentsURL: nil
                )
            } else {
                try data.write(to: url, options: .atomic)
            }
            saveURL = url
            displayName = url.deletingPathExtension().lastPathComponent
            savedRevision = revision
            isDirty = false
            setStatus("Saved to \(url.lastPathComponent)")
            return true
        } catch {
            setStatus("Save failed: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    @discardableResult
    func saveInPlaceOrAs() -> Bool {
        if let url = saveURL {
            return save(to: url)
        }
        return saveAs()
    }

    @discardableResult
    func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = displayName
        panel.title = "Save House"
        if usesPackage {
            panel.allowedContentTypes = [UTType(exportedAs: "com.mcchord.glider.house-package", conformingTo: .package)]
            panel.message = "Save the house with its artwork, sounds, and room data."
        } else {
            panel.allowedContentTypes = [UTType(exportedAs: "com.mcchord.glider.house", conformingTo: .data)]
            panel.message = "Save in Glider PRO house format."
        }
        if panel.runModal() == .OK, let url = panel.url {
            if save(to: url) {
                NSDocumentController.shared.noteNewRecentDocumentURL(url)
                return true
            }
        }
        return false
    }
    #endif
}

/// Object palette metadata and sensible defaults for newly placed objects.
enum ObjectCatalog {
    struct Entry: Identifiable {
        let what: Int16
        let name: String
        let category: String
        var id: Int16 { what }
    }

    struct InvisibleStyle {
        let badge: String
        let category: String
    }

    /// All 13 invisible object types that draw no artwork on `workMap` and need
    /// visible labeled outlines in the House Editor canvas.
    static let invisibleStyles: [Int16: InvisibleStyle] = [
        ObjectWhat.invisBlower: InvisibleStyle(badge: "Air", category: "Blowers"),
        ObjectWhat.liftArea: InvisibleStyle(badge: "Lift", category: "Blowers"),
        ObjectWhat.invisObstacle: InvisibleStyle(badge: "Wall", category: "Furniture"),
        ObjectWhat.invisBounce: InvisibleStyle(badge: "Bounce", category: "Furniture"),
        ObjectWhat.invisBonus: InvisibleStyle(badge: "Bonus", category: "Prizes"),
        ObjectWhat.slider: InvisibleStyle(badge: "Slide", category: "Prizes"),
        ObjectWhat.invisTrans: InvisibleStyle(badge: "Trans", category: "Transport"),
        ObjectWhat.deluxeTrans: InvisibleStyle(badge: "D.Trans", category: "Transport"),
        ObjectWhat.invisSwitch: InvisibleStyle(badge: "Switch", category: "Switches"),
        ObjectWhat.trigger: InvisibleStyle(badge: "Trig", category: "Switches"),
        ObjectWhat.lgTrigger: InvisibleStyle(badge: "LgTrig", category: "Switches"),
        ObjectWhat.soundTrigger: InvisibleStyle(badge: "Sound", category: "Switches"),
        ObjectWhat.invisLight: InvisibleStyle(badge: "Light", category: "Lights"),
    ]

    static let entries: [Entry] = [
        // Blowers
        Entry(what: ObjectWhat.floorVent, name: "Floor Vent", category: "Blowers"),
        Entry(what: ObjectWhat.ceilingVent, name: "Ceiling Vent", category: "Blowers"),
        Entry(what: ObjectWhat.floorBlower, name: "Floor Blower", category: "Blowers"),
        Entry(what: ObjectWhat.ceilingBlower, name: "Ceiling Blower", category: "Blowers"),
        Entry(what: ObjectWhat.sewerGrate, name: "Sewer Grate", category: "Blowers"),
        Entry(what: ObjectWhat.leftFan, name: "Fan (Blows Left)", category: "Blowers"),
        Entry(what: ObjectWhat.rightFan, name: "Fan (Blows Right)", category: "Blowers"),
        Entry(what: ObjectWhat.taper, name: "Taper Candle", category: "Blowers"),
        Entry(what: ObjectWhat.candle, name: "Candle", category: "Blowers"),
        Entry(what: ObjectWhat.stubby, name: "Stubby Candle", category: "Blowers"),
        Entry(what: ObjectWhat.tiki, name: "Tiki Torch", category: "Blowers"),
        Entry(what: ObjectWhat.bbq, name: "BBQ Grill", category: "Blowers"),
        Entry(what: ObjectWhat.invisBlower, name: "Invisible Blower", category: "Blowers"),
        Entry(what: ObjectWhat.grecoVent, name: "Greco Vent", category: "Blowers"),
        Entry(what: ObjectWhat.sewerBlower, name: "Sewer Blower", category: "Blowers"),
        Entry(what: ObjectWhat.liftArea, name: "Lift Area", category: "Blowers"),
        // Furniture
        Entry(what: ObjectWhat.table, name: "Table", category: "Furniture"),
        Entry(what: ObjectWhat.shelf, name: "Shelf", category: "Furniture"),
        Entry(what: ObjectWhat.cabinet, name: "Cabinet", category: "Furniture"),
        Entry(what: ObjectWhat.filingCabinet, name: "Filing Cabinet", category: "Furniture"),
        Entry(what: ObjectWhat.wasteBasket, name: "Waste Basket", category: "Furniture"),
        Entry(what: ObjectWhat.milkCrate, name: "Milk Crate", category: "Furniture"),
        Entry(what: ObjectWhat.counter, name: "Counter", category: "Furniture"),
        Entry(what: ObjectWhat.dresser, name: "Dresser", category: "Furniture"),
        Entry(what: ObjectWhat.deckTable, name: "Deck Table", category: "Furniture"),
        Entry(what: ObjectWhat.stool, name: "Stool", category: "Furniture"),
        Entry(what: ObjectWhat.trunk, name: "Trunk", category: "Furniture"),
        Entry(what: ObjectWhat.invisObstacle, name: "Invisible Obstacle", category: "Furniture"),
        Entry(what: ObjectWhat.manhole, name: "Manhole", category: "Furniture"),
        Entry(what: ObjectWhat.books, name: "Books", category: "Furniture"),
        Entry(what: ObjectWhat.invisBounce, name: "Invisible Bounce", category: "Furniture"),
        // Bonuses
        Entry(what: ObjectWhat.redClock, name: "Red Clock (100)", category: "Prizes"),
        Entry(what: ObjectWhat.blueClock, name: "Blue Clock (300)", category: "Prizes"),
        Entry(what: ObjectWhat.yellowClock, name: "Yellow Clock (500)", category: "Prizes"),
        Entry(what: ObjectWhat.cuckoo, name: "Cuckoo Clock (1000)", category: "Prizes"),
        Entry(what: ObjectWhat.paper, name: "Extra Glider", category: "Prizes"),
        Entry(what: ObjectWhat.battery, name: "Battery", category: "Prizes"),
        Entry(what: ObjectWhat.bands, name: "Rubber Bands", category: "Prizes"),
        Entry(what: ObjectWhat.greaseRt, name: "Grease (Falls Right)", category: "Prizes"),
        Entry(what: ObjectWhat.greaseLf, name: "Grease (Falls Left)", category: "Prizes"),
        Entry(what: ObjectWhat.foil, name: "Foil", category: "Prizes"),
        Entry(what: ObjectWhat.invisBonus, name: "Invisible Bonus", category: "Prizes"),
        Entry(what: ObjectWhat.star, name: "Star", category: "Prizes"),
        Entry(what: ObjectWhat.sparkle, name: "Sparkle", category: "Prizes"),
        Entry(what: ObjectWhat.helium, name: "Helium", category: "Prizes"),
        Entry(what: ObjectWhat.slider, name: "Slider", category: "Prizes"),
        // Transport
        Entry(what: ObjectWhat.upStairs, name: "Stairs Up", category: "Transport"),
        Entry(what: ObjectWhat.downStairs, name: "Stairs Down", category: "Transport"),
        Entry(what: ObjectWhat.mailboxLf, name: "Mailbox (Left)", category: "Transport"),
        Entry(what: ObjectWhat.mailboxRt, name: "Mailbox (Right)", category: "Transport"),
        Entry(what: ObjectWhat.floorTrans, name: "Floor Duct", category: "Transport"),
        Entry(what: ObjectWhat.ceilingTrans, name: "Ceiling Duct", category: "Transport"),
        Entry(what: ObjectWhat.doorInLf, name: "Door In (Left)", category: "Transport"),
        Entry(what: ObjectWhat.doorInRt, name: "Door In (Right)", category: "Transport"),
        Entry(what: ObjectWhat.doorExRt, name: "Door Exit (Right)", category: "Transport"),
        Entry(what: ObjectWhat.doorExLf, name: "Door Exit (Left)", category: "Transport"),
        Entry(what: ObjectWhat.windowInLf, name: "Window In (Left)", category: "Transport"),
        Entry(what: ObjectWhat.windowInRt, name: "Window In (Right)", category: "Transport"),
        Entry(what: ObjectWhat.windowExRt, name: "Window Exit (Right)", category: "Transport"),
        Entry(what: ObjectWhat.windowExLf, name: "Window Exit (Left)", category: "Transport"),
        Entry(what: ObjectWhat.invisTrans, name: "Invisible Transport", category: "Transport"),
        Entry(what: ObjectWhat.deluxeTrans, name: "Deluxe Transport", category: "Transport"),
        // Switches
        Entry(what: ObjectWhat.lightSwitch, name: "Light Switch", category: "Switches"),
        Entry(what: ObjectWhat.machineSwitch, name: "Machine Switch", category: "Switches"),
        Entry(what: ObjectWhat.thermostat, name: "Thermostat", category: "Switches"),
        Entry(what: ObjectWhat.powerSwitch, name: "Power Switch", category: "Switches"),
        Entry(what: ObjectWhat.knifeSwitch, name: "Knife Switch", category: "Switches"),
        Entry(what: ObjectWhat.invisSwitch, name: "Invisible Switch", category: "Switches"),
        Entry(what: ObjectWhat.trigger, name: "Trigger", category: "Switches"),
        Entry(what: ObjectWhat.lgTrigger, name: "Large Trigger", category: "Switches"),
        Entry(what: ObjectWhat.soundTrigger, name: "Sound Trigger", category: "Switches"),
        // Lights
        Entry(what: ObjectWhat.ceilingLight, name: "Ceiling Light", category: "Lights"),
        Entry(what: ObjectWhat.lightBulb, name: "Light Bulb", category: "Lights"),
        Entry(what: ObjectWhat.tableLamp, name: "Table Lamp", category: "Lights"),
        Entry(what: ObjectWhat.hipLamp, name: "Hip Lamp", category: "Lights"),
        Entry(what: ObjectWhat.decoLamp, name: "Deco Lamp", category: "Lights"),
        Entry(what: ObjectWhat.flourescent, name: "Fluorescent Light", category: "Lights"),
        Entry(what: ObjectWhat.trackLight, name: "Track Light", category: "Lights"),
        Entry(what: ObjectWhat.invisLight, name: "Invisible Light", category: "Lights"),
        // Appliances
        Entry(what: ObjectWhat.shredder, name: "Shredder", category: "Appliances"),
        Entry(what: ObjectWhat.toaster, name: "Toaster", category: "Appliances"),
        Entry(what: ObjectWhat.macPlus, name: "Mac Plus", category: "Appliances"),
        Entry(what: ObjectWhat.guitar, name: "Guitar", category: "Appliances"),
        Entry(what: ObjectWhat.tv, name: "Television", category: "Appliances"),
        Entry(what: ObjectWhat.coffee, name: "Coffee Maker", category: "Appliances"),
        Entry(what: ObjectWhat.outlet, name: "Outlet", category: "Appliances"),
        Entry(what: ObjectWhat.vcr, name: "VCR", category: "Appliances"),
        Entry(what: ObjectWhat.stereo, name: "Stereo", category: "Appliances"),
        Entry(what: ObjectWhat.microwave, name: "Microwave", category: "Appliances"),
        Entry(what: ObjectWhat.cinderBlock, name: "Cinder Block", category: "Appliances"),
        Entry(what: ObjectWhat.flowerBox, name: "Flower Box", category: "Appliances"),
        Entry(what: ObjectWhat.cds, name: "CDs", category: "Appliances"),
        Entry(what: ObjectWhat.customPict, name: "Custom Picture", category: "Appliances"),
        // Enemies
        Entry(what: ObjectWhat.balloon, name: "Balloon", category: "Enemies"),
        Entry(what: ObjectWhat.copterLf, name: "Copter (Drifts Left)", category: "Enemies"),
        Entry(what: ObjectWhat.copterRt, name: "Copter (Drifts Right)", category: "Enemies"),
        Entry(what: ObjectWhat.dartLf, name: "Dart (Flies Left)", category: "Enemies"),
        Entry(what: ObjectWhat.dartRt, name: "Dart (Flies Right)", category: "Enemies"),
        Entry(what: ObjectWhat.ball, name: "Bouncing Ball", category: "Enemies"),
        Entry(what: ObjectWhat.drip, name: "Water Drip", category: "Enemies"),
        Entry(what: ObjectWhat.fish, name: "Fish Bowl", category: "Enemies"),
        Entry(what: ObjectWhat.cobweb, name: "Cobweb", category: "Enemies"),
        // Clutter
        Entry(what: ObjectWhat.ozma, name: "Ozma Poster", category: "Clutter"),
        Entry(what: ObjectWhat.mirror, name: "Mirror", category: "Clutter"),
        Entry(what: ObjectWhat.mousehole, name: "Mousehole", category: "Clutter"),
        Entry(what: ObjectWhat.fireplace, name: "Fireplace", category: "Clutter"),
        Entry(what: ObjectWhat.flower, name: "Flower", category: "Clutter"),
        Entry(what: ObjectWhat.wallWindow, name: "Wall Window", category: "Clutter"),
        Entry(what: ObjectWhat.bear, name: "Teddy Bear", category: "Clutter"),
        Entry(what: ObjectWhat.calendar, name: "Calendar", category: "Clutter"),
        Entry(what: ObjectWhat.vase1, name: "Vase 1", category: "Clutter"),
        Entry(what: ObjectWhat.vase2, name: "Vase 2", category: "Clutter"),
        Entry(what: ObjectWhat.bulletin, name: "Bulletin Board", category: "Clutter"),
        Entry(what: ObjectWhat.cloud, name: "Cloud", category: "Clutter"),
        Entry(what: ObjectWhat.faucet, name: "Faucet", category: "Clutter"),
        Entry(what: ObjectWhat.rug, name: "Rug", category: "Clutter"),
        Entry(what: ObjectWhat.chimes, name: "Wind Chimes", category: "Clutter"),
    ]

    static func name(for what: Int16) -> String {
        entries.first { $0.what == what }?.name ?? "Object 0x\(String(what, radix: 16))"
    }

    static let categories: [String] = [
        "Blowers", "Furniture", "Prizes", "Transport", "Switches",
        "Lights", "Appliances", "Enemies", "Clutter",
    ]

    static func defaultObject(what: Int16) -> HouseObject {
        let center = QDPoint(v: 150, h: 230)
        let data: ObjectData
        guard let category = ObjectCategory(what: what) else {
            return HouseObject(what: what, data: .furniture(bounds: QDRect(x: 220, y: 140, width: 64, height: 64), pict: 0))
        }
        switch category {
        case .blower:
            if what == ObjectWhat.liftArea {
                // LiftArea: distance = width, tall * 2 = height (64x64 default)
                data = .blower(topLeft: center, distance: 64, initial: 1, state: 1, vector: 1, tall: 32)
            } else {
                data = .blower(topLeft: center, distance: 64, initial: 1, state: 1, vector: 1, tall: 8)
            }
        case .furniture:
            var size = SrcRects.object[what] ?? QDRect(x: 0, y: 0, width: 64, height: 64)
            size = QDRect(x: 220, y: 140, width: size.width, height: size.height)
            data = .furniture(bounds: size, pict: 0)
        case .bonus:
            data = .bonus(topLeft: center, length: 64, points: 500, state: 1, initial: 1)
        case .transport:
            if what == ObjectWhat.deluxeTrans {
                // Classic ObjectAdd.c:469-472: 0x1010 = 64x64, high nibble 0x10 = initial ON, low nibble 0x01 = active ON
                data = .transport(topLeft: center, tall: 0x1010, where_: -1, who: 255, wide: 0x11)
            } else if what == ObjectWhat.invisTrans {
                data = .transport(topLeft: center, tall: 64, where_: -1, who: 255, wide: 0)
            } else {
                data = .transport(topLeft: center, tall: 64, where_: -1, who: 255, wide: 0)
            }
        case .switchObj:
            if what == ObjectWhat.soundTrigger {
                data = .switchObj(topLeft: center, delay: 0, where_: 3000, who: 255, type: UInt8(GC.toggle))
            } else if what == ObjectWhat.trigger || what == ObjectWhat.lgTrigger {
                data = .switchObj(topLeft: center, delay: 0, where_: -1, who: 255, type: UInt8(GC.oneShot))
            } else {
                data = .switchObj(topLeft: center, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle))
            }
        case .light:
            data = .light(topLeft: center, length: 64, byte0: 0, byte1: 0, initial: 1, state: 1)
        case .appliance:
            if what == ObjectWhat.customPict {
                data = .appliance(topLeft: center, height: 3000, byte0: 0, delay: 0, initial: 1, state: 1)
            } else {
                data = .appliance(topLeft: center, height: 64, byte0: 0, delay: 10, initial: 1, state: 1)
            }
        case .enemy:
            data = .enemy(topLeft: center, length: 64, delay: 10, byte0: 0, initial: 1, state: 1)
        case .clutter:
            var size = SrcRects.object[what] ?? QDRect(x: 0, y: 0, width: 64, height: 64)
            size = QDRect(x: 220, y: 140, width: size.width, height: size.height)
            data = .clutter(bounds: size, pict: 0)
        }
        return HouseObject(what: what, data: data)
    }
}
