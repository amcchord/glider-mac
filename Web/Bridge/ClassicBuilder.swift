import Foundation

// Keep the authored Pascal records, not the synthetic light, transports
// and paired stair objects created by the importer for play.
final class ClassicBuilder {
    typealias Room = Glider4Importer.G4Room
    typealias Object = Glider4Importer.G4Object

    // E-Globals, E-Initialize.srcRect and E-ObjectStuff.DragOffPalette.
    struct Tool {
        let id: Int
        let name: String
        let width: Int
        let height: Int
        var badge: String?
        init(_ id: Int, _ name: String, _ width: Int, _ height: Int, _ badge: String? = nil) {
            self.id = id
            self.name = name
            self.width = width
            self.height = height
            self.badge = badge
        }
    }
    static let groups = ["Furniture", "Air", "Bonuses", "Wall", "Animated", "Decor"]
    static let tools: [Tool] = [
        Tool(8,"Floor vent",48,13), Tool(9,"Ceiling vent",48,12), Tool(10,"Ceiling duct",48,13),
        Tool(11,"Candle",32,21), Tool(12,"Left fan",35,55), Tool(13,"Right fan",35,55),
        Tool(1,"Table",100,9), Tool(2,"Shelf",100,7), Tool(3,"Books",64,55),
        Tool(4,"Cabinet",100,60), Tool(5,"Exit",64,32,"Exit"), Tool(6,"Obstacle",64,32,"Wall"),
        Tool(16,"Alarm clock",32,29), Tool(17,"Extra glider",48,21), Tool(18,"Grease",32,29),
        Tool(19,"Hidden bonus",64,32,"Pts"), Tool(20,"Battery",16,26), Tool(21,"Rubber bands",32,23),
        Tool(24,"Light switch",18,26), Tool(25,"Outlet",32,25), Tool(26,"Thermostat",18,27),
        Tool(27,"Shredder",64,24), Tool(28,"Power switch",18,26), Tool(29,"Guitar",64,170),
        Tool(32,"Drip",16,13), Tool(33,"Toaster",38,27), Tool(34,"Ball",32,32),
        Tool(35,"Fish bowl",32,29), Tool(36,"Tea kettle",41,30), Tool(37,"Window",100,120),
        Tool(40,"Painting",102,93), Tool(41,"Mirror",64,128), Tool(42,"Wastebasket",63,71),
        Tool(43,"Mac Plus",45,58), Tool(44,"Up stairs",161,254), Tool(45,"Down stairs",161,254)
    ]

    struct State {
        var rooms: [Room]
        var index = 0
        var selection: Int?
        var room: Room {
            get { rooms[index] }
            set { rooms[index] = newValue }
        }
    }
    private(set) var state: State
    private var past = [State]()
    private var future = [State]()
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    init(vents: Bool) {
        state = State(rooms: [Self.starter("Entryway", vents: vents)])
    }

    // Only resume native editing if *everything*, including padding and
    // file links, survives a round trip. Other imports keep the ZIP workflow.
    init?(parts: [Data]) {
        var all = [Room]()
        for (index, data) in parts.enumerated() {
            guard let raw = try? Glider4Importer.parseRooms(data),
                  let info = try? Glider4Importer.fileInfo(data),
                  raw.count == 40 || index == parts.count-1,
                  info.firstFile.isEmpty == (index == 0),
                  info.nextFile.isEmpty == (index == parts.count-1) else { return nil }
            var rooms = Array(raw.rooms.prefix(raw.count))
            for i in rooms.indices {
                guard (0...16).contains(rooms[i].numberOfObjects) else { return nil }
                rooms[i].objects = Array(rooms[i].objects.prefix(rooms[i].numberOfObjects))
                guard rooms[i].objects.allSatisfy({ o in Self.tools.contains { $0.id == o.objectIs } }) else { return nil }
            }
            guard Self.encode(rooms, next: info.nextFile, first: info.firstFile) == data else { return nil }
            all += rooms
        }
        state = State(rooms: all)
    }

    struct Part: Encodable {
        let name: String
        let data: Data
    }

    static func parts(_ rooms: [Room], name: String) -> [Part] {
        let stem = EditorModel.sanitizeMacRoman(name, maxBytes: 28)
        let starts = Array(stride(from: 0, to: rooms.count, by: 40))
        let names = starts.map { start -> String in
            if start == 0 { return stem }
            return stem + " " + String(start/40 + 1)
        }
        return starts.enumerated().map { i, start in
            var next = "", first = ""
            if i+1 < names.count { next = names[i+1] }
            if i > 0 { first = names[0] }
            let slice = Array(rooms[start..<min(start+40,rooms.count)])
            return Part(name: names[i], data: encode(slice, next: next, first: first))
        }
    }

    static func encode(_ rooms: [Room], next: String, first: String) -> Data {
        func flag(_ value: Bool) -> UInt8 {
            if value { return 1 }
            return 0
        }
        var w = BinaryWriter()
        w.s16(0x0100)
        w.s16(Int16(rooms.count))
        // Timestamp, high scores and custom picture filename.
        w.bytes([UInt8](repeating: 0, count: 1198))
        PascalString(next, capacity: 34).write(&w)
        PascalString(first, capacity: 34).write(&w)
        for r in rooms {
            PascalString(r.name, capacity: 25).write(&w)
            w.u8(0)
            w.s16(Int16(r.objects.count))
            w.s16(Int16(r.backPictID))
            for tile in r.tileOrder { w.s16(Int16(tile)) }
            w.u8(flag(r.leftOpen))
            w.u8(flag(r.rightOpen))
            w.s16(Int16(r.animateKind))
            w.s16(Int16(r.animateNumber))
            w.s32(Int32(r.animateDelay))
            w.s16(Int16(r.conditionCode))
            for o in r.objects {
                w.s16(Int16(o.objectIs))
                o.bounds.write(&w)
                w.s16(Int16(clamping: o.amount))
                w.s16(Int16(clamping: o.extra))
                w.u8(flag(o.isOn))
                w.u8(0)
            }
            w.bytes([UInt8](repeating: 0, count: (16 - r.objects.count) * 16))
        }
        w.bytes([UInt8](repeating: 0, count: (40 - rooms.count) * 314))
        return Data(w.data)
    }

    static func starter(_ name: String, vents: Bool) -> Room {
        var r = Room(name: name, backPictID: 200, rightOpen: true)
        if vents {
            r.objects = [136, 364].map { x in
                Object(objectIs: 8, bounds: QDRect(x: x-24, y: 325, width: 48, height: 13), amount: 44)
            }
        }
        return r
    }

    // Work in the 512×322 playfield and translate to Pascal's 342px screen
    // only at the boundary. Vents and stairs slide on a fixed horizontal rail.
    static func positioned(_ input: Object, left: Int, top: Int) -> Object {
        var o = input
        let w = o.bounds.width, h = o.bounds.height
        let x = min(512-w, max(0, left))
        var y = min(325-h, max(24, top - Glider4Importer.vShift))
        switch o.objectIs {
        case 8: y = 325
        case 9,10: y = 24
        case 44,45: y = 54
        default: break
        }
        let dx = x - Int(o.bounds.left), dy = y - Int(o.bounds.top)
        switch o.objectIs {
        case 11: o.amount = max(24, min(y, o.amount + dy))
        case 12,13,18: o.amount = min(512, max(0, o.amount + dx))
        default: break
        }
        o.bounds = QDRect(x: x, y: y, width: w, height: h)
        return o
    }

    static func make(_ tool: Tool, x: Int, y: Int, room: Int) -> Object {
        let id = tool.id
        var o = Object(objectIs: id, bounds: QDRect(x: 0, y: 0, width: tool.width, height: tool.height))
        o = positioned(o, left: x-tool.width/2, top: y-tool.height/2)
        // E-ObjectStuff.SetUpFields: amount is an absolute endpoint for
        // airflow and travel, not a distance as in the PRO inspector.
        switch id {
        case 8,33,34,35: o.amount = 44
        case 5,44,45: o.amount = room % 40 + 1
        case 9,10,32: o.amount = 305
        case 11: o.amount = max(74, Int(o.bounds.top)-100)
        case 12: o.amount = max(0, Int(o.bounds.left)-100)
        case 13,18: o.amount = min(512, Int(o.bounds.right)+100)
        case 16,17,19: o.amount = 1000
        case 20: o.amount = 40
        case 21: o.amount = 10
        case 25,36: o.amount = 120
        default: break
        }
        o.isOn = [10,12,13,18,27].contains(id)
        if id == 10 { o.extra = room % 40 + 1 }
        if [32,33,35].contains(id) { o.extra = 120 }
        return o
    }

    static func rect(_ o: Object) -> QDRect {
        o.bounds.offsetBy(dh: 0, dv: Glider4Importer.vShift)
    }

    static func converted(_ rooms: [Room], name: String) throws -> (house: House, metadata: [Glider4Importer.RoomMetadata]) {
        try Glider4Importer.importHouseWithMetadata(parts(rooms, name: name).map(\.data), name: name)
    }

    // Maintain the authored 1-based room and switch destinations on delete.
    private func removeRoom(_ s: inout State) {
        let removed = s.index
        let count = s.rooms.count
        s.rooms.remove(at: s.index)
        s.index = min(s.index, s.rooms.count-1)
        for i in s.rooms.indices {
            for j in s.rooms[i].objects.indices {
                var o = s.rooms[i].objects[j]
                func rebase(_ local: Int) -> Int {
                    var old = i
                    if i >= removed { old += 1 }
                    var target = old / 40 * 40 + local - 1
                    if local == 0 || target >= count { return 0 }
                    if target == removed { return i % 40 + 1 }
                    if target > removed { target -= 1 }
                    return target - i / 40 * 40 + 1
                }
                if [5,44,45].contains(o.objectIs) { o.amount = rebase(o.amount) }
                if o.objectIs == 10 { o.extra = rebase(o.extra) }
                s.rooms[i].objects[j] = o
            }
        }
    }

    func edit(_ cmd: Command, in editor: EditorModel) throws {
        state.index = editor.roomIndex
        let id = cmd.id ?? -1, x = cmd.x ?? 0, y = cmd.y ?? 0
        var next = state
        next.selection = nil
        func reject(_ message: String) { editor.setStatus(message, isError: true) }
        switch cmd.op {
        case "undo":
            guard let previous = past.popLast() else { return }
            future.append(state)
            next = previous
        case "redo":
            guard let later = future.popLast() else { return }
            past.append(state)
            next = later
        case "room+":
            guard state.rooms.count < Glider4Importer.maximumLinkedRooms else {
                return reject("This house has reached the linked room limit.")
            }
            let title = EditorModel.sanitizeMacRoman(cmd.name ?? "Untitled Room", maxBytes: 24)
            var room = Self.starter(title, vents: cmd.vents == true)
            if cmd.connect == true {
                next.rooms[next.rooms.count-1].rightOpen = true
                room.leftOpen = true
            }
            next.index = next.rooms.count
            next.rooms.append(room)
        case "room-":
            guard state.rooms.count > 1 else { return }
            removeRoom(&next)
            for r in next.rooms {
                for o in r.objects {
                    var dest = 0
                    if [5,44,45].contains(o.objectIs) { dest = o.amount }
                    if o.objectIs == 10 { dest = o.extra }
                    if !(0...80).contains(dest) {
                        return reject("Change the links that would cross a file boundary before deleting this room.")
                    }
                }
            }
        case "name": next.room.name = EditorModel.sanitizeMacRoman(cmd.text ?? "", maxBytes: 24)
        case "left": next.room.leftOpen = x != 0
        case "right": next.room.rightOpen = x != 0
        case "condition": next.room.conditionCode = min(2,max(0,x))
        case "background": next.room.backPictID = min(209,max(200,id-2800))
        case "tile":
            guard (0..<8).contains(id) else { return }
            next.room.tileOrder[id] = min(7,max(0,x))
        case "hazard":
            next.room.animateKind = min(2,max(-1,id))
            next.room.animateNumber = min(16,max(0,x))
            next.room.animateDelay = min(32767,max(0,y))
        case "add":
            guard let tool = Self.tools.first(where: { $0.id == id }) else { return }
            next.selection = next.room.objects.count
            next.room.objects.append(Self.make(tool, x: cmd.x ?? 256, y: cmd.y ?? 161, room: next.index))
        case "move","delete","duplicate","amount","extra","power","size":
            guard next.room.objects.indices.contains(id) else { return reject("Select an object.") }
            state.selection = id
            next.selection = id
            var o = next.room.objects[id]
            let r = Self.rect(o)
            switch cmd.op {
            case "move":
                o = Self.positioned(o, left: Int(r.left)+x, top: Int(r.top)+y)
            case "amount": o.amount = min(32767,max(0,x))
            case "extra": o.extra = min(32767,max(0,x))
            case "power": o.isOn = x != 0
            case "size":
                o.bounds = QDRect(x: Int(o.bounds.left), y: Int(o.bounds.top),
                                  width: max(4,min(512-Int(o.bounds.left),x)),
                                  height: max(4,min(325-Int(o.bounds.top),y)))
            case "duplicate":
                next.selection = next.room.objects.count
                next.room.objects.append(Self.positioned(o, left: Int(r.left)+16, top: Int(r.top)+16))
            default:
                next.selection = nil
                next.room.objects.remove(at: id)
                for j in next.room.objects.indices where next.room.objects[j].objectIs == 28 {
                    let target = next.room.objects[j].amount
                    if target == id+1 { next.room.objects[j].amount = 0 }
                    if target > id+1 { next.room.objects[j].amount -= 1 }
                }
            }
            if cmd.op != "delete" { next.room.objects[id] = o }
        default: return
        }
        guard next.room.objects.count <= 16 else { return reject("Glider 4 allows 16 objects per room.") }
        // Stairs need a second slot for the trigger. Reserve one slot for
        // the implicit light and one for a possible final-room exit.
        let stairs = next.room.objects.filter { [44,45].contains($0.objectIs) }.count
        if next.room.objects.count + stairs > GC.maxRoomObs - 2 {
            return reject("Not enough space for the stair triggers. Remove an object or stair first.")
        }
        let result = try Self.converted(next.rooms, name: editor.displayName)
        if cmd.op != "undo" && cmd.op != "redo" {
            past.append(state)
            if past.count > 50 { past.removeFirst() }
            future.removeAll()
        }
        state = next
        editor.rt.house = result.house
        editor.rt.glider4Rooms = result.metadata
        editor.rebuildRoomLookup()
        editor.setRoom(next.index)
        editor.selectedObject = next.selection
    }
}
