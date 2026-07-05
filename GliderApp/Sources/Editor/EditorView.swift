import SwiftUI

/// The house editor: map strip, room canvas with selection, object palette,
/// and an inspector for the selected object and room.
struct EditorView: View {
    @EnvironmentObject var appModel: AppModel
    @ObservedObject var model: EditorModel

    @State private var showPalette = false

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                toolbar
                Divider()
                RoomCanvas(model: model)
                    .background(Color.black)
                Divider()
                MapStrip(model: model)
                    .frame(height: 120)
            }
            .frame(minWidth: 560)

            InspectorPane(model: model)
                .frame(minWidth: 260, maxWidth: 320)
        }
        .frame(minWidth: 900, minHeight: 560)
        .navigationTitle("\(model.bundle.name) — Editor")
        .sheet(isPresented: $showPalette) {
            PaletteSheet(model: model, isPresented: $showPalette)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                appModel.backToPicker()
            } label: {
                Label("Houses", systemImage: "chevron.left")
            }

            Divider().frame(height: 20)

            Button {
                showPalette = true
            } label: {
                Label("Add Object", systemImage: "plus")
            }

            Button {
                if let sel = model.selectedObject {
                    model.deleteObject(sel)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(model.selectedObject == nil)

            Spacer()

            Text(model.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Try Out") {
                tryOutHouse()
            }

            Button("Save…") {
                model.saveAs()
            }
            .keyboardShortcut("s")
        }
        .padding(8)
    }

    private func tryOutHouse() {
        // Play the edited house starting at the current room.
        var house = model.rt.house
        house.firstRoom = Int16(model.roomIndex)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GliderTryOut.glider-house", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let data = HouseFile.write(house)
        let houseURL = tempDir.appendingPathComponent("house.dat")
        try? data.write(to: houseURL)
        // Carry over custom art/sounds/bounds if the source had them.
        for sub in ["images", "sounds"] {
            let src = model.bundle.url.appendingPathComponent(sub)
            let dst = tempDir.appendingPathComponent(sub)
            try? FileManager.default.removeItem(at: dst)
            if FileManager.default.fileExists(atPath: src.path) {
                try? FileManager.default.copyItem(at: src, to: dst)
            }
        }
        if let boundsURL = model.bundle.boundsURL {
            let dst = tempDir.appendingPathComponent("bounds.json")
            try? FileManager.default.removeItem(at: dst)
            try? FileManager.default.copyItem(at: boundsURL, to: dst)
        }
        let bundle = HouseBundle(name: model.bundle.name + " (Try Out)", url: tempDir)
        appModel.openHouse(bundle)
        appModel.session?.startNewGame()
    }
}

/// The 512x322 room preview with clickable object handles.
struct RoomCanvas: View {
    @ObservedObject var model: EditorModel
    @State private var dragStart: QDPoint? = nil

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / CGFloat(GC.roomWide), geo.size.height / CGFloat(GC.tileHigh))
            let width = CGFloat(GC.roomWide) * scale
            let height = CGFloat(GC.tileHigh) * scale
            let originX = (geo.size.width - width) / 2
            let originY = (geo.size.height - height) / 2

            ZStack(alignment: .topLeading) {
                if let preview = model.preview {
                    Image(decorative: preview, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: width, height: height)
                        .offset(x: originX, y: originY)
                }

                // Selection marquees
                if let room = model.currentRoom {
                    ForEach(0..<GC.maxRoomObs, id: \.self) { i in
                        if room.objects[i] != nil, let rect = model.objectRect(i) {
                            let isSelected = model.selectedObject == i
                            Rectangle()
                                .strokeBorder(
                                    isSelected ? Color.yellow : Color.white.opacity(0.001),
                                    lineWidth: isSelected ? 2 : 8)
                                .frame(
                                    width: max(6, CGFloat(rect.width) * scale),
                                    height: max(6, CGFloat(rect.height) * scale))
                                .offset(
                                    x: originX + CGFloat(rect.left) * scale,
                                    y: originY + CGFloat(rect.top) * scale)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    model.selectedObject = i
                                }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard let sel = model.selectedObject else { return }
                        let dh = Int((value.translation.width / scale).rounded())
                        let dv = Int((value.translation.height / scale).rounded())
                        if dragStart == nil {
                            if let rect = model.objectRect(sel) {
                                dragStart = QDPoint(v: rect.top, h: rect.left)
                            }
                        }
                        if let start = dragStart, let rect = model.objectRect(sel) {
                            let targetH = Int(start.h) + dh
                            let targetV = Int(start.v) + dv
                            let moveH = targetH - Int(rect.left)
                            let moveV = targetV - Int(rect.top)
                            if moveH != 0 || moveV != 0 {
                                model.moveObject(sel, dh: moveH, dv: moveV)
                            }
                        }
                    }
                    .onEnded { _ in
                        dragStart = nil
                    }
            )
        }
    }
}

/// Map of the house rooms laid out by suite (x) and floor (y).
struct MapStrip: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            let layout = mapLayout()
            VStack(alignment: .leading, spacing: 2) {
                ForEach(layout.floors, id: \.self) { floor in
                    HStack(spacing: 2) {
                        ForEach(layout.suites, id: \.self) { suite in
                            let roomNum = model.rt.roomNumber(floor: floor, suite: suite)
                            Button {
                                if roomNum != GC.roomIsEmpty {
                                    model.setRoom(roomNum)
                                } else {
                                    model.addRoom(floor: floor, suite: suite)
                                }
                            } label: {
                                RoomCell(
                                    label: roomNum != GC.roomIsEmpty
                                        ? model.rt.house.rooms[roomNum].name.string
                                        : "+",
                                    exists: roomNum != GC.roomIsEmpty,
                                    isCurrent: roomNum == model.roomIndex,
                                    isFirst: roomNum != GC.roomIsEmpty && roomNum == Int(model.rt.house.firstRoom))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(8)
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func mapLayout() -> (floors: [Int], suites: [Int]) {
        var minFloor = 0
        var maxFloor = 0
        var minSuite = 0
        var maxSuite = 0
        var found = false
        for room in model.rt.house.rooms where Int(room.suite) != GC.roomIsEmpty {
            let f = Int(room.floor)
            let s = Int(room.suite)
            if !found {
                minFloor = f
                maxFloor = f
                minSuite = s
                maxSuite = s
                found = true
            } else {
                minFloor = min(minFloor, f)
                maxFloor = max(maxFloor, f)
                minSuite = min(minSuite, s)
                maxSuite = max(maxSuite, s)
            }
        }
        // Higher floors at the top; pad one row/column for adding rooms.
        let floors = Array((minFloor - 1)...(maxFloor + 1)).reversed()
        let suites = Array((minSuite - 1)...(maxSuite + 1))
        return (Array(floors), suites)
    }
}

private struct RoomCell: View {
    let label: String
    let exists: Bool
    let isCurrent: Bool
    let isFirst: Bool

    var body: some View {
        Text(label)
            .font(.caption2)
            .lineLimit(2)
            .frame(width: 84, height: 34)
            .background(exists ? (isCurrent ? Color.accentColor.opacity(0.7) : Color.gray.opacity(0.3)) : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(
                        isFirst ? Color.green : (exists ? Color.gray : Color.gray.opacity(0.3)),
                        lineWidth: isFirst ? 2 : 1)
            )
            .foregroundStyle(exists ? Color.primary : Color.secondary)
    }
}

/// Right-hand inspector: room properties + selected object properties.
struct InspectorPane: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                roomSection
                Divider()
                objectListSection
                if model.selectedObject != nil {
                    Divider()
                    objectSection
                }
                Spacer()
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private var roomSection: some View {
        Text("Room").font(.headline)
        if model.currentRoom != nil {
            let binding = Binding(
                get: { model.currentRoom?.name.string ?? "" },
                set: { newValue in
                    model.house.rooms[model.roomIndex].name = PascalString(newValue, capacity: 28)
                    model.isDirty = true
                })
            TextField("Name", text: binding)
                .textFieldStyle(.roundedBorder)

            let bgBinding = Binding(
                get: { Int(model.currentRoom?.background ?? 2000) },
                set: { newValue in
                    model.house.rooms[model.roomIndex].background = Int16(newValue)
                    model.refreshPreview()
                })
            Picker("Background", selection: bgBinding) {
                Text("Simple Room").tag(GC.simpleRoom)
                Text("Paneled Room").tag(GC.paneledRoom)
                Text("Basement").tag(GC.basement)
                Text("Child's Room").tag(GC.childsRoom)
                Text("Asian Room").tag(GC.asianRoom)
                Text("Unfinished Room").tag(GC.unfinishedRoom)
                Text("Swinger's Room").tag(GC.swingersRoom)
                Text("Bathroom").tag(GC.bathroom)
                Text("Library").tag(GC.library)
                Text("Garden").tag(GC.garden)
                Text("Skywalk").tag(GC.skywalk)
                Text("Dirt").tag(GC.dirt)
                Text("Meadow").tag(GC.meadow)
                Text("Field").tag(GC.field)
                Text("Roof").tag(GC.roof)
                Text("Sky").tag(GC.sky)
                Text("Stratosphere").tag(GC.stratosphere)
                Text("Stars").tag(GC.stars)
                if Int(model.currentRoom?.background ?? 0) >= GC.userBackground {
                    Text("Custom (\(Int(model.currentRoom?.background ?? 0)))")
                        .tag(Int(model.currentRoom?.background ?? 0))
                }
            }

            HStack {
                Button("Set as First Room") {
                    model.house.firstRoom = Int16(model.roomIndex)
                }
                Button("Delete Room", role: .destructive) {
                    model.deleteCurrentRoom()
                }
            }
            .font(.caption)
        } else {
            Text("No room").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var objectListSection: some View {
        Text("Objects").font(.headline)
        if let room = model.currentRoom {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(0..<GC.maxRoomObs, id: \.self) { i in
                    if let obj = room.objects[i] {
                        Button {
                            model.selectedObject = i
                        } label: {
                            HStack {
                                Text("\(i)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                Text(model.objectName(obj))
                                    .font(.caption)
                                Spacer()
                            }
                            .padding(.vertical, 2)
                            .padding(.horizontal, 4)
                            .background(model.selectedObject == i ? Color.accentColor.opacity(0.25) : Color.clear)
                            .cornerRadius(3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var objectSection: some View {
        if let sel = model.selectedObject,
           let room = model.currentRoom,
           let obj = room.objects[sel] {
            Text(model.objectName(obj)).font(.headline)
            ObjectInspector(model: model, index: sel, object: obj)
        }
    }
}

/// Property editors for the selected object.
struct ObjectInspector: View {
    @ObservedObject var model: EditorModel
    let index: Int
    let object: HouseObject

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            positionEditors
            switch object.data {
            case let .blower(_, distance, initial, _, vector, _):
                stepper("Distance", Int(distance), range: 0...400) { newValue in
                    model.updateObject(index) { obj in
                        if case let .blower(topLeft, _, ini, state, vec, tall) = obj.data {
                            obj.data = .blower(topLeft: topLeft, distance: Int16(newValue), initial: ini, state: state, vector: vec, tall: tall)
                        }
                    }
                }
                toggleRow("Initially On", initial != 0) { newValue in
                    model.updateObject(index) { obj in
                        if case let .blower(topLeft, dist, _, _, vec, tall) = obj.data {
                            obj.data = .blower(topLeft: topLeft, distance: dist, initial: newValue ? 1 : 0, state: newValue ? 1 : 0, vector: vec, tall: tall)
                        }
                    }
                }
                if object.what == ObjectWhat.invisBlower || object.what == ObjectWhat.liftArea {
                    directionPicker(Int(vector))
                }
            case let .bonus(_, length, points, _, _):
                if object.what == ObjectWhat.greaseRt || object.what == ObjectWhat.greaseLf {
                    stepper("Spill Length", Int(length), range: 16...256) { newValue in
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, _, pts, state, ini) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: Int16(newValue), points: pts, state: state, initial: ini)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.invisBonus {
                    stepper("Points", Int(points), range: 100...10000, step: 100) { newValue in
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, len, _, state, ini) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: len, points: Int16(newValue), state: state, initial: ini)
                            }
                        }
                    }
                }
            case let .transport(_, tall, where_, who, _):
                linkEditor(where_: Int(where_), who: Int(who)) { newWhere, newWho in
                    model.updateObject(index) { obj in
                        if case let .transport(topLeft, t, _, _, wide) = obj.data {
                            obj.data = .transport(topLeft: topLeft, tall: t, where_: Int16(newWhere), who: UInt8(clamping: newWho), wide: wide)
                        }
                    }
                }
                if object.what == ObjectWhat.invisTrans {
                    stepper("Height", Int(tall), range: 16...322) { newValue in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, _, w, who2, wide) = obj.data {
                                obj.data = .transport(topLeft: topLeft, tall: Int16(newValue), where_: w, who: who2, wide: wide)
                            }
                        }
                    }
                }
            case let .switchObj(_, delay, where_, who, type):
                Picker("Action", selection: Binding(
                    get: { Int(type) },
                    set: { newValue in
                        model.updateObject(index) { obj in
                            if case let .switchObj(topLeft, d, w, who2, _) = obj.data {
                                obj.data = .switchObj(topLeft: topLeft, delay: d, where_: w, who: who2, type: UInt8(newValue))
                            }
                        }
                    })) {
                    Text("Toggle").tag(Int(GC.toggle))
                    Text("Force On").tag(Int(GC.forceOn))
                    Text("Force Off").tag(Int(GC.forceOff))
                }
                if object.what == ObjectWhat.trigger || object.what == ObjectWhat.lgTrigger {
                    stepper("Delay", Int(delay), range: 0...300) { newValue in
                        model.updateObject(index) { obj in
                            if case let .switchObj(topLeft, _, w, who2, t) = obj.data {
                                obj.data = .switchObj(topLeft: topLeft, delay: Int16(newValue), where_: w, who: who2, type: t)
                            }
                        }
                    }
                }
                linkEditor(where_: Int(where_), who: Int(who)) { newWhere, newWho in
                    model.updateObject(index) { obj in
                        if case let .switchObj(topLeft, d, _, _, t) = obj.data {
                            obj.data = .switchObj(topLeft: topLeft, delay: d, where_: Int16(newWhere), who: UInt8(clamping: newWho), type: t)
                        }
                    }
                }
            case let .light(_, length, _, _, initial, _):
                if object.what == ObjectWhat.flourescent || object.what == ObjectWhat.trackLight {
                    stepper("Length", Int(length), range: 32...512) { newValue in
                        model.updateObject(index) { obj in
                            if case let .light(topLeft, _, b0, b1, ini, state) = obj.data {
                                obj.data = .light(topLeft: topLeft, length: Int16(newValue), byte0: b0, byte1: b1, initial: ini, state: state)
                            }
                        }
                    }
                }
                toggleRow("Initially On", initial != 0) { newValue in
                    model.updateObject(index) { obj in
                        if case let .light(topLeft, len, b0, b1, _, _) = obj.data {
                            obj.data = .light(topLeft: topLeft, length: len, byte0: b0, byte1: b1, initial: newValue ? 1 : 0, state: newValue ? 1 : 0)
                        }
                    }
                }
            case let .appliance(_, height, _, delay, initial, _):
                if object.what == ObjectWhat.toaster {
                    stepper("Toast Height", Int(height), range: 16...200) { newValue in
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, _, b0, d, ini, state) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: Int16(newValue), byte0: b0, delay: d, initial: ini, state: state)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.customPict {
                    stepper("PICT ID", Int(height), range: 3000...20000) { newValue in
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, _, b0, d, ini, state) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: Int16(newValue), byte0: b0, delay: d, initial: ini, state: state)
                            }
                        }
                    }
                }
                stepper("Delay", Int(delay), range: 0...255) { newValue in
                    model.updateObject(index) { obj in
                        if case let .appliance(topLeft, h, b0, _, ini, state) = obj.data {
                            obj.data = .appliance(topLeft: topLeft, height: h, byte0: b0, delay: UInt8(newValue), initial: ini, state: state)
                        }
                    }
                }
                toggleRow("Initially On", initial != 0) { newValue in
                    model.updateObject(index) { obj in
                        if case let .appliance(topLeft, h, b0, d, _, _) = obj.data {
                            obj.data = .appliance(topLeft: topLeft, height: h, byte0: b0, delay: d, initial: newValue ? 1 : 0, state: newValue ? 1 : 0)
                        }
                    }
                }
            case let .enemy(_, length, delay, _, initial, _):
                stepper("Range/Length", Int(length), range: 0...322) { newValue in
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, _, d, b0, ini, state) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: Int16(newValue), delay: d, byte0: b0, initial: ini, state: state)
                        }
                    }
                }
                stepper("Delay", Int(delay), range: 0...255) { newValue in
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, len, _, b0, ini, state) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: len, delay: UInt8(newValue), byte0: b0, initial: ini, state: state)
                        }
                    }
                }
                toggleRow("Initially Active", initial != 0) { newValue in
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, len, d, b0, _, _) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: len, delay: d, byte0: b0, initial: newValue ? 1 : 0, state: newValue ? 1 : 0)
                        }
                    }
                }
            case let .furniture(bounds, _), let .clutter(bounds, _):
                sizeEditors(bounds)
            }
        }
        .font(.caption)
    }

    @ViewBuilder
    private var positionEditors: some View {
        if let rect = model.objectRect(index) {
            HStack {
                Text("Position")
                Spacer()
                Text("h: \(rect.left)  v: \(rect.top)")
                    .font(.caption.monospaced())
            }
            HStack(spacing: 6) {
                nudge("←", -8, 0)
                nudge("→", 8, 0)
                nudge("↑", 0, -8)
                nudge("↓", 0, 8)
                Text("(drag object to move)")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func nudge(_ label: String, _ dh: Int, _ dv: Int) -> some View {
        Button(label) {
            model.moveObject(index, dh: dh, dv: dv)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    @ViewBuilder
    private func sizeEditors(_ bounds: QDRect) -> some View {
        stepper("Width", bounds.width, range: 8...512, step: 8) { newValue in
            model.updateObject(index) { obj in
                switch obj.data {
                case let .furniture(b, pict):
                    var nb = b
                    nb.right = Int16(Int(nb.left) + newValue)
                    obj.data = .furniture(bounds: nb, pict: pict)
                case let .clutter(b, pict):
                    var nb = b
                    nb.right = Int16(Int(nb.left) + newValue)
                    obj.data = .clutter(bounds: nb, pict: pict)
                default:
                    break
                }
            }
        }
        stepper("Height", bounds.height, range: 4...322, step: 4) { newValue in
            model.updateObject(index) { obj in
                switch obj.data {
                case let .furniture(b, pict):
                    var nb = b
                    nb.bottom = Int16(Int(nb.top) + newValue)
                    obj.data = .furniture(bounds: nb, pict: pict)
                case let .clutter(b, pict):
                    var nb = b
                    nb.bottom = Int16(Int(nb.top) + newValue)
                    obj.data = .clutter(bounds: nb, pict: pict)
                default:
                    break
                }
            }
        }
    }

    @ViewBuilder
    private func linkEditor(where_: Int, who: Int, apply: @escaping (Int, Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Link").bold()
            if where_ == -1 {
                Text("Not linked").foregroundStyle(.secondary)
            } else {
                let (floor, suite) = model.rt.extractFloorSuite(where_)
                let roomNum = model.rt.roomNumber(floor: floor, suite: suite)
                if roomNum != GC.roomIsEmpty {
                    Text("→ \(model.rt.house.rooms[roomNum].name.string), object \(who)")
                } else {
                    Text("→ missing room (\(where_))").foregroundStyle(.red)
                }
            }
            HStack {
                Menu("Link to…") {
                    ForEach(0..<model.rt.numberOfRooms, id: \.self) { r in
                        if Int(model.rt.house.rooms[r].suite) != GC.roomIsEmpty {
                            Menu(model.rt.house.rooms[r].name.string) {
                                ForEach(0..<GC.maxRoomObs, id: \.self) { o in
                                    if let target = model.rt.house.rooms[r].objects[o] {
                                        Button("\(o): \(ObjectCatalog.name(for: target.what))") {
                                            let combo = HouseRuntime.mergeFloorSuite(
                                                floor: Int(model.rt.house.rooms[r].floor) + GC.numUndergroundFloors,
                                                suite: Int(model.rt.house.rooms[r].suite))
                                            apply(combo, o)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                if where_ != -1 {
                    Button("Unlink") {
                        apply(-1, 255)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func directionPicker(_ vector: Int) -> some View {
        Picker("Direction", selection: Binding(
            get: { vector & 0x0F },
            set: { newValue in
                model.updateObject(index) { obj in
                    if case let .blower(topLeft, dist, ini, state, _, tall) = obj.data {
                        obj.data = .blower(topLeft: topLeft, distance: dist, initial: ini, state: state, vector: UInt8(newValue), tall: tall)
                    }
                }
            })) {
            Text("Up").tag(1)
            Text("Right").tag(2)
            Text("Down").tag(4)
            Text("Left").tag(8)
        }
    }

    private func stepper(_ label: String, _ value: Int, range: ClosedRange<Int>, step: Int = 1, apply: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(label)
            Spacer()
            Stepper(value: Binding(get: { value }, set: { apply($0) }), in: range, step: step) {
                Text("\(value)").font(.caption.monospaced())
            }
        }
    }

    private func toggleRow(_ label: String, _ value: Bool, apply: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { value }, set: { apply($0) }))
    }
}

/// Sheet listing the object palette grouped by category.
struct PaletteSheet: View {
    @ObservedObject var model: EditorModel
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add Object")
                .font(.title3.bold())
                .padding()
            List {
                ForEach(ObjectCatalog.categories, id: \.self) { category in
                    Section(category) {
                        ForEach(ObjectCatalog.entries.filter { $0.category == category }, id: \.what) { entry in
                            Button(entry.name) {
                                model.addObject(what: entry.what)
                                isPresented = false
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()
        }
        .frame(width: 340, height: 480)
    }
}
