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

    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: "hapticsEnabled")
        }
    }

    @Published var alwaysShowTouchControls: Bool {
        didSet {
            UserDefaults.standard.set(alwaysShowTouchControls, forKey: "alwaysShowTouchControls")
        }
    }

    /// Requests the controls (key mapping) sheet.
    @Published var showControlsSheet = false

    private init() {
        let defaults = UserDefaults.standard
        musicEnabled = defaults.object(forKey: "musicEnabled") as? Bool ?? true
        showAirflow = defaults.bool(forKey: "showAirflow")
        hapticsEnabled = defaults.object(forKey: "hapticsEnabled") as? Bool ?? true
        alwaysShowTouchControls = defaults.bool(forKey: "alwaysShowTouchControls")
        MusicPlayer.shared.isEnabled = musicEnabled
    }
}
