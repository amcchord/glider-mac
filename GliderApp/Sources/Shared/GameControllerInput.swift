import Combine
import GameController

/// Discrete menu navigation events produced by a connected game controller
/// whenever the active session is not in `.playing`.
enum GameControllerMenuAction: Equatable {
    case up
    case down
    case left
    case right
    case confirm
    case cancel
    case menu
}

/// Bridges every connected controller into the same logical zones used by
/// touch and keyboard input. Scanning all controllers on each event also
/// makes simultaneous controllers combine naturally.
final class GameControllerInput {
    static let shared = GameControllerInput()
    static let axisDeadzone: Float = 0.35
    static let menuAxisThreshold: Float = 0.5
    static let triggerThreshold: Float = 0.25

    private let controllers: () -> [GCController]
    private weak var session: GameSession?
    private var showZones: ((Set<TouchZone>) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var phaseObservation: AnyCancellable?
    private var blockedUntilRelease = Set<TouchZone>()
    private var lastMenuDirection = (x: 0, y: 0)
    private var menuButtonAPressed = false
    private var menuButtonBPressed = false

    /// Optional handler invoked for menu navigation when the attached session
    /// is not actively `.playing`. Return `true` when handled; otherwise safe
    /// default fallbacks run (starting `.banner`, resuming `.paused`, never
    /// discarding `.gameOver`).
    var onMenuAction: ((GameControllerMenuAction) -> Bool)?

    init(controllers: @escaping () -> [GCController] = GCController.controllers, observeConnections: Bool = true) {
        self.controllers = controllers
        guard observeConnections else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] notification in
            guard let controller = notification.object as? GCController else { return }
            self?.configure(controller)
            self?.controllerChanged()
        })
        observers.append(center.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] _ in
            self?.handleControllerDisconnected()
        })

        for controller in controllers() {
            configure(controller)
        }
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func attach(session: GameSession, showZones: ((Set<TouchZone>) -> Void)? = nil) {
        if self.session === session {
            // Re-attaching the same session must refresh its zone overlay closure.
            self.showZones = showZones
            publishCurrentState()
            return
        }
        if let previous = self.session { detach(session: previous) }
        self.session = session
        self.showZones = showZones
        blockedUntilRelease = heldZones()
        lastMenuDirection = (0, 0)
        menuButtonAPressed = false
        menuButtonBPressed = false
        phaseObservation = session.$phase.sink { [weak self] phase in
            guard let self else { return }
            self.lastMenuDirection = (0, 0)
            self.menuButtonAPressed = false
            self.menuButtonBPressed = false
            if case .playing = phase { return }
            self.blockedUntilRelease = self.heldZones()
            self.showZones?([])
        }
        for controller in controllers() {
            configure(controller)
        }
        publishCurrentState()
    }

    func detach(session: GameSession) {
        // A window resigning late must not detach the newly focused window.
        guard self.session === session else { return }
        session.clearInput(.gamepad)
        showZones?([])
        clearSessionBindings()
    }

    private func clearSessionBindings() {
        phaseObservation = nil
        blockedUntilRelease.removeAll()
        lastMenuDirection = (0, 0)
        menuButtonAPressed = false
        menuButtonBPressed = false
        self.session = nil
        self.showZones = nil
    }

    /// Auto-pauses an active flight when a controller disconnects mid-run.
    func handleControllerDisconnected() {
        guard let session else {
            clearSessionBindings()
            return
        }
        session.clearInput(.gamepad)
        showZones?([])
        if case .playing = session.phase {
            session.togglePause()
        }
        publishCurrentState()
    }

    private func configure(_ controller: GCController) {
        controller.handlerQueue = .main

        if let gamepad = controller.extendedGamepad {
            gamepad.valueChangedHandler = { [weak self, weak gamepad] _, element in
                guard let self, let gamepad else { return }
                self.handleExtendedElement(element, on: gamepad)
                self.controllerChanged()
            }
            gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                if pressed {
                    self?.handleMenuButtonPressed()
                }
            }
        } else if let gamepad = controller.microGamepad {
            gamepad.valueChangedHandler = { [weak self, weak gamepad] _, element in
                guard let self, let gamepad else { return }
                self.handleMicroElement(element, on: gamepad)
                self.controllerChanged()
            }
            gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                if pressed {
                    self?.handleMenuButtonPressed()
                }
            }
        }
    }

    private func handleMenuButtonPressed() {
        guard let session else {
            clearSessionBindings()
            return
        }
        if case .playing = session.phase {
            session.handlePauseControl()
            return
        }
        dispatchMenuAction(.menu)
    }

    private func handleExtendedElement(_ element: GCControllerElement, on gamepad: GCExtendedGamepad) {
        guard let session else {
            clearSessionBindings()
            return
        }
        if case .playing = session.phase {
            return
        }
        if element === gamepad.buttonMenu {
            return
        }
        if element === gamepad.buttonA {
            let pressed = gamepad.buttonA.isPressed
            if pressed && !menuButtonAPressed {
                menuButtonAPressed = true
                dispatchMenuAction(.confirm)
            } else if !pressed {
                menuButtonAPressed = false
            }
            return
        }
        if element === gamepad.buttonB {
            let pressed = gamepad.buttonB.isPressed
            if pressed && !menuButtonBPressed {
                menuButtonBPressed = true
                dispatchMenuAction(.cancel)
            } else if !pressed {
                menuButtonBPressed = false
            }
            return
        }

        if element === gamepad.dpad
            || element === gamepad.leftThumbstick
            || element === gamepad.dpad.xAxis
            || element === gamepad.dpad.yAxis
            || element === gamepad.leftThumbstick.xAxis
            || element === gamepad.leftThumbstick.yAxis {
            let xAxis = strongestValue(gamepad.dpad.xAxis.value, gamepad.leftThumbstick.xAxis.value)
            let yAxis = strongestValue(gamepad.dpad.yAxis.value, gamepad.leftThumbstick.yAxis.value)
            updateMenuDirection(x: xAxis, y: yAxis)
            if case .banner = session.phase, onMenuAction == nil, abs(xAxis) > Self.axisDeadzone {
                session.handleGameplayControl()
            }
            return
        }

        // Only mapped gameplay buttons (never right stick, L3/R3, or Options)
        // can dismiss the welcome banner.
        if case .banner = session.phase, isMappedExtendedBannerTrigger(element, on: gamepad) {
            session.handleGameplayControl()
        }
    }

    private func handleMicroElement(_ element: GCControllerElement, on gamepad: GCMicroGamepad) {
        guard let session else {
            clearSessionBindings()
            return
        }
        if case .playing = session.phase {
            return
        }
        if element === gamepad.buttonMenu {
            return
        }
        if element === gamepad.buttonA {
            let pressed = gamepad.buttonA.isPressed
            if pressed && !menuButtonAPressed {
                menuButtonAPressed = true
                dispatchMenuAction(.confirm)
            } else if !pressed {
                menuButtonAPressed = false
            }
            return
        }
        if element === gamepad.dpad
            || element === gamepad.dpad.xAxis
            || element === gamepad.dpad.yAxis {
            updateMenuDirection(x: gamepad.dpad.xAxis.value, y: gamepad.dpad.yAxis.value)
            if case .banner = session.phase, onMenuAction == nil, abs(gamepad.dpad.xAxis.value) > Self.axisDeadzone {
                session.handleGameplayControl()
            }
            return
        }
        if case .banner = session.phase, element === gamepad.buttonX, gamepad.buttonX.isPressed {
            session.handleGameplayControl()
        }
    }

    private func isMappedExtendedBannerTrigger(
        _ element: GCControllerElement, on gamepad: GCExtendedGamepad
    ) -> Bool {
        if element === gamepad.buttonX { return gamepad.buttonX.isPressed }
        if element === gamepad.buttonY { return gamepad.buttonY.isPressed }
        if element === gamepad.leftShoulder { return gamepad.leftShoulder.isPressed }
        if element === gamepad.rightShoulder { return gamepad.rightShoulder.isPressed }
        if element === gamepad.leftTrigger { return gamepad.leftTrigger.value > Self.triggerThreshold }
        if element === gamepad.rightTrigger { return gamepad.rightTrigger.value > Self.triggerThreshold }
        return false
    }

    private func updateMenuDirection(x: Float, y: Float) {
        var quantizedX = 0
        if x < -Self.menuAxisThreshold {
            quantizedX = -1
        } else if x > Self.menuAxisThreshold {
            quantizedX = 1
        }
        var quantizedY = 0
        if y > Self.menuAxisThreshold {
            quantizedY = 1
        } else if y < -Self.menuAxisThreshold {
            quantizedY = -1
        }
        if quantizedY != lastMenuDirection.y {
            if quantizedY > 0 {
                dispatchMenuAction(.up)
            } else if quantizedY < 0 {
                dispatchMenuAction(.down)
            }
        }
        if quantizedX != lastMenuDirection.x {
            if quantizedX < 0 {
                dispatchMenuAction(.left)
            } else if quantizedX > 0 {
                dispatchMenuAction(.right)
            }
        }
        lastMenuDirection = (quantizedX, quantizedY)
    }

    func dispatchMenuAction(_ action: GameControllerMenuAction) {
        guard let session else {
            clearSessionBindings()
            return
        }
        if let onMenuAction, onMenuAction(action) {
            return
        }
        guard !session.hardwareControlsSuspended else { return }
        switch action {
        case .confirm:
            switch session.phase {
            case .banner:
                session.beginPlay()
            case .paused:
                session.togglePause()
            case .gameOver, .playing:
                break
            }
        case .cancel:
            if case .paused = session.phase {
                session.togglePause()
            }
        case .menu:
            session.handlePauseControl()
        case .up, .down, .left, .right:
            break
        }
    }

    func controllerChanged() {
        guard session != nil else {
            clearSessionBindings()
            return
        }
        publishCurrentState()
    }

    private func publishCurrentState() {
        guard let session else {
            clearSessionBindings()
            return
        }
        let held = heldZones()
        guard session.acceptsGameplayInput else {
            blockedUntilRelease = held
            session.clearInput(.gamepad)
            showZones?([])
            return
        }
        blockedUntilRelease.formIntersection(held)
        let zones = held.subtracting(blockedUntilRelease)
        let controls = ControlZoneSnapshot(activeZones: zones)
        session.setInput(controls, source: .gamepad)
        showZones?(zones)
    }

    private func heldZones() -> Set<TouchZone> {
        var zones = Set<TouchZone>()
        for controller in controllers() {
            zones.formUnion(activeZones(for: controller))
        }
        return zones
    }

    private func activeZones(for controller: GCController) -> Set<TouchZone> {
        if let gamepad = controller.extendedGamepad {
            return activeZones(for: gamepad)
        }
        if let gamepad = controller.microGamepad {
            return activeZones(for: gamepad)
        }
        return []
    }

    private func activeZones(for gamepad: GCExtendedGamepad) -> Set<TouchZone> {
        var zones = Set<TouchZone>()
        let horizontal = strongestValue(
            gamepad.dpad.xAxis.value, gamepad.leftThumbstick.xAxis.value)
        addMovement(horizontal, to: &zones)

        if gamepad.buttonX.isPressed || gamepad.leftTrigger.value > Self.triggerThreshold {
            zones.insert(.energizeLeft)
        }
        if gamepad.buttonA.isPressed || gamepad.rightTrigger.value > Self.triggerThreshold {
            zones.insert(.energizeRight)
        }
        if gamepad.buttonY.isPressed || gamepad.leftShoulder.isPressed {
            zones.insert(.fireLeft)
        }
        if gamepad.buttonB.isPressed || gamepad.rightShoulder.isPressed {
            zones.insert(.fireRight)
        }
        return zones
    }

    private func activeZones(for gamepad: GCMicroGamepad) -> Set<TouchZone> {
        var zones = Set<TouchZone>()
        addMovement(gamepad.dpad.xAxis.value, to: &zones)
        if gamepad.buttonA.isPressed {
            zones.insert(.energizeRight)
        }
        if gamepad.buttonX.isPressed {
            zones.insert(.fireRight)
        }
        return zones
    }

    private func strongestValue(_ first: Float, _ second: Float) -> Float {
        if abs(first) >= abs(second) {
            return first
        }
        return second
    }

    private func addMovement(_ value: Float, to zones: inout Set<TouchZone>) {
        if value < -Self.axisDeadzone {
            zones.insert(.moveLeft)
        }
        if value > Self.axisDeadzone {
            zones.insert(.moveRight)
        }
    }
}
