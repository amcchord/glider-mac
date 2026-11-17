import Foundation

/// The four gameplay keys, stored as macOS virtual key codes.
struct KeyBindings: Codable, Equatable {
    var left: UInt16 = 123  // left arrow
    var right: UInt16 = 124  // right arrow
    var battery: UInt16 = 125  // down arrow
    var band: UInt16 = 49  // space

    enum Control: String, CaseIterable {
        case left = "Glide Left"
        case right = "Glide Right"
        case battery = "Energize"
        case band = "Fire Rubber Band"

        var key: WritableKeyPath<KeyBindings, UInt16> {
            switch self {
            case .left: return \.left
            case .right: return \.right
            case .battery: return \.battery
            case .band: return \.band
            }
        }
    }

    // Return starts/resumes, Escape and Tab pause, and standalone modifiers
    // arrive as flagsChanged rather than playable keys.
    static func canAssign(_ code: UInt16) -> Bool {
        !([36, 48, 53, 76].contains(code) || (54...63).contains(code))
    }

    mutating func assign(_ code: UInt16, to control: Control) -> Bool {
        guard Self.canAssign(code) else { return false }
        if let other = Control.allCases.first(where: { $0 != control && self[keyPath: $0.key] == code }) {
            self[keyPath: other.key] = self[keyPath: control.key]
        }
        self[keyPath: control.key] = code
        return true
    }

    static var current: KeyBindings {
        get {
            guard let data = UserDefaults.standard.data(forKey: "keyBindings"),
                  let bindings = try? JSONDecoder().decode(KeyBindings.self, from: data) else {
                return KeyBindings()
            }
            let codes = Control.allCases.map { bindings[keyPath: $0.key] }
            guard Set(codes).count == codes.count, codes.allSatisfy(canAssign) else { return KeyBindings() }
            return bindings
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: "keyBindings")
            }
        }
    }

    /// Human-readable name for a virtual key code.
    static func keyName(_ code: UInt16) -> String {
        let special: [UInt16: String] = [
            123: "Left Arrow", 124: "Right Arrow", 125: "Down Arrow", 126: "Up Arrow",
            49: "Space", 36: "Return", 48: "Tab", 53: "Escape", 51: "Delete",
            56: "Shift", 59: "Control", 58: "Option", 55: "Command",
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 32: "U", 34: "I", 31: "O", 35: "P",
            37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
            18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6",
            26: "7", 28: "8", 25: "9", 29: "0",
            43: ", (comma)", 47: ". (period)", 44: "/ (slash)", 41: "; (semicolon)",
        ]
        return special[code] ?? "Key \(code)"
    }
}
