import CoreGraphics
import Foundation

/// The six side controls plus the center pause region.
enum TouchZone: Hashable {
    case moveLeft
    case moveRight
    case fireLeft
    case fireRight
    case energizeLeft
    case energizeRight
    case center
}

/// Which screen edge contains a point.
enum TouchPad: Hashable {
    case back
    case forward
    case none
}

/// Pure geometry edge insets (in physical left/right coordinates) so full-bleed
/// touch pads can extend to physical screen bezels while keeping icons and room
/// content clear of camera islands and rounded corners.
struct TouchEdgeInsets: Equatable {
    var leading: CGFloat = 0
    var trailing: CGFloat = 0
    var top: CGFloat = 0
    var bottom: CGFloat = 0

    static let zero = TouchEdgeInsets()
}

/// Device-independent interpretation of the six visible control zones.
/// Keyboard and gamepad mappings use the same direction/energize smarts as
/// touch: an explicit movement hold wins over an energize button's edge.
struct ControlZoneSnapshot: Equatable {
    var activeZones: Set<TouchZone> = []
    var neutralEnergizeHeld: Bool = false

    private var explicitMoveLeftHeld: Bool { activeZones.contains(.moveLeft) }
    private var explicitMoveRightHeld: Bool { activeZones.contains(.moveRight) }
    private var hasExplicitMovement: Bool {
        explicitMoveLeftHeld || explicitMoveRightHeld
    }

    var moveLeftHeld: Bool {
        if hasExplicitMovement {
            return explicitMoveLeftHeld
        }
        return activeZones.contains(.energizeLeft)
    }

    var moveRightHeld: Bool {
        if hasExplicitMovement {
            return explicitMoveRightHeld
        }
        return activeZones.contains(.energizeRight)
    }

    var energizeHeld: Bool {
        neutralEnergizeHeld || activeZones.contains(.energizeLeft) || activeZones.contains(.energizeRight)
    }

    var fireHeld: Bool {
        activeZones.contains(.fireLeft) || activeZones.contains(.fireRight)
    }
}

/// Where the thumb controls sit on a given screen. One value drives both
/// hit testing and the drawn legend, so each label marks its true region.
struct TouchLayout: Equatable {
    var size: CGSize
    var padWidth: CGFloat = 0
    private var padBounds: CGRect = .zero
    private var reserved: [CGRect] = []
    private var safeEdgeInsets: TouchEdgeInsets = .zero
    private var isLowerBank = false
    private var fireFraction: CGFloat = 0.27
    private var energizeFraction: CGFloat = 0.73
    var roomRect: CGRect = .zero
    var scoreboardRect: CGRect = .zero
    var showsMetricLabels = false
    init(size: CGSize) { self.size = size }
    var gameRect: CGRect { scoreboardRect.union(roomRect) }
    var gameSize: CGSize { gameRect.size }
    var scoreboardHeight: CGFloat { scoreboardRect.height }
    enum ScoreboardRows { case single, stacked, pairs, compactPairs, column }

    /// Keep SwiftUI's row heights and the reserved geometry in agreement.
    var scoreboardRows: ScoreboardRows {
        if scoreboardRect.width < 220 { return .column }
        if scoreboardHeight >= 132 { return .pairs }
        if scoreboardHeight >= 88 {
            if scoreboardRect.width < 360 { return .compactPairs }
            return .stacked
        }
        return .single
    }
    var padTop: CGFloat { padBounds.minY }
    var controlsBottom: CGFloat { padBounds.maxY }
    var fireEndY: CGFloat { padTop + padBounds.height * fireFraction }
    var energizeStartY: CGFloat { padTop + padBounds.height * energizeFraction }

    static let pauseTapMaxDuration: TimeInterval = 0.4
    static let pauseTapMaxDrift: CGFloat = 24
    static let pauseTapEdgeBuffer: CGFloat = 12

    /// The size is the local window canvas (which may bleed into horizontal
    /// safe areas when `safeEdgeInsets` is provided). Reserved regions use the
    /// same local coordinate space.
    static func standard(
        for size: CGSize, displayScale: CGFloat = 2, keyboardAttached: Bool = false,
        divisions: [CGRect] = [], occlusions: [CGRect] = [],
        safeEdgeInsets: TouchEdgeInsets = .zero
    ) -> TouchLayout {
        var result = TouchLayout(size: size)
        result.reserved = divisions + occlusions
        result.safeEdgeInsets = safeEdgeInsets
        let regions = MobileDisplayRegions(size: size, divisions: divisions, occlusions: occlusions)
        let density = max(1, displayScale)
        if let panes = regions.panes {
            let first = regions.unobstructed(panes.first)
            let second = regions.unobstructed(panes.second)
            if panes.horizontal {
                if Self.canUseLaptopDeck(upperPane: first, deck: second, keyboardAttached: keyboardAttached) {
                    result.roomRect = Self.laptopRoomRect(in: first)
                    result.layoutLaptopDeck(in: second, keyboardAttached: keyboardAttached)
                    return result
                }
            } else if keyboardAttached || min(first.maxY, second.maxY) - max(first.minY, second.minY) >= 132 {
                result.layoutBook(left: first, right: second, density: density, keyboardAttached: keyboardAttached)
                return result
            }
        }
        // A fold too small for two usable panes falls back to one clear page.
        let usable = regions.preferredPane
        guard !usable.isEmpty else { return result }
        var stage = usable
        var pads = usable
        let spacious = min(usable.width, usable.height) >= 520
        // In short, nearly square windows a lower bank would take most of
        // the height. Side controls leave substantially more room to fly.
        var below = usable.height >= 320 && usable.width < usable.height
        if usable.height >= 440 { below = usable.width < usable.height * 1.3 }
        let safe = regions.preferredPane(safeEdgeInsets: safeEdgeInsets)
        if !below {
            // A camera already removed by unobstructed() needs no further
            // horizontal offset. The remaining insets are local to this pane.
            result.safeEdgeInsets.leading = max(0, safe.minX - usable.minX)
            result.safeEdgeInsets.trailing = max(0, usable.maxX - safe.maxX)
        }
        result.isLowerBank = below

        var stackedAtSides = false
        if !keyboardAttached {
            if below {
                // Anchor the lower bank to the physical bottom bounds before
                // avoiding any occlusion that actually overlaps the bank, so a
                // top-corner camera never pulls the bottom thumbs inward.
                var bankRegion = regions.bounds
                if regions.panes != nil {
                    bankRegion = pads
                }
                let padHeight = min(300, max(132, bankRegion.height * 0.32), bankRegion.height)
                let bottomGap = min(28, max(0, (bankRegion.height - padHeight) * 0.08))
                let rawPads = CGRect(
                    x: bankRegion.minX,
                    y: bankRegion.maxY - bottomGap - padHeight,
                    width: bankRegion.width,
                    height: padHeight)
                pads = regions.unobstructed(rawPads)
                if pads.height < 132 {
                    pads = usable
                    let fallbackHeight = min(300, max(132, pads.height * 0.32), pads.height)
                    let fallbackGap = min(28, max(0, (pads.height - fallbackHeight) * 0.08))
                    pads = CGRect(
                        x: pads.minX,
                        y: pads.maxY - fallbackGap - fallbackHeight,
                        width: pads.width,
                        height: fallbackHeight)
                }
                stage.size.height = max(0, min(stage.maxY, pads.minY - 12) - stage.minY)
                let maxHalf: CGFloat
                if pads.width >= 112 {
                    maxHalf = (pads.width - 24) / 2
                } else {
                    maxHalf = pads.width / 2
                }
                result.padWidth = min(190, max(44, pads.width * 0.36), maxHalf)
            } else {
                stackedAtSides = true
                // Both pads have the same width. Reserve the larger inset
                // plus a 44-point visible glyph area and the four-point gap.
                let margin = max(result.safeEdgeInsets.leading, result.safeEdgeInsets.trailing)
                stage = stage.insetBy(dx: min(48 + margin, stage.width * 0.25), dy: 0)
                if spacious {
                    stage = stage.insetBy(dx: 0, dy: 16)
                    let height = min(380, pads.height * 0.54)
                    let center = min(pads.minY + pads.height * 0.64, pads.maxY - height / 2 - 24)
                    pads = CGRect(x: pads.minX, y: center - height / 2, width: pads.width, height: height)
                }
            }
        } else if !below {
            stage = safe
        }

        guard !stage.isEmpty else { return result }
        let width = CGFloat(GC.roomWide)
        let height = CGFloat(GC.tileHigh)
        func align(_ value: CGFloat) -> CGFloat { (value * density).rounded(.down) / density }

        // Let the strip be wider than the raster in short windows. Only the
        // room title may truncate; the pause target and counters must fit.
        var header: CGFloat = 44
        if spacious { header = 56 }
        if stage.width < 490 { header = 88 }
        if stage.width < 360 { header = 132 }
        // The native rows have fixed heights. A fractional header can spill
        // onto the room; use two compact counter rows in a short window.
        if stage.width >= 220 && stage.width < 360 && stage.height < 220 { header = 88 }
        header = min(header, stage.height)
        let fit = min(stage.width / width, (stage.height - header) / height)
        var scale = fit
        // Snap to whole physical display pixels only on spacious full-size
        // viewports when upscaling and flooring keeps at least 80% of width.
        // Portrait phones, iPad Split View, and iPad mini portrait stay full-fit.
        if spacious && fit >= 1.0 {
            let pixels = floor(fit * density)
            if pixels >= 1 && (pixels / (fit * density)) >= 0.80 {
                scale = pixels / density
            }
        }
        let roomSize = CGSize(width: width * scale, height: height * scale)
        let x = max(stage.minX, align(stage.midX - roomSize.width / 2))
        let y = max(stage.minY, align(stage.midY - (roomSize.height + header) / 2))
        var stripWidth = max(roomSize.width, min(490, stage.width))
        if header > 60 { stripWidth = stage.width }
        let stripX = max(stage.minX, align(stage.midX - stripWidth / 2))
        result.scoreboardRect = CGRect(x: stripX, y: y, width: stripWidth, height: header)
        result.roomRect = CGRect(x: x, y: y + header, width: roomSize.width, height: roomSize.height)
        result.showsMetricLabels = (spacious && stripWidth >= 680) || header > 60
        if !keyboardAttached {
            if stackedAtSides {
                let gutter = min(result.gameRect.minX - pads.minX, pads.maxX - result.gameRect.maxX)
                result.padWidth = max(0, min(160, gutter - 4))
            }
            result.padBounds = pads
            result.applyThumbZoneProportions()
        }
        return result
    }

    /// Work from each page's clear rectangle separately: a bottom camera
    /// near the fold must not push both thumbs onto the same page.
    private mutating func layoutBook(left: CGRect, right: CGRect, density: CGFloat, keyboardAttached: Bool) {
        var stage = left
        var instruments = right
        let cardHeight: CGFloat = 132
        if !keyboardAttached {
            let top = max(left.minY, right.minY)
            let bottom = min(left.maxY, right.maxY)
            let available = bottom - top
            let width = right.maxX - left.minX
            if available >= cardHeight + 12 + 132 {
                isLowerBank = true
                let bankHeight = min(300, max(132, size.height * 0.32), available - cardHeight - 12)
                let gap = min(28, (available - bankHeight) * 0.08, available - bankHeight - cardHeight - 12)
                padBounds = CGRect(x: left.minX, y: bottom - gap - bankHeight, width: width, height: bankHeight)
                padWidth = min(190, width * 0.36, left.width, right.width)
                stage.size.height = padTop - 12 - stage.minY
                instruments.size.height = padTop - 12 - instruments.minY
            } else {
                // Short book windows need the outer columns, not a lower bank
                // that collapses the room or hides the score and Pause.
                padWidth = min(90, max(44, min(left.width, right.width) * 0.22))
                padBounds = CGRect(x: left.minX, y: top, width: width, height: available)
                stage = left.divided(atDistance: padWidth, from: .minXEdge).remainder
                instruments = right.divided(atDistance: padWidth, from: .maxXEdge).remainder
            }
            applyThumbZoneProportions()
        }
        func align(_ value: CGFloat) -> CGFloat { (value * density).rounded(.down) / density }
        let width = CGFloat(GC.roomWide)
        let height = CGFloat(GC.tileHigh)
        let scale = min(stage.width / width, stage.height / height)
        let room = CGSize(width: width * scale, height: height * scale)
        roomRect = CGRect(x: max(stage.minX, align(stage.midX - room.width / 2)),
                          y: max(stage.minY, align(stage.midY - room.height / 2)),
                          width: room.width, height: room.height)
        let inset = min(12, instruments.width * 0.025)
        scoreboardRect = CGRect(x: instruments.minX + inset,
                                y: max(instruments.minY, align(instruments.midY - cardHeight / 2)),
                                width: instruments.width - 2 * inset, height: cardHeight)
        showsMetricLabels = true
    }

    private static func canUseLaptopDeck(upperPane: CGRect, deck: CGRect, keyboardAttached: Bool) -> Bool {
        guard !upperPane.isEmpty, !deck.isEmpty else { return false }
        if keyboardAttached {
            return deck.height >= 44 && deck.width >= 120
        }
        guard deck.height >= 132 else { return false }
        let header = laptopHeaderHeight(forWidth: deck.width)
        if deck.height >= header + 132 {
            return deck.width >= 120
        }
        // A single-column status card can sit between two 44-point pads.
        return deck.width >= 120 + 2 * 44
    }

    private static func laptopHeaderHeight(forWidth width: CGFloat) -> CGFloat {
        if width < 360 { return 132 }
        if width < 490 { return 88 }
        return 56
    }

    /// Preserve full upper-pane room fill on normal Duo laptop windows, while
    /// preventing extreme aspect-ratio distortion on narrow split windows that
    /// happen to straddle a horizontal fold.
    private static func laptopRoomRect(in upperPane: CGRect) -> CGRect {
        let nativeWidth = CGFloat(GC.roomWide)
        let nativeHeight = CGFloat(GC.tileHigh)
        let nativeAspect = nativeWidth / nativeHeight
        let paneAspect = upperPane.width / max(1, upperPane.height)
        if paneAspect >= nativeAspect * 0.72 && paneAspect <= nativeAspect * 1.38 {
            return upperPane
        }
        let fit = min(upperPane.width / nativeWidth, upperPane.height / nativeHeight)
        let roomSize = CGSize(width: nativeWidth * fit, height: nativeHeight * fit)
        return CGRect(
            x: upperPane.midX - roomSize.width / 2,
            y: upperPane.midY - roomSize.height / 2,
            width: roomSize.width,
            height: roomSize.height)
    }

    /// Give movement (`BACK` / `FORWARD`) a thumb-dominant ~46% middle band,
    /// while keeping `FIRE` above and `ENERGIZE` below at least 44 points tall.
    private mutating func applyThumbZoneProportions() {
        guard padBounds.height > 0 else { return }
        let minEnd = min(1.0 / 3.0, 44.0 / padBounds.height)
        let endFraction = max(0.27, minEnd)
        fireFraction = endFraction
        energizeFraction = 1.0 - endFraction
    }

    /// The fold separates a dedicated room display from the lower instruments.
    /// Removing touch controls must not move the room or bring the HUD upstairs.
    private mutating func layoutLaptopDeck(in deck: CGRect, keyboardAttached: Bool) {
        guard !deck.isEmpty else { return }
        isLowerBank = true
        let header = Self.laptopHeaderHeight(forWidth: deck.width)
        scoreboardRect = CGRect(x: deck.minX, y: deck.minY, width: deck.width, height: min(header, deck.height))
        showsMetricLabels = true
        guard !keyboardAttached else { return }

        let maxHalf: CGFloat
        if deck.width >= 112 {
            maxHalf = (deck.width - 24) / 2
        } else {
            maxHalf = deck.width / 2
        }
        padWidth = min(180, max(44, deck.width * 0.34), maxHalf)
        let minimumBankHeight: CGFloat = 3 * 44
        if deck.height >= header + minimumBankHeight {
            // Place the scoreboard directly beneath the fold crease as a visual
            // buffer, then seat the thumb bank in the lower comfortable zone.
            let bank = deck.divided(atDistance: header, from: .minYEdge).remainder
            let height = min(300, bank.height)
            let bottomGap = min(16, max(0, (bank.height - height) * 0.35))
            padBounds = CGRect(
                x: bank.minX,
                y: bank.maxY - bottomGap - height,
                width: bank.width,
                height: height)
        } else {
            // A short window has no space for a strip above three touch rows.
            // Keep the status card between thumbs; below 308 points wide its
            // metrics stack individually instead of sharing two rows.
            padWidth = min(padWidth, max(44, (deck.width - 220) / 2))
            let height = min(132, deck.height)
            scoreboardRect = CGRect(x: deck.minX + padWidth, y: deck.midY - height / 2,
                                    width: deck.width - 2 * padWidth, height: height)
            let bankHeight = min(300, deck.height)
            padBounds = CGRect(
                x: deck.minX,
                y: deck.midY - bankHeight / 2,
                width: deck.width,
                height: bankHeight)
        }
        applyThumbZoneProportions()
    }

    func acceptsTouch(at point: CGPoint) -> Bool {
        CGRect(origin: .zero, size: size).contains(point) && !reserved.contains { $0.contains(point) }
    }

    func pad(at point: CGPoint) -> TouchPad {
        guard padWidth > 0, padBounds.contains(point) else { return .none }
        if point.x < padBounds.minX + padWidth { return .back }
        if point.x >= padBounds.maxX - padWidth { return .forward }
        return .none
    }

    /// Control bound by a fresh touch. Once down, the touch keeps this
    /// control even if the thumb drifts into another region.
    func zone(at point: CGPoint) -> TouchZone {
        let pad = pad(at: point)
        if pad == .none {
            return .center
        }
        if point.y < fireEndY {
            if pad == .back {
                return .fireLeft
            }
            return .fireRight
        }
        if point.y > energizeStartY {
            if pad == .back {
                return .energizeLeft
            }
            return .energizeRight
        }
        if pad == .back {
            return .moveLeft
        }
        return .moveRight
    }

    /// Inner portion of the room that accepts a single-finger tap to pause.
    /// Excludes the scoreboard, the gap between lower-bank pads, and a slim
    /// buffer beside any adjacent pad edge so missed controls never pause play.
    var pauseTapRect: CGRect {
        guard !roomRect.isEmpty else { return .zero }
        var rect = roomRect
        if padWidth > 0 {
            let buffer = Self.pauseTapEdgeBuffer
            let leftColumn = CGRect(x: padBounds.minX, y: padBounds.minY, width: padWidth, height: padBounds.height)
            let rightColumn = CGRect(x: padBounds.maxX - padWidth, y: padBounds.minY, width: padWidth, height: padBounds.height)
            if leftColumn.maxY > rect.minY && leftColumn.minY < rect.maxY {
                let minX = max(rect.minX, leftColumn.maxX + buffer)
                if minX < rect.maxX {
                    rect = CGRect(x: minX, y: rect.minY, width: rect.maxX - minX, height: rect.height)
                }
            }
            if rightColumn.maxY > rect.minY && rightColumn.minY < rect.maxY {
                let maxX = min(rect.maxX, rightColumn.minX - buffer)
                if maxX > rect.minX {
                    rect = CGRect(x: rect.minX, y: rect.minY, width: maxX - rect.minX, height: rect.height)
                }
            }
            if padBounds.minY >= rect.maxY - buffer && padBounds.minY <= rect.maxY + buffer {
                let maxY = min(rect.maxY, padBounds.minY - buffer)
                if maxY > rect.minY {
                    rect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: maxY - rect.minY)
                }
            }
        }
        return rect
    }

    func isPauseTapLocation(_ point: CGPoint) -> Bool {
        acceptsTouch(at: point) && zone(at: point) == .center && pauseTapRect.contains(point)
    }

    /// Screen rect of one control zone, used to draw the legend and hit area.
    func rect(of zone: TouchZone) -> CGRect {
        let leftX = padBounds.minX
        let rightX = padBounds.maxX - padWidth
        let moveHeight = energizeStartY - fireEndY
        let energizeHeight = controlsBottom - energizeStartY
        switch zone {
        case .moveLeft:
            return CGRect(x: leftX, y: fireEndY, width: padWidth, height: moveHeight)
        case .moveRight:
            return CGRect(x: rightX, y: fireEndY, width: padWidth, height: moveHeight)
        case .fireLeft:
            return CGRect(x: leftX, y: padTop, width: padWidth, height: fireEndY - padTop)
        case .fireRight:
            return CGRect(x: rightX, y: padTop, width: padWidth, height: fireEndY - padTop)
        case .energizeLeft:
            return CGRect(x: leftX, y: energizeStartY, width: padWidth, height: energizeHeight)
        case .energizeRight:
            return CGRect(
                x: rightX, y: energizeStartY, width: padWidth, height: energizeHeight)
        case .center:
            return CGRect(
                x: leftX + padWidth, y: padTop,
                width: max(0, padBounds.width - padWidth * 2), height: padBounds.height)
        }
    }

    /// Safe visual region inside a control zone for drawing icons and captions,
    /// offset clear of the Dynamic Island / horizontal bezel safe area while
    /// keeping the full hit rect live all the way to the physical edge.
    func glyphRect(of zone: TouchZone) -> CGRect {
        let hit = rect(of: zone)
        guard hit.width > 0, hit.height > 0 else { return hit }
        switch zone {
        case .fireLeft, .moveLeft, .energizeLeft:
            let inset = glyphEdgeInset(for: safeEdgeInsets.leading, padWidth: hit.width)
            return CGRect(x: hit.minX + inset, y: hit.minY, width: hit.width - inset, height: hit.height)
        case .fireRight, .moveRight, .energizeRight:
            let inset = glyphEdgeInset(for: safeEdgeInsets.trailing, padWidth: hit.width)
            return CGRect(x: hit.minX, y: hit.minY, width: hit.width - inset, height: hit.height)
        case .center:
            return hit
        }
    }

    private func glyphEdgeInset(for safeInset: CGFloat, padWidth: CGFloat) -> CGFloat {
        guard safeInset > 0 else { return 0 }
        if isLowerBank {
            // Lower-bank pads are already wide; nudge subtly clear of rounded
            // bezel corners without shifting glyphs off-balance.
            return min(16, safeInset * 0.2, max(0, padWidth - 64))
        }
        return min(safeInset, max(0, padWidth - 44))
    }
}

/// Tracks active touches. Each touch binds to one control at touch-down.
/// An explicit movement hold determines direction; when there is no such
/// hold, an energize control supplies the direction of its screen edge.
struct TouchZoneState {
    private struct Touch {
        var zone: TouchZone
        var startedAt: TimeInterval
        var startPoint: CGPoint
        var drifted: Bool
        var canPause: Bool
    }

    private var touches: [AnyHashable: Touch] = [:]

    @discardableResult
    mutating func touchBegan(
        _ id: AnyHashable, at point: CGPoint, in layout: TouchLayout, at time: TimeInterval = 0
    ) -> TouchZone {
        let zone = layout.zone(at: point)
        // A fold and a camera are never an invisible pause button.
        guard layout.acceptsTouch(at: point) else { return zone }
        // A second finger disqualifies both taps, regardless of release order
        // and even if neither touch landed on a control.
        let canPause = touches.isEmpty && layout.isPauseTapLocation(point)
        for key in touches.keys {
            touches[key]?.canPause = false
        }
        touches[id] = Touch(
            zone: zone, startedAt: time, startPoint: point, drifted: false, canPause: canPause)
        return zone
    }

    /// A held touch remains bound to its original control. Movement only
    /// records drift so a center swipe cannot be mistaken for a pause tap.
    @discardableResult
    mutating func touchMoved(_ id: AnyHashable, to point: CGPoint) -> Bool {
        guard var touch = touches[id] else { return false }
        let dx = point.x - touch.startPoint.x
        let dy = point.y - touch.startPoint.y
        let maxDrift = TouchLayout.pauseTapMaxDrift
        if (dx * dx + dy * dy) > (maxDrift * maxDrift) {
            touch.drifted = true
        }
        touches[id] = touch
        return false
    }

    /// Ends a touch. Returns its bound zone and whether releasing it was a
    /// deliberate single-finger tap inside the room.
    @discardableResult
    mutating func touchEnded(
        _ id: AnyHashable, at time: TimeInterval = 0
    ) -> (zone: TouchZone?, wasPauseTap: Bool) {
        guard let touch = touches.removeValue(forKey: id) else { return (nil, false) }
        let quick = (time - touch.startedAt) <= TouchLayout.pauseTapMaxDuration
        let wasPauseTap = touch.canPause && !touch.drifted && quick
        return (touch.zone, wasPauseTap)
    }

    mutating func reset() {
        touches.removeAll()
    }

    func isActive(_ zone: TouchZone) -> Bool {
        activeZones.contains(zone)
    }

    var activeZones: Set<TouchZone> {
        var zones = Set<TouchZone>()
        for touch in touches.values where touch.zone != .center {
            zones.insert(touch.zone)
        }
        return zones
    }

    private var controls: ControlZoneSnapshot {
        ControlZoneSnapshot(activeZones: activeZones)
    }

    var moveLeftHeld: Bool {
        controls.moveLeftHeld
    }

    var moveRightHeld: Bool {
        controls.moveRightHeld
    }

    var energizeHeld: Bool {
        controls.energizeHeld
    }

    var fireHeld: Bool {
        controls.fireHeld
    }
}
