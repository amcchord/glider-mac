import Combine
import Foundation

/// USB HID codes, independent of UIKit so saved mappings can be tested on Mac.
enum MobileKeyboardAction: String, CaseIterable, Codable, Identifiable {
    case moveLeft, moveRight, energizeLeft, energizeRight, fire, pause
    var id: String { rawValue }

    var title: String {
        switch self {
        case .moveLeft: return "Move left"
        case .moveRight: return "Move right"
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
        case .energizeLeft: return [.init(code: 20, label: "Q")]
        case .energizeRight: return [.init(code: 8, label: "E"), .init(code: 81, label: "↓"), .init(code: 22, label: "S")]
        case .fire: return [.init(code: 44, label: "Space"), .init(code: 82, label: "↑"), .init(code: 26, label: "W")]
        case .pause: return [.init(code: 19, label: "P")]
        }
    }

    var zone: TouchZone? {
        switch self {
        case .moveLeft: return .moveLeft
        case .moveRight: return .moveRight
        case .energizeLeft: return .energizeLeft
        case .energizeRight: return .energizeRight
        case .fire: return .fireRight
        case .pause: return nil
        }
    }
}

struct MobileKeyboardKey: Codable, Equatable {
    var code: Int
    var label: String

    static func isAssignable(_ code: Int) -> Bool {
        // Return starts/resumes; Escape and Tab always pause. System modifiers
        // and shortcuts remain available to iPadOS.
        (4...115).contains(code) && ![40, 41, 43].contains(code)
    }
}

struct MobileKeyboardBindings: Codable, Equatable {
    private(set) var overrides: [String: MobileKeyboardKey] = [:]

    func keys(for action: MobileKeyboardAction) -> [MobileKeyboardKey] {
        if let key = overrides[action.rawValue] { return [key] }
        return action.defaultKeys
    }

    func action(for code: Int) -> MobileKeyboardAction? {
        if code == 41 || code == 43 { return .pause }
        return MobileKeyboardAction.allCases.first { action in
            keys(for: action).contains { $0.code == code }
        }
    }

    /// Swap a conflicting action to the old primary key. Both actions stay
    /// usable, and the editor immediately shows the resulting assignments.
    @discardableResult
    mutating func assign(_ key: MobileKeyboardKey, to action: MobileKeyboardAction) -> Bool {
        guard MobileKeyboardKey.isAssignable(key.code) else { return false }
        let previous = keys(for: action)[0]
        if let owner = self.action(for: key.code), owner != action {
            overrides[owner.rawValue] = previous
        }
        overrides[action.rawValue] = key
        return true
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
