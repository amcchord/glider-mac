import AppKit
import Combine
import CoreGraphics
import Foundation
import UniformTypeIdentifiers

/// Model for the house editor: an editable house, a current room, a selected
/// object, and a live room preview rendered with the game's own renderer.
final class EditorModel: ObservableObject {
    let bundle: HouseBundle
    let sprites: SpriteStore
    var rt: HouseRuntime

    @Published var roomIndex: Int = 0
    @Published var selectedObject: Int? = nil
    @Published var preview: CGImage?
    @Published var isDirty = false
    @Published var statusMessage = ""

    private var renderer: GamePlay

    init?(bundle: HouseBundle) {
        self.bundle = bundle
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        var boundsRes: [Int: [Int]] = [:]
        if let boundsURL = bundle.boundsURL,
           let boundsData = try? Data(contentsOf: boundsURL),
           let dict = try? JSONSerialization.jsonObject(with: boundsData) as? [String: [Int]] {
            for (key, value) in dict {
                if let id = Int(key) {
                    boundsRes[id] = value
                }
            }
        }
        let mainImages = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets").appendingPathComponent("Images")
        let houseImages = bundle.imagesURL
        let sprites = SpriteStore(resolve: { id in
            if let houseImages {
                let url = houseImages.appendingPathComponent("\(id).png")
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
            let url = mainImages.appendingPathComponent("\(id).png")
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            return nil
        })
        self.sprites = sprites
        let runtime = HouseRuntime(house: house, boundsResource: boundsRes) { id in
            sprites.pictExists(id)
        }
        if FileManager.default.fileExists(atPath: bundle.url.appendingPathComponent("g4music.wav").path) {
            applyGlider4Overrides(runtime, bundle: bundle)
        }
        self.rt = runtime
        renderer = GamePlay(rt: runtime, sprites: sprites)
        roomIndex = runtime.firstRoomNumber()
        if roomIndex < 0 {
            roomIndex = 0
        }
        refreshPreview()
    }

    var house: House {
        get { rt.house }
        set {
            rt.house = newValue
            isDirty = true
        }
    }

    var currentRoom: Room? {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return nil }
        return rt.house.rooms[roomIndex]
    }

    func setRoom(_ index: Int) {
        guard index >= 0, index < rt.numberOfRooms else { return }
        roomIndex = index
        selectedObject = nil
        refreshPreview()
    }

    func refreshPreview() {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else {
            preview = nil
            return
        }
        // Render with the play renderer for a faithful preview.
        renderer = GamePlay(rt: rt, sprites: sprites)
        renderer.isGlider4Era = !rt.objectRectOverrides.isEmpty
        renderer.forceThisRoom(roomIndex)
        renderer.determineRoomOpenings()
        renderer.drawLocale()
        preview = renderer.workMap.makeImage()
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

    // MARK: - Edits

    func updateObject(_ index: Int, _ mutate: (inout HouseObject) -> Void) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              index >= 0, index < GC.maxRoomObs,
              var obj = rt.house.rooms[roomIndex].objects[index] else { return }
        let old = obj
        let oldRect = objectRect(index)
        mutate(&obj)
        rt.house.rooms[roomIndex].objects[index] = obj
        if let oldRect, let newRect = objectRect(index), rt.glider4Rooms.indices.contains(roomIndex),
           var original = rt.glider4Rooms[roomIndex].objects[index] {
            // The 1991 collision shape and the far end of an air column
            // are stored separately from the PRO drawing object.
            let dx = Int(newRect.left) - Int(oldRect.left)
            let dy = Int(newRect.top) - Int(oldRect.top)
            original.bounds.offset(dh: dx, dv: dy)
            original.bounds.right = Int16(clamping: Int(original.bounds.right) + newRect.width - oldRect.width)
            original.bounds.bottom = Int16(clamping: Int(original.bounds.bottom) + newRect.height - oldRect.height)
            if case let .blower(_, before, _, _, _, _) = old.data,
               case let .blower(_, after, _, _, _, _) = obj.data {
                let change = Int(after) - Int(before)
                switch original.objectIs {
                case 8, 11: original.amount += dy - change
                case 9, 10: original.amount += dy + change
                case 12: original.amount += dx - change
                case 13: original.amount += dx + change
                default: break
                }
            }
            rt.glider4Rooms[roomIndex].objects[index] = original
        }
        rt.house.rooms[roomIndex].objectsDidChange()
        isDirty = true
        refreshPreview()
    }

    func moveObject(_ index: Int, dh: Int, dv: Int) {
        updateObject(index) { obj in
            obj.data = Self.offsetData(obj.data, dh: dh, dv: dv)
        }
    }

    static func offsetData(_ data: ObjectData, dh: Int, dv: Int) -> ObjectData {
        func moved(_ p: QDPoint) -> QDPoint {
            QDPoint(v: Int16(Int(p.v) + dv), h: Int16(Int(p.h) + dh))
        }
        switch data {
        case let .blower(topLeft, distance, initial, state, vector, tall):
            return .blower(topLeft: moved(topLeft), distance: distance, initial: initial, state: state, vector: vector, tall: tall)
        case let .furniture(bounds, pict):
            return .furniture(bounds: bounds.offsetBy(dh: dh, dv: dv), pict: pict)
        case let .bonus(topLeft, length, points, state, initial):
            return .bonus(topLeft: moved(topLeft), length: length, points: points, state: state, initial: initial)
        case let .transport(topLeft, tall, where_, who, wide):
            return .transport(topLeft: moved(topLeft), tall: tall, where_: where_, who: who, wide: wide)
        case let .switchObj(topLeft, delay, where_, who, type):
            return .switchObj(topLeft: moved(topLeft), delay: delay, where_: where_, who: who, type: type)
        case let .light(topLeft, length, byte0, byte1, initial, state):
            return .light(topLeft: moved(topLeft), length: length, byte0: byte0, byte1: byte1, initial: initial, state: state)
        case let .appliance(topLeft, height, byte0, delay, initial, state):
            return .appliance(topLeft: moved(topLeft), height: height, byte0: byte0, delay: delay, initial: initial, state: state)
        case let .enemy(topLeft, length, delay, byte0, initial, state):
            return .enemy(topLeft: moved(topLeft), length: length, delay: delay, byte0: byte0, initial: initial, state: state)
        case let .clutter(bounds, pict):
            return .clutter(bounds: bounds.offsetBy(dh: dh, dv: dv), pict: pict)
        }
    }

    func deleteObject(_ index: Int) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms,
              index >= 0, index < GC.maxRoomObs else { return }
        rt.house.rooms[roomIndex].objects[index] = nil
        if rt.glider4Rooms.indices.contains(roomIndex) { rt.glider4Rooms[roomIndex].objects[index] = nil }
        rt.house.rooms[roomIndex].objectsDidChange()
        selectedObject = nil
        isDirty = true
        refreshPreview()
    }

    /// Add a new object of the given kind at a default location.
    func addObject(what: Int16) {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        guard let slot = rt.house.rooms[roomIndex].objects.firstIndex(where: { $0 == nil }) else {
            statusMessage = "This room already has \(GC.maxRoomObs) objects."
            return
        }
        let obj = ObjectCatalog.defaultObject(what: what)
        rt.house.rooms[roomIndex].objects[slot] = obj
        rt.house.rooms[roomIndex].objectsDidChange()
        selectedObject = slot
        isDirty = true
        refreshPreview()
    }

    // MARK: - Rooms

    func addRoom(floor: Int, suite: Int) {
        var room = Room(
            name: PascalString("Untitled Room", capacity: 28),
            bounds: 0, leftStart: 32, rightStart: 32, unusedByte: 0, visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 1, 1, 1, 1, 1, 7],
            floor: Int16(floor), suite: Int16(suite), openings: 0, numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: GC.maxRoomObs),
            rawObjectSlots: [])
        room.objectsDidChange()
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
            while rt.glider4Rooms.count <= roomIndex { rt.glider4Rooms.append(.init()) }
            rt.glider4Rooms[roomIndex] = .init()
        }
        selectedObject = nil
        isDirty = true
        refreshPreview()
    }

    func deleteCurrentRoom() {
        guard roomIndex >= 0, roomIndex < rt.numberOfRooms else { return }
        guard rt.house.rooms.indices.contains(where: { $0 != roomIndex && Int(rt.house.rooms[$0].suite) != GC.roomIsEmpty }) else {
            statusMessage = "Keep at least one room in the house."
            return
        }
        rt.house.rooms[roomIndex].suite = Int16(GC.roomIsEmpty)
        if Int(rt.house.firstRoom) == roomIndex {
            rt.house.firstRoom = Int16(rt.house.rooms.firstIndex { Int($0.suite) != GC.roomIsEmpty } ?? 0)
        }
        if let next = rt.house.rooms.firstIndex(where: { Int($0.suite) != GC.roomIsEmpty }) {
            roomIndex = next
        }
        selectedObject = nil
        isDirty = true
        refreshPreview()
    }

    // MARK: - Saving

    private var usesPackage: Bool { bundle.houseDataURL != bundle.url }

    @discardableResult
    func save(to url: URL) -> Bool {
        let data = HouseFile.write(rt.house)
        do {
            if usesPackage {
                var items = ["house.dat": FileWrapper(regularFileWithContents: data)]
                for name in ["images", "sounds", "bounds.json", "g4music.wav", "g4bass.wav"] {
                    let source = bundle.url.appendingPathComponent(name)
                    if FileManager.default.fileExists(atPath: source.path) {
                        items[name] = try FileWrapper(url: source, options: .immediate)
                    }
                }
                if !rt.glider4Rooms.isEmpty {
                    items["glider4.json"] = FileWrapper(regularFileWithContents: try JSONEncoder().encode(rt.glider4Rooms))
                }
                try FileWrapper(directoryWithFileWrappers: items).write(to: url, options: .atomic,
                                                                         originalContentsURL: nil)
            } else {
                try data.write(to: url, options: .atomic)
            }
            isDirty = false
            statusMessage = "Saved to \(url.lastPathComponent)"
            return true
        } catch {
            statusMessage = "Save failed: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = bundle.name
        panel.title = "Save House"
        if usesPackage {
            panel.allowedContentTypes = [UTType(exportedAs: "com.mcchord.glider.house-package", conformingTo: .package)]
            panel.message = "Save the house with its artwork, sounds, and room data."
        } else {
            panel.allowedContentTypes = [UTType(exportedAs: "com.mcchord.glider.house", conformingTo: .data)]
            panel.message = "Save in Glider PRO house format."
        }
        if panel.runModal() == .OK, let url = panel.url {
            return save(to: url)
        }
        return false
    }
}

/// Object palette metadata and sensible defaults for newly placed objects.
enum ObjectCatalog {
    struct Entry {
        let what: Int16
        let name: String
        let category: String
    }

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
            data = .blower(topLeft: center, distance: 64, initial: 1, state: 1, vector: 1, tall: 8)
        case .furniture:
            var size = SrcRects.object[what] ?? QDRect(x: 0, y: 0, width: 64, height: 64)
            size = QDRect(x: 220, y: 140, width: size.width, height: size.height)
            data = .furniture(bounds: size, pict: 0)
        case .bonus:
            data = .bonus(topLeft: center, length: 64, points: 500, state: 1, initial: 1)
        case .transport:
            data = .transport(topLeft: center, tall: 64, where_: -1, who: 255, wide: 32)
        case .switchObj:
            data = .switchObj(topLeft: center, delay: 0, where_: -1, who: 255, type: UInt8(GC.toggle))
        case .light:
            data = .light(topLeft: center, length: 64, byte0: 0, byte1: 0, initial: 1, state: 1)
        case .appliance:
            data = .appliance(topLeft: center, height: 64, byte0: 0, delay: 10, initial: 1, state: 1)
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
