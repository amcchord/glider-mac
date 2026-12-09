import AppKit
import SwiftUI

/// The house editor: toolbar, room canvas with direct selection/dragging,
/// virtualized map strip with search, searchable object palette, and full inspector.
struct EditorView: View {
    @EnvironmentObject var appModel: AppModel
    @ObservedObject var model: EditorModel

    @State private var showPalette = false
    @State private var showHouseInfo = false
    @State private var confirmLeaving = false

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                toolbar
                Divider()
                RoomCanvas(model: model, previewStore: model.previewStore)
                    .background(Color.black)
                Divider()
                MapStrip(model: model, mapStore: model.mapStore)
                    .frame(height: 152)
            }
            .frame(minWidth: 580)

            InspectorPane(model: model, previewStore: model.previewStore)
                .frame(minWidth: 280, maxWidth: 340)
        }
        .frame(minWidth: 920, minHeight: 600)
        .background(EditorKeyMonitor(model: model))
        .navigationTitle("\(model.displayName) — Editor")
        .alert("Save changes to \(model.displayName)?", isPresented: $confirmLeaving) {
            Button(saveButtonTitle) {
                if model.saveInPlaceOrAs() {
                    appModel.backToPicker()
                }
            }
            Button("Discard Changes", role: .destructive) {
                model.discardDirtyStateForClose()
                appModel.backToPicker()
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showPalette) {
            PaletteSheet(model: model, isPresented: $showPalette)
        }
        .sheet(isPresented: $showHouseInfo) {
            HouseInfoSheet(model: model, isPresented: $showHouseInfo)
        }
    }

    private var saveButtonTitle: String {
        if model.saveURL != nil {
            return "Save"
        }
        return "Save…"
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Button {
                if model.isDirty {
                    confirmLeaving = true
                } else {
                    appModel.backToPicker()
                }
            } label: {
                Label("Houses", systemImage: "chevron.left")
            }

            Divider().frame(height: 18)

            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)
            .help("Undo (⌘Z)")
            .accessibilityLabel("Undo")

            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!model.canRedo)
            .help("Redo (⇧⌘Z)")
            .accessibilityLabel("Redo")

            Divider().frame(height: 18)

            Button {
                showPalette = true
            } label: {
                Label("Add", systemImage: "plus")
            }
            .help("Add an object to this room")

            Button {
                model.duplicateSelectedObject()
            } label: {
                Image(systemName: "plus.square.on.square")
            }
            .disabled(model.selectedObject == nil)
            .help("Duplicate selected object (⌘D)")
            .accessibilityLabel("Duplicate object")

            Button {
                if let sel = model.selectedObject {
                    model.deleteObject(sel)
                }
            } label: {
                Image(systemName: "trash")
            }
            .disabled(model.selectedObject == nil)
            .help("Delete selected object (⌫)")
            .accessibilityLabel("Delete object")

            Divider().frame(height: 18)

            Toggle(isOn: $model.showAirflow) {
                Label("Air", systemImage: "wind")
            }
            .toggleStyle(.button)
            .help("Show blower and fan airflow columns")

            Toggle(isOn: $model.previewDarkLighting) {
                Image(systemName: "moon")
            }
            .toggleStyle(.button)
            .help("Preview dark rooms without editor illumination")
            .accessibilityLabel("Preview dark lighting")

            Button {
                showHouseInfo = true
            } label: {
                Image(systemName: "info.circle")
            }
            .help("Edit house banner, trailer, and glider start position")
            .accessibilityLabel("House info")

            Spacer(minLength: 4)

            if !model.statusMessage.isEmpty {
                Text(model.statusMessage)
                    .font(.caption)
                    .foregroundStyle(statusForegroundStyle)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Button("Try Out") {
                appModel.tryOutEditor()
            }

            Button(saveButtonTitle) {
                _ = model.saveInPlaceOrAs()
            }
            .help("Save house (⌘S)")

            Button("Save As…") {
                _ = model.saveAs()
            }
            .help("Save a copy (⇧⌘S)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var statusForegroundStyle: Color {
        if model.isStatusError {
            return .red
        }
        return .secondary
    }
}

/// Captures editor keyboard shortcuts (Undo/Redo, Copy/Paste/Duplicate, Delete,
/// and 1 px / 8 px Arrow nudging) for the active editor window without
/// interfering with text fields or sheets.
private struct EditorKeyMonitor: NSViewRepresentable {
    let model: EditorModel

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.model = model
        return view
    }

    func updateNSView(_ nsView: MonitorView, context: Context) {
        nsView.model = model
    }

    final class MonitorView: NSView {
        weak var model: EditorModel?
        private var monitor: Any?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            removeMonitor()
            super.viewWillMove(toWindow: newWindow)
            if let newWindow {
                installMonitor(for: newWindow)
            }
        }

        deinit {
            removeMonitor()
        }

        private func installMonitor(for hostWindow: NSWindow) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak hostWindow] event in
                guard let self, let hostWindow, let model = self.model else { return event }
                guard event.window === hostWindow,
                      hostWindow.isKeyWindow,
                      hostWindow.attachedSheet == nil else {
                    return event
                }
                if hostWindow.firstResponder is NSText {
                    return event
                }
                if self.handleKey(event, model: model) {
                    return nil
                }
                return event
            }
        }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }

        private func handleKey(_ event: NSEvent, model: EditorModel) -> Bool {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

            if flags == .command && chars == "z" {
                model.undo()
                return true
            }
            if flags == [.command, .shift] && chars == "z" {
                model.redo()
                return true
            }
            if flags == .command && chars == "c" {
                if model.selectedObject != nil {
                    model.copySelectedObject()
                    return true
                }
                return false
            }
            if flags == .command && chars == "v" {
                if model.canPaste {
                    model.pasteObject()
                    return true
                }
                return false
            }
            if flags == .command && chars == "d" {
                if model.selectedObject != nil {
                    model.duplicateSelectedObject()
                    return true
                }
                return false
            }

            if !flags.contains(.command) && !flags.contains(.control) && !flags.contains(.option) {
                if event.keyCode == 51 || event.keyCode == 117 {
                    if let sel = model.selectedObject {
                        model.deleteObject(sel)
                        return true
                    }
                    return false
                }
                if let sel = model.selectedObject {
                    let step: Int
                    if flags.contains(.shift) {
                        step = 8
                    } else {
                        step = 1
                    }
                    switch event.keyCode {
                    case 123:
                        model.moveObject(sel, dh: -step, dv: 0)
                        return true
                    case 124:
                        model.moveObject(sel, dh: step, dv: 0)
                        return true
                    case 126:
                        model.moveObject(sel, dh: 0, dv: -step)
                        return true
                    case 125:
                        model.moveObject(sel, dh: 0, dv: step)
                        return true
                    default:
                        break
                    }
                }
            }
            return false
        }
    }
}

/// Separate image host observing only `EditorModel.PreviewStore` so 1 px drags
/// repaint the canvas image without triggering `MapStrip` or `InspectorPane`.
private struct RoomCanvasPreviewImage: View {
    @ObservedObject var previewStore: EditorModel.PreviewStore
    let width: CGFloat
    let height: CGFloat
    let originX: CGFloat
    let originY: CGFloat

    var body: some View {
        if let preview = previewStore.image {
            Image(decorative: preview, scale: 1)
                .resizable()
                .interpolation(.none)
                .frame(width: width, height: height)
                .offset(x: originX, y: originY)
        }
    }
}

/// The 512x322 room preview with visible marquees, invisible-object labels,
/// direct click-drag selection/movement, and empty-space deselection.
struct RoomCanvas: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var previewStore: EditorModel.PreviewStore
    @State private var isGestureActive = false
    @State private var dragTarget: Int? = nil
    @State private var dragStartOrigin: QDPoint? = nil
    @State private var didRecordUndo = false

    var body: some View {
        let _ = previewStore.revision
        return GeometryReader { geo in
            let scale = min(geo.size.width / CGFloat(GC.roomWide), geo.size.height / CGFloat(GC.tileHigh))
            let width = CGFloat(GC.roomWide) * max(0, scale)
            let height = CGFloat(GC.tileHigh) * max(0, scale)
            let originX = (geo.size.width - width) / 2
            let originY = (geo.size.height - height) / 2

            ZStack(alignment: .topLeading) {
                RoomCanvasPreviewImage(
                    previewStore: model.previewStore,
                    width: width,
                    height: height,
                    originX: originX,
                    originY: originY
                )

                // Glider starting position marker in the first room
                if scale > 0, model.roomIndex == Int(model.rt.house.firstRoom) {
                    let start = model.rt.house.initial
                    ZStack {
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(Color.green.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
                            .background(Color.green.opacity(0.15))
                        Text("START")
                            .font(.system(size: max(8, 8 * scale), weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.green)
                    }
                    .frame(
                        width: max(16, CGFloat(GC.gliderWide) * scale),
                        height: max(10, CGFloat(GC.gliderHigh) * scale)
                    )
                    .offset(
                        x: originX + CGFloat(start.h) * scale,
                        y: originY + CGFloat(start.v) * scale
                    )
                    .allowsHitTesting(false)
                }

                // Object marquees & invisible-object indicators
                if scale > 0, let room = model.currentRoom {
                    ForEach(0..<GC.maxRoomObs, id: \.self) { i in
                        if let obj = room.objects[i], let rect = model.objectRect(i) {
                            objectOverlay(index: i, obj: obj, rect: rect, originX: originX, originY: originY, scale: scale)
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard scale > 0 else { return }
                        if !isGestureActive {
                            isGestureActive = true
                            didRecordUndo = false
                            let hit = hitTestObject(
                                at: value.startLocation,
                                originX: originX,
                                originY: originY,
                                scale: scale
                            )
                            model.selectedObject = hit
                            dragTarget = hit
                            if let hit, let rect = model.objectRect(hit) {
                                dragStartOrigin = QDPoint(v: rect.top, h: rect.left)
                            } else {
                                dragStartOrigin = nil
                            }
                            return
                        }
                        guard let target = dragTarget, let start = dragStartOrigin else { return }
                        let distanceMoved = hypot(value.translation.width, value.translation.height)
                        guard distanceMoved >= 2 else { return }
                        if !didRecordUndo {
                            model.beginUndoGroup()
                            didRecordUndo = true
                        }
                        let dh = Int((value.translation.width / scale).rounded())
                        let dv = Int((value.translation.height / scale).rounded())
                        if let rect = model.objectRect(target) {
                            let targetH = Int(start.h) + dh
                            let targetV = Int(start.v) + dv
                            let moveH = targetH - Int(rect.left)
                            let moveV = targetV - Int(rect.top)
                            if moveH != 0 || moveV != 0 {
                                model.moveObject(target, dh: moveH, dv: moveV, recordUndo: false)
                            }
                        }
                    }
                    .onEnded { _ in
                        isGestureActive = false
                        dragTarget = nil
                        dragStartOrigin = nil
                        didRecordUndo = false
                    }
            )
        }
    }

    @ViewBuilder
    private func objectOverlay(
        index: Int,
        obj: HouseObject,
        rect: QDRect,
        originX: CGFloat,
        originY: CGFloat,
        scale: CGFloat
    ) -> some View {
        let isSelected = model.selectedObject == index
        let boxWidth = max(10, CGFloat(rect.width) * scale)
        let boxHeight = max(10, CGFloat(rect.height) * scale)
        let invisibleStyle = ObjectCatalog.invisibleStyles[obj.what]
        let tint = invisibleTint(for: invisibleStyle?.category)

        ZStack {
            if let invisibleStyle {
                Rectangle()
                    .fill(tint.opacity(0.22))
                if isSelected {
                    Rectangle()
                        .strokeBorder(Color.yellow, lineWidth: 2)
                } else {
                    Rectangle()
                        .strokeBorder(tint.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                Text(invisibleStyle.badge)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 2)
                    .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else if isSelected {
                Rectangle()
                    .strokeBorder(Color.yellow, lineWidth: 2)
                    .shadow(color: .black.opacity(0.8), radius: 1)
            } else {
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .frame(width: boxWidth, height: boxHeight)
        .offset(
            x: originX + CGFloat(rect.left) * scale,
            y: originY + CGFloat(rect.top) * scale
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.objectName(obj)), slot \(index), at x \(rect.left), y \(rect.top)")
        .accessibilityAddTraits(accessibilityTraits(isSelected: isSelected))
        .accessibilityAction {
            model.selectedObject = index
        }
    }

    private func accessibilityTraits(isSelected: Bool) -> AccessibilityTraits {
        if isSelected {
            return [.isButton, .isSelected]
        }
        return [.isButton]
    }

    private func invisibleTint(for category: String?) -> Color {
        switch category {
        case "Blowers": return .cyan
        case "Furniture": return .orange
        case "Prizes": return .green
        case "Transport": return .purple
        case "Switches": return .yellow
        case "Lights": return .mint
        default: return .white
        }
    }

    private func hitTestObject(at point: CGPoint, originX: CGFloat, originY: CGFloat, scale: CGFloat) -> Int? {
        guard scale > 0, let room = model.currentRoom else { return nil }
        let roomX = (point.x - originX) / scale
        let roomY = (point.y - originY) / scale

        // Collect all objects under the cursor, preferring the smallest area so
        // switches/clocks sitting in front of furniture are easy to select.
        var bestIndex: Int? = nil
        var bestArea = CGFloat.greatestFiniteMagnitude

        for i in 0..<GC.maxRoomObs {
            guard room.objects[i] != nil, let rect = model.objectRect(i) else { continue }
            let minHitSize = max(10.0 / scale, 6.0)
            let w = max(CGFloat(rect.width), minHitSize)
            let h = max(CGFloat(rect.height), minHitSize)
            let hitRect = CGRect(x: CGFloat(rect.left), y: CGFloat(rect.top), width: w, height: h)
            if hitRect.contains(CGPoint(x: roomX, y: roomY)) {
                let area = w * h
                if area <= bestArea {
                    bestArea = area
                    bestIndex = i
                }
            }
        }
        return bestIndex
    }
}

/// Virtualized O(1) map of house rooms laid out by suite (x) and floor (y),
/// with room search, clamped PRO coordinates, and automatic scroll to active room.
struct MapStrip: View {
    let model: EditorModel
    @ObservedObject var mapStore: EditorModel.MapStore
    @State private var searchText = ""

    private var matchingRooms: [(index: Int, name: String, floor: Int, suite: Int)] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }
        var matches: [(Int, String, Int, Int)] = []
        for (i, room) in model.rt.house.rooms.enumerated() where Int(room.suite) != GC.roomIsEmpty {
            let title = room.name.string
            let coordText = "f\(room.floor) s\(room.suite)"
            if title.lowercased().contains(query) || coordText.contains(query) {
                let displayName: String
                if title.isEmpty {
                    displayName = "Room \(i)"
                } else {
                    displayName = title
                }
                matches.append((i, displayName, Int(room.floor), Int(room.suite)))
                if matches.count >= 24 {
                    break
                }
            }
        }
        return matches
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let room = model.currentRoom {
                    Text("Floor \(room.floor), Suite \(room.suite)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                TextField("Find room…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(maxWidth: 200)
                if !searchText.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(matchingRooms, id: \.index) { item in
                                Button("\(item.name) (\(item.floor),\(item.suite))") {
                                    model.setRoom(item.index)
                                    searchText = ""
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                            if matchingRooms.isEmpty {
                                Text("No matches")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            Divider()

            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(mapStore.floors, id: \.self) { floor in
                            LazyHStack(spacing: 2) {
                                ForEach(mapStore.suites, id: \.self) { suite in
                                    let roomNum = model.roomIndex(floor: floor, suite: suite)
                                    let exists = roomNum != GC.roomIsEmpty
                                    Button {
                                        if exists {
                                            model.setRoom(roomNum)
                                        } else {
                                            model.addRoom(floor: floor, suite: suite)
                                        }
                                    } label: {
                                        RoomCell(
                                            label: roomLabel(roomNum: roomNum),
                                            exists: exists,
                                            isCurrent: exists && roomNum == mapStore.currentRoomIndex,
                                            isFirst: exists && roomNum == mapStore.firstRoomIndex
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .id(cellID(floor: floor, suite: suite))
                                    .accessibilityLabel(cellAccessibilityLabel(roomNum: roomNum, floor: floor, suite: suite))
                                }
                            }
                        }
                    }
                    .padding(8)
                    .id(mapStore.revision)
                }
                .onAppear {
                    scrollToCurrentRoom(using: proxy)
                }
                .onChange(of: mapStore.currentRoomIndex) { _, _ in
                    scrollToCurrentRoom(using: proxy)
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func cellID(floor: Int, suite: Int) -> String {
        "cell-\(floor)-\(suite)"
    }

    private func scrollToCurrentRoom(using proxy: ScrollViewProxy) {
        guard let room = model.currentRoom else { return }
        let target = cellID(floor: Int(room.floor), suite: Int(room.suite))
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.15)) {
                proxy.scrollTo(target, anchor: .center)
            }
        }
    }

    private func roomLabel(roomNum: Int) -> String {
        if roomNum == GC.roomIsEmpty {
            return "+"
        }
        let name = model.rt.house.rooms[roomNum].name.string
        if name.isEmpty {
            return "Room \(roomNum)"
        }
        return name
    }

    private func cellAccessibilityLabel(roomNum: Int, floor: Int, suite: Int) -> String {
        if roomNum == GC.roomIsEmpty {
            return "Add room at floor \(floor), suite \(suite)"
        }
        var desc = "Room \(roomLabel(roomNum: roomNum)), floor \(floor), suite \(suite)"
        if roomNum == model.roomIndex {
            desc += ", selected"
        }
        if roomNum == Int(model.rt.house.firstRoom) {
            desc += ", first room"
        }
        return desc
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
            .background(backgroundFill)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(borderColor, lineWidth: borderWidth)
            )
            .foregroundStyle(textColor)
    }

    private var backgroundFill: Color {
        if !exists {
            return .clear
        }
        if isCurrent {
            return Color.accentColor.opacity(0.7)
        }
        return Color.gray.opacity(0.3)
    }

    private var borderColor: Color {
        if isFirst {
            return .green
        }
        if exists {
            return .gray
        }
        return Color.gray.opacity(0.3)
    }

    private var borderWidth: CGFloat {
        if isFirst {
            return 2
        }
        return 1
    }

    private var textColor: Color {
        if exists {
            return .primary
        }
        return .secondary
    }
}

/// Right-hand inspector: room properties, object list, and selected object properties.
struct InspectorPane: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var previewStore: EditorModel.PreviewStore
    @State private var confirmDeleteRoom = false
    @State private var showTiles = false

    var body: some View {
        let _ = previewStore.revision
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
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
        .alert(deleteRoomAlertTitle, isPresented: $confirmDeleteRoom) {
            Button("Delete Room", role: .destructive) {
                model.deleteCurrentRoom()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteRoomAlertMessage)
        }
    }

    private var deleteRoomAlertTitle: String {
        if let room = model.currentRoom, !room.name.string.isEmpty {
            return "Delete “\(room.name.string)”?"
        }
        return "Delete this room?"
    }

    private var deleteRoomAlertMessage: String {
        let objCount: Int
        if let room = model.currentRoom {
            objCount = room.objects.compactMap { $0 }.count
        } else {
            objCount = 0
        }
        let incomingCount = model.incomingLinks(toRoom: model.roomIndex).count
        var parts: [String] = []
        if objCount > 0 {
            parts.append("contains \(objCount) object(s)")
        }
        if incomingCount > 0 {
            parts.append("has \(incomingCount) incoming link(s) from other rooms that will be unlinked")
        }
        if parts.isEmpty {
            return "This empty room will be removed. You can undo with ⌘Z."
        }
        return "This room \(parts.joined(separator: " and ")). You can undo with ⌘Z."
    }

    @ViewBuilder
    private var roomSection: some View {
        Text("Room").font(.headline)
        if let room = model.currentRoom {
            let nameString = room.name.string
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    TextField(
                        "Name",
                        text: Binding(
                            get: { model.currentRoom?.name.string ?? "" },
                            set: { model.setRoomName($0) }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    Text("\(nameString.count)/27")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            let bgBinding = Binding(
                get: { Int(model.currentRoom?.background ?? Int16(GC.simpleRoom)) },
                set: { model.setRoomBackground($0) }
            )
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
                ForEach(model.availableCustomBackgrounds, id: \.self) { bgID in
                    Text("Custom (\(bgID))").tag(bgID)
                }
            }

            // Wall openings & entry altitudes
            let openings = model.rt.openings(for: room)
            let isCustom = Int(room.background) >= GC.userBackground
            let hasToggleableSideWalls = isCustom || ![
                GC.garden, GC.skywalk, GC.field, GC.stratosphere, GC.stars,
            ].contains(Int(room.background))

            if hasToggleableSideWalls {
                HStack {
                    Toggle(
                        "Left Open",
                        isOn: Binding(
                            get: { openings.leftOpen },
                            set: { model.setLeftWallOpen($0) }
                        )
                    )
                    Spacer()
                    Toggle(
                        "Right Open",
                        isOn: Binding(
                            get: { openings.rightOpen },
                            set: { model.setRightWallOpen($0) }
                        )
                    )
                }
                .font(.caption)
            } else {
                Text("Outdoor background: sides are always open.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if isCustom {
                HStack {
                    Toggle(
                        "Top Open",
                        isOn: Binding(
                            get: { openings.topOpen },
                            set: { model.setTopOpen($0) }
                        )
                    )
                    Spacer()
                    Toggle(
                        "Bottom Open",
                        isOn: Binding(
                            get: { openings.bottomOpen },
                            set: { model.setBottomOpen($0) }
                        )
                    )
                }
                .font(.caption)
            }

            NumericStepperRow(
                label: "Left Entry Y",
                value: Int(room.leftStart),
                range: 0...255
            ) { newLeft in
                model.setEntryStarts(left: newLeft, right: Int(room.rightStart))
            }

            NumericStepperRow(
                label: "Right Entry Y",
                value: Int(room.rightStart),
                range: 0...255
            ) { newRight in
                model.setEntryStarts(left: Int(room.leftStart), right: newRight)
            }

            DisclosureGroup("Tiles (0–7)", isExpanded: $showTiles) {
                HStack(spacing: 4) {
                    ForEach(0..<GC.numTiles, id: \.self) { col in
                        VStack(spacing: 2) {
                            Text("\(col)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                            Picker(
                                "",
                                selection: Binding(
                                    get: { Int(model.currentRoom?.tiles[col] ?? 0) },
                                    set: { model.setTile(column: col, value: $0) }
                                )
                            ) {
                                ForEach(0..<8, id: \.self) { tileVal in
                                    Text("\(tileVal)").tag(tileVal)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.mini)
                            .accessibilityLabel("Tile column \(col)")
                        }
                    }
                }
                .padding(.top, 4)
            }
            .font(.caption)

            let isFirst = Int(model.rt.house.firstRoom) == model.roomIndex
            HStack {
                Button(firstRoomButtonTitle(isFirst: isFirst)) {
                    model.setFirstRoom(model.roomIndex)
                }
                .disabled(isFirst)

                Spacer()

                Button("Delete Room…", role: .destructive) {
                    confirmDeleteRoom = true
                }
            }
            .font(.caption)
        } else {
            Text("No room").foregroundStyle(.secondary)
        }
    }

    private func firstRoomButtonTitle(isFirst: Bool) -> String {
        if isFirst {
            return "First Room"
        }
        return "Set as First Room"
    }

    @ViewBuilder
    private var objectListSection: some View {
        if let room = model.currentRoom {
            let count = room.objects.compactMap { $0 }.count
            HStack {
                Text("Objects").font(.headline)
                Spacer()
                Text("\(count)/\(GC.maxRoomObs)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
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
                            .background(rowSelectionBackground(selected: model.selectedObject == i))
                            .cornerRadius(3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func rowSelectionBackground(selected: Bool) -> Color {
        if selected {
            return Color.accentColor.opacity(0.25)
        }
        return .clear
    }

    @ViewBuilder
    private var objectSection: some View {
        if let sel = model.selectedObject,
           let room = model.currentRoom,
           let obj = room.objects[sel] {
            Text("\(model.objectName(obj)) (#\(sel))").font(.headline)
            ObjectInspector(model: model, index: sel, object: obj)
                .id("\(model.roomIndex)-\(sel)")
        }
    }
}

/// Property editors for the selected object.
struct ObjectInspector: View {
    @ObservedObject var model: EditorModel
    let index: Int
    let object: HouseObject
    @State private var showLinkPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            positionEditors
            switch object.data {
            case let .blower(_, distance, initial, _, vector, tall):
                if object.what == ObjectWhat.liftArea {
                    NumericStepperRow(label: "Width", value: Int(distance), range: 8...512, step: 8) { newValue in
                        model.updateObject(index) { obj in
                            if case let .blower(topLeft, _, ini, state, vec, t) = obj.data {
                                obj.data = .blower(topLeft: topLeft, distance: Int16(clamping: newValue), initial: ini, state: state, vector: vec, tall: t)
                            }
                        }
                    }
                    NumericStepperRow(label: "Height", value: Int(tall) * 2, range: 16...322, step: 4) { newValue in
                        model.updateObject(index) { obj in
                            if case let .blower(topLeft, dist, ini, state, vec, _) = obj.data {
                                obj.data = .blower(topLeft: topLeft, distance: dist, initial: ini, state: state, vector: vec, tall: UInt8(clamping: newValue / 2))
                            }
                        }
                    }
                } else {
                    NumericStepperRow(label: "Distance", value: Int(distance), range: 0...400) { newValue in
                        model.updateObject(index) { obj in
                            if case let .blower(topLeft, _, ini, state, vec, t) = obj.data {
                                obj.data = .blower(topLeft: topLeft, distance: Int16(clamping: newValue), initial: ini, state: state, vector: vec, tall: t)
                            }
                        }
                    }
                }
                toggleRow("Initially On", initial != 0) { newValue in
                    let flag = boolByte(newValue)
                    model.updateObject(index) { obj in
                        if case let .blower(topLeft, dist, _, _, vec, t) = obj.data {
                            obj.data = .blower(topLeft: topLeft, distance: dist, initial: flag, state: flag, vector: vec, tall: t)
                        }
                    }
                }
                if object.what == ObjectWhat.invisBlower || object.what == ObjectWhat.liftArea {
                    directionPicker(Int(vector))
                }

            case let .bonus(_, length, points, _, initial):
                if object.what == ObjectWhat.greaseRt || object.what == ObjectWhat.greaseLf {
                    NumericStepperRow(label: "Spill Length", value: Int(length), range: 16...256) { newValue in
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, _, pts, state, ini) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: Int16(clamping: newValue), points: pts, state: state, initial: ini)
                            }
                        }
                    }
                    toggleRow("Initially Upright", initial != 0) { newValue in
                        let flag = boolByte(newValue)
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, len, pts, _, _) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: len, points: pts, state: flag, initial: flag)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.slider {
                    NumericStepperRow(label: "Width", value: Int(length), range: 16...512, step: 8) { newValue in
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, _, pts, state, ini) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: Int16(clamping: newValue), points: pts, state: state, initial: ini)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.invisBonus
                    || (model.rt.isGlider4Era && [
                        ObjectWhat.yellowClock, ObjectWhat.paper, ObjectWhat.battery, ObjectWhat.bands,
                    ].contains(object.what)) {
                    NumericStepperRow(
                        label: "Points / Amount",
                        value: Int(points),
                        range: 0...10000,
                        step: bonusPointsStep(for: object.what)
                    ) { newValue in
                        model.updateObject(index) { obj in
                            if case let .bonus(topLeft, len, _, state, ini) = obj.data {
                                obj.data = .bonus(topLeft: topLeft, length: len, points: Int16(clamping: newValue), state: state, initial: ini)
                            }
                        }
                    }
                }

            case let .transport(_, tall, where_, who, wide):
                if EditorModel.isLinkSource(object) {
                    linkEditor(where_: Int(where_), who: Int(who), allowExitHouse: true) { newWhere, newWho in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, t, _, _, w) = obj.data {
                                obj.data = .transport(topLeft: topLeft, tall: t, where_: Int16(clamping: newWhere), who: UInt8(clamping: newWho), wide: w)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.invisTrans {
                    NumericStepperRow(label: "Width", value: 64 + Int(wide), range: 64...319, step: 8) { newWidth in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, t, w, who2, _) = obj.data {
                                obj.data = .transport(topLeft: topLeft, tall: t, where_: w, who: who2, wide: UInt8(clamping: newWidth - 64))
                            }
                        }
                    }
                    NumericStepperRow(label: "Height", value: Int(tall), range: 16...322, step: 4) { newHeight in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, _, w, who2, wide2) = obj.data {
                                obj.data = .transport(topLeft: topLeft, tall: Int16(clamping: newHeight), where_: w, who: who2, wide: wide2)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.deluxeTrans {
                    let currentWidth = max(4, ((Int(tall) & 0xFF00) >> 8) * 4)
                    let currentHeight = max(4, (Int(tall) & 0x00FF) * 4)
                    NumericStepperRow(label: "Width", value: currentWidth, range: 16...508, step: 4) { newWidth in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, t, w, who2, wide2) = obj.data {
                                let wUnits = max(1, min(127, newWidth / 4))
                                let hUnits = Int(t) & 0x00FF
                                let packed = Int16(bitPattern: UInt16((wUnits << 8) | hUnits))
                                obj.data = .transport(topLeft: topLeft, tall: packed, where_: w, who: who2, wide: wide2)
                            }
                        }
                    }
                    NumericStepperRow(label: "Height", value: currentHeight, range: 16...322, step: 4) { newHeight in
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, t, w, who2, wide2) = obj.data {
                                let wUnits = (Int(t) & 0xFF00) >> 8
                                let hUnits = max(1, min(255, newHeight / 4))
                                let packed = Int16(bitPattern: UInt16((wUnits << 8) | hUnits))
                                obj.data = .transport(topLeft: topLeft, tall: packed, where_: w, who: who2, wide: wide2)
                            }
                        }
                    }
                    let isInitiallyOn = (Int(wide) & 0xF0) != 0
                    toggleRow("Initially On", isInitiallyOn) { newValue in
                        let packedWide: UInt8
                        if newValue {
                            packedWide = 0x11
                        } else {
                            packedWide = 0x00
                        }
                        model.updateObject(index) { obj in
                            if case let .transport(topLeft, t, w, who2, _) = obj.data {
                                obj.data = .transport(topLeft: topLeft, tall: t, where_: w, who: who2, wide: packedWide)
                            }
                        }
                    }
                }

            case let .switchObj(_, delay, where_, who, type):
                if object.what == ObjectWhat.soundTrigger {
                    NumericStepperRow(label: "Sound ID", value: Int(where_), range: 1000...20000) { newID in
                        model.updateObject(index) { obj in
                            if case let .switchObj(topLeft, d, _, who2, t) = obj.data {
                                obj.data = .switchObj(topLeft: topLeft, delay: d, where_: Int16(clamping: newID), who: who2, type: t)
                            }
                        }
                    }
                } else {
                    Picker(
                        "Action",
                        selection: Binding(
                            get: { Int(type) },
                            set: { newValue in
                                model.updateObject(index) { obj in
                                    if case let .switchObj(topLeft, d, w, who2, _) = obj.data {
                                        obj.data = .switchObj(topLeft: topLeft, delay: d, where_: w, who: who2, type: UInt8(clamping: newValue))
                                    }
                                }
                            }
                        )
                    ) {
                        Text("Toggle").tag(Int(GC.toggle))
                        Text("Force On").tag(Int(GC.forceOn))
                        Text("Force Off").tag(Int(GC.forceOff))
                        Text("One-Shot").tag(Int(GC.oneShot))
                    }
                    if object.what == ObjectWhat.trigger || object.what == ObjectWhat.lgTrigger {
                        NumericStepperRow(label: "Delay", value: Int(delay), range: 0...300) { newValue in
                            model.updateObject(index) { obj in
                                if case let .switchObj(topLeft, _, w, who2, t) = obj.data {
                                    obj.data = .switchObj(topLeft: topLeft, delay: Int16(clamping: newValue), where_: w, who: who2, type: t)
                                }
                            }
                        }
                    }
                    linkEditor(where_: Int(where_), who: Int(who), allowExitHouse: false) { newWhere, newWho in
                        model.updateObject(index) { obj in
                            if case let .switchObj(topLeft, d, _, _, t) = obj.data {
                                obj.data = .switchObj(topLeft: topLeft, delay: d, where_: Int16(clamping: newWhere), who: UInt8(clamping: newWho), type: t)
                            }
                        }
                    }
                }

            case let .light(_, length, _, _, initial, _):
                if object.what == ObjectWhat.flourescent || object.what == ObjectWhat.trackLight {
                    NumericStepperRow(label: "Length", value: Int(length), range: 32...512, step: 8) { newValue in
                        model.updateObject(index) { obj in
                            if case let .light(topLeft, _, b0, b1, ini, state) = obj.data {
                                obj.data = .light(topLeft: topLeft, length: Int16(clamping: newValue), byte0: b0, byte1: b1, initial: ini, state: state)
                            }
                        }
                    }
                }
                toggleRow("Initially On", initial != 0) { newValue in
                    let flag = boolByte(newValue)
                    model.updateObject(index) { obj in
                        if case let .light(topLeft, len, b0, b1, _, _) = obj.data {
                            obj.data = .light(topLeft: topLeft, length: len, byte0: b0, byte1: b1, initial: flag, state: flag)
                        }
                    }
                }

            case let .appliance(_, height, _, delay, initial, _):
                if object.what == ObjectWhat.toaster {
                    NumericStepperRow(label: "Toast Height", value: Int(height), range: 16...200) { newValue in
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, _, b0, d, ini, state) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: Int16(clamping: newValue), byte0: b0, delay: d, initial: ini, state: state)
                            }
                        }
                    }
                }
                if object.what == ObjectWhat.customPict {
                    NumericStepperRow(label: "PICT ID", value: Int(height), range: 3000...20000) { newValue in
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, _, b0, d, ini, state) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: Int16(clamping: newValue), byte0: b0, delay: d, initial: ini, state: state)
                            }
                        }
                    }
                }
                if object.what != ObjectWhat.customPict {
                    NumericStepperRow(label: "Delay", value: Int(delay), range: 0...255) { newValue in
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, h, b0, _, ini, state) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: h, byte0: b0, delay: UInt8(clamping: newValue), initial: ini, state: state)
                            }
                        }
                    }
                    toggleRow("Initially On", initial != 0) { newValue in
                        let flag = boolByte(newValue)
                        model.updateObject(index) { obj in
                            if case let .appliance(topLeft, h, b0, d, _, _) = obj.data {
                                obj.data = .appliance(topLeft: topLeft, height: h, byte0: b0, delay: d, initial: flag, state: flag)
                            }
                        }
                    }
                }

            case let .enemy(_, length, delay, _, initial, _):
                NumericStepperRow(label: "Range / Length", value: Int(length), range: 0...322) { newValue in
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, _, d, b0, ini, state) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: Int16(clamping: newValue), delay: d, byte0: b0, initial: ini, state: state)
                        }
                    }
                }
                NumericStepperRow(label: "Delay", value: Int(delay), range: 0...255) { newValue in
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, len, _, b0, ini, state) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: len, delay: UInt8(clamping: newValue), byte0: b0, initial: ini, state: state)
                        }
                    }
                }
                toggleRow("Initially Active", initial != 0) { newValue in
                    let flag = boolByte(newValue)
                    model.updateObject(index) { obj in
                        if case let .enemy(topLeft, len, d, b0, _, _) = obj.data {
                            obj.data = .enemy(topLeft: topLeft, length: len, delay: d, byte0: b0, initial: flag, state: flag)
                        }
                    }
                }

            case let .furniture(bounds, _):
                sizeEditors(bounds)

            case let .clutter(bounds, pict):
                sizeEditors(bounds)
                if object.what == ObjectWhat.flower {
                    Picker(
                        "Flower Style",
                        selection: Binding(
                            get: { max(0, min(GC.numFlowers - 1, Int(pict))) },
                            set: { newValue in
                                model.updateObject(index) { obj in
                                    if case let .clutter(b, _) = obj.data {
                                        obj.data = .clutter(bounds: b, pict: Int16(clamping: newValue))
                                    }
                                }
                            }
                        )
                    ) {
                        ForEach(0..<GC.numFlowers, id: \.self) { idx in
                            Text("Style \(idx + 1)").tag(idx)
                        }
                    }
                }
                if object.what == ObjectWhat.wallWindow && model.rt.isGlider4Era {
                    toggleRow("Open Window (Wind)", pict != 0) { newValue in
                        let flag: Int16
                        if newValue {
                            flag = 1
                        } else {
                            flag = 0
                        }
                        model.updateObject(index) { obj in
                            if case let .clutter(b, _) = obj.data {
                                obj.data = .clutter(bounds: b, pict: flag)
                            }
                        }
                    }
                }
            }

            incomingLinksSection
        }
        .font(.caption)
    }

    private func bonusPointsStep(for what: Int16) -> Int {
        if what == ObjectWhat.battery || what == ObjectWhat.bands {
            return 1
        }
        return 100
    }

    private func boolByte(_ flag: Bool) -> UInt8 {
        if flag {
            return 1
        }
        return 0
    }

    @ViewBuilder
    private var positionEditors: some View {
        if let rect = model.objectRect(index) {
            HStack {
                Text("Position")
                Spacer()
                Text("x: \(rect.left)  y: \(rect.top)")
                    .font(.caption.monospaced())
            }
            HStack(spacing: 6) {
                nudge("←", -8, 0, label: "Nudge left 8 pixels")
                nudge("→", 8, 0, label: "Nudge right 8 pixels")
                nudge("↑", 0, -8, label: "Nudge up 8 pixels")
                nudge("↓", 0, 8, label: "Nudge down 8 pixels")
                Text("Arrows: 1 px, Shift: 8 px")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func nudge(_ symbol: String, _ dh: Int, _ dv: Int, label: String) -> some View {
        Button(symbol) {
            model.moveObject(index, dh: dh, dv: dv)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityLabel(label)
        .help(label)
    }

    @ViewBuilder
    private func sizeEditors(_ bounds: QDRect) -> some View {
        NumericStepperRow(label: "Width", value: max(8, bounds.width), range: 8...512, step: 8) { newValue in
            model.updateObject(index) { obj in
                switch obj.data {
                case let .furniture(b, pict):
                    var nb = b
                    nb.right = Int16(clamping: Int(nb.left) + newValue)
                    obj.data = .furniture(bounds: nb, pict: pict)
                case let .clutter(b, pict):
                    var nb = b
                    nb.right = Int16(clamping: Int(nb.left) + newValue)
                    obj.data = .clutter(bounds: nb, pict: pict)
                default:
                    break
                }
            }
        }
        NumericStepperRow(label: "Height", value: max(4, bounds.height), range: 4...322, step: 4) { newValue in
            model.updateObject(index) { obj in
                switch obj.data {
                case let .furniture(b, pict):
                    var nb = b
                    nb.bottom = Int16(clamping: Int(nb.top) + newValue)
                    obj.data = .furniture(bounds: nb, pict: pict)
                case let .clutter(b, pict):
                    var nb = b
                    nb.bottom = Int16(clamping: Int(nb.top) + newValue)
                    obj.data = .clutter(bounds: nb, pict: pict)
                default:
                    break
                }
            }
        }
    }

    @ViewBuilder
    private func linkEditor(
        where_: Int,
        who: Int,
        allowExitHouse: Bool,
        apply: @escaping (Int, Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Link").bold()
            linkTargetSummary(where_: where_, who: who)
            HStack(spacing: 6) {
                Button("Link to…") {
                    showLinkPicker = true
                }
                .popover(isPresented: $showLinkPicker, arrowEdge: .leading) {
                    LinkPickerPopover(
                        model: model,
                        sourceWhat: object.what,
                        allowExitHouse: allowExitHouse
                    ) { newWhere, newWho in
                        apply(newWhere, newWho)
                        showLinkPicker = false
                    }
                }

                if let dest = resolvedLinkTarget(where_: where_, who: who) {
                    Button("Jump") {
                        model.jumpToObject(room: dest.room, slot: dest.slot)
                    }
                    .help("Jump to linked object")
                }

                if where_ != -1 || who == Int(Glider4Importer.exitHouseWho) {
                    Button("Unlink") {
                        apply(-1, 255)
                    }
                }
            }
        }
    }

    private func resolvedLinkTarget(where_: Int, who: Int) -> (room: Int, slot: Int)? {
        guard where_ != -1, who != 255, who != Int(Glider4Importer.exitHouseWho) else {
            return nil
        }
        let (floor, suite) = model.rt.extractFloorSuite(where_)
        let roomNum = model.roomIndex(floor: floor, suite: suite)
        guard roomNum != GC.roomIsEmpty else { return nil }
        return (roomNum, who)
    }

    @ViewBuilder
    private func linkTargetSummary(where_: Int, who: Int) -> some View {
        if who == Int(Glider4Importer.exitHouseWho) {
            Label("Exit House (Win)", systemImage: "flag.checkered")
                .foregroundStyle(.green)
        } else if where_ == -1 || who == 255 {
            Text("Not linked")
                .foregroundStyle(.secondary)
        } else {
            let (floor, suite) = model.rt.extractFloorSuite(where_)
            let roomNum = model.roomIndex(floor: floor, suite: suite)
            if roomNum == GC.roomIsEmpty {
                Text("→ Missing room (\(where_))")
                    .foregroundStyle(.red)
            } else {
                let roomName = model.rt.house.rooms[roomNum].name.string
                if who >= 0, who < GC.maxRoomObs,
                   let target = model.rt.house.rooms[roomNum].objects[who] {
                    Text("→ \(roomName) • #\(who) \(ObjectCatalog.name(for: target.what))")
                } else {
                    Text("→ \(roomName) • empty slot #\(who)")
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder
    private var incomingLinksSection: some View {
        let incoming = model.incomingLinks(toRoom: model.roomIndex, object: index)
        if !incoming.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("Linked From (\(incoming.count))").bold()
                ForEach(incoming) { link in
                    HStack {
                        Text("\(link.roomName) • #\(link.slot) \(link.objectName)")
                            .lineLimit(1)
                        Spacer()
                        Button("Jump") {
                            model.jumpToObject(room: link.roomIndex, slot: link.slot)
                        }
                        .controlSize(.mini)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func directionPicker(_ vector: Int) -> some View {
        Picker(
            "Direction",
            selection: Binding(
                get: { vector & 0x0F },
                set: { newValue in
                    model.updateObject(index) { obj in
                        if case let .blower(topLeft, dist, ini, state, _, tall) = obj.data {
                            obj.data = .blower(topLeft: topLeft, distance: dist, initial: ini, state: state, vector: UInt8(clamping: newValue), tall: tall)
                        }
                    }
                }
            )
        ) {
            Text("Up").tag(1)
            Text("Right").tag(2)
            Text("Down").tag(4)
            Text("Left").tag(8)
        }
    }

    private func toggleRow(_ label: String, _ value: Bool, apply: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { value }, set: { apply($0) }))
    }
}

/// Numeric text field paired with a stepper so large ranges (like PICT ID 3000..20000)
/// can be typed directly or fine-tuned step-by-step.
private struct NumericStepperRow: View {
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    let apply: (Int) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            Spacer(minLength: 4)
            TextField("", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .multilineTextAlignment(.trailing)
                .frame(width: 64)
                .focused($focused)
                .onSubmit {
                    commitText()
                }
                .onChange(of: focused) { _, isFocused in
                    if !isFocused {
                        commitText()
                    }
                }
                .accessibilityLabel(label)
            Stepper(
                "",
                value: Binding(
                    get: { max(range.lowerBound, min(range.upperBound, value)) },
                    set: { apply($0) }
                ),
                in: range,
                step: step
            )
            .labelsHidden()
        }
        .onAppear {
            text = String(value)
        }
        .onChange(of: value) { _, newValue in
            if !focused {
                text = String(newValue)
            }
        }
    }

    private func commitText() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = Int(trimmed) {
            let clamped = max(range.lowerBound, min(range.upperBound, parsed))
            text = String(clamped)
            if clamped != value {
                apply(clamped)
            }
        } else {
            text = String(value)
        }
    }
}

/// Searchable room & target-object picker popover replacing the 531-room nested Menu.
private struct LinkPickerPopover: View {
    @ObservedObject var model: EditorModel
    let sourceWhat: Int16
    let allowExitHouse: Bool
    let onSelect: (Int, Int) -> Void

    @State private var searchText = ""
    @State private var selectedRoom: Int? = nil
    @State private var filterValidTargets = true

    private var activeRooms: [Int] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var result: [Int] = []
        for i in model.rt.house.rooms.indices {
            let room = model.rt.house.rooms[i]
            guard Int(room.suite) != GC.roomIsEmpty else { continue }
            if query.isEmpty {
                result.append(i)
            } else {
                let name = room.name.string.lowercased()
                let coords = "f\(room.floor) s\(room.suite)"
                if name.contains(query) || coords.contains(query) {
                    result.append(i)
                }
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Link Target")
                    .font(.headline)
                Spacer()
                Toggle("Valid targets only", isOn: $filterValidTargets)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }

            TextField("Search rooms…", text: $searchText)
                .textFieldStyle(.roundedBorder)

            if allowExitHouse {
                Button {
                    let firstRoom = model.rt.firstRoomNumber()
                    let combo: Int
                    if firstRoom >= 0, firstRoom < model.rt.numberOfRooms {
                        let r = model.rt.house.rooms[firstRoom]
                        combo = model.packFloorSuite(floor: Int(r.floor), suite: Int(r.suite))
                    } else {
                        combo = 0
                    }
                    onSelect(combo, Int(Glider4Importer.exitHouseWho))
                } label: {
                    Label("Exit House (Win Game)", systemImage: "flag.checkered")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                List(activeRooms, id: \.self, selection: $selectedRoom) { r in
                    let room = model.rt.house.rooms[r]
                    VStack(alignment: .leading, spacing: 1) {
                        Text(roomDisplayName(r))
                            .font(.caption)
                            .lineLimit(1)
                        Text("Floor \(room.floor), Suite \(room.suite)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    .tag(r)
                }
                .frame(width: 190)

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    if let r = selectedRoom, r >= 0, r < model.rt.numberOfRooms {
                        let room = model.rt.house.rooms[r]
                        let allowed = EditorModel.validTargetKinds(
                            for: sourceWhat,
                            sameRoom: r == model.roomIndex
                        )
                        let candidates = targetSlots(in: room, allowed: allowed)
                        if candidates.isEmpty {
                            Text("No matching target objects in this room.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(8)
                            Spacer()
                        } else {
                            List(candidates, id: \.slot) { item in
                                Button {
                                    let combo = model.packFloorSuite(
                                        floor: Int(room.floor),
                                        suite: Int(room.suite)
                                    )
                                    onSelect(combo, item.slot)
                                } label: {
                                    HStack {
                                        Text("#\(item.slot)")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                        Text(item.name)
                                            .font(.caption)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        Text("Select a room to pick an object.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(8)
                        Spacer()
                    }
                }
                .frame(width: 210)
            }
            .frame(height: 260)
        }
        .padding(12)
        .frame(width: 436)
        .onAppear {
            selectedRoom = model.roomIndex
        }
    }

    private func roomDisplayName(_ r: Int) -> String {
        let name = model.rt.house.rooms[r].name.string
        if name.isEmpty {
            return "Room \(r)"
        }
        return name
    }

    private func targetSlots(in room: Room, allowed: Set<Int16>) -> [(slot: Int, name: String)] {
        var list: [(Int, String)] = []
        for o in 0..<GC.maxRoomObs {
            guard let target = room.objects[o] else { continue }
            if filterValidTargets && !allowed.contains(target.what) {
                continue
            }
            list.append((o, ObjectCatalog.name(for: target.what)))
        }
        return list
    }
}

/// Searchable object palette sheet grouped by category.
struct PaletteSheet: View {
    @ObservedObject var model: EditorModel
    @Binding var isPresented: Bool
    @State private var searchText = ""
    @State private var keepOpen = false

    private var filteredEntriesByCategory: [(category: String, entries: [ObjectCatalog.Entry])] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var sections: [(String, [ObjectCatalog.Entry])] = []
        for category in ObjectCatalog.categories {
            let matches = ObjectCatalog.entries.filter { entry in
                guard entry.category == category else { return false }
                if query.isEmpty { return true }
                return entry.name.lowercased().contains(query) || entry.category.lowercased().contains(query)
            }
            if !matches.isEmpty {
                sections.append((category, matches))
            }
        }
        return sections
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Add Object")
                    .font(.title3.bold())
                TextField("Search objects…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
            }
            .padding()

            List {
                ForEach(filteredEntriesByCategory, id: \.category) { section in
                    Section(section.category) {
                        ForEach(section.entries) { entry in
                            Button {
                                model.addObject(what: entry.what)
                                if !keepOpen {
                                    isPresented = false
                                }
                            } label: {
                                HStack {
                                    Text(entry.name)
                                    Spacer()
                                    if ObjectCatalog.invisibleStyles[entry.what] != nil {
                                        Text("Invisible")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Toggle("Keep open after adding", isOn: $keepOpen)
                    .font(.caption)
                Spacer()
                Button("Close") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()
        }
        .frame(width: 360, height: 500)
    }
}

/// Sheet for editing house-wide banner, trailer, and starting glider position.
private struct HouseInfoSheet: View {
    @ObservedObject var model: EditorModel
    @Binding var isPresented: Bool

    @State private var banner = ""
    @State private var trailer = ""
    @State private var initialH = 64
    @State private var initialV = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("House Settings")
                .font(.title3.bold())

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Welcome Banner").font(.headline)
                    Spacer()
                    Text("\(banner.count)/255")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                TextField("Shown before flight begins", text: $banner, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Victory Trailer").font(.headline)
                    Spacer()
                    Text("\(trailer.count)/255")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                TextField("Shown when the player completes the house", text: $trailer, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)
            }

            Divider()

            Text("Glider Start Position (First Room)")
                .font(.headline)
            NumericStepperRow(label: "Start X", value: initialH, range: 0...(GC.roomWide - GC.gliderWide), step: 4) {
                initialH = $0
            }
            NumericStepperRow(label: "Start Y", value: initialV, range: 0...(GC.tileHigh - GC.gliderHigh), step: 4) {
                initialV = $0
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)
                Button("Save Settings") {
                    model.setHouseInfo(banner: banner, trailer: trailer, initialH: initialH, initialV: initialV)
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            banner = model.rt.house.banner.string
            trailer = model.rt.house.trailer.string
            initialH = Int(model.rt.house.initial.h)
            initialV = Int(model.rt.house.initial.v)
        }
    }
}
