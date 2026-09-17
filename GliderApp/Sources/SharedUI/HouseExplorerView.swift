import SwiftUI

struct HouseExplorerSheet: View {
    let document: HouseExplorerDocument
    let onDismiss: () -> Void
    var onPlay: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("HOUSE MAP").font(.system(.caption2, design: .monospaced).bold()).tracking(2)
                        .foregroundStyle(FlightTheme.muted)
                    Text(document.map.name)
                        .font(.system(.headline, design: .serif))
                    Text(explorerSubtitle)
                        .font(.caption)
                        .foregroundStyle(FlightTheme.muted)
                }
                Spacer()
                if let onPlay {
                    FlightAction(title: "Fly this house", kind: .primary, action: onPlay)
                        .frame(maxWidth: 160)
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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .foregroundStyle(FlightTheme.ink)
            .background(FlightTheme.paper)

            HouseExplorerView(
                map: document.map,
                thumbnails: document.thumbnails,
                initiallySelectedRoom: document.initiallySelectedRoom)
        }
        .background(Color.black)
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
    @State private var selectedRoom: Int?
    @State private var scale: CGFloat = 1
    @State private var scaleAtMagnifyStart: CGFloat = 1
    @State private var pan = CGSize.zero
    @State private var panAtDragStart = CGSize.zero
    @State private var viewportSize = CGSize.zero
    @State private var visibleConnectionKinds: Set<HouseExplorerConnectionKind> = [
        .stairs, .duct, .airControl,
    ]

    init(
        map: HouseExplorerMap,
        thumbnails: [Int: CGImage] = [:],
        initiallySelectedRoom: Int? = nil
    ) {
        self.map = map
        self.thumbnails = thumbnails
        var initialRoom = initiallySelectedRoom
        if initialRoom == nil {
            initialRoom = map.firstRoomNumber ?? map.rooms.first?.id
        }
        _selectedRoom = State(initialValue: initialRoom)
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack {
                    Color(red: 0.035, green: 0.045, blue: 0.06)

                    Canvas(rendersAsynchronously: true) { context, size in
                        drawMap(context: &context, size: size)
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(panGesture)
                    .simultaneousGesture(magnifyGesture)
                    .simultaneousGesture(SpatialTapGesture().onEnded { value in
                        selectRoom(at: value.location, size: geo.size)
                    })

                    roomLayer(size: geo.size)

                    if showsTriggerDetails {
                        Canvas(rendersAsynchronously: true) { context, size in
                            drawConnections(
                                context: &context,
                                size: size,
                                useTriggerPoints: true)
                        }
                        .allowsHitTesting(false)
                    }

                    VStack {
                        HStack(alignment: .top) {
                            legend
                            Spacer()
                            zoomControls
                        }
                        Spacer()
                    }
                    .padding(12)
                    .allowsHitTesting(true)
                }
                .clipped()
                .onAppear {
                    viewportSize = geo.size
                    prepareInitialView(in: geo.size)
                }
                .onChange(of: geo.size) { _, newSize in
                    viewportSize = newSize
                }
            }

            roomInspector
        }
        .foregroundStyle(Color.white)
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                pan = CGSize(
                    width: panAtDragStart.width + value.translation.width,
                    height: panAtDragStart.height + value.translation.height)
            }
            .onEnded { _ in
                panAtDragStart = pan
            }
    }

    private var magnifyGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = clampedScale(scaleAtMagnifyStart * value)
            }
            .onEnded { _ in
                scaleAtMagnifyStart = scale
            }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("LINKS")
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            ForEach(HouseExplorerConnectionKind.allCases, id: \.rawValue) { kind in
                Button {
                    toggleConnectionKind(kind)
                } label: {
                    HStack(spacing: 7) {
                        Capsule()
                            .fill(color(for: kind))
                            .frame(width: 22, height: 3)
                        Text(kind.title)
                            .font(.caption2)
                        Image(systemName: connectionVisibilityIcon(for: kind))
                            .font(.caption2)
                    }
                    .opacity(connectionVisibilityOpacity(for: kind))
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 7) {
                Rectangle()
                    .fill(Color.green.opacity(0.85))
                    .frame(width: 22, height: 3)
                Text("Open room edge")
                    .font(.caption2)
            }
        }
        .padding(9)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }

    private var zoomControls: some View {
        HStack(spacing: 0) {
            Button {
                zoom(by: 0.8)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .frame(width: 34, height: 30)
            }
            Button {
                fitMap(to: viewportSize)
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .frame(width: 34, height: 30)
            }
            Button {
                zoom(by: 1.25)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .frame(width: 34, height: 30)
            }
        }
        .buttonStyle(.plain)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Map zoom controls")
    }

    @ViewBuilder
    private var roomInspector: some View {
        if let room = map.rooms.first(where: { $0.id == selectedRoom }) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(room.name)
                            .font(.headline)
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
                Spacer()
                Text(connectionSummary(for: room.id))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 66)
            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        } else {
            Text("Tap a room to inspect it. Drag to pan and pinch or use the buttons to zoom.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 66)
                .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        }
    }

    private func drawMap(context: inout GraphicsContext, size: CGSize) {
        guard !map.rooms.isEmpty else {
            let message = Text("This house has no rooms.")
                .font(.headline)
                .foregroundColor(.white)
            context.draw(context.resolve(message), at: CGPoint(x: size.width / 2, y: size.height / 2))
            return
        }

        let roomByID = Dictionary(uniqueKeysWithValues: map.rooms.map { ($0.id, $0) })
        drawFloorLabels(context: &context, size: size)

        if !showsTriggerDetails {
            drawConnections(
                roomByID: roomByID,
                context: &context,
                size: size,
                useTriggerPoints: false)
        }
    }

    private func drawConnections(
        context: inout GraphicsContext,
        size: CGSize,
        useTriggerPoints: Bool
    ) {
        let roomByID = Dictionary(uniqueKeysWithValues: map.rooms.map { ($0.id, $0) })
        drawConnections(
            roomByID: roomByID,
            context: &context,
            size: size,
            useTriggerPoints: useTriggerPoints)
    }

    private func drawConnections(
        roomByID: [Int: HouseExplorerRoom],
        context: inout GraphicsContext,
        size: CGSize,
        useTriggerPoints: Bool
    ) {
        for connection in map.connections {
            if !visibleConnectionKinds.contains(connection.kind) {
                continue
            }
            guard let source = roomByID[connection.sourceRoom],
                  let destination = roomByID[connection.destinationRoom] else {
                continue
            }
            drawConnection(
                connection, source: source, destination: destination,
                context: &context, size: size,
                useTriggerPoints: useTriggerPoints)
        }
    }

    private func roomLayer(size: CGSize) -> some View {
        ZStack {
            ForEach(map.rooms) { room in
                roomCard(room)
                    .frame(
                        width: Self.roomSize.width * scale,
                        height: Self.roomSize.height * scale)
                    .position(screenPoint(for: room, size: size))
            }
        }
        .allowsHitTesting(false)
    }

    private func roomCard(_ room: HouseExplorerRoom) -> some View {
        let selected = room.id == selectedRoom
        let width = Self.roomSize.width * scale
        let height = Self.roomSize.height * scale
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
        var thumbnailOpacity = 0.86
        if selected {
            thumbnailOpacity = 1
        }

        return ZStack {
            RoundedRectangle(cornerRadius: max(2, 11 * scale))
                .fill(fill)
                .overlay {
                    RoundedRectangle(cornerRadius: max(2, 11 * scale))
                        .stroke(border, lineWidth: borderWidth)
                }

            if let thumbnail = thumbnails[room.id] {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .clipShape(RoundedRectangle(cornerRadius: max(2, 10 * scale)))
                    .padding(max(1, 3 * scale))
                    .opacity(thumbnailOpacity)
            } else if width >= 26 && height >= 18 {
                Text("#\(room.id + 1)")
                    .font(.system(
                        size: max(7, min(15, 13 * scale)),
                        weight: .semibold,
                        design: .monospaced))
            }

            if scale >= 0.28 {
                Text("\(room.id + 1)")
                    .font(.system(
                        size: max(7, min(11, 9 * scale)),
                        weight: .bold,
                        design: .monospaced))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, max(2, 4 * scale))
                    .padding(.vertical, max(1, 2 * scale))
                    .background(Color.black.opacity(0.72), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(max(1, 5 * scale))
            }

            if room.isFirstRoom {
                Image(systemName: "star.fill")
                    .font(.system(size: max(7, 11 * scale), weight: .bold))
                    .foregroundStyle(Color.green)
                    .padding(max(2, 4 * scale))
                    .background(Color.black.opacity(0.72), in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(max(1, 5 * scale))
            }

            roomEdgeIndicators(room)
        }
    }

    private func roomEdgeIndicators(_ room: HouseExplorerRoom) -> some View {
        let indicator = Color.green.opacity(0.9)
        return ZStack {
            if room.topOpen {
                Capsule()
                    .fill(indicator)
                    .frame(width: max(4, Self.roomSize.width * scale * 0.28), height: 3)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            if room.bottomOpen {
                Capsule()
                    .fill(indicator)
                    .frame(width: max(4, Self.roomSize.width * scale * 0.28), height: 3)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            if room.leftOpen {
                Capsule()
                    .fill(indicator)
                    .frame(width: 3, height: max(4, Self.roomSize.height * scale * 0.35))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if room.rightOpen {
                Capsule()
                    .fill(indicator)
                    .frame(width: 3, height: max(4, Self.roomSize.height * scale * 0.35))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func drawFloorLabels(context: inout GraphicsContext, size: CGSize) {
        if scale < 0.22 {
            return
        }
        let floors = Set(map.rooms.map(\.floor)).sorted()
        for floor in floors {
            let floorRooms = map.rooms.filter { $0.floor == floor }
            guard let first = floorRooms.min(by: { $0.suite < $1.suite }) else {
                continue
            }
            var point = screenPoint(for: first, size: size)
            point.x -= Self.roomSize.width * scale / 2 + 10
            let label = Text("F\(floor)")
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

    private func selectRoom(at point: CGPoint, size: CGSize) {
        for room in map.rooms.reversed() {
            let hitRect = screenRect(for: room, size: size).insetBy(dx: -5, dy: -5)
            if hitRect.contains(point) {
                selectedRoom = room.id
                return
            }
        }
    }

    private func fitMap(to size: CGSize) {
        guard size.width > 1, size.height > 1, !map.rooms.isEmpty else {
            return
        }
        scale = fitScale(for: size)
        scaleAtMagnifyStart = scale
        pan = .zero
        panAtDragStart = .zero
    }

    /// Huge houses can contain hundreds of rooms. Opening them at a true
    /// whole-house fit makes each room only a few pixels wide, so start at
    /// a readable neighborhood around the entrance. The fit button still
    /// zooms all the way out to the complete house.
    private func prepareInitialView(in size: CGSize) {
        guard size.width > 1, size.height > 1, !map.rooms.isEmpty else {
            return
        }
        let fitted = fitScale(for: size)
        scale = fitted
        if scale < 0.18 {
            scale = 0.18
        }
        scaleAtMagnifyStart = scale
        pan = .zero
        if let selectedRoom,
           let room = map.rooms.first(where: { $0.id == selectedRoom }) {
            let offset = logicalOffset(for: room)
            pan = CGSize(width: -offset.x * scale, height: -offset.y * scale)
        }
        panAtDragStart = pan
    }

    private func fitScale(for size: CGSize) -> CGFloat {
        let bounds = mapBounds
        let horizontalScale = max(0.01, (size.width - 84) / bounds.width)
        let verticalScale = max(0.01, (size.height - 64) / bounds.height)
        return clampedScale(min(horizontalScale, verticalScale))
    }

    private func zoom(by factor: CGFloat) {
        scale = clampedScale(scale * factor)
        scaleAtMagnifyStart = scale
    }

    private func clampedScale(_ proposed: CGFloat) -> CGFloat {
        max(0.045, min(4, proposed))
    }

    private var showsTriggerDetails: Bool {
        scale >= Self.triggerDetailScale
    }

    private var mapBounds: (
        minFloor: Int, maxFloor: Int, minSuite: Int, width: CGFloat, height: CGFloat
    ) {
        let minFloor = map.rooms.map(\.floor).min() ?? 0
        let maxFloor = map.rooms.map(\.floor).max() ?? 0
        let minSuite = map.rooms.map(\.suite).min() ?? 0
        let maxSuite = map.rooms.map(\.suite).max() ?? 0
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
        var counts: [HouseExplorerConnectionKind: Int] = [:]
        for connection in map.connections {
            if connection.sourceRoom == roomID || connection.destinationRoom == roomID {
                counts[connection.kind, default: 0] += 1
            }
        }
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

    private func toggleConnectionKind(_ kind: HouseExplorerConnectionKind) {
        if visibleConnectionKinds.contains(kind) {
            visibleConnectionKinds.remove(kind)
        } else {
            visibleConnectionKinds.insert(kind)
        }
    }

    private func connectionVisibilityIcon(for kind: HouseExplorerConnectionKind) -> String {
        if visibleConnectionKinds.contains(kind) {
            return "checkmark.circle.fill"
        }
        return "circle"
    }

    private func connectionVisibilityOpacity(for kind: HouseExplorerConnectionKind) -> Double {
        if visibleConnectionKinds.contains(kind) {
            return 1
        }
        return 0.55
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
