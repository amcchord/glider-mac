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

/// Device-independent interpretation of the six visible control zones.
/// Keyboard and gamepad mappings use the same direction/energize smarts as
/// touch: an explicit movement hold wins over an energize button's edge.
struct ControlZoneSnapshot: Equatable {
    var activeZones: Set<TouchZone> = []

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
        activeZones.contains(.energizeLeft) || activeZones.contains(.energizeRight)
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
    private var fireFraction: CGFloat = 1 / 3
    private var energizeFraction: CGFloat = 2 / 3
    var roomRect: CGRect = .zero
    var scoreboardRect: CGRect = .zero
    var showsMetricLabels = false
    init(size: CGSize) { self.size = size }
    var gameRect: CGRect { scoreboardRect.union(roomRect) }
    var gameSize: CGSize { gameRect.size }
    var scoreboardHeight: CGFloat { scoreboardRect.height }
    var padTop: CGFloat { padBounds.minY }
    var controlsBottom: CGFloat { padBounds.maxY }
    var fireEndY: CGFloat { padTop + padBounds.height * fireFraction }
    var energizeStartY: CGFloat { padTop + padBounds.height * energizeFraction }

    static let pauseTapMaxDuration: TimeInterval = 0.4
    static let pauseTapMaxDrift: CGFloat = 24

    /// The size is the safe, local window, not the physical device. Reserved
    /// regions also use local coordinates and already include system margins.
    static func standard(
        for size: CGSize, displayScale: CGFloat = 2, keyboardAttached: Bool = false,
        divisions: [CGRect] = [], occlusions: [CGRect] = []
    ) -> TouchLayout {
        var result = TouchLayout(size: size)
        result.reserved = divisions + occlusions
        let regions = MobileDisplayRegions(size: size, divisions: divisions, occlusions: occlusions)
        if let panes = regions.panes, panes.horizontal {
            result.roomRect = regions.unobstructed(panes.first)
            result.layoutLaptopDeck(in: regions.unobstructed(panes.second), keyboardAttached: keyboardAttached)
            return result
        }
        let usable = regions.unobstructed(regions.bounds)
        guard !usable.isEmpty else { return result }
        let density = max(1, displayScale)
        var stage = usable
        var pads = usable
        let spacious = usable.height >= 520
        // In short, nearly square windows a lower bank would take most of
        // the height. Side controls leave substantially more room to fly.
        var below = usable.width < usable.height
        if usable.height >= 440 { below = usable.width < usable.height * 1.3 }
        if let panes = regions.panes {
            // In book pose keep both thumbs on their physical sides.
            stage = regions.unobstructed(panes.first)
            below = true
        }

        var stackedAtSides = false
        if !keyboardAttached {
            if below {
                let padHeight = min(300, max(132, pads.height * 0.30), pads.height)
                let bottomGap = min(28, max(0, (pads.height - padHeight) * 0.08))
                pads.origin.y = pads.maxY - bottomGap - padHeight
                pads.size.height = padHeight
                stage.size.height = max(0, pads.minY - stage.minY - 12)
                result.padWidth = min(180, max(44, pads.width * 0.25), pads.width / 2)
                if let panes = regions.panes {
                    result.padWidth = min(result.padWidth, panes.first.maxX - pads.minX,
                                          pads.maxX - panes.second.minX)
                    result.padWidth = max(0, result.padWidth)
                }
            } else {
                stackedAtSides = true
                let gutter = min(48, stage.width * 0.25)
                stage = stage.insetBy(dx: gutter, dy: 0)
                if spacious {
                    stage = stage.insetBy(dx: 0, dy: 16)
                    let height = min(360, pads.height * 0.52)
                    let center = min(pads.minY + pads.height * 0.64, pads.maxY - height / 2 - 32)
                    pads = CGRect(x: pads.minX, y: center - height / 2, width: pads.width, height: height)
                } else {
                    // Leave at least a 44-point target for each end control.
                    result.fireFraction = max(0.28, min(1 / 3, 44 / pads.height))
                    result.energizeFraction = min(0.80, 1 - min(1 / 3, 44 / pads.height))
                }
            }
        }

        guard !stage.isEmpty else { return result }
        let width = CGFloat(GC.roomWide)
        let height = CGFloat(GC.tileHigh)
        func align(_ value: CGFloat) -> CGFloat { (value * density).rounded(.down) / density }

        if let panes = regions.panes {
            // Book pose has two narrow pages. Put the intact room on one
            // page and the instruments on the other, above the resting thumbs.
            // Rounding to an integer scale here loses up to a third of a page.
            let scale = min(stage.width / width, stage.height / height)
            let room = CGSize(width: width * scale, height: height * scale)
            result.roomRect = CGRect(x: max(stage.minX, align(stage.midX - room.width / 2)),
                                     y: max(stage.minY, align(stage.midY - room.height / 2)),
                                     width: room.width, height: room.height)
            var instruments = regions.unobstructed(panes.second)
            if !keyboardAttached {
                instruments.size.height = min(instruments.height, max(0, pads.minY - instruments.minY - 12))
                result.padBounds = pads
            }
            let inset = min(12, instruments.width * 0.025)
            let cardHeight = min(132, instruments.height)
            result.scoreboardRect = CGRect(x: instruments.minX + inset,
                                           y: align(instruments.midY - cardHeight / 2),
                                           width: max(0, instruments.width - 2 * inset), height: cardHeight)
            result.showsMetricLabels = true
            return result
        }

        // Let the strip be wider than the raster in short windows. Only the
        // room title may truncate; the pause target and counters must fit.
        var header: CGFloat = 44
        if spacious { header = 56 }
        if stage.width < 490 { header = 88 }
        if stage.width < 360 { header = 132 }
        header = min(header, stage.height * 0.7)
        let fit = min(stage.width / width, (stage.height - header) / height)
        var scale = fit
        if spacious {
            let pixels = floor(fit * density)
            if pixels >= 1 { scale = pixels / density }
        }
        let roomSize = CGSize(width: width * scale, height: height * scale)
        let x = max(stage.minX, align(stage.midX - roomSize.width / 2))
        let y = max(stage.minY, align(stage.midY - (roomSize.height + header) / 2))
        var stripWidth = max(roomSize.width, min(490, stage.width))
        if header > 60 { stripWidth = stage.width }
        let stripX = max(stage.minX, align(stage.midX - stripWidth / 2))
        result.scoreboardRect = CGRect(x: stripX, y: y, width: stripWidth, height: header)
        result.roomRect = CGRect(x: x, y: y + header, width: roomSize.width, height: roomSize.height)
        result.showsMetricLabels = spacious && (stripWidth >= 680 || header > 60)
        if !keyboardAttached {
            if stackedAtSides {
                let gutter = min(result.gameRect.minX - pads.minX, pads.maxX - result.gameRect.maxX)
                result.padWidth = max(0, min(140, gutter - 4))
            }
            result.padBounds = pads
        }
        return result
    }

    /// The fold separates a dedicated room display from the lower instruments.
    /// Removing touch controls must not move the room or bring the HUD upstairs.
    private mutating func layoutLaptopDeck(in deck: CGRect, keyboardAttached: Bool) {
        guard !deck.isEmpty else { return }
        var header: CGFloat = 56
        if deck.width < 490 { header = 88 }
        if deck.width < 360 { header = 132 }
        scoreboardRect = CGRect(x: deck.minX, y: deck.minY, width: deck.width, height: min(header, deck.height))
        showsMetricLabels = true
        guard !keyboardAttached else { return }

        padWidth = min(180, max(44, deck.width / 4), deck.width / 2)
        var bank = deck
        let minimumBankHeight: CGFloat = 3 * 44
        if deck.height >= header + minimumBankHeight {
            bank = deck.divided(atDistance: header, from: .minYEdge).remainder
        } else {
            // A short window has no space for a strip above three touch rows.
            // Keep the three-row scoreboard between the two thumb columns.
            padWidth = min(padWidth, max(44, (deck.width - 220) / 2))
            let height = min(132, deck.height)
            scoreboardRect = CGRect(x: deck.minX + padWidth, y: deck.midY - height / 2,
                                    width: deck.width - 2 * padWidth, height: height)
        }
        let height = min(300, bank.height)
        padBounds = CGRect(x: bank.minX, y: bank.midY - height / 2, width: bank.width, height: height)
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

    /// Screen rect of one control zone, used to draw the legend.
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
    }

    private var touches: [AnyHashable: Touch] = [:]

    @discardableResult
    mutating func touchBegan(
        _ id: AnyHashable, at point: CGPoint, in layout: TouchLayout, at time: TimeInterval = 0
    ) -> TouchZone {
        let zone = layout.zone(at: point)
        // A fold and a camera are never an invisible pause button.
        guard layout.acceptsTouch(at: point) else { return zone }
        touches[id] = Touch(
            zone: zone, startedAt: time, startPoint: point, drifted: false)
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
    /// deliberate tap in the middle of the screen.
    @discardableResult
    mutating func touchEnded(
        _ id: AnyHashable, at time: TimeInterval = 0
    ) -> (zone: TouchZone?, wasPauseTap: Bool) {
        guard let touch = touches.removeValue(forKey: id) else { return (nil, false) }
        let quick = (time - touch.startedAt) <= TouchLayout.pauseTapMaxDuration
        let wasPauseTap = touch.zone == .center && !touch.drifted && quick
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
