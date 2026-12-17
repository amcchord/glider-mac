import SwiftUI
#if os(macOS)
import AppKit
#endif

struct HouseExplorerSheet: View {
    @ObservedObject var document: HouseExplorerDocument
    let onDismiss: () -> Void
    var onPlay: (() -> Void)? = nil

    var body: some View {
        #if os(iOS)
        MobilePane { content }.background(Color.black)
        #else
        content
        #endif
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(document.map.name)
                        .font(.system(.headline, design: .serif)).lineLimit(2)
                    Text(explorerSubtitle)
                        .font(.caption)
                        .foregroundStyle(FlightTheme.muted)
                }
                Spacer()
                if let onPlay {
                    Button(action: onPlay) {
                        Text("Fly").font(.headline).frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                        .accessibilityLabel("Fly this house")
                }
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(FlightTheme.rule))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close house explorer")
                .accessibilityIdentifier("map.close")
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 3)
            .foregroundStyle(FlightTheme.ink)
            .background(FlightTheme.paper)

            HouseExplorerView(
                map: document.map,
                thumbnails: document.thumbnails,
                initiallySelectedRoom: document.initiallySelectedRoom,
                onVisibleRoomsChanged: { visibleIDs in
                    document.prioritizeRooms(visibleIDs)
                })
        }
        .background(Color.black)
        .onAppear {
            var initialPriority: [Int] = []
            if let current = document.initiallySelectedRoom ?? document.map.firstRoomNumber {
                initialPriority.append(current)
            }
            document.startThumbnailRendering(prioritizing: initialPriority)
        }
        .onDisappear {
            document.cancelThumbnailRendering()
        }
    }

    private var explorerSubtitle: String {
        var era = "Glider PRO"
        if document.map.isGlider4 {
            era = "Glider 4.0"
        }
        return "\(era) • \(document.map.rooms.count) rooms"
    }
}

struct HouseExplorerView: View {
    private static let roomSize = CGSize(width: 210, height: 132)
    private static let roomStep = CGSize(width: 244, height: 182)
    private static let triggerDetailScale: CGFloat = 0.55

    let map: HouseExplorerMap
    let thumbnails: [Int: CGImage]
    var onVisibleRoomsChanged: (([Int]) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedRoom: Int?
    @State private var scale: CGFloat = 1
    @State private var pinchStart: (scale: CGFloat, pan: CGSize)?
    @State private var pan = CGSize.zero
    @State private var panAtDragStart = CGSize.zero
    @State private var viewportSize = CGSize.zero
    @State private var didPrepareInitialView = false
    @State private var fittingEntireHouse = false
    @State private var findingRoom = false
    @State private var roomQuery = ""
    @State private var visibleConnectionKinds: Set<HouseExplorerConnectionKind> = [
        .stairs, .duct, .airControl,
    ]

    init(
        map: HouseExplorerMap,
        thumbnails: [Int: CGImage] = [:],
        initiallySelectedRoom: Int? = nil,
        onVisibleRoomsChanged: (([Int]) -> Void)? = nil
    ) {
        self.map = map
        self.thumbnails = thumbnails
        self.onVisibleRoomsChanged = onVisibleRoomsChanged
        var initialRoom = initiallySelectedRoom
        if initialRoom == nil {
            initialRoom = map.firstRoomNumber ?? map.rooms.first?.id
        }
        _selectedRoom = State(initialValue: initialRoom)
    }

    var body: some View {
        VStack(spacing: 0) {
            mapToolbar
            GeometryReader { geo in
                ZStack {
                    Color(red: 0.035, green: 0.045, blue: 0.06)

                    // Single Canvas draws floor labels, room cards/thumbnails,
                    // open-wall indicators, and links so 500+ room houses stay
                    // constant-cost in SwiftUI's view tree.
                    Canvas(rendersAsynchronously: true) { context, size in
                        drawMap(context: &context, size: size)
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(panGesture)
                    .simultaneousGesture(magnifyGesture)
                    .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { value in
                        handleDoubleTap(at: value.location, size: geo.size)
                    })
                    .simultaneousGesture(SpatialTapGesture(count: 1).onEnded { value in
                        selectRoom(at: value.location, size: geo.size)
                    })

                    #if os(macOS)
                    MapScrollWheelOverlay(
                        onScroll: { delta, location, zoomModifier in
                            handleMacScroll(delta: delta, location: location, zoomModifier: zoomModifier, size: geo.size)
                        })
                    #endif
                }
                .environment(\.layoutDirection, .leftToRight)
                .clipped()
                .onAppear {
                    viewportSize = geo.size
                    prepareInitialViewIfNeeded(in: geo.size)
                }
                .onChange(of: geo.size) { _, newSize in
                    viewportSize = newSize
                    if fittingEntireHouse {
                        fitMap(to: newSize)
                        return
                    }
                    prepareInitialViewIfNeeded(in: newSize)
                    notifyVisibleRooms(in: newSize)
                }
            }

            roomInspector
        }
        .foregroundStyle(Color.white)
        .sheet(isPresented: $findingRoom) {
            #if os(iOS)
            MobilePane { finder }
            #else
            finder
            #endif
        }
    }

    private var finder: some View {
        RoomFinderSheet(map: map, query: $roomQuery, selectedRoom: selectedRoom,
                        onSelect: { room in focusRoom(room) }, onClose: { findingRoom = false })
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard pinchStart == nil else { return }
                fittingEntireHouse = false
                pan = CGSize(
                    width: panAtDragStart.width + value.translation.width,
                    height: panAtDragStart.height + value.translation.height)
            }
            .onEnded { _ in
                panAtDragStart = pan
                notifyVisibleRooms(in: viewportSize)
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? (scale, pan)
                pinchStart = start
                let anchor = CGPoint(x: (value.startAnchor.x - 0.5) * viewportSize.width,
                                     y: (value.startAnchor.y - 0.5) * viewportSize.height)
                setZoom(start.scale * value.magnification, from: start, anchor: anchor)
            }
            .onEnded { _ in
                pinchStart = nil
                panAtDragStart = pan
                notifyVisibleRooms(in: viewportSize)
            }
    }

    #if os(macOS)
    private func handleMacScroll(delta: CGSize, location: CGPoint, zoomModifier: Bool, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        fittingEntireHouse = false
        if zoomModifier {
            let factor = max(0.75, min(1.33, 1 + delta.height * 0.015))
            let anchor = CGPoint(x: location.x - size.width / 2, y: location.y - size.height / 2)
            setZoom(scale * factor, from: (scale, pan), anchor: anchor)
            panAtDragStart = pan
        } else {
            pan = CGSize(width: pan.width + delta.width, height: pan.height + delta.height)
            panAtDragStart = pan
        }
        notifyVisibleRooms(in: size)
    }
    #endif

    private var mapToolbar: some View {
        ViewThatFits(in: .horizontal) {
            toolbarControls(showLabels: true, showZoomLabels: true)
            toolbarControls(showLabels: true)
            toolbarControls(showLabels: false)
            ScrollView(.horizontal) { toolbarControls(showLabels: false) }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Color.white)
        .background(Color(red: 0.10, green: 0.12, blue: 0.14))
    }

    private func toolbarControls(showLabels: Bool, showZoomLabels: Bool = false) -> some View {
        HStack(spacing: 4) {
            Button { roomQuery = ""; findingRoom = true } label: {
                toolLabel("Find room", symbol: "magnifyingglass", showTitle: showLabels)
            }
            .accessibilityLabel("Find room").accessibilityIdentifier("map.find")
            .keyboardShortcut("f", modifiers: .command)
            Menu {
                ForEach(HouseExplorerConnectionKind.allCases, id: \.rawValue) { kind in
                    Toggle(isOn: Binding(get: { visibleConnectionKinds.contains(kind) },
                                         set: { enabled in
                                             if enabled { visibleConnectionKinds.insert(kind) }
                                             else { visibleConnectionKinds.remove(kind) }
                                         })) {
                        Label {
                            Text("\(kind.title) · \(colorName(for: kind))")
                        } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(color(for: kind))
                        }
                    }
                }
                Divider()
                Label("Green edges are open", systemImage: "line.diagonal")
            } label: {
                toolLabel("Links", symbol: "line.3.horizontal.decrease", showTitle: showLabels)
            }
            .accessibilityLabel("Map links").accessibilityIdentifier("map.links")
            Spacer(minLength: 0)
            #if os(macOS)
            zoomButton("Zoom out", symbol: "minus.magnifyingglass", id: "map.zoomOut", showTitle: showZoomLabels) {
                zoom(by: 0.8)
            }
            .keyboardShortcut("-", modifiers: [])
            zoomButton("Fit entire house", symbol: "arrow.up.left.and.arrow.down.right", id: "map.fit", showTitle: showZoomLabels) {
                fitMap(to: viewportSize)
            }
            .keyboardShortcut("0", modifiers: [])
            zoomButton("Zoom in", symbol: "plus.magnifyingglass", id: "map.zoomIn", showTitle: showZoomLabels) {
                zoom(by: 1.25)
            }
            .keyboardShortcut("=", modifiers: [])
            #else
            zoomButton("Zoom out", symbol: "minus.magnifyingglass", id: "map.zoomOut", showTitle: showZoomLabels) {
                zoom(by: 0.8)
            }
            zoomButton("Fit entire house", symbol: "arrow.up.left.and.arrow.down.right", id: "map.fit", showTitle: showZoomLabels) {
                fitMap(to: viewportSize)
            }
            zoomButton("Zoom in", symbol: "plus.magnifyingglass", id: "map.zoomIn", showTitle: showZoomLabels) {
                zoom(by: 1.25)
            }
            #endif
        }
        .buttonStyle(.plain)
    }

    private func toolLabel(_ title: String, symbol: String, showTitle: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            if showTitle { Text(title).font(.subheadline).fixedSize() }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func zoomButton(_ title: String, symbol: String, id: String, showTitle: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) { toolLabel(title, symbol: symbol, showTitle: showTitle).padding(.horizontal, 2) }
            .accessibilityLabel(title)
            .accessibilityValue(Text(scale, format: .percent.precision(.fractionLength(0))))
            .accessibilityIdentifier(id)
            .help(title)
    }

    private func focusRoom(_ room: HouseExplorerRoom) {
        findingRoom = false
        fittingEntireHouse = false
        selectedRoom = room.id
        scale = max(scale, 0.65)
        let offset = logicalOffset(for: room)
        pan = CGSize(width: -offset.x * scale, height: -offset.y * scale)
        panAtDragStart = pan
        notifyVisibleRooms(in: viewportSize)
        announceSelection(room)
    }

    private func announceSelection(_ room: HouseExplorerRoom) {
        let summary = connectionSummary(for: room.id)
        AccessibilityNotification.Announcement("Room \(room.id + 1), \(room.name). \(summary)").post()
    }

    @ViewBuilder
    private var roomInspector: some View {
        if let selectedRoom, let room = map.roomByID[selectedRoom] {
            let destinations = map.connectedDestinations(for: room.id)
            VStack(alignment: .leading, spacing: 6) {
                inspectorHeader(room: room)
                if !destinations.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(destinations) { dest in
                                if let targetRoom = map.roomByID[dest.roomID] {
                                    Button {
                                        focusRoom(targetRoom)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(color(for: dest.kind))
                                                .frame(width: 7, height: 7)
                                                .accessibilityHidden(true)
                                            Text(destinationLabel(dest))
                                                .font(.caption.weight(.medium))
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .frame(minHeight: 32)
                                        .background(Color.white.opacity(0.11), in: Capsule())
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Jump to \(targetRoom.name) via \(dest.kind.title)")
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        } else {
            Text("Tap a room to inspect it, double-tap to zoom in, drag to pan.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .padding(.horizontal, 16)
                .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        }
    }

    private var inspectorHeaderLayout: AnyLayout {
        if typeSize.isAccessibilitySize {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        }
        return AnyLayout(HStackLayout(alignment: .center, spacing: 14))
    }

    @ViewBuilder
    private func inspectorHeader(room: HouseExplorerRoom) -> some View {
        let layout = inspectorHeaderLayout
        layout {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(room.name)
                        .font(.headline)
                        .accessibilityIdentifier("map.selectedRoom")
                    if room.isFirstRoom {
                        Text("START")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.25), in: Capsule())
                    }
                }
                Text(roomLocation(room))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !typeSize.isAccessibilitySize {
                Spacer()
            }
            Text(connectionSummary(for: room.id))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func destinationLabel(_ destination: HouseExplorerDestination) -> String {
        if destination.isBidirectional {
            return "↔ \(destination.roomName)"
        }
        if destination.isOutgoing {
            return "→ \(destination.roomName)"
        }
        return "← \(destination.roomName)"
    }

    private func drawMap(context: inout GraphicsContext, size: CGSize) {
        guard !map.rooms.isEmpty else {
            let message = Text("This house has no rooms.")
                .font(.headline)
                .foregroundColor(.white)
            context.draw(context.resolve(message), at: CGPoint(x: size.width / 2, y: size.height / 2))
            return
        }

        drawFloorLabels(context: &context, size: size)

        if !showsTriggerDetails {
            drawConnections(
                context: &context,
                size: size,
                useTriggerPoints: false)
        }

        drawRooms(context: &context, size: size)

        if showsTriggerDetails {
            drawConnections(
                context: &context,
                size: size,
                useTriggerPoints: true)
        }
    }

    private func drawRooms(context: inout GraphicsContext, size: CGSize) {
        let viewport = CGRect(origin: .zero, size: size)
        let cornerRadius = max(2, 11 * scale)
        let imageCornerRadius = max(2, 10 * scale)
        let imageInset = max(1, 3 * scale)
        let indicatorColor = Color.green.opacity(0.9)

        for room in map.rooms {
            let rect = screenRect(for: room, size: size)
            guard rect.intersects(viewport) else { continue }
            let selected = room.id == selectedRoom

            var fill = Color(red: 0.16, green: 0.18, blue: 0.22)
            if !room.isStructure {
                fill = Color(red: 0.12, green: 0.2, blue: 0.2)
            }
            if map.isGlider4 {
                fill = Color(red: 0.23, green: 0.16, blue: 0.11)
            }
            if selected {
                fill = Color(red: 0.12, green: 0.31, blue: 0.52)
            }

            var border = Color.white.opacity(0.42)
            var borderWidth: CGFloat = 1
            if selected {
                border = Color.white.opacity(0.95)
                borderWidth = 2.5
            }

            let cardPath = Path(roundedRect: rect, cornerRadius: cornerRadius)
            context.fill(cardPath, with: .color(fill))

            if let thumbnail = thumbnails[room.id] {
                let imageRect = rect.insetBy(dx: imageInset, dy: imageInset)
                if imageRect.width > 1 && imageRect.height > 1 {
                    var thumbnailOpacity = 0.86
                    if selected {
                        thumbnailOpacity = 1
                    }
                    let clipPath = Path(roundedRect: imageRect, cornerRadius: imageCornerRadius)
                    context.drawLayer { layer in
                        layer.clip(to: clipPath)
                        layer.opacity = thumbnailOpacity
                        let resolved = layer.resolve(
                            Image(decorative: thumbnail, scale: 1).interpolation(.none))
                        layer.draw(resolved, in: imageRect)
                    }
                }
            } else if rect.width >= 26 && rect.height >= 18 {
                let placeholder = Text("#\(room.id + 1)")
                    .font(.system(
                        size: max(7, min(15, 13 * scale)),
                        weight: .semibold,
                        design: .monospaced))
                    .foregroundColor(.white)
                context.draw(
                    context.resolve(placeholder),
                    at: CGPoint(x: rect.midX, y: rect.midY),
                    anchor: .center)
            }

            context.stroke(cardPath, with: .color(border), lineWidth: borderWidth)

            if scale >= 0.28 {
                let fontSize = max(7, min(11, 9 * scale))
                let badgeText = Text("\(room.id + 1)")
                    .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                let resolvedText = context.resolve(badgeText)
                let textSize = resolvedText.measure(in: rect.size)
                let padH = max(2, 4 * scale)
                let padV = max(1, 2 * scale)
                let margin = max(1, 5 * scale)
                let pillSize = CGSize(
                    width: textSize.width + padH * 2,
                    height: textSize.height + padV * 2)
                let pillRect = CGRect(
                    x: rect.minX + margin,
                    y: rect.maxY - margin - pillSize.height,
                    width: pillSize.width,
                    height: pillSize.height)
                context.fill(
                    Path(roundedRect: pillRect, cornerRadius: pillSize.height / 2),
                    with: .color(Color.black.opacity(0.72)))
                context.draw(
                    resolvedText,
                    at: CGPoint(x: pillRect.midX, y: pillRect.midY),
                    anchor: .center)
            }

            if room.isFirstRoom {
                let margin = max(1, 5 * scale)
                let diameter = max(11, 18 * scale)
                let starRect = CGRect(
                    x: rect.minX + margin,
                    y: rect.minY + margin,
                    width: diameter,
                    height: diameter)
                context.fill(Path(ellipseIn: starRect), with: .color(Color.black.opacity(0.72)))
                let star = Text("★")
                    .font(.system(size: max(7, 11 * scale), weight: .bold))
                    .foregroundColor(.green)
                context.draw(
                    context.resolve(star),
                    at: CGPoint(x: starRect.midX, y: starRect.midY),
                    anchor: .center)
            }

            // Open-wall edge indicators (green)
            let horizontalLen = max(4, rect.width * 0.28)
            let verticalLen = max(4, rect.height * 0.35)
            if room.topOpen {
                let bar = CGRect(x: rect.midX - horizontalLen / 2, y: rect.minY, width: horizontalLen, height: 3)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(indicatorColor))
            }
            if room.bottomOpen {
                let bar = CGRect(x: rect.midX - horizontalLen / 2, y: rect.maxY - 3, width: horizontalLen, height: 3)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(indicatorColor))
            }
            if room.leftOpen {
                let bar = CGRect(x: rect.minX, y: rect.midY - verticalLen / 2, width: 3, height: verticalLen)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(indicatorColor))
            }
            if room.rightOpen {
                let bar = CGRect(x: rect.maxX - 3, y: rect.midY - verticalLen / 2, width: 3, height: verticalLen)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(indicatorColor))
            }
        }
    }

    private func drawConnections(
        context: inout GraphicsContext,
        size: CGSize,
        useTriggerPoints: Bool
    ) {
        for connection in map.connections {
            if !visibleConnectionKinds.contains(connection.kind) {
                continue
            }
            guard let source = map.roomByID[connection.sourceRoom],
                  let destination = map.roomByID[connection.destinationRoom] else {
                continue
            }
            drawConnection(
                connection, source: source, destination: destination,
                context: &context, size: size,
                useTriggerPoints: useTriggerPoints)
        }
    }

    private func drawFloorLabels(context: inout GraphicsContext, size: CGSize) {
        if scale < 0.22 {
            return
        }
        for first in map.floorLeaders {
            var point = screenPoint(for: first, size: size)
            point.x -= Self.roomSize.width * scale / 2 + 10
            guard CGRect(origin: .zero, size: size).insetBy(dx: -48, dy: -20).contains(point) else { continue }
            let label = Text("F\(first.floor)")
                .font(.system(size: max(8, 11 * scale), weight: .bold, design: .rounded))
                .foregroundColor(Color.white.opacity(0.5))
            context.draw(context.resolve(label), at: point, anchor: .trailing)
        }
    }

    private func drawConnection(
        _ connection: HouseExplorerConnection,
        source: HouseExplorerRoom,
        destination: HouseExplorerRoom,
        context: inout GraphicsContext,
        size: CGSize,
        useTriggerPoints: Bool
    ) {
        let sourceCenter = screenPoint(for: source, size: size)
        let destinationCenter = screenPoint(for: destination, size: size)
        let envelope = screenRect(for: source, size: size).union(screenRect(for: destination, size: size))
            .insetBy(dx: -100, dy: -100)
        guard envelope.intersects(CGRect(origin: .zero, size: size)) else { return }
        let lineColor = color(for: connection.kind)
        var style = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        if connection.kind == .airControl {
            style.dash = [3, 5]
        } else if connection.kind == .passage {
            style.dash = [8, 5]
        }

        if source.id == destination.id && !useTriggerPoints {
            let roomRect = screenRect(for: source, size: size)
            var loop = Path()
            let start = CGPoint(x: roomRect.maxX - 18, y: roomRect.minY + 8)
            let end = CGPoint(x: roomRect.maxX - 8, y: roomRect.minY + 18)
            loop.move(to: start)
            loop.addCurve(
                to: end,
                control1: CGPoint(x: roomRect.maxX + 42, y: roomRect.minY - 36),
                control2: CGPoint(x: roomRect.maxX + 46, y: roomRect.minY + 34))
            context.stroke(loop, with: .color(Color.black.opacity(0.7)),
                           style: StrokeStyle(lineWidth: 6, lineCap: .round))
            context.stroke(loop, with: .color(lineColor), style: style)
            return
        }

        var sourceEndpoint = edgePoint(from: sourceCenter, toward: destinationCenter)
        var destinationEndpoint = edgePoint(from: destinationCenter, toward: sourceCenter)
        if useTriggerPoints {
            sourceEndpoint = screenPoint(
                for: connection.sourceTrigger,
                in: source,
                size: size)
            if let destinationTrigger = connection.destinationTrigger {
                destinationEndpoint = screenPoint(
                    for: destinationTrigger,
                    in: destination,
                    size: size)
            }
        }
        let dx = destinationEndpoint.x - sourceEndpoint.x
        let dy = destinationEndpoint.y - sourceEndpoint.y
        let distance = max(1, hypot(dx, dy))
        let normal = CGPoint(x: -dy / distance, y: dx / distance)
        var bend = min(90, distance * 0.18)
        if connection.kind == .duct || connection.kind == .passage {
            bend = -bend
        }
        if abs(dy) > abs(dx) {
            bend *= 0.55
        }
        if source.id == destination.id {
            bend = max(44, Self.roomSize.width * scale * 0.3)
        }
        var control1 = CGPoint(
            x: sourceEndpoint.x + dx * 0.34 + normal.x * bend,
            y: sourceEndpoint.y + dy * 0.34 + normal.y * bend)
        var control2 = CGPoint(
            x: sourceEndpoint.x + dx * 0.66 + normal.x * bend,
            y: sourceEndpoint.y + dy * 0.66 + normal.y * bend)
        if source.id == destination.id && hypot(dx, dy) < 4 {
            let roomRect = screenRect(for: source, size: size)
            control1 = CGPoint(x: roomRect.maxX + 54, y: roomRect.minY - 30)
            control2 = CGPoint(x: roomRect.maxX + 54, y: roomRect.maxY + 30)
        }
        var path = Path()
        path.move(to: sourceEndpoint)
        path.addCurve(to: destinationEndpoint, control1: control1, control2: control2)
        context.stroke(path, with: .color(Color.black.opacity(0.72)),
                       style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        context.stroke(path, with: .color(lineColor), style: style)
        drawArrow(
            at: destinationEndpoint, from: control2, color: lineColor,
            context: &context)
        if connection.bidirectional {
            drawArrow(
                at: sourceEndpoint,
                from: control1,
                color: lineColor,
                context: &context)
        } else if useTriggerPoints {
            drawTriggerMarker(at: sourceEndpoint, color: lineColor, context: &context)
        }
    }

    private func drawTriggerMarker(
        at point: CGPoint,
        color: Color,
        context: inout GraphicsContext
    ) {
        let diameter = max(7, min(12, 8 * scale))
        let rect = CGRect(
            x: point.x - diameter / 2,
            y: point.y - diameter / 2,
            width: diameter,
            height: diameter)
        context.fill(Path(ellipseIn: rect), with: .color(Color.black.opacity(0.82)))
        context.stroke(
            Path(ellipseIn: rect),
            with: .color(color),
            lineWidth: 2.5)
    }

    private func drawArrow(
        at point: CGPoint, from previous: CGPoint, color: Color,
        context: inout GraphicsContext
    ) {
        let dx = point.x - previous.x
        let dy = point.y - previous.y
        let distance = max(1, hypot(dx, dy))
        let ux = dx / distance
        let uy = dy / distance
        let px = -uy
        let py = ux
        var arrow = Path()
        arrow.move(to: point)
        arrow.addLine(to: CGPoint(
            x: point.x - ux * 10 + px * 5,
            y: point.y - uy * 10 + py * 5))
        arrow.addLine(to: CGPoint(
            x: point.x - ux * 10 - px * 5,
            y: point.y - uy * 10 - py * 5))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(color))
    }

    private func screenPoint(for room: HouseExplorerRoom, size: CGSize) -> CGPoint {
        let bounds = mapBounds
        let logicalX = CGFloat(room.suite - bounds.minSuite) * Self.roomStep.width
            + Self.roomSize.width / 2
        let logicalY = CGFloat(bounds.maxFloor - room.floor) * Self.roomStep.height
            + Self.roomSize.height / 2
        let logicalCenterX = bounds.width / 2
        let logicalCenterY = bounds.height / 2
        return CGPoint(
            x: size.width / 2 + pan.width + (logicalX - logicalCenterX) * scale,
            y: size.height / 2 + pan.height + (logicalY - logicalCenterY) * scale)
    }

    private func screenRect(for room: HouseExplorerRoom, size: CGSize) -> CGRect {
        let center = screenPoint(for: room, size: size)
        let width = Self.roomSize.width * scale
        let height = Self.roomSize.height * scale
        return CGRect(
            x: center.x - width / 2,
            y: center.y - height / 2,
            width: width,
            height: height)
    }

    private func screenPoint(
        for trigger: CGPoint,
        in room: HouseExplorerRoom,
        size: CGSize
    ) -> CGPoint {
        let inset = max(1, 3 * scale)
        let contentRect = screenRect(for: room, size: size).insetBy(dx: inset, dy: inset)
        let horizontal = min(1, max(0, trigger.x / CGFloat(GC.roomWide)))
        let vertical = min(1, max(0, trigger.y / CGFloat(GC.tileHigh)))
        return CGPoint(
            x: contentRect.minX + contentRect.width * horizontal,
            y: contentRect.minY + contentRect.height * vertical)
    }

    private func edgePoint(from center: CGPoint, toward other: CGPoint) -> CGPoint {
        let dx = other.x - center.x
        let dy = other.y - center.y
        let halfWidth = Self.roomSize.width * scale / 2 + 3
        let halfHeight = Self.roomSize.height * scale / 2 + 3
        let xRatio = abs(dx) / max(1, halfWidth)
        let yRatio = abs(dy) / max(1, halfHeight)
        let divisor = max(1, max(xRatio, yRatio))
        return CGPoint(x: center.x + dx / divisor, y: center.y + dy / divisor)
    }

    private func room(at point: CGPoint, size: CGSize) -> HouseExplorerRoom? {
        for room in map.rooms.reversed() {
            let hitRect = screenRect(for: room, size: size).insetBy(dx: -5, dy: -5)
            if hitRect.contains(point) {
                return room
            }
        }
        return nil
    }

    /// Single tap selects a room for inspection without yanking the camera or zoom.
    private func selectRoom(at point: CGPoint, size: CGSize) {
        if let hit = room(at: point, size: size) {
            selectedRoom = hit.id
            announceSelection(hit)
        }
    }

    /// Double tap focuses a tapped room (zooming to readable detail) or zooms in
    /// around empty space.
    private func handleDoubleTap(at point: CGPoint, size: CGSize) {
        if let hit = room(at: point, size: size) {
            focusRoom(hit)
            return
        }
        let anchor = CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
        setZoom(scale * 1.5, from: (scale, pan), anchor: anchor)
        panAtDragStart = pan
        notifyVisibleRooms(in: size)
    }

    private func fitMap(to size: CGSize) {
        guard size.width > 1, size.height > 1, !map.rooms.isEmpty else {
            return
        }
        fittingEntireHouse = true
        scale = fitScale(for: size)
        pinchStart = nil
        pan = .zero
        panAtDragStart = .zero
        notifyVisibleRooms(in: size)
    }

    private func prepareInitialViewIfNeeded(in size: CGSize) {
        guard !didPrepareInitialView, size.width > 1, size.height > 1, !map.rooms.isEmpty else {
            return
        }
        didPrepareInitialView = true
        prepareInitialView(in: size)
        notifyVisibleRooms(in: size)
    }

    /// Huge houses can contain hundreds of rooms. Opening them at a true
    /// whole-house fit makes each room only a few pixels wide, so start at
    /// a readable neighborhood around the entrance. The fit button still
    /// zooms all the way out to the complete house.
    private func prepareInitialView(in size: CGSize) {
        let fitted = fitScale(for: size)
        scale = fitted
        scale = max(scale, min(0.55, size.width / (Self.roomStep.width * 3)))
        pinchStart = nil
        pan = .zero
        if let selectedRoom,
           let room = map.roomByID[selectedRoom] {
            let offset = logicalOffset(for: room)
            pan = CGSize(width: -offset.x * scale, height: -offset.y * scale)
        }
        panAtDragStart = pan
    }

    private func notifyVisibleRooms(in size: CGSize) {
        guard let onVisibleRoomsChanged, size.width > 1, size.height > 1 else { return }
        let viewport = CGRect(origin: .zero, size: size)
        let visibleIDs = map.rooms.compactMap { room -> Int? in
            if screenRect(for: room, size: size).intersects(viewport) {
                return room.id
            }
            return nil
        }
        if !visibleIDs.isEmpty {
            onVisibleRoomsChanged(visibleIDs)
        }
    }

    private func fitScale(for size: CGSize) -> CGFloat {
        let bounds = mapBounds
        let horizontalScale = max(1, size.width - 24) / bounds.width
        let verticalScale = max(1, size.height - 24) / bounds.height
        return min(4, horizontalScale, verticalScale)
    }

    private func zoom(by factor: CGFloat) {
        setZoom(scale * factor, from: (scale, pan), anchor: .zero)
        panAtDragStart = pan
        notifyVisibleRooms(in: viewportSize)
    }

    private func setZoom(_ proposed: CGFloat, from start: (scale: CGFloat, pan: CGSize), anchor: CGPoint) {
        fittingEntireHouse = false
        scale = clampedScale(proposed)
        pan = HouseMapZoom.pan(start.pan, from: start.scale, to: scale, around: anchor)
    }

    private func clampedScale(_ proposed: CGFloat) -> CGFloat {
        max(min(0.045, fitScale(for: viewportSize)), min(4, proposed))
    }

    private var showsTriggerDetails: Bool {
        scale >= Self.triggerDetailScale
    }

    private var mapBounds: (
        minFloor: Int, maxFloor: Int, minSuite: Int, width: CGFloat, height: CGFloat
    ) {
        let (minFloor, maxFloor, minSuite, maxSuite) = map.extents
        let width = CGFloat(maxSuite - minSuite) * Self.roomStep.width + Self.roomSize.width
        let height = CGFloat(maxFloor - minFloor) * Self.roomStep.height + Self.roomSize.height
        return (minFloor, maxFloor, minSuite, max(1, width), max(1, height))
    }

    private func logicalOffset(for room: HouseExplorerRoom) -> CGPoint {
        let bounds = mapBounds
        let logicalX = CGFloat(room.suite - bounds.minSuite) * Self.roomStep.width
            + Self.roomSize.width / 2
        let logicalY = CGFloat(bounds.maxFloor - room.floor) * Self.roomStep.height
            + Self.roomSize.height / 2
        return CGPoint(x: logicalX - bounds.width / 2, y: logicalY - bounds.height / 2)
    }

    private func connectionSummary(for roomID: Int) -> String {
        let counts = map.linkCounts[roomID] ?? [:]
        if counts.isEmpty {
            return "No mapped links"
        }
        var parts: [String] = []
        for kind in HouseExplorerConnectionKind.allCases {
            if let count = counts[kind] {
                parts.append("\(count) \(kind.title.lowercased())")
            }
        }
        return parts.joined(separator: " • ")
    }

    private func roomLocation(_ room: HouseExplorerRoom) -> String {
        if map.isGlider4 {
            return "Room \(room.id + 1) • Floor \(room.floor)"
        }
        return "Room \(room.id + 1) • Floor \(room.floor), Suite \(room.suite)"
    }

    private func colorName(for kind: HouseExplorerConnectionKind) -> String {
        switch kind {
        case .stairs: return "Orange"
        case .duct: return "Blue"
        case .airControl: return "Mint"
        case .passage: return "Purple"
        }
    }

    private func color(for kind: HouseExplorerConnectionKind) -> Color {
        switch kind {
        case .stairs:
            return Color(red: 1, green: 0.65, blue: 0.18)
        case .duct:
            return Color(red: 0.2, green: 0.72, blue: 1)
        case .airControl:
            return Color(red: 0.28, green: 0.9, blue: 0.65)
        case .passage:
            return Color(red: 0.74, green: 0.5, blue: 0.98)
        }
    }
}

/// Separate sheet view so `@FocusState` auto-focuses the room query field reliably.
private struct RoomFinderSheet: View {
    let map: HouseExplorerMap
    @Binding var query: String
    let selectedRoom: Int?
    let onSelect: (HouseExplorerRoom) -> Void
    let onClose: () -> Void
    @FocusState private var queryFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Find room").font(.headline)
                Spacer()
                Button(action: onClose) {
                    Text("Close").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("map.find.close")
            }
            HStack {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Room name or number", text: $query)
                    .focused($queryFocused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("map.query")
                    .onSubmit {
                        let results = map.rooms(matching: query)
                        if let match = results.first {
                            onSelect(match)
                        }
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                        queryFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear room search")
                    .accessibilityIdentifier("map.query.clear")
                }
            }
            .padding(.horizontal, 8).frame(minHeight: 44)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            let results = map.rooms(matching: query)
            if results.isEmpty {
                Text("No matching rooms").foregroundStyle(.secondary)
                    .padding(.vertical, 8)
                Spacer()
            } else {
                List(results) { room in
                    Button {
                        onSelect(room)
                    } label: {
                        HStack {
                            Text("#\(room.id + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text(room.name)
                            Spacer()
                            if selectedRoom == room.id { Image(systemName: "checkmark") }
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Room \(room.id + 1), \(room.name)")
                    .accessibilityIdentifier("map.result.\(room.id)")
                }
                .listStyle(.plain)
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)
        .onAppear {
            queryFocused = true
        }
        #if os(macOS)
        .frame(minWidth: 320, idealWidth: 390, minHeight: 260, idealHeight: 460)
        #endif
    }
}

#if os(macOS)
/// Forwards trackpad/mouse scroll wheel events over the macOS map canvas
/// without blocking drag or tap gestures.
private struct MapScrollWheelOverlay: NSViewRepresentable {
    let onScroll: (_ delta: CGSize, _ location: CGPoint, _ zoomModifier: Bool) -> Void

    func makeNSView(context: Context) -> ScrollMonitorNSView {
        let view = ScrollMonitorNSView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: ScrollMonitorNSView, context: Context) {
        nsView.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: ScrollMonitorNSView, coordinator: ()) {
        nsView.stopMonitoring()
    }

    final class ScrollMonitorNSView: NSView {
        var onScroll: ((_ delta: CGSize, _ location: CGPoint, _ zoomModifier: Bool) -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }

        private func startMonitoring() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self,
                      let window = self.window,
                      event.window === window,
                      window.attachedSheet == nil else {
                    return event
                }
                let local = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(local) else {
                    return event
                }
                let flippedY = self.bounds.height - local.y
                let location = CGPoint(x: local.x, y: flippedY)
                let zoomModifier = event.modifierFlags.contains(.option)
                    || event.modifierFlags.contains(.command)
                    || !event.hasPreciseScrollingDeltas
                let delta: CGSize
                if event.hasPreciseScrollingDeltas {
                    delta = CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY)
                } else {
                    delta = CGSize(width: event.scrollingDeltaX * 12, height: event.scrollingDeltaY * 12)
                }
                self.onScroll?(delta, location, zoomModifier)
                return nil
            }
        }

        func stopMonitoring() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            stopMonitoring()
        }
    }
}
#endif
