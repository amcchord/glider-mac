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

enum TouchZoneMap {
    /// Fraction of each screen edge given over to the hold zones.
    static let edgeFraction: CGFloat = 0.2

    /// Zone for a touch location. Energize (top) and fire (bottom) rows
    /// run the full width - including the side-panel corners where their
    /// labels sit - and the move columns own the middle of each side.
    static func zone(at point: CGPoint, in size: CGSize) -> TouchZone {
        guard size.width > 0, size.height > 0 else {
            return .center
        }
        if point.y < size.height * edgeFraction {
            return .energize
        }
        if point.y > size.height * (1 - edgeFraction) {
            return .fire
        }
        if point.x < size.width * edgeFraction {
            return .moveLeft
        }
        if point.x > size.width * (1 - edgeFraction) {
            return .moveRight
        }
        return .center
    }
}

/// Tracks which zones currently have an active touch. Each touch is bound
/// to its zone at touch-down, so holding one control while tapping another
/// works; the engine's own band latch makes a fire-zone tap shoot exactly
/// one rubber band.
struct TouchZoneState {
    private var zonesByTouch: [AnyHashable: TouchZone] = [:]

    @discardableResult
    mutating func touchBegan(_ id: AnyHashable, at point: CGPoint, in size: CGSize) -> TouchZone {
        let zone = TouchZoneMap.zone(at: point, in: size)
        zonesByTouch[id] = zone
        return zone
    }

    @discardableResult
    mutating func touchEnded(_ id: AnyHashable) -> TouchZone? {
        zonesByTouch.removeValue(forKey: id)
    }

    mutating func reset() {
        zonesByTouch.removeAll()
    }

    func isActive(_ zone: TouchZone) -> Bool {
        zonesByTouch.values.contains(zone)
    }

    var activeZones: Set<TouchZone> {
        Set(zonesByTouch.values)
    }

    var moveLeftHeld: Bool { isActive(.moveLeft) }
    var moveRightHeld: Bool { isActive(.moveRight) }
    var energizeHeld: Bool { isActive(.energize) }
    var fireHeld: Bool { isActive(.fire) }
}
