import Foundation

/// A single finger can combine steering with an action by sliding from an
/// arrow. Crown input is a short independent pulse, not a latched direction.
struct WristControls {
    enum Pad: Int, CaseIterable {
        case left, energize, fire, right

        static func at(x: CGFloat, width: CGFloat) -> Pad? {
            guard width > 0, x >= 0, x < width else { return nil }
            return Pad(rawValue: Int(x / width * CGFloat(allCases.count)))
        }
    }

    private(set) var held: Pad?
    private var slide: Pad?
    private var crown: Pad?

    mutating func touch(_ pad: Pad?) {
        held = pad
        switch pad {
        case .left, .right: slide = pad
        case .none: slide = nil
        default: break
        }
    }

    mutating func turn(_ delta: Double) {
        if delta > 0 { crown = .right }
        else if delta < 0 { crown = .left }
        else { crown = nil }
    }

    var input: ControlInputState {
        var direction = slide ?? crown
        if held == .energize && direction == nil { direction = .right }
        return ControlInputState(leftHeld: direction == .left, rightHeld: direction == .right,
                                 batteryHeld: held == .energize, bandHeld: held == .fire)
    }
}
