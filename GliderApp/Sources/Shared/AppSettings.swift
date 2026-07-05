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