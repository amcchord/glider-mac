import SwiftUI

/// Per-window command targets published by the active window's `RootView` so
/// menu items affect only the focused window instead of mutating global state.
struct GliderWindowActions {
    var openHouse: () -> Void
    var newHouse: () -> Void
    var showControls: () -> Void
    var showLicenses: () -> Void
    var setWindowScale: (Int) -> Void
    var setIntegerScaling: (Bool) -> Void
    var isIntegerScaling: Bool
    var canPauseGame: Bool
    var isGamePaused: Bool
    var togglePause: () -> Void
    var canRestartGame: Bool
    var restartGame: () -> Void
    var editorSave: (() -> Void)?
    var editorSaveAs: (() -> Void)?
    var editorDuplicate: (() -> Void)?
    var editorHasSelection: Bool
}

private struct GliderWindowActionsKey: FocusedValueKey {
    typealias Value = GliderWindowActions
}

extension FocusedValues {
    var gliderWindowActions: GliderWindowActions? {
        get { self[GliderWindowActionsKey.self] }
        set { self[GliderWindowActionsKey.self] = newValue }
    }
}

struct GliderCommands: Commands {
    @ObservedObject private var settings = AppSettings.shared
    @FocusedValue(\.gliderWindowActions) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New House") {
                actions?.newHouse()
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(actions == nil)

            Button("Open House…") {
                actions?.openHouse()
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(actions == nil)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Save") {
                actions?.editorSave?()
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(actions?.editorSave == nil)

            Button("Save As…") {
                actions?.editorSaveAs?()
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(actions?.editorSaveAs == nil)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Duplicate") {
                actions?.editorDuplicate?()
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(actions?.editorDuplicate == nil || actions?.editorHasSelection != true)
        }

        CommandGroup(before: .toolbar) {
            Button("Actual Size (1×)") {
                actions?.setWindowScale(1)
            }
            .keyboardShortcut("1", modifiers: .command)
            .disabled(actions == nil)

            Button("Double Size (2×)") {
                actions?.setWindowScale(2)
            }
            .keyboardShortcut("2", modifiers: .command)
            .disabled(actions == nil)

            Button("Triple Size (3×)") {
                actions?.setWindowScale(3)
            }
            .keyboardShortcut("3", modifiers: .command)
            .disabled(actions == nil)

            Divider()

            Toggle(
                "Crisp Integer Scaling",
                isOn: Binding(
                    get: { actions?.isIntegerScaling ?? true },
                    set: { actions?.setIntegerScaling($0) }
                )
            )
            .disabled(actions == nil)

            Divider()
        }

        CommandMenu("Game") {
            Button(pauseTitle) {
                actions?.togglePause()
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(actions?.canPauseGame != true)

            Button("Restart") {
                actions?.restartGame()
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(actions?.canRestartGame != true)
        }

        CommandMenu("Options") {
            Toggle("Music", isOn: $settings.musicEnabled)
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Toggle("Show Airflow", isOn: $settings.showAirflow)
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Divider()
            Button("Controls…") {
                actions?.showControls()
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])
            .disabled(actions == nil)
        }

        CommandGroup(after: .appInfo) {
            Divider()
            Text("Based on Glider PRO & Glider 4.0 by John Calhoun")
        }

        CommandGroup(replacing: .help) {
            Button("Licenses & Credits…") {
                actions?.showLicenses()
            }
            .disabled(actions == nil)
        }
    }

    private var pauseTitle: String {
        if actions?.isGamePaused == true {
            return "Resume"
        }
        return "Pause"
    }
}
