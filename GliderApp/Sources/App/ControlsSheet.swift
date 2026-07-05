import AppKit
import SwiftUI

/// Key mapping editor: click a control, press the new key.
struct ControlsSheet: View {
    @Binding var isPresented: Bool
    @State private var bindings = KeyBindings.current
    @State private var recording: Control?
    @State private var monitor: Any?

    enum Control: String, CaseIterable {
        case left = "Glide Left"
        case right = "Glide Right"
        case battery = "Battery / Helium"
        case band = "Rubber Band"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Controls")
                .font(.title2.bold())
            Text("Click a control, then press the key you want to use.")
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
                            Text(recording == control ? "Press a key…" : KeyBindings.keyName(code(for: control)))
                                .frame(minWidth: 130)
                        }
                        .buttonStyle(.bordered)
                        .tint(recording == control ? .accentColor : nil)
                    }
                }
            }

            HStack {
                Button("Reset to Defaults") {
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

    private func code(for control: Control) -> UInt16 {
        switch control {
        case .left: return bindings.left
        case .right: return bindings.right
        case .battery: return bindings.battery
        case .band: return bindings.band
        }
    }

    private func beginRecording(_ control: Control) {
        stopRecording()
        recording = control
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            assign(event.keyCode, to: control)
            return nil  // swallow the keystroke
        }
    }

    private func assign(_ keyCode: UInt16, to control: Control) {
        switch control {
        case .left: bindings.left = keyCode
        case .right: bindings.right = keyCode
        case .battery: bindings.battery = keyCode
        case .band: bindings.band = keyCode
        }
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
