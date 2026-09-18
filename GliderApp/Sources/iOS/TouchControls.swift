import Combine
import SwiftUI
import UIKit

/// Publishes which zones currently have a finger down, so the side panels
/// can light up the matching glyphs.
final class TouchControlsModel: ObservableObject {
    @Published var activeZones: Set<TouchZone> = []
    private var zonesBySource: [ControlInputSource: Set<TouchZone>] = [:]

    func setActiveZones(_ zones: Set<TouchZone>, for source: ControlInputSource) {
        zonesBySource[source] = zones
        var combined = Set<TouchZone>()
        for sourceZones in zonesBySource.values {
            combined.formUnion(sourceZones)
        }
        activeZones = combined
    }

    func clear(_ source: ControlInputSource) {
        zonesBySource.removeValue(forKey: source)
        var combined = Set<TouchZone>()
        for sourceZones in zonesBySource.values {
            combined.formUnion(sourceZones)
        }
        activeZones = combined
    }
}

/// Full-screen multi-touch layer. Each edge has three controls: fire,
/// movement, and energize. A touch binds to the control where it began,
/// so a drifting thumb never silently changes or releases that control.
final class TouchControlsUIView: UIView {
    private var state = TouchZoneState()
    private var keyboardKeysDown = Set<UIKeyboardHIDUsage>()
    var bindings = MobileKeyboardBindings() {
        didSet { if oldValue != bindings { clearKeyboard() } }
    }
    var layout = TouchLayout(size: .zero, padWidth: 0) {
        didSet {
            if oldValue != layout {
                // Rotation and keyboard attachment move the controls. Release
                // existing touches instead of carrying invisible holds forward.
                state.reset()
                clearKeyboard()
                onStateChanged?(state)
            }
        }
    }
    var gameplayEnabled = false {
        didSet {
            if oldValue && !gameplayEnabled {
                state.reset()
                clearKeyboard()
                onStateChanged?(state)
            }
        }
    }
    var onZoneDown: ((TouchZone) -> Void)?
    var onPauseTap: (() -> Void)?
    var onStateChanged: ((TouchZoneState) -> Void)?
    var onKeyboardChanged: ((ControlZoneSnapshot) -> Void)?
    var onPrimaryControl: (() -> Void)?
    var onGameplayControl: (() -> Void)?
    var onPauseControl: (() -> Void)?

    override var canBecomeFirstResponder: Bool { true }

    override var keyCommands: [UIKeyCommand]? {
        // SwiftUI's focus system otherwise consumes Return before pressesBegan.
        let start = UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(startOrResume))
        start.wantsPriorityOverSystemBehavior = true
        return [start]
    }

    @objc private func startOrResume() { onPrimaryControl?() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            becomeFirstResponder()
        } else {
            clearKeyboard()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard gameplayEnabled else { return }
        for touch in touches {
            let zone = state.touchBegan(
                ObjectIdentifier(touch),
                at: touch.location(in: self),
                in: layout,
                at: touch.timestamp)
            onZoneDown?(zone)
        }
        onStateChanged?(state)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var changed = false
        for touch in touches {
            if state.touchMoved(
                ObjectIdentifier(touch), to: touch.location(in: self)) {
                changed = true
            }
        }
        if changed {
            onStateChanged?(state)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let result = state.touchEnded(ObjectIdentifier(touch), at: touch.timestamp)
            if result.wasPauseTap {
                onPauseTap?()
            }
        }
        onStateChanged?(state)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            state.touchEnded(ObjectIdentifier(touch), at: touch.timestamp)
        }
        onStateChanged?(state)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        var keyboardChanged = false
        for press in presses {
            guard let key = press.key else {
                unhandled.insert(press)
                continue
            }
            let code = key.keyCode
            let inserted = keyboardKeysDown.insert(code).inserted
            if isPauseKey(code) {
                if inserted {
                    onPauseControl?()
                }
            } else if code == .keyboardReturnOrEnter {
                if inserted {
                    onPrimaryControl?()
                }
            } else if keyboardZone(for: code) != nil {
                if inserted {
                    onGameplayControl?()
                    keyboardChanged = true
                }
            } else {
                keyboardKeysDown.remove(code)
                unhandled.insert(press)
            }
        }
        if keyboardChanged {
            publishKeyboard()
        }
        if !unhandled.isEmpty {
            super.pressesBegan(unhandled, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finishPresses(presses, event: event, cancelled: false)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finishPresses(presses, event: event, cancelled: true)
    }

    private func finishPresses(
        _ presses: Set<UIPress>, event: UIPressesEvent?, cancelled: Bool
    ) {
        var unhandled = Set<UIPress>()
        var keyboardChanged = false
        for press in presses {
            guard let key = press.key else {
                unhandled.insert(press)
                continue
            }
            let code = key.keyCode
            if keyboardKeysDown.remove(code) != nil {
                if keyboardZone(for: code) != nil {
                    keyboardChanged = true
                }
            } else {
                unhandled.insert(press)
            }
        }
        if keyboardChanged {
            publishKeyboard()
        }
        if !unhandled.isEmpty {
            if cancelled {
                super.pressesCancelled(unhandled, with: event)
            } else {
                super.pressesEnded(unhandled, with: event)
            }
        }
    }

    private func publishKeyboard() {
        var zones = Set<TouchZone>()
        for code in keyboardKeysDown {
            if let zone = keyboardZone(for: code) {
                zones.insert(zone)
            }
        }
        onKeyboardChanged?(ControlZoneSnapshot(activeZones: zones))
    }

    private func clearKeyboard() {
        guard !keyboardKeysDown.isEmpty else { return }
        keyboardKeysDown.removeAll()
        onKeyboardChanged?(ControlZoneSnapshot())
    }

    private func isPauseKey(_ code: UIKeyboardHIDUsage) -> Bool {
        bindings.action(for: code.rawValue) == .pause
    }

    private func keyboardZone(for code: UIKeyboardHIDUsage) -> TouchZone? {
        bindings.action(for: code.rawValue)?.zone
    }
}

/// Hooks the touch layer up to the running game: zone holds feed the
/// engine's input snapshot, taps drive phase changes (begin/pause/restart).
struct TouchControlsView: UIViewRepresentable {
    @ObservedObject var session: GameSession
    @ObservedObject private var keyboard = MobileKeyboardSettings.shared
    let model: TouchControlsModel
    let layout: TouchLayout

    func makeUIView(context: Context) -> TouchControlsUIView {
        let view = TouchControlsUIView(frame: .zero)
        view.layout = layout
        view.bindings = keyboard.bindings
        view.onZoneDown = { zone in
            context.coordinator.zoneDown(zone)
        }
        view.onPauseTap = {
            context.coordinator.pauseTapped()
        }
        view.onStateChanged = { state in
            context.coordinator.stateChanged(state)
        }
        view.onKeyboardChanged = { controls in
            context.coordinator.keyboardChanged(controls)
        }
        view.onPrimaryControl = {
            context.coordinator.session.handlePrimaryControl()
        }
        view.onGameplayControl = {
            context.coordinator.session.handleGameplayControl()
        }
        view.onPauseControl = {
            context.coordinator.session.handlePauseControl()
        }
        return view
    }

    func updateUIView(_ uiView: TouchControlsUIView, context: Context) {
        context.coordinator.session = session
        uiView.layout = layout
        uiView.bindings = keyboard.bindings
        if case .playing = session.phase {
            uiView.gameplayEnabled = true
            // SwiftUI may move focus while removing a menu. Reclaim the
            // hardware responder after that removal, once play resumes.
            if !session.hardwareControlsSuspended && !uiView.isFirstResponder {
                DispatchQueue.main.async { [weak uiView] in
                    guard let uiView, uiView.gameplayEnabled, uiView.window != nil else { return }
                    uiView.becomeFirstResponder()
                }
            }
        } else {
            uiView.gameplayEnabled = false
        }
    }

    static func dismantleUIView(_ uiView: TouchControlsUIView, coordinator: Coordinator) {
        coordinator.clearInputs()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, model: model)
    }

    final class Coordinator {
        var session: GameSession
        let model: TouchControlsModel

        init(session: GameSession, model: TouchControlsModel) {
            self.session = session
            self.model = model
        }

        /// Menus require an explicit button, not a resting thumb.
        func zoneDown(_ zone: TouchZone) {
            // Menus require an explicit button. A resting thumb should
            // never dismiss pause or discard the game-over choices.
        }

        /// A deliberate tap in the middle of the screen pauses play.
        func pauseTapped() {
            switch session.phase {
            case .playing:
                session.togglePause()
            case .gameOver, .banner, .paused:
                break
            }
        }

        func stateChanged(_ state: TouchZoneState) {
            let controls = ControlZoneSnapshot(activeZones: state.activeZones)
            session.setInput(controls, source: .touch)
            let zones = state.activeZones
            DispatchQueue.main.async { [model] in
                model.setActiveZones(zones, for: .touch)
            }
        }

        func keyboardChanged(_ controls: ControlZoneSnapshot) {
            guard !session.hardwareControlsSuspended else {
                session.clearInput(.keyboard)
                return
            }
            session.setInput(controls, source: .keyboard)
            DispatchQueue.main.async { [model] in
                model.setActiveZones(controls.activeZones, for: .keyboard)
            }
        }

        func clearInputs() {
            session.clearInput(.touch)
            session.clearInput(.keyboard)
            model.clear(.touch)
            model.clear(.keyboard)
        }
    }
}
