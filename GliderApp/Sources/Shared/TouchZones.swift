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
    /// Width of each pad, measured in from the screen edge.
    var padWidth: CGFloat
    /// The native status bar plus the original 512×322 room raster.
    var gameSize: CGSize = .zero
    var scoreboardHeight: CGFloat = 44
    var displayScale: CGFloat = 1
    var isTablet = false
    var padTop: CGFloat = 0
    var padBottom: CGFloat = 0
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0
    var gameTop: CGFloat? = nil
    /// Fire sits above movement and energize sits below it on both sides.
    var fireEnd: CGFloat = 0.28
    var energizeStart: CGFloat = 0.80

    /// A center touch counts as a pause tap only if it is released within
    /// this long and without wandering.
    static let pauseTapMaxDuration: TimeInterval = 0.4
    static let pauseTapMaxDrift: CGFloat = 24

    /// iPad artwork uses a whole number of physical display pixels per
    /// source pixel. Points are not pixels on Retina displays (3× art on
    /// a 2× screen occupies 1.5 points per original pixel).
    static func standard(
        for size: CGSize, tablet: Bool = false, displayScale: CGFloat = 2, keyboardAttached: Bool = false,
        leadingInset: CGFloat = 0, trailingInset: CGFloat = 0
    ) -> TouchLayout {
        guard size.width > 0, size.height > 0 else {
            return TouchLayout(size: size, padWidth: 0)
        }
        let density = max(1, displayScale)
        let sourceWidth = CGFloat(GC.roomWide)
        let sourceHeight = CGFloat(GC.tileHigh)
        if keyboardAttached {
            var header: CGFloat = 44
            if tablet { header = 56 }
            if size.width < 768 { header = 88 }
            if size.width < 512 { header = 132 }
            let fittingScale = min(size.width / sourceWidth,
                                   max(1, size.height - header) / sourceHeight)
            let pixels = floor(fittingScale * density)
            var scale = fittingScale
            if pixels >= 1 { scale = pixels / density }
            return TouchLayout(size: size, padWidth: 0,
                               gameSize: CGSize(width: sourceWidth * scale, height: sourceHeight * scale + header),
                               scoreboardHeight: header, displayScale: density, isTablet: tablet)
        }
        if tablet {
            let belowRoom = size.width < size.height * 1.3
            var padWidth = min(140, max(100, size.width * 0.10))
            var padHeight = min(360, size.height * 0.52)
            // Give artwork first claim on space. A 44-point control target
            // plus a small gap is enough; unused margins become the pads.
            var availableWidth = max(1, size.width - 96)
            var availableHeight = max(1, size.height - 32)
            if belowRoom {
                padWidth = min(180, size.width * 0.25)
                padHeight = min(300, size.height * 0.30)
                availableWidth = max(1, size.width - 32)
                availableHeight = max(1, size.height - padHeight - 100)
            }
            // Compact windows put the title and counters on separate rows.
            var header: CGFloat = 56
            if availableWidth < 768 { header = 88 }
            if availableWidth < 512 { header = 132 }
            let fittingScale = min(availableWidth / sourceWidth,
                                   max(1, availableHeight - header) / sourceHeight)
            let pixels = floor(fittingScale * density)
            var scale = fittingScale
            if pixels >= 1 { scale = pixels / density }
            let gameSize = CGSize(width: sourceWidth * scale,
                                  height: sourceHeight * scale + header)
            if !belowRoom { padWidth = floor(min(140, (size.width - gameSize.width) / 2 - 4) * density) / density }
            var padCenter = min(size.height * 0.64, size.height - padHeight / 2 - 32)
            var top = (size.height - gameSize.height) / 2
            if belowRoom {
                padCenter = size.height - padHeight / 2 - 28
                top = max(24, (size.height - padHeight - 60 - gameSize.height) / 2)
            }
            return TouchLayout(
                size: size, padWidth: padWidth, gameSize: gameSize,
                scoreboardHeight: header, displayScale: density,
                isTablet: true, padTop: padCenter - padHeight / 2,
                padBottom: padCenter + padHeight / 2,
                leadingInset: leadingInset, trailingInset: trailingInset,
                gameTop: top, fireEnd: 1 / 3, energizeStart: 2 / 3)
        }
        let header: CGFloat = 44
        let scale = min(size.width / sourceWidth, max(1, size.height - header) / sourceHeight)
        let gameSize = CGSize(width: sourceWidth * scale, height: sourceHeight * scale + header)
        let pillar = (size.width - gameSize.width) / 2
        let padWidth = min(max(pillar, size.width * 0.17), size.width * 0.3)
        return TouchLayout(size: size, padWidth: padWidth, gameSize: gameSize,
                           scoreboardHeight: header, displayScale: density,
                           leadingInset: leadingInset, trailingInset: trailingInset)
    }

    var controlsBottom: CGFloat {
        if padBottom > padTop { return padBottom }
        return size.height
    }
    var controlsHeight: CGFloat { controlsBottom - padTop }
    var fireEndY: CGFloat { padTop + controlsHeight * fireEnd }
    var energizeStartY: CGFloat { padTop + controlsHeight * energizeStart }
    var gameRect: CGRect {
        CGRect(x: ((size.width - gameSize.width) / 2 * displayScale).rounded(.down) / displayScale,
               y: ((gameTop ?? (size.height - gameSize.height) / 2) * displayScale).rounded(.down) / displayScale,
               width: gameSize.width, height: gameSize.height)
    }

    var roomRect: CGRect {
        CGRect(x: gameRect.minX, y: gameRect.minY + scoreboardHeight,
               width: gameSize.width, height: max(0, gameSize.height - scoreboardHeight))
    }

    func pad(at point: CGPoint) -> TouchPad {
        guard size.width > 0, size.height > 0, padWidth > 0 else { return .none }
        guard point.y >= padTop, point.y <= controlsBottom else { return .none }
        if point.x < padWidth {
            return .back
        }
        if point.x > size.width - padWidth {
            return .forward
        }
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
        let rightX = size.width - padWidth
        let moveHeight = energizeStartY - fireEndY
        let energizeHeight = controlsBottom - energizeStartY
        switch zone {
        case .moveLeft:
            return CGRect(x: 0, y: fireEndY, width: padWidth, height: moveHeight)
        case .moveRight:
            return CGRect(x: rightX, y: fireEndY, width: padWidth, height: moveHeight)
        case .fireLeft:
            return CGRect(x: 0, y: padTop, width: padWidth, height: fireEndY - padTop)
        case .fireRight:
            return CGRect(x: rightX, y: padTop, width: padWidth, height: fireEndY - padTop)
        case .energizeLeft:
            return CGRect(x: 0, y: energizeStartY, width: padWidth, height: energizeHeight)
        case .energizeRight:
            return CGRect(
                x: rightX, y: energizeStartY, width: padWidth, height: energizeHeight)
        case .center:
            return CGRect(
                x: padWidth, y: 0,
                width: max(0, size.width - padWidth * 2), height: size.height)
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
