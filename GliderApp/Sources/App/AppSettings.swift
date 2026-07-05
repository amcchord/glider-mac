import AppKit
import Combine
import Foundation

/// App-wide options, persisted in UserDefaults and shared between the menu
/// bar commands, the game sessions, and the settings UI.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: "musicEnabled")
            MusicPlayer.shared.isEnabled = musicEnabled
        }
    }

    @Published var showAirflow: Bool {
        didSet {
            UserDefaults.standard.set(showAirflow, forKey: "showAirflow")
        }
    }

    /// Requests the controls (key mapping) sheet.
    @Published var showControlsSheet = false

    private init() {
        musicEnabled = UserDefaults.standard.object(forKey: "musicEnabled") as? Bool ?? true
        showAirflow = UserDefaults.standard.bool(forKey: "showAirflow")
        MusicPlayer.shared.isEnabled = musicEnabled
    }
}

/// The four gameplay keys, stored as macOS virtual key codes.
struct KeyBindings: Codable, Equatable {
    var left: UInt16 = 123  // left arrow
    var right: UInt16 = 124  // right arrow
    var battery: UInt16 = 125  // down arrow
    var band: UInt16 = 49  // space

    static var current: KeyBindings {
        get {
            guard let data = UserDefaults.standard.data(forKey: "keyBindings"),
                  let bindings = try? JSONDecoder().decode(KeyBindings.self, from: data) else {
                return KeyBindings()
            }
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
