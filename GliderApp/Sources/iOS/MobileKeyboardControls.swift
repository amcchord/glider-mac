import SwiftUI
import UIKit

struct MobileKeyboardControls: View {
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var settings = MobileKeyboardSettings.shared
    @State private var selection: MobileKeyboardAction?
    @State private var message = ""

    var body: some View {
        FlightDialog(title: "Keyboard controls",
                     subtitle: "Connect a keyboard, choose a control, then press a key.",
                     maxWidth: 680, onClose: onClose) { wide in
            VStack(alignment: .leading, spacing: 10) {
                actionsList(wide: wide)
                if let selection {
                    let promptLayout = adaptiveRowLayout
                    promptLayout {
                        Text("Press a key for “\(selection.title)”.")
                            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Cancel") { self.selection = nil; message = "" }
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier("keyboard.cancel")
                    }
                }
                if !message.isEmpty {
                    Text(message).font(.subheadline).foregroundStyle(FlightTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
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

    @ViewBuilder
    private func actionsList(wide: Bool) -> some View {
        let all = Array(MobileKeyboardAction.allCases)
        if wide && !typeSize.isAccessibilitySize {
            let split = (all.count + 1) / 2
            let leadingActions = Array(all.prefix(split))
            let trailingActions = Array(all.dropFirst(split))
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 8) {
                    ForEach(leadingActions) { action in
                        actionButton(for: action)
                    }
                }
                VStack(spacing: 8) {
                    ForEach(trailingActions) { action in
                        actionButton(for: action)
                    }
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(all) { action in
                    actionButton(for: action)
                }
            }
        }
    }

    private func actionButton(for action: MobileKeyboardAction) -> some View {
        let rowLayout = adaptiveRowLayout
        return Button {
            selection = action
            message = ""
        } label: {
            rowLayout {
                Text(action.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(keyLabel(for: action))
                    .font(.system(.subheadline, design: .monospaced).bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(FlightTheme.rule.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .buttonStyle(FlightButtonStyle())
        .accessibilityIdentifier("keyboard." + action.rawValue)
        .accessibilityValue(keyLabel(for: action))
    }

    private var adaptiveRowLayout: AnyLayout {
        if typeSize.isAccessibilitySize {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        }
        return AnyLayout(HStackLayout(spacing: 12))
    }

    private func keyLabel(for action: MobileKeyboardAction) -> String {
        if selection == action { return "Press a key…" }
        return settings.bindings.keys(for: action).map(\.label).joined(separator: " / ")
    }
}

/// Captures hardware presses without presenting a software keyboard. Restore
/// the previous responder as soon as capture ends so Return and Escape stay free.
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
        } else {
            view.restoreResponder()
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
    override var canBecomeFirstResponder: Bool { active }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if active, window != nil { capture() }
    }
    override var keyCommands: [UIKeyCommand]? {
        guard active else { return nil }
        let reservedReturnCmd = UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(reservedReturn))
        reservedReturnCmd.wantsPriorityOverSystemBehavior = true
        let reservedEscapeCmd = UIKeyCommand(
            input: UIKeyCommand.inputEscape,
            modifierFlags: [],
            action: #selector(reservedEscape)
        )
        reservedEscapeCmd.wantsPriorityOverSystemBehavior = true
        return [reservedReturnCmd, reservedEscapeCmd]
    }
    @objc private func reservedReturn() {
        if active { onKey?(MobileKeyboardKey(code: 40, label: "Return")) }
    }
    @objc private func reservedEscape() {
        if active { onKey?(MobileKeyboardKey(code: 41, label: "Escape")) }
    }

    func capture() {
        if !isFirstResponder {
            if previousResponder == nil { previousResponder = findResponder(in: window) }
            becomeFirstResponder()
        }
    }
    func restoreResponder() {
        guard isFirstResponder else {
            previousResponder = nil
            return
        }
        resignFirstResponder()
        if let previous = previousResponder, previous.window != nil, previous.canBecomeFirstResponder {
            previous.becomeFirstResponder()
        }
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
        guard active, let key = presses.first?.key else {
            super.pressesBegan(presses, with: event)
            return
        }
        let systemModifiers: UIKeyModifierFlags = [.command, .control, .alternate]
        if !key.modifierFlags.intersection(systemModifiers).isEmpty {
            super.pressesBegan(presses, with: event)
            return
        }
        onKey?(MobileKeyboardKey(code: key.keyCode.rawValue, label: label(for: key)))
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !active {
            super.pressesEnded(presses, with: event)
        }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !active {
            super.pressesCancelled(presses, with: event)
        }
    }

    private func label(for key: UIKey) -> String {
        switch key.keyCode {
        case .keyboardReturnOrEnter: return "Return"
        case .keyboardEscape: return "Escape"
        case .keyboardTab: return "Tab"
        case .keyboardLeftArrow: return "←"
        case .keyboardRightArrow: return "→"
        case .keyboardUpArrow: return "↑"
        case .keyboardDownArrow: return "↓"
        case .keyboardSpacebar: return "Space"
        case .keyboardDeleteOrBackspace: return "Delete"
        case .keyboardDeleteForward: return "Forward Delete"
        case .keyboardCapsLock: return "Caps Lock"
        case .keyboardPrintScreen: return "Print Screen"
        case .keyboardScrollLock: return "Scroll Lock"
        case .keyboardPause: return "Pause"
        case .keyboardInsert: return "Insert"
        case .keyboardHome: return "Home"
        case .keyboardEnd: return "End"
        case .keyboardPageUp: return "Page Up"
        case .keyboardPageDown: return "Page Down"
        case .keypadNumLock: return "Num Lock"
        case .keypadSlash: return "Keypad /"
        case .keypadAsterisk: return "Keypad *"
        case .keypadHyphen: return "Keypad -"
        case .keypadPlus: return "Keypad +"
        case .keypadEnter: return "Keypad Enter"
        case .keypad1: return "Keypad 1"
        case .keypad2: return "Keypad 2"
        case .keypad3: return "Keypad 3"
        case .keypad4: return "Keypad 4"
        case .keypad5: return "Keypad 5"
        case .keypad6: return "Keypad 6"
        case .keypad7: return "Keypad 7"
        case .keypad8: return "Keypad 8"
        case .keypad9: return "Keypad 9"
        case .keypad0: return "Keypad 0"
        case .keypadPeriod: return "Keypad ."
        case .keypadEqualSign: return "Keypad ="
        case .keyboardNonUSBackslash: return "\\"
        case .keyboardApplication: return "Menu"
        case .keyboardPower: return "Power"
        default:
            let code = key.keyCode.rawValue
            if (58...69).contains(code) { return "F\(code - 57)" }
            if (104...115).contains(code) { return "F\(code - 91)" }
            if let fallback = Self.fallbackLabels[code] { return fallback }
            let characters = key.charactersIgnoringModifiers.trimmingCharacters(in: .whitespacesAndNewlines)
            if !characters.isEmpty { return characters.uppercased() }
            return "Key \(code)"
        }
    }

    private static let fallbackLabels: [Int: String] = [
        45: "-", 46: "=", 47: "[", 48: "]", 49: "\\", 50: "#",
        51: ";", 52: "'", 53: "`", 54: ",", 55: ".", 56: "/"
    ]
}
