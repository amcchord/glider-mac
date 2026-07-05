import SwiftUI

struct GliderCommands: Commands {
    @ObservedObject private var settings = AppSettings.shared

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandMenu("Options") {
            Toggle("Music", isOn: $settings.musicEnabled)
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Toggle("Show Airflow", isOn: $settings.showAirflow)
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Divider()
            Button("Controls…") {
                settings.showControlsSheet = true
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])
        }

        CommandGroup(after: .appInfo) {
            Divider()
            Text("Based on Glider PRO by John Calhoun")
        }
    }
}
