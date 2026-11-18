import AppKit
import SwiftUI

/// Key mapping editor: click a control, press the new key.
struct ControlsSheet: View {
    @Binding var isPresented: Bool
    @State private var bindings = KeyBindings.current
    @State private var recording: Control?
    @State private var monitor: Any?
    @State private var feedback = ""
    typealias Control = KeyBindings.Control

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Controls")
                .font(.title2.bold())
            Text("Choose a control and press a key. A key already in use swaps the two controls. Escape cancels.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                ForEach(Control.allCases, id: \.self) { control in
                    HStack {
                        Text(control.rawValue)
                            .frame(width: 140, alignment: .leading)
                        Button {
                            beginRecording(control)
                        } label: {
                            Text(label(for: control))
                                .frame(minWidth: 130)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(control.rawValue)
                        .accessibilityValue(label(for: control))
                    }
                }
            }

            if !feedback.isEmpty { Text(feedback).font(.caption) }
            Divider()
            Text("Gamepad").font(.headline)
            Text("Move with the stick or D-pad. Use either trigger to energize, a shoulder button to fire, and Menu to pause.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Reset to Defaults") {
                    stopRecording()
                    feedback = ""
                    bindings = KeyBindings()
                    KeyBindings.current = bindings
                }
                Spacer()
                Button("Done") {
                    stopRecording()
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(24)
        .frame(width: 380)
        .onDisappear {
            stopRecording()
        }
    }

    private func label(for control: Control) -> String {
        if recording == control { return "Press a key…" }
        return KeyBindings.keyName(bindings[keyPath: control.key])
    }

    private func beginRecording(_ control: Control) {
        stopRecording()
        recording = control
        feedback = ""
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window?.isKeyWindow == true else { return event }
            if event.modifierFlags.contains(.command) { return event }
            if event.keyCode == 53 { stopRecording(); return nil }
            assign(event.keyCode, to: control)
            return nil  // swallow the keystroke
        }
    }

    private func assign(_ keyCode: UInt16, to control: Control) {
        guard bindings.assign(keyCode, to: control) else {
            feedback = "That key is reserved. Choose another key."
            return
        }
        feedback = ""
        KeyBindings.current = bindings
        stopRecording()
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        recording = nil
    }
}
