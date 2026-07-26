import CoreGraphics
import Foundation

/// The five touch regions of the landscape game screen.
enum TouchZone: Hashable {
    case moveLeft
    case moveRight
    case energize
    case fire
    case center
}

/// Which thumb a touch belongs to. A touch is bound to a pad when it goes
/// down and keeps that pad for its whole life, so a thumb that drifts off
/// the pad while held never silently drops the control it is holding.
enum TouchPad: Hashable {
    case move   // left thumb: moveLeft | moveRight
    case action // right thumb: fire | energize
    case none   // anywhere else: a tap here pauses
}

/// Where the thumb pads sit on a given screen. One value drives both the
/// hit testing and the drawn legend, so the labels always mark the zones
/// they actually trigger.
struct TouchLayout: Equatable {
    var size: CGSize
    /// Width of each pad, measured in from the screen edge.
    var padWidth: CGFloat
    /// The original 512x342 frame scaled so every source pixel occupies an
    /// integer number of physical display pixels. The game view and the
    /// control-panel geometry both use this same size.
    var gameSize: CGSize = .zero
    /// Fraction of the height where the right pad changes from FIRE to
    /// ENERGIZE. Energize gets the bigger, lower share: it is the
    /// sustained control and the thumb already rests in that corner.
    var actionSplit: CGFloat = 0.42

    /// A center touch counts as a pause tap only if it is released within
    /// this long and without wandering - so a finger resting on the glass
    /// never pauses the game.
    static let pauseTapMaxDuration: TimeInterval = 0.4
    static let pauseTapMaxDrift: CGFloat = 24

    /// Pads fill the pillarbox beside the integer-scaled 512-wide game
    /// screen, widened on narrow displays if a thumb needs more room.
    static func standard(for size: CGSize, displayScale: CGFloat) -> TouchLayout {
        guard size.width > 0, size.height > 0, displayScale > 0 else {
            return TouchLayout(size: size, padWidth: 0)
        }
        let gameSize = integerScaledGameSize(for: size, displayScale: displayScale)
        let pillar = (size.width - gameSize.width) / 2
        let padWidth = min(max(pillar, size.width * 0.17), size.width * 0.3)
        return TouchLayout(size: size, padWidth: padWidth, gameSize: gameSize)
    }

    /// Largest game frame that fits while mapping each original pixel to a
    /// square, integer-sized block of physical screen pixels. Fractional
    /// nearest-neighbor scaling still produces uneven pixel widths; doing
    /// this in device pixels preserves the original raster exactly.
    static func integerScaledGameSize(for size: CGSize, displayScale: CGFloat) -> CGSize {
        guard size.width > 0, size.height > 0, displayScale > 0 else { return .zero }
        let sourceWidth = CGFloat(GC.roomWide)
        let sourceHeight = CGFloat(GC.tileHigh + GC.scoreboardTall)
        let widthScale = size.width * displayScale / sourceWidth
        let heightScale = size.height * displayScale / sourceHeight
        let physicalPixelScale = floor(min(widthScale, heightScale))
        if physicalPixelScale >= 1 {
            let pointScale = physicalPixelScale / displayScale
            return CGSize(width: sourceWidth * pointScale, height: sourceHeight * pointScale)
        }

        // This is not expected on a landscape iPhone, but keep the layout
        // usable in tiny previews rather than allowing the game to overflow.
        let pointScale = min(size.width / sourceWidth, size.height / sourceHeight)
        return CGSize(width: sourceWidth * pointScale, height: sourceHeight * pointScale)
    }

    var actionSplitY: CGFloat { size.height * actionSplit }

    func pad(at point: CGPoint) -> TouchPad {
        guard size.width > 0, size.height > 0, padWidth > 0 else { return .none }
        if point.x < padWidth {
            return .move
        }
        if point.x > size.width - padWidth {
            return .action
        }
        return .none
    }

    /// The zone a touch bound to `pad` is currently over. Outside the pad
    /// there is no answer, so callers keep the previous zone.
    func zone(in pad: TouchPad, at point: CGPoint) -> TouchZone? {
        guard size.width > 0, size.height > 0 else { return nil }
        switch pad {
        case .move:
            if point.x > padWidth / 2 {
                return .moveRight
            }
            return .moveLeft
        case .action:
            if point.y < actionSplitY {
                return .fire
            }
            return .energize
        case .none:
            return .center
        }
    }

    /// Zone for a fresh touch. Center touches report `.center`; the caller
    /// decides whether the eventual release is a pause tap.
    func zone(at point: CGPoint) -> TouchZone {
        zone(in: pad(at: point), at: point) ?? .center
    }

    /// Screen rect of a control zone, for drawing the legend.
    func rect(of zone: TouchZone) -> CGRect {
        switch zone {
        case .moveLeft:
            return CGRect(x: 0, y: 0, width: padWidth / 2, height: size.height)
        case .moveRight:
            return CGRect(x: padWidth / 2, y: 0, width: padWidth / 2, height: size.height)
        case .fire:
            return CGRect(x: size.width - padWidth, y: 0, width: padWidth, height: actionSplitY)
        case .energize:
            return CGRect(
                x: size.width - padWidth, y: actionSplitY,
                width: padWidth, height: size.height - actionSplitY)
        case .center:
            return CGRect(
                x: padWidth, y: 0, width: max(0, size.width - padWidth * 2), height: size.height)
        }
    }
}

/// Tracks which zones currently have an active touch. Each touch is bound
/// to a pad at touch-down and then tracks within it, so a thumb can slide
/// from left to right - or from fire to energize - without lifting, while
/// drifting off the pad keeps whatever it was holding.
struct TouchZoneState {
    private struct Touch {
        var pad: TouchPad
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
        let pad = layout.pad(at: point)
        let zone = layout.zone(in: pad, at: point) ?? .center
        touches[id] = Touch(
            pad: pad, zone: zone, startedAt: time, startPoint: point, drifted: false)
        return zone
    }

    /// Update a held touch as the finger moves. Returns true if its zone
    /// changed, so callers can refresh the engine's input snapshot.
    @discardableResult
    mutating func touchMoved(_ id: AnyHashable, to point: CGPoint, in layout: TouchLayout) -> Bool {
        guard var touch = touches[id] else { return false }
        let dx = point.x - touch.startPoint.x
        let dy = point.y - touch.startPoint.y
        let maxDrift = TouchLayout.pauseTapMaxDrift
        if (dx * dx + dy * dy) > (maxDrift * maxDrift) {
            touch.drifted = true
        }
        var changed = false
        if let zone = layout.zone(in: touch.pad, at: point), zone != touch.zone {
            touch.zone = zone
            changed = true
        }
        touches[id] = touch
        return changed
    }

    /// Ends a touch. Returns its last zone, and whether releasing it was a
    /// deliberate tap in the middle of the screen (the pause gesture).
    @discardableResult
    mutating func touchEnded(
        _ id: AnyHashable, at time: TimeInterval = 0
    ) -> (zone: TouchZone?, wasPauseTap: Bool) {
        guard let touch = touches.removeValue(forKey: id) else { return (nil, false) }
        let quick = (time - touch.startedAt) <= TouchLayout.pauseTapMaxDuration
        let wasPauseTap = touch.pad == .none && !touch.drifted && quick
        return (touch.zone, wasPauseTap)
    }

    mutating func reset() {
        touches.removeAll()
    }

    func isActive(_ zone: TouchZone) -> Bool {
        touches.values.contains { $0.zone == zone }
    }

    var activeZones: Set<TouchZone> {
        var zones = Set<TouchZone>()
        for touch in touches.values where touch.pad != .none {
            zones.insert(touch.zone)
        }
        return zones
    }

    var moveLeftHeld: Bool { isActive(.moveLeft) }
    var moveRightHeld: Bool { isActive(.moveRight) }
    var energizeHeld: Bool { isActive(.energize) }
    var fireHeld: Bool { isActive(.fire) }
}
