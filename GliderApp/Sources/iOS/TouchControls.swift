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
    private lazy var lightImpact = UIImpactFeedbackGenerator(style: .light)
    private lazy var mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private lazy var selectionFeedback = UISelectionFeedbackGenerator()
    private var foregroundObserver: NSObjectProtocol?
    var bindings = MobileKeyboardBindings() {
        didSet { if oldValue != bindings { clearKeyboard() } }
    }
    var layout = TouchLayout(size: .zero) {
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
            } else if !oldValue && gameplayEnabled {
                prepareHaptics()
            }
        }
    }
    var hardwareControlsSuspended = false {
        didSet {
            if hardwareControlsSuspended {
                clearKeyboard()
            }
        }
    }
    var yieldResponder = false {
        didSet {
            if yieldResponder {
                clearKeyboard()
                if isFirstResponder {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.yieldResponder, self.isFirstResponder else { return }
                        self.resignFirstResponder()
                    }
                }
            }
        }
    }
    var onZoneDown: ((TouchZone) -> Void)?
    var onPauseTap: (() -> Void)?
    var onStateChanged: ((TouchZoneState) -> Void)?
    var onKeyboardChanged: ((ControlZoneSnapshot) -> Void)?
    var onPrimaryControl: (() -> Void)?
    var onCancelControl: (() -> Bool)?
    var onGameplayControl: (() -> Void)?
    var onPauseControl: (() -> Void)?

    override var canBecomeFirstResponder: Bool { !yieldResponder }

    private lazy var cachedKeyCommands: [UIKeyCommand] = {
        // SwiftUI's focus system otherwise consumes Return/Escape before
        // pressesBegan, and UIKit may cache keyCommands across state changes.
        // Keep both commands registered and gate them dynamically in
        // canPerformAction(_:withSender:).
        let start = UIKeyCommand(
            input: "\r",
            modifierFlags: [],
            action: #selector(startOrResume)
        )
        start.wantsPriorityOverSystemBehavior = true
        let escape = UIKeyCommand(
            input: UIKeyCommand.inputEscape,
            modifierFlags: [],
            action: #selector(handleEscapeCommand)
        )
        escape.wantsPriorityOverSystemBehavior = true
        return [start, escape]
    }()

    override var keyCommands: [UIKeyCommand]? {
        guard !yieldResponder else { return nil }
        return cachedKeyCommands
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(startOrResume) {
            return !hardwareControlsSuspended && !yieldResponder
        }
        if action == #selector(handleEscapeCommand) {
            return !yieldResponder
        }
        return super.canPerformAction(action, withSender: sender)
    }

    @objc private func startOrResume() {
        guard !hardwareControlsSuspended, !yieldResponder else { return }
        onPrimaryControl?()
    }

    @objc private func handleEscapeCommand() {
        guard !yieldResponder else { return }
        if hardwareControlsSuspended {
            _ = onCancelControl?()
        } else {
            onPauseControl?()
        }
    }

    func hasActiveTextInputInWindow() -> Bool {
        guard let window else { return false }
        return Self.containsFirstResponderTextInput(in: window)
    }

    private static func containsFirstResponderTextInput(in view: UIView) -> Bool {
        if view.isFirstResponder {
            return view is UITextInput
        }
        for child in view.subviews {
            if containsFirstResponderTextInput(in: child) {
                return true
            }
        }
        return false
    }

    func reclaimFirstResponderIfEligible() {
        guard window != nil, !yieldResponder, !hasActiveTextInputInWindow() else { return }
        if !isFirstResponder {
            becomeFirstResponder()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reclaimFirstResponderIfEligible()
        }
    }

    deinit {
        if let foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reclaimFirstResponderIfEligible()
                if !self.isFirstResponder {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                        self?.reclaimFirstResponderIfEligible()
                    }
                }
            }
        } else {
            clearKeyboard()
        }
    }

    private func prepareHaptics() {
        guard AppSettings.shared.hapticsEnabled else { return }
        lightImpact.prepare()
        mediumImpact.prepare()
        selectionFeedback.prepare()
    }

    private func emitZoneHaptic(_ zone: TouchZone) {
        guard AppSettings.shared.hapticsEnabled else { return }
        switch zone {
        case .moveLeft, .moveRight, .fireLeft, .fireRight:
            lightImpact.impactOccurred()
            lightImpact.prepare()
        case .energizeLeft, .energizeRight:
            mediumImpact.impactOccurred()
            mediumImpact.prepare()
        case .center:
            break
        }
    }

    private func emitPauseHaptic() {
        guard AppSettings.shared.hapticsEnabled else { return }
        selectionFeedback.selectionChanged()
        selectionFeedback.prepare()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard gameplayEnabled else { return }
        for touch in touches {
            let point = touch.location(in: self)
            let accepted = layout.acceptsTouch(at: point)
            let zone = state.touchBegan(
                ObjectIdentifier(touch),
                at: point,
                in: layout,
                at: touch.timestamp)
            if accepted {
                emitZoneHaptic(zone)
            }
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
                emitPauseHaptic()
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
        if hardwareControlsSuspended {
            if !yieldResponder {
                let systemModifiers: UIKeyModifierFlags = [.command, .control, .alternate]
                var unhandled = Set<UIPress>()
                for press in presses {
                    if let key = press.key,
                       key.modifierFlags.intersection(systemModifiers).isEmpty,
                       key.keyCode == .keyboardEscape,
                       onCancelControl?() == true {
                        continue
                    }
                    unhandled.insert(press)
                }
                if !unhandled.isEmpty {
                    super.pressesBegan(unhandled, with: event)
                }
                return
            }
            super.pressesBegan(presses, with: event)
            return
        }
        var unhandled = Set<UIPress>()
        var keyboardChanged = false
        let systemModifiers: UIKeyModifierFlags = [.command, .control, .alternate]
        for press in presses {
            guard let key = press.key else {
                unhandled.insert(press)
                continue
            }
            // Never swallow iPadOS Command/Control/Option shortcuts.
            if !key.modifierFlags.intersection(systemModifiers).isEmpty {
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
            } else if isGameplayKey(code) {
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
                if isGameplayKey(code) {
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
        var neutralEnergize = false
        for code in keyboardKeysDown {
            guard let action = bindings.action(for: code.rawValue) else { continue }
            if let zone = action.zone {
                zones.insert(zone)
            } else if action == .energize {
                neutralEnergize = true
            }
        }
        onKeyboardChanged?(ControlZoneSnapshot(activeZones: zones, neutralEnergizeHeld: neutralEnergize))
    }

    private func clearKeyboard() {
        guard !keyboardKeysDown.isEmpty else { return }
        keyboardKeysDown.removeAll()
        onKeyboardChanged?(ControlZoneSnapshot())
    }

    private func isPauseKey(_ code: UIKeyboardHIDUsage) -> Bool {
        bindings.action(for: code.rawValue) == .pause
    }

    private func isGameplayKey(_ code: UIKeyboardHIDUsage) -> Bool {
        bindings.action(for: code.rawValue)?.isGameplayAction == true
    }
}

/// Hooks the touch layer up to the running game: zone holds feed the
/// engine's input snapshot, taps drive phase changes (begin/pause/restart).
struct TouchControlsView: UIViewRepresentable {
    @ObservedObject var session: GameSession
    @ObservedObject var menuBridge: MobileMenuBridge
    @ObservedObject private var keyboard = MobileKeyboardSettings.shared
    let model: TouchControlsModel
    let layout: TouchLayout
    var onPrimaryControl: (() -> Void)? = nil
    var onCancelControl: (() -> Bool)? = nil

    private var controlsSuspended: Bool {
        session.hardwareControlsSuspended || menuBridge.controlsSuspended
    }

    func makeUIView(context: Context) -> TouchControlsUIView {
        let view = TouchControlsUIView(frame: .zero)
        view.layout = layout
        view.bindings = keyboard.bindings
        view.hardwareControlsSuspended = controlsSuspended
        view.yieldResponder = menuBridge.yieldResponder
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
            if let handler = context.coordinator.onPrimaryControl {
                handler()
            } else {
                context.coordinator.session.handlePrimaryControl()
            }
        }
        view.onCancelControl = {
            context.coordinator.onCancelControl?() ?? false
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
        context.coordinator.onPrimaryControl = onPrimaryControl
        context.coordinator.onCancelControl = onCancelControl
        uiView.layout = layout
        uiView.bindings = keyboard.bindings
        let suspended = controlsSuspended
        let yield = menuBridge.yieldResponder
        let isPlaying: Bool
        if case .playing = session.phase {
            isPlaying = true
        } else {
            isPlaying = false
        }
        let exitedYield = context.coordinator.wasYielding && !yield
        let exitedSuspension = context.coordinator.wasSuspended && !suspended
        let enteredSecondaryOverlay = !context.coordinator.wasSuspended && suspended && !yield
        let needsInitialClaim = !context.coordinator.didClaimInitialResponder && !yield
        if needsInitialClaim {
            context.coordinator.didClaimInitialResponder = true
        }
        context.coordinator.wasSuspended = suspended
        context.coordinator.wasYielding = yield

        uiView.hardwareControlsSuspended = suspended
        uiView.yieldResponder = yield
        uiView.gameplayEnabled = isPlaying

        // Reclaim first responder asynchronously when returning to play,
        // opening a secondary overlay dialog (so Escape dismisses it), or
        // after a sheet/modal/text editor finishes yielding focus — never
        // synchronously during a view update and never over an active text field.
        let shouldReclaim = !yield && !uiView.isFirstResponder
            && (isPlaying || exitedYield || exitedSuspension || enteredSecondaryOverlay || needsInitialClaim)
        if shouldReclaim {
            DispatchQueue.main.async { [weak uiView] in
                guard let uiView else { return }
                uiView.reclaimFirstResponderIfEligible()
                if exitedYield && !uiView.isFirstResponder {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak uiView] in
                        guard let uiView else { return }
                        uiView.reclaimFirstResponderIfEligible()
                        if !uiView.isFirstResponder {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak uiView] in
                                uiView?.reclaimFirstResponderIfEligible()
                            }
                        }
                    }
                }
            }
        }
    }

    static func dismantleUIView(_ uiView: TouchControlsUIView, coordinator: Coordinator) {
        coordinator.clearInputs()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            session: session,
            model: model,
            onPrimaryControl: onPrimaryControl,
            onCancelControl: onCancelControl
        )
    }

    final class Coordinator {
        var session: GameSession
        let model: TouchControlsModel
        var onPrimaryControl: (() -> Void)?
        var onCancelControl: (() -> Bool)?
        var wasSuspended = false
        var wasYielding = false
        var didClaimInitialResponder = false

        init(
            session: GameSession,
            model: TouchControlsModel,
            onPrimaryControl: (() -> Void)?,
            onCancelControl: (() -> Bool)?
        ) {
            self.session = session
            self.model = model
            self.onPrimaryControl = onPrimaryControl
            self.onCancelControl = onCancelControl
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
                DispatchQueue.main.async { [model] in
                    model.clear(.keyboard)
                }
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
