import AppKit
import SwiftUI

@main
struct GliderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup("Glider") {
            RootView()
                .frame(minWidth: 512, minHeight: 342)
        }
        .windowResizability(.contentSize)
        .handlesExternalEvents(matching: ["*"])
        .commands {
            GliderCommands()
        }
    }
}

/// Tracks open window models so application quit and window close can protect
/// unsaved house edits and autosave active macOS flights.
final class AppWindowRegistry {
    static let shared = AppWindowRegistry()

    private struct WeakBox {
        weak var model: AppModel?
    }

    private var entries: [ObjectIdentifier: WeakBox] = [:]

    func register(_ model: AppModel) {
        entries[ObjectIdentifier(model)] = WeakBox(model: model)
        prune()
    }

    func unregister(_ id: ObjectIdentifier) {
        entries.removeValue(forKey: id)
        prune()
    }

    var liveModels: [AppModel] {
        prune()
        return entries.values.compactMap(\.model)
    }

    private func prune() {
        entries = entries.filter { $0.value.model != nil }
    }

    @MainActor
    static func confirmClosingDirtyEditor(_ editor: EditorModel, forTermination: Bool) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if forTermination {
            alert.messageText = "Save changes to “\(editor.displayName)” before quitting?"
        } else {
            alert.messageText = "Save changes to “\(editor.displayName)”?"
        }
        alert.informativeText = "Your unsaved edits will be lost if you don’t save them."
        if editor.saveURL != nil {
            alert.addButton(withTitle: "Save")
        } else {
            alert.addButton(withTitle: "Save…")
        }
        alert.addButton(withTitle: "Discard Changes")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            return editor.saveInPlaceOrAs()
        case .alertSecondButtonReturn:
            // Consent applies only to this close attempt. Another window's
            // Cancel (or the original delegate) can still veto termination.
            return true
        default:
            return false
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let models = AppWindowRegistry.shared.liveModels

        for model in models {
            if let editor = model.editorModel, editor.isDirty {
                model.window?.makeKeyAndOrderFront(nil)
                if !AppWindowRegistry.confirmClosingDirtyEditor(editor, forTermination: true) {
                    return .terminateCancel
                }
            }
        }

        for model in models {
            if let session = model.session {
                session.handleAppBackgrounded()
            }
        }

        return .terminateNow
    }
}
