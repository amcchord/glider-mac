import Combine
import Foundation

/// USB HID codes, independent of UIKit so saved mappings can be tested on Mac.
enum MobileKeyboardAction: String, CaseIterable, Codable, Identifiable {
    case moveLeft, moveRight, energize, energizeLeft, energizeRight, fire, pause
    var id: String { rawValue }

    var title: String {
        switch self {
        case .moveLeft: return "Move left"
        case .moveRight: return "Move right"
        case .energize: return "Energize"
        case .energizeLeft: return "Energize left"
        case .energizeRight: return "Energize right"
        case .fire: return "Fire rubber bands"
        case .pause: return "Pause"
        }
    }

    var defaultKeys: [MobileKeyboardKey] {
        switch self {
        case .moveLeft: return [.init(code: 80, label: "←"), .init(code: 4, label: "A")]
        case .moveRight: return [.init(code: 79, label: "→"), .init(code: 7, label: "D")]
        case .energize: return [.init(code: 81, label: "↓"), .init(code: 22, label: "S")]
        case .energizeLeft: return [.init(code: 20, label: "Q")]
        case .energizeRight: return [.init(code: 8, label: "E")]
        case .fire: return [.init(code: 44, label: "Space"), .init(code: 82, label: "↑"), .init(code: 26, label: "W")]
        case .pause: return [.init(code: 19, label: "P")]
        }
    }

    var zone: TouchZone? {
        switch self {
        case .moveLeft: return .moveLeft
        case .moveRight: return .moveRight
        case .energize: return nil
        case .energizeLeft: return .energizeLeft
        case .energizeRight: return .energizeRight
        case .fire: return .fireRight
        case .pause: return nil
        }
    }

    var isGameplayAction: Bool {
        self != .pause
    }
}

struct MobileKeyboardKey: Codable, Equatable {
    var code: Int
    var label: String

    private static let reservedCodes: Set<Int> = [
        40,  // Return
        41,  // Escape
        43,  // Tab
        57,  // Caps Lock
        70,  // Print Screen
        71,  // Scroll Lock
        72,  // Pause / Break
        83,  // Num Lock
        88,  // Keypad Enter
        101, // Application / Menu
        102, // Power
    ]

    static func isAssignable(_ code: Int) -> Bool {
        // Return starts/resumes; Escape and Tab always pause; lock/system
        // keys and modifiers remain reserved for the OS.
        (4...115).contains(code) && !reservedCodes.contains(code)
    }
}

struct MobileKeyboardBindings: Codable, Equatable {
    private(set) var overrides: [String: [MobileKeyboardKey]] = [:]

    private enum CodingKeys: String, CodingKey {
        case overrides
    }

    init(overrides: [String: [MobileKeyboardKey]] = [:]) {
        self.overrides = overrides
        sanitize()
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let lists = try? container.decode([String: [MobileKeyboardKey]].self, forKey: .overrides) {
            overrides = lists
        } else if let legacy = try? container.decode([String: MobileKeyboardKey].self, forKey: .overrides) {
            var converted: [String: [MobileKeyboardKey]] = [:]
            for (action, key) in legacy {
                converted[action] = [key]
            }
            overrides = converted
        } else {
            overrides = [:]
        }
        sanitize()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(overrides, forKey: .overrides)
    }

    func keys(for action: MobileKeyboardAction) -> [MobileKeyboardKey] {
        if let custom = overrides[action.rawValue], !custom.isEmpty {
            return custom
        }
        return action.defaultKeys
    }

    func action(for code: Int) -> MobileKeyboardAction? {
        if code == 41 || code == 43 { return .pause }
        return MobileKeyboardAction.allCases.first { action in
            keys(for: action).contains { $0.code == code }
        }
    }

    /// Reassigns `action` to `key`. If another action already uses `key`,
    /// preserves any remaining unconflicted aliases on that action; if `key`
    /// was its only key, swaps in `action`'s previous primary key so neither
    /// control becomes unbound.
    @discardableResult
    mutating func assign(_ key: MobileKeyboardKey, to action: MobileKeyboardAction) -> Bool {
        guard MobileKeyboardKey.isAssignable(key.code) else { return false }
        let previous = keys(for: action)[0]
        if let owner = self.action(for: key.code), owner != action {
            let remaining = keys(for: owner).filter { $0.code != key.code }
            if remaining.isEmpty {
                overrides[owner.rawValue] = [previous]
            } else {
                overrides[owner.rawValue] = remaining
            }
        }
        overrides[action.rawValue] = [key]
        return true
    }

    /// Validates loaded overrides: removes unknown actions, non-assignable
    /// codes, and duplicate key codes across actions.
    private mutating func sanitize() {
        var validOverrides: [String: [MobileKeyboardKey]] = [:]
        var usedCodes = Set<Int>()

        for action in MobileKeyboardAction.allCases {
            guard let rawList = overrides[action.rawValue] else { continue }
            var cleaned: [MobileKeyboardKey] = []
            for key in rawList {
                guard MobileKeyboardKey.isAssignable(key.code),
                      !usedCodes.contains(key.code) else { continue }
                usedCodes.insert(key.code)
                cleaned.append(key)
            }
            if !cleaned.isEmpty {
                validOverrides[action.rawValue] = cleaned
            }
        }

        // If an override claimed a default key of another non-overridden action,
        // strip the claimed code from that action's remaining defaults.
        for action in MobileKeyboardAction.allCases where validOverrides[action.rawValue] == nil {
            let defaults = action.defaultKeys
            let conflicting = defaults.contains { usedCodes.contains($0.code) }
            if conflicting {
                let remaining = defaults.filter { !usedCodes.contains($0.code) }
                if !remaining.isEmpty {
                    validOverrides[action.rawValue] = remaining
                    for key in remaining {
                        usedCodes.insert(key.code)
                    }
                } else {
                    // Fallback: drop overrides that would completely strand an action.
                    validOverrides.removeAll()
                    break
                }
            } else {
                for key in defaults {
                    usedCodes.insert(key.code)
                }
            }
        }

        overrides = validOverrides
    }
}

final class MobileKeyboardSettings: ObservableObject {
    static let shared = MobileKeyboardSettings()
    private let defaults: UserDefaults
    private static let storageKey = "mobileKeyboardBindings.v1"
    @Published private(set) var bindings: MobileKeyboardBindings

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(MobileKeyboardBindings.self, from: data) {
            bindings = saved
        } else {
            bindings = MobileKeyboardBindings()
        }
    }

    @discardableResult
    func assign(_ key: MobileKeyboardKey, to action: MobileKeyboardAction) -> Bool {
        var updated = bindings
        guard updated.assign(key, to: action) else { return false }
        bindings = updated
        if let data = try? JSONEncoder().encode(updated) {
            defaults.set(data, forKey: Self.storageKey)
        }
        return true
    }

    func reset() {
        bindings = MobileKeyboardBindings()
        defaults.removeObject(forKey: Self.storageKey)
    }
}
