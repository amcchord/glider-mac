import SwiftUI
import UIKit

struct MobileKeyboardControls: View {
    let onClose: () -> Void
    @ObservedObject private var settings = MobileKeyboardSettings.shared
    @State private var selection: MobileKeyboardAction?
    @State private var message = ""

    var body: some View {
        FlightDialog(title: "Keyboard controls",
                     subtitle: "Connect a keyboard, choose a control, then press a key.",
                     maxWidth: 600, onClose: onClose) { _ in
            VStack(alignment: .leading, spacing: 10) {
                ForEach(MobileKeyboardAction.allCases) { action in
                    Button {
                        selection = action
                        message = ""
                    } label: {
                        HStack(spacing: 16) {
                            Text(action.title).frame(maxWidth: .infinity, alignment: .leading)
                            Text(keyLabel(for: action))
                                .font(.system(.subheadline, design: .monospaced).bold())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(FlightTheme.rule.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    .buttonStyle(FlightButtonStyle())
                    .accessibilityIdentifier("keyboard." + action.rawValue)
                    .accessibilityValue(keyLabel(for: action))
                }
                if let selection {
                    HStack {
                        Text("Press a key for “\(selection.title)”.")
                            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Cancel") { self.selection = nil; message = "" }
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier("keyboard.cancel")
                    }
                }
                if !message.isEmpty {
                    Text(message).font(.subheadline).foregroundStyle(FlightTheme.warning)
                        .accessibilityIdentifier("keyboard.feedback")
                }
                FlightRule()
                Text("Escape and Tab always pause. Return starts or resumes. Assigning a key that’s already in use swaps the two controls.")
                    .font(.footnote).foregroundStyle(FlightTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                FlightAction(title: "Reset to defaults", kind: .quiet, id: "keyboard.reset") {
                    selection = nil
                    message = ""
                    settings.reset()
                }
            }
            .background {
                KeyboardKeyCapture(active: selection != nil) { key in
                    guard let selection else { return }
                    if settings.assign(key, to: selection) {
                        self.selection = nil
                        message = ""
                    } else {
                        message = "That key is reserved. Choose a letter, number, arrow, Space, or function key."
                    }
                }
                .frame(width: 0, height: 0)
            }
        }
    }

    private func keyLabel(for action: MobileKeyboardAction) -> String {
        if selection == action { return "Press a key…" }
        return settings.bindings.keys(for: action).map(\.label).joined(separator: " / ")
    }
}

/// Captures hardware presses without presenting a software keyboard. Restore
/// the gameplay responder when the editor closes so Return works at pause.
private struct KeyboardKeyCapture: UIViewRepresentable {
    let active: Bool
    let onKey: (MobileKeyboardKey) -> Void

    func makeUIView(context: Context) -> KeyCaptureView { KeyCaptureView() }
    func updateUIView(_ view: KeyCaptureView, context: Context) {
        view.onKey = onKey
        view.active = active
        if active {
            if view.window != nil { view.capture() }
            DispatchQueue.main.async { [weak view] in
                guard let view, view.active, view.window != nil else { return }
                view.capture()
            }
        }
    }
    static func dismantleUIView(_ view: KeyCaptureView, coordinator: ()) {
        view.restoreResponder()
    }
}

private final class KeyCaptureView: UIView {
    var active = false
    var onKey: ((MobileKeyboardKey) -> Void)?
    private weak var previousResponder: UIView?
    override var canBecomeFirstResponder: Bool { true }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if active, window != nil { capture() }
    }
    override var keyCommands: [UIKeyCommand]? {
        let reserved = UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(reservedReturn))
        reserved.wantsPriorityOverSystemBehavior = true
        return [reserved]
    }
    @objc private func reservedReturn() {
        if active { onKey?(MobileKeyboardKey(code: 40, label: "Return")) }
    }

    func capture() {
        if !isFirstResponder {
            if previousResponder == nil { previousResponder = findResponder(in: window) }
            becomeFirstResponder()
        }
    }
    func restoreResponder() {
        guard isFirstResponder else { return }
        resignFirstResponder()
        if previousResponder?.window != nil { previousResponder?.becomeFirstResponder() }
        previousResponder = nil
    }
    private func findResponder(in view: UIView?) -> UIView? {
        guard let view else { return nil }
        if view.isFirstResponder { return view }
        for child in view.subviews {
            if let responder = findResponder(in: child) { return responder }
        }
        return nil
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        // The editor owns input even between assignments; menu shortcuts
        // must never resume the game behind it.
        guard active, let key = presses.first?.key else {
            super.pressesBegan(presses, with: event)
            return
        }
        onKey?(MobileKeyboardKey(code: key.keyCode.rawValue, label: label(for: key)))
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {}
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {}

    private func label(for key: UIKey) -> String {
        switch key.keyCode {
        case .keyboardLeftArrow: return "←"
        case .keyboardRightArrow: return "→"
        case .keyboardUpArrow: return "↑"
        case .keyboardDownArrow: return "↓"
        case .keyboardSpacebar: return "Space"
        case .keyboardDeleteOrBackspace: return "Delete"
        case .keyboardCapsLock: return "Caps Lock"
        case .keyboardHome: return "Home"
        case .keyboardEnd: return "End"
        case .keyboardPageUp: return "Page Up"
        case .keyboardPageDown: return "Page Down"
        default:
            let code = key.keyCode.rawValue
            if (58...69).contains(code) { return "F\(code - 57)" }
            if (104...115).contains(code) { return "F\(code - 91)" }
            let characters = key.charactersIgnoringModifiers.trimmingCharacters(in: .whitespacesAndNewlines)
            if !characters.isEmpty { return characters.uppercased() }
            return "Key \(code)"
        }
    }
}
