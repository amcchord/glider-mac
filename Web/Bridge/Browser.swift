import Foundation

// JS writes one JSON command into linear memory; the reply is consumed
// synchronously before returning. No filesystem or network APIs in WASM.
private var inbox: UnsafeMutableRawPointer?
private var length = 0
@_cdecl("reserve")
public func reserve(_ size: Int32) -> Int32 {
    inbox?.deallocate()
    length = Int(size)
    inbox = .allocate(byteCount: length, alignment: 8)
    return Int32(truncatingIfNeeded: Int(bitPattern: inbox))
}

private func answer<T: Encodable>(_ value: T) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    _ = data.withUnsafeBytes { brush(22, Int(bitPattern: $0.baseAddress), data.count) }
}

private var document: EditorModel?
private var classic: ClassicBuilder?
private var mapPreview: EditorModel?
private var objectPreview: EditorModel?
private var dragPreview: EditorModel?
private var game: GamePlay?
private var bounds: [Int: [Int]] = [:]
private var picture = ""

struct Command: Decodable {
    let op: String
    var classic: Bool?
    var name: String?
    var text: String?
    var x: Int?
    var y: Int?
    var id: Int?
    var connect: Bool?
    var vents: Bool?
    var bytes: [UInt8]?
    var parts: [Data]?
    var sidecar: Data?
    var bounds: [String: [Int]]?
    fileprivate var checkpoint: Checkpoint?
}

private struct Export: Encodable {
    let data: Data
    let sidecar: Data?
}

private struct Checkpoint: Codable {
    let data: Data
    let room: Int
    let dest: QDRect
    let entry: QDRect
    let left: Bool
    let lives: Int
    let score: Int
    let bands: Int
    let energy: Int
    let foil: Int
    let side: Int
    let fromLeft: Bool
    let loops: Int
}

private struct Item: Encodable {
    let id: Int16
    let name: String
    let group: String
    let hidden: String?
}

private struct ObjectView: Encodable {
    let slot: Int
    let id: Int16
    let name: String
    let rect: QDRect?
    let data: ObjectData?
    var original: Glider4Importer.G4Object?
    let bytes: [UInt8]
    let links: Bool
    let room: Int
    let target: Int
}

private struct RoomView: Encodable {
    let id: Int
    let name: String
    let floor: Int16
    let suite: Int16
    let exits: [Bool]
}

private struct ViewState: Encodable {
    let name: String
    let classic: Bool
    let native4: Bool
    let condition: Int?
    let hazard: [Int]?
    let room: Int
    let first: Int16
    let rooms: [RoomView]
    let objects: [ObjectView]
    let selected: Int?
    let background: Int16
    let tiles: [Int16]
    let starts: [UInt8]
    let openings: [Bool]
    let banner: String
    let trailer: String
    let start: QDPoint
    let undo: Bool
    let redo: Bool
    let message: String
    let error: Bool
}

private func describe(_ editor: EditorModel) {
    guard let room = editor.currentRoom else { return answer(["failure":"No room to display."]) }
    let rt = editor.rt
    let house = rt.house
    let rooms = house.rooms.enumerated().compactMap { index, r -> RoomView? in
        if Int(r.suite) == GC.roomIsEmpty { return nil }
        let sides = rt.openings(for: r)
        return RoomView(id: index, name: r.name.string, floor: r.floor, suite: r.suite,
                        exits: [sides.leftOpen, sides.topOpen, sides.rightOpen, sides.bottomOpen])
    }
    var objects = room.objects.enumerated().compactMap { slot, o -> ObjectView? in
        guard let o else { return nil }
        return ObjectView(slot: slot, id: o.what, name: editor.objectName(o),
                          rect: editor.objectRect(slot), data: o.data, bytes: HouseFile.encodeObject(o),
                          links: EditorModel.isLinkSource(o), room: rt.roomLinked(o), target: rt.objectLinked(o))
    }
    let authored = classic?.state.rooms[editor.roomIndex]
    if let authored {
        objects = authored.objects.enumerated().map { slot, o in
            let tool = ClassicBuilder.tools.first { $0.id == o.objectIs }
            return ObjectView(slot: slot, id: Int16(o.objectIs), name: tool?.name ?? "Object",
                              rect: ClassicBuilder.rect(o), data: nil, original: o, bytes: [],
                              links: false, room: -1, target: -1)
        }
    }
    let walls = rt.openings(for: room)
    if let preview = editor.preview { brush(27, preview.handle) }
    answer(ViewState(name: editor.displayName, classic: rt.isGlider4Era,
                     native4: authored != nil, condition: authored?.conditionCode,
                     hazard: authored.map { [$0.animateKind, $0.animateNumber, $0.animateDelay] },
                     room: editor.roomIndex, first: house.firstRoom, rooms: rooms, objects: objects,
                     selected: editor.selectedObject, background: room.background, tiles: room.tiles,
                     starts: [room.leftStart, room.rightStart],
                     openings: [walls.leftOpen, walls.topOpen, walls.rightOpen, walls.bottomOpen],
                     banner: house.banner.string, trailer: house.trailer.string, start: house.initial,
                     undo: classic?.canUndo ?? editor.canUndo, redo: classic?.canRedo ?? editor.canRedo,
                     message: editor.statusMessage, error: editor.isStatusError))
}

private func open(_ command: Command) throws -> EditorModel {
    let name = command.name ?? "New house"
    var resources = [Int: [Int]]()
    for (key, values) in command.bounds ?? [:] {
        if let id = Int(key) { resources[id] = values }
    }
    var meta = Glider4Importer.HouseMetadata(rooms: [])
    classic = nil
    guard let parts = command.parts, let data = parts.first else {
        picture = ""
        bounds = [:]
        if command.classic == true {
            let builder = ClassicBuilder(vents: command.vents == true)
            let result = try ClassicBuilder.converted(builder.state.rooms, name: name)
            classic = builder
            return EditorModel(newHouse: result.house, name: name, metadata: result.metadata)
        }
        return .newHouse(name: name, openRight: true, vents: command.vents == true)
    }
    let house: House
    if Glider4Importer.looksLikeGlider4House(data) {
        let imported = try Glider4Importer.importHouseWithMetadata(parts, name: name)
        house = imported.house
        meta.rooms = imported.metadata
        meta.pictFile = try Glider4Importer.fileInfo(data).pictFile
        classic = ClassicBuilder(parts: parts)
    } else {
        house = try HouseFile.read(data)
        if let sidecar = command.sidecar {
            meta = try JSONDecoder().decode(Glider4Importer.HouseMetadata.self, from: sidecar)
            guard meta.rooms.count == house.rooms.count else { throw HouseFileError.truncated }
        }
    }
    guard house.rooms.contains(where: { Int($0.suite) != GC.roomIsEmpty }) else {
        throw HouseFileError.corruptHeader("No rooms")
    }
    bounds = resources
    picture = meta.pictFile
    return EditorModel(newHouse: house, name: name, bounds: resources, metadata: meta.rooms)
}

private struct Target: Encodable {
    let slot: Int
    let name: String
}

// Render thumbnails offscreen. Browsing the map or palette must never move
// the edit selection, mutate a draft or add to the user's undo history.
private func thumbnail(_ editor: EditorModel, room: Int) {
    guard editor.house.rooms.indices.contains(room),
          Int(editor.house.rooms[room].suite) != GC.roomIsEmpty else { return }
    if mapPreview == nil {
        mapPreview = EditorModel(newHouse: editor.house, name: "", bounds: bounds, metadata: editor.rt.glider4Rooms)
    }
    guard let sample = mapPreview else { return }
    sample.rt.house = editor.house
    sample.rt.glider4Rooms = editor.rt.glider4Rooms
    sample.setRoom(room)
    if let image = sample.preview { brush(30, image.handle) }
    answer(true)
}

private func objectIcon(_ id: Int) {
    guard let what = Int16(exactly: id), ObjectCatalog.entries.contains(where: { $0.what == what }) else { return }
    if objectPreview == nil { objectPreview = .newHouse() }
    guard let sample = objectPreview else { return }
    var item = ObjectCatalog.defaultObject(what: what)
    let size = SrcRects.object[what] ?? .zero
    item.data = EditorModel.offsetData(item.data, dh: -size.width / 2, dv: -size.height / 2)
    sample.rt.house.rooms[0].objects[0] = item
    sample.rt.house.rooms[0].objectsDidChange()
    sample.refreshPreview()
    guard let image = sample.preview, let rect = sample.objectRect(0) else { return }
    brush(30, image.handle)
    answer(rect)
}

// Draw only the current room in an isolated model. A cancelled gesture
// must not affect the draft, undo, room thumbnails or test flight.
private func previewPosition(_ cmd: Command, _ e: EditorModel) throws {
    let id = cmd.id ?? -1, x = cmd.x ?? 256, y = cmd.y ?? 161
    var house = e.house
    var metadata = e.rt.glider4Rooms
    var room = e.roomIndex
    let rect: QDRect
    if let classic {
        var r = classic.state.rooms[room]
        let o: ClassicBuilder.Object
        if cmd.op == "previewMove" {
            guard r.objects.indices.contains(id) else { return }
            let start = ClassicBuilder.rect(r.objects[id])
            o = ClassicBuilder.positioned(r.objects[id], left: Int(start.left)+x, top: Int(start.top)+y)
            r.objects[id] = o
        } else {
            guard let tool = ClassicBuilder.tools.first(where: { $0.id == id }) else { return }
            if cmd.op == "icon" { r = ClassicBuilder.starter("", vents: false) }
            guard r.objects.count < 16 else { return }
            o = ClassicBuilder.make(tool, x: x, y: y, room: room)
            r.objects.append(o)
        }
        rect = ClassicBuilder.rect(o)
        (house,metadata) = try ClassicBuilder.converted([r], name: "")
        room = 0
    } else {
        let slot: Int
        if cmd.op == "previewMove" {
            guard let start = e.objectRect(id) else { return }
            slot = id
            rect = start.offsetBy(dh: x, dv: y)
            guard var obj = house.rooms[room].objects[slot] else { return }
            obj.data = EditorModel.offsetData(obj.data, dh: x, dv: y)
            house.rooms[room].objects[slot] = obj
            if metadata.indices.contains(room), var original = metadata[room].objects[slot] {
                original.bounds.offset(dh: x, dv: y)
                metadata[room].objects[slot] = original
            }
        } else {
            guard let what = Int16(exactly: id), ObjectCatalog.entries.contains(where: { $0.what == what }),
                  let free = house.rooms[room].objects.firstIndex(where: { $0 == nil }) else { return }
            slot = free
            var obj = ObjectCatalog.defaultObject(what: what)
            let start = e.rt.objectRect(obj)
            let dx = x - Int(start.left) - start.width/2, dy = y - Int(start.top) - start.height/2
            obj.data = EditorModel.offsetData(obj.data, dh: dx, dv: dy)
            rect = start.offsetBy(dh: dx, dv: dy)
            house.rooms[room].objects[slot] = obj
        }
        house.rooms[room].objectsDidChange()
    }
    if dragPreview == nil {
        dragPreview = EditorModel(newHouse: house, name: "", bounds: bounds, metadata: metadata)
    }
    guard let sample = dragPreview else { return }
    sample.rt.house = house
    sample.rt.glider4Rooms = metadata
    let air = cmd.op != "icon" && e.showAirflow
    let dark = cmd.op != "icon" && e.previewDarkLighting
    if sample.showAirflow != air { sample.showAirflow = air }
    if sample.previewDarkLighting != dark { sample.previewDarkLighting = dark }
    sample.setRoom(room)
    if let image = sample.preview { brush(30, image.handle) }
    answer(rect)
}

private func edit(_ cmd: Command, _ e: EditorModel) throws {
    e.clearStatus()
    let x = cmd.x ?? 0
    let y = cmd.y ?? 0
    let id = cmd.id ?? -1
    if let classic {
        if cmd.op == "export" {
            return answer(["parts": ClassicBuilder.parts(classic.state.rooms, name: cmd.name ?? e.displayName)])
        }
        if !["room", "air", "dark", "stop"].contains(cmd.op) {
            try classic.edit(cmd, in: e)
            return describe(e)
        }
    }
    switch cmd.op {
    case "stop": game = nil
    case "room": e.setRoom(id)
    case "name": e.setRoomName(cmd.text ?? "")
    case "first": e.setFirstRoom(e.roomIndex)
    case "room+":
        _ = e.addRoom(floor: y, suite: x, name: cmd.name ?? "Untitled Room",
                      lit: true, vents: cmd.vents == true, connect: cmd.connect == true)
    case "room-": e.deleteCurrentRoom()
    case "house": e.setHouseInfo(banner: cmd.name ?? "", trailer: cmd.text ?? "", initialH: x, initialV: y)
    case "background": e.setRoomBackground(id)
    case "starts": e.setEntryStarts(left: x, right: y)
    case "tile": e.setTile(column: id, value: x)
    case "left": e.setLeftWallOpen(x != 0)
    case "top": e.setTopOpen(x != 0)
    case "right": e.setRightWallOpen(x != 0)
    case "bottom": e.setBottomOpen(x != 0)
    case "air": e.showAirflow = x != 0
    case "dark": e.previewDarkLighting = x != 0
    case "undo": e.undo()
    case "redo": e.redo()
    case "add":
        guard let what = Int16(exactly: id), ObjectCatalog.entries.contains(where: { $0.what == what }) else { break }
        e.addObject(what: what)
        if !e.isStatusError, let slot = e.selectedObject, cmd.x != nil, let rect = e.objectRect(slot) {
            e.moveObject(slot, dh: x - Int(rect.left) - rect.width / 2,
                         dv: y - Int(rect.top) - rect.height / 2, recordUndo: false)
        }
    case "move", "delete", "duplicate", "object", "targets", "link":
        guard (0..<GC.maxRoomObs).contains(id), let object = e.currentRoom?.objects[id] else {
            return answer(["failure":"Select an object."])
        }
        e.selectedObject = id
        switch cmd.op {
        case "move": e.moveObject(id, dh: x, dv: y)
        case "delete": e.deleteObject(id)
        case "duplicate": e.duplicateSelectedObject()
        case "object":
            guard let bytes = cmd.bytes, bytes.count == 12,
                  let changed = try HouseFile.decodeObject(bytes), changed.what == object.what else {
                return answer(["failure":"Invalid object settings."])
            }
            e.updateObject(id) { $0 = changed }
        default:
            var targets: [Target] = []
            var combo: Int16 = -1
            var who: UInt8 = 255
            if e.rt.house.rooms.indices.contains(x) {
                let destination = e.rt.house.rooms[x]
                let kinds = EditorModel.validTargetKinds(for: object.what, sameRoom: x == e.roomIndex)
                for (slot, item) in destination.objects.enumerated() {
                    if let item, kinds.contains(item.what), !(x == e.roomIndex && slot == id) {
                        targets.append(Target(slot: slot, name: e.objectName(item)))
                    }
                }
                if cmd.op == "link" {
                    guard targets.contains(where: { $0.slot == y }),
                          let packed = Int16(exactly: e.packFloorSuite(floor: Int(destination.floor), suite: Int(destination.suite))) else {
                        return answer(["failure":"Choose a compatible target."])
                    }
                    combo = packed
                    who = UInt8(y)
                }
            }
            if cmd.op == "targets" { return answer(targets) }
            e.updateObject(id) { item in
                switch item.data {
                case let .transport(p, h, _, _, w): item.data = .transport(topLeft: p, tall: h, where_: combo, who: who, wide: w)
                case let .switchObj(p, delay, _, _, type): item.data = .switchObj(topLeft: p, delay: delay, where_: combo, who: who, type: type)
                default: break
                }
            }
        }
    case "export":
        var sidecar: Data?
        if e.rt.isGlider4Era {
            sidecar = try JSONEncoder().encode(Glider4Importer.HouseMetadata(pictFile: picture, rooms: e.rt.glider4Rooms))
        }
        return answer(Export(data: HouseFile.write(e.house), sidecar: sidecar))
    default: break
    }
    describe(e)
}

private struct Status: Encodable {
    let title: String
    let room: Int
    let score: Int
    let lives: Int
    let energy: Int
    let bands: Int
    let foil: Int
    let stars: Int
    let x: Int16
    let y: Int16
    let state: String
}

// During the Glider 4 time bonus the engine has already entered the next
// room, but the outgoing picture and title are still on screen.
private var visibleRoom = 0
private func present(_ play: GamePlay) {
    brush(27, play.finalMap.handle, GC.scoreboardTall)
    if play.g4BonusPauseFrames == 0 { visibleRoom = play.thisRoomNumber }
    var state = "flying"
    if !play.playing {
        state = "lost"
        if case .wonHouse = play.outcome { state = "won" }
    }
    answer(Status(title: play.displayedRoomName, room: visibleRoom, score: play.displayedScore,
                  lives: play.mortals, energy: play.batteryTotal, bands: play.bandsTotal, foil: play.foilTotal,
                  stars: play.numStarsRemaining, x: play.theGlider.dest.left, y: play.theGlider.dest.top, state: state))
}

@_cdecl("step")
public func step(_ bits: Int32) {
    guard let play = game else { return }
    play.input = GameInput(leftHeld: bits & 1 != 0, rightHeld: bits & 2 != 0,
                           batteryHeld: bits & 4 != 0, bandHeld: bits & 8 != 0)
    _ = play.stepFrame()
    present(play)
}

private func playHouse(_ command: Command, _ editor: EditorModel) throws {
    var house = editor.house
    if let id = command.id, house.rooms.indices.contains(id) {
        house.firstRoom = Int16(id)
    }
    let rt = HouseRuntime(house: house, boundsResource: bounds, pictExists: editor.sprites.pictExists)
    if editor.rt.isGlider4Era {
        rt.isGlider4Era = true
        rt.glider4Rooms = editor.rt.glider4Rooms
        applyGlider4Art(rt)
    }
    let play = GamePlay(rt: rt, sprites: editor.sprites)
    play.isGlider4Era = rt.isGlider4Era
    play.skipScoreboardRender = true
    play.showAirflow = command.x == 1
    play.playSound = { sound, priority in
        brush(23, 1000 + sound, priority)
    }
    play.onRoomTransition = { _ in brush(28) }
    play.onStereoToggled = { enabled in
        if enabled { brush(29, 1) } else { brush(29) }
    }
    if let save = command.checkpoint {
        let saved = try HouseFile.read(save.data)
        guard saved.rooms.count == house.rooms.count else { throw HouseFileError.truncated }
        play.resumeSavedGame(house: saved, roomNumber: save.room, gliderDest: save.dest, facingLeft: save.left,
                             mortals: save.lives, score: save.score, bands: save.bands, battery: save.energy,
                             foil: save.foil, isMusicEnabled: command.y == 1)
        play.theGlider.enteredRect = save.entry
        play.g4EntranceSide = save.side
        play.g4EnteredLeft = save.fromLeft
        play.g4LoopsThruRoom = save.loops
        play.renderFrame()
    } else {
        play.newGame(isMusicEnabled: command.y == 1)
    }
    game = play
    present(play)
}

@_cdecl("perform")
public func perform() {
    guard let inbox else { return }
    do {
        let cmd = try JSONDecoder().decode(Command.self, from: Data(bytes: inbox, count: length))
        if cmd.op == "sounds" { return answer(Glider4Bundle.soundMap) }
        if cmd.op == "catalog" {
            if classic != nil {
                return answer(ClassicBuilder.tools.map { Item(id: Int16($0.id), name: $0.name,
                    group: ClassicBuilder.groups[$0.id/8], hidden: $0.badge) })
            }
            return answer(ObjectCatalog.entries.map { Item(id: $0.what, name: $0.name, group: $0.category,
                hidden: ObjectCatalog.invisibleStyles[$0.what]?.badge) })
        }
        if cmd.op == "open" {
            game = nil
            mapPreview = nil
            dragPreview = nil
            objectPreview = nil
            document = try open(cmd)
        }
        guard let e = document else { return answer(["failure":"Open a house first."]) }
        switch cmd.op {
        case "thumbnail": thumbnail(e, room: cmd.id ?? -1)
        case "icon" where classic == nil: objectIcon(cmd.id ?? -1)
        case "icon", "previewAdd", "previewMove": try previewPosition(cmd, e)
        case "play": try playHouse(cmd, e)
        case "airflow": game?.showAirflow = cmd.x == 1
        case "music":
            let enabled = cmd.x == 1
            game?.isMusicPlaying = enabled
            game?.syncStereoObjects(isOn: enabled)
        case "retry": game?.continueFromCurrentRoom()
        case "save":
            guard let p = game, p.isSafeToSave else { return answer(["failure":"Resume and save in flight."]) }
            answer(Checkpoint(data: HouseFile.write(p.rt.house), room: p.thisRoomNumber, dest: p.theGlider.dest,
                              entry: p.theGlider.enteredRect, left: !p.theGlider.facingRight, lives: p.mortals,
                              score: p.theScore, bands: p.bandsTotal, energy: p.batteryTotal, foil: p.foilTotal,
                              side: p.g4EntranceSide, fromLeft: p.g4EnteredLeft, loops: p.g4LoopsThruRoom))
        default: try edit(cmd, e)
        }
    } catch {
        answer(["failure":"Could not read this house. Check the format and any linked files."])
    }
}
