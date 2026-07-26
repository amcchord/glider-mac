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

/// Which thumb a touch belongs to. The side fixes the movement direction
/// for the life of the touch; vertical sliding can chord an action onto it.
enum TouchPad: Hashable {
    case back     // left thumb: hold left/back
    case forward  // right thumb: hold right/forward
    case none     // anywhere else: a tap here pauses
}

/// Where the thumb pads sit on a given screen. One value drives both the
/// hit testing and the drawn legend, so the labels always mark the zones
/// they actually trigger.
struct TouchLayout: Equatable {
    var size: CGSize
    /// Width of each pad, measured in from the screen edge.
    var padWidth: CGFloat
    /// The largest 512x342 frame that fits the screen. The game view and
    /// the control-panel geometry both use this same size.
    var gameSize: CGSize = .zero
    /// The top and bottom action bands on both pads. The broad middle band
    /// is direction-only; slide up to add fire or down to add energize.
    var fireEnd: CGFloat = 0.28
    var energizeStart: CGFloat = 0.80

    /// A center touch counts as a pause tap only if it is released within
    /// this long and without wandering - so a finger resting on the glass
    /// never pauses the game.
    static let pauseTapMaxDuration: TimeInterval = 0.4
    static let pauseTapMaxDrift: CGFloat = 24

    /// Pads fill the pillarbox beside the largest aspect-fit game screen,
    /// widened slightly on narrow phones so a thumb still has room.
    static func standard(for size: CGSize) -> TouchLayout {
        guard size.width > 0, size.height > 0 else {
            return TouchLayout(size: size, padWidth: 0)
        }
        let sourceWidth = CGFloat(GC.roomWide)
        let sourceHeight = CGFloat(GC.tileHigh + GC.scoreboardTall)
        let pointScale = min(size.width / sourceWidth, size.height / sourceHeight)
        let gameSize = CGSize(width: sourceWidth * pointScale, height: sourceHeight * pointScale)
        let pillar = (size.width - gameSize.width) / 2
        let padWidth = min(max(pillar, size.width * 0.17), size.width * 0.3)
        return TouchLayout(size: size, padWidth: padWidth, gameSize: gameSize)
    }

    var fireEndY: CGFloat { size.height * fireEnd }
    var energizeStartY: CGFloat { size.height * energizeStart }

    func pad(at point: CGPoint) -> TouchPad {
        guard size.width > 0, size.height > 0, padWidth > 0 else { return .none }
        if point.x < padWidth {
            return .back
        }
        if point.x > size.width - padWidth {
            return .forward
        }
        return .none
    }

    func movementZone(in pad: TouchPad) -> TouchZone? {
        switch pad {
        case .back:
            return .moveLeft
        case .forward:
            return .moveRight
        case .none:
            return nil
        }
    }

    /// Optional action added to a side-bound movement touch at this height.
    func actionZone(at point: CGPoint) -> TouchZone? {
        if point.y < fireEndY {
            return .fire
        }
        if point.y > energizeStartY {
            return .energize
        }
        return nil
    }

    /// Primary zone for a fresh touch. Side touches report their movement;
    /// center touches report `.center` for the pause gesture.
    func zone(at point: CGPoint) -> TouchZone {
        movementZone(in: pad(at: point)) ?? .center
    }

    /// Screen rects of a control zone, for drawing the legend. Actions are
    /// mirrored on both thumb pads because either direction can chord them.
    func rects(of zone: TouchZone) -> [CGRect] {
        switch zone {
        case .moveLeft:
            return [CGRect(x: 0, y: 0, width: padWidth, height: size.height)]
        case .moveRight:
            return [CGRect(
                x: size.width - padWidth, y: 0, width: padWidth, height: size.height)]
        case .fire:
            return [
                CGRect(x: 0, y: 0, width: padWidth, height: fireEndY),
                CGRect(x: size.width - padWidth, y: 0, width: padWidth, height: fireEndY),
            ]
        case .energize:
            let height = size.height - energizeStartY
            return [
                CGRect(x: 0, y: energizeStartY, width: padWidth, height: height),
                CGRect(
                    x: size.width - padWidth, y: energizeStartY,
                    width: padWidth, height: height),
            ]
        case .center:
            return [CGRect(
                x: padWidth, y: 0,
                width: max(0, size.width - padWidth * 2), height: size.height)]
        }
    }
}

/// Tracks active touches. A side touch keeps its movement direction while
/// its vertical position optionally adds fire or energize.
struct TouchZoneState {
    private struct Touch {
        var pad: TouchPad
        var action: TouchZone?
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
        var action: TouchZone?
        if pad != .none {
            action = layout.actionZone(at: point)
        }
        touches[id] = Touch(
            pad: pad, action: action, startedAt: time, startPoint: point, drifted: false)
        return layout.movementZone(in: pad) ?? .center
    }

    /// Update a held touch as the finger moves. Its side never changes, but
    /// vertical sliding may add, remove, or switch the chorded action.
    @discardableResult
    mutating func touchMoved(_ id: AnyHashable, to point: CGPoint, in layout: TouchLayout) -> Bool {
        guard var touch = touches[id] else { return false }
        let dx = point.x - touch.startPoint.x
        let dy = point.y - touch.startPoint.y
        let maxDrift = TouchLayout.pauseTapMaxDrift
        if (dx * dx + dy * dy) > (maxDrift * maxDrift) {
            touch.drifted = true
        }
        var nextAction: TouchZone?
        if touch.pad != .none {
            nextAction = layout.actionZone(at: point)
        }
        let changed = nextAction != touch.action
        touch.action = nextAction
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
        return (layoutZone(for: touch.pad), wasPauseTap)
    }

    private func layoutZone(for pad: TouchPad) -> TouchZone? {
        switch pad {
        case .back:
            return .moveLeft
        case .forward:
            return .moveRight
        case .none:
            return .center
        }
    }

    mutating func reset() {
        touches.removeAll()
    }

    func isActive(_ zone: TouchZone) -> Bool {
        activeZones.contains(zone)
    }

    var activeZones: Set<TouchZone> {
        var zones = Set<TouchZone>()
        for touch in touches.values {
            if let movement = layoutZone(for: touch.pad), touch.pad != .none {
                zones.insert(movement)
            }
            if let action = touch.action {
                zones.insert(action)
            }
        }
        return zones
    }

    var moveLeftHeld: Bool { isActive(.moveLeft) }
    var moveRightHeld: Bool { isActive(.moveRight) }
    var energizeHeld: Bool { isActive(.energize) }
    var fireHeld: Bool { isActive(.fire) }
}
