import Combine
import GameController

/// Bridges every connected controller into the same logical zones used by
/// touch and keyboard input. Scanning all controllers on each event also
/// makes simultaneous controllers combine naturally.
final class GameControllerInput: ObservableObject {
    private weak var session: GameSession?
    private weak var controlsModel: TouchControlsModel?
    private var observers: [NSObjectProtocol] = []
    private var phaseObservation: AnyCancellable?
    private var blockedUntilRelease = Set<TouchZone>()

    init() {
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
            self?.controllerChanged()
        })

        for controller in GCController.controllers() {
            configure(controller)
        }
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func attach(session: GameSession, controlsModel: TouchControlsModel) {
        self.session = session
        self.controlsModel = controlsModel
        phaseObservation = session.$phase.sink { [weak self] phase in
            guard let self else { return }
            if case .playing = phase { return }
            self.blockedUntilRelease = self.heldZones()
            self.controlsModel?.clear(.gamepad)
        }
        for controller in GCController.controllers() {
            configure(controller)
        }
        publishCurrentState()
    }

    func detach() {
        session?.clearInput(.gamepad)
        controlsModel?.clear(.gamepad)
        phaseObservation = nil
        blockedUntilRelease.removeAll()
        session = nil
        controlsModel = nil
    }

    private func configure(_ controller: GCController) {
        controller.handlerQueue = .main

        if let gamepad = controller.extendedGamepad {
            gamepad.valueChangedHandler = { [weak self, weak gamepad] _, element in
                guard let self, let gamepad else { return }
                if element !== gamepad.buttonMenu {
                    self.startFromGameplayElement(element)
                }
                self.controllerChanged()
            }
            gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                if pressed {
                    self?.session?.handlePauseControl()
                }
            }
        } else if let gamepad = controller.microGamepad {
            gamepad.valueChangedHandler = { [weak self, weak gamepad] _, element in
                guard let self, let gamepad else { return }
                if element !== gamepad.buttonMenu {
                    self.startFromGameplayElement(element)
                }
                self.controllerChanged()
            }
            gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                if pressed {
                    self?.session?.handlePauseControl()
                }
            }
        }
    }

    private func startFromGameplayElement(_ element: GCControllerElement) {
        if let button = element as? GCControllerButtonInput {
            if button.isPressed {
                session?.handleGameplayControl()
            }
            return
        }
        if let axis = element as? GCControllerAxisInput {
            if abs(axis.value) > 0.35 {
                session?.handleGameplayControl()
            }
            return
        }
        if let pad = element as? GCControllerDirectionPad {
            if abs(pad.xAxis.value) > 0.35 || abs(pad.yAxis.value) > 0.35 {
                session?.handleGameplayControl()
            }
        }
    }

    private func controllerChanged() {
        guard session != nil else { return }
        publishCurrentState()
    }

    private func publishCurrentState() {
        let held = heldZones()
        guard session?.acceptsGameplayInput == true else {
            blockedUntilRelease = held
            session?.clearInput(.gamepad)
            controlsModel?.clear(.gamepad)
            return
        }
        blockedUntilRelease.formIntersection(held)
        let zones = held.subtracting(blockedUntilRelease)
        let controls = ControlZoneSnapshot(activeZones: zones)
        session?.setInput(controls, source: .gamepad)
        controlsModel?.setActiveZones(zones, for: .gamepad)
    }

    private func heldZones() -> Set<TouchZone> {
        var zones = Set<TouchZone>()
        for controller in GCController.controllers() {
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
        let horizontal = strongestHorizontal(
            gamepad.dpad.xAxis.value, gamepad.leftThumbstick.xAxis.value)
        addMovement(horizontal, to: &zones)

        if gamepad.buttonX.isPressed || gamepad.leftTrigger.isPressed {
            zones.insert(.energizeLeft)
        }
        if gamepad.buttonA.isPressed || gamepad.rightTrigger.isPressed {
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

    private func strongestHorizontal(_ first: Float, _ second: Float) -> Float {
        if abs(first) >= abs(second) {
            return first
        }
        return second
    }

    private func addMovement(_ value: Float, to zones: inout Set<TouchZone>) {
        if value < -0.35 {
            zones.insert(.moveLeft)
        }
        if value > 0.35 {
            zones.insert(.moveRight)
        }
    }
}
