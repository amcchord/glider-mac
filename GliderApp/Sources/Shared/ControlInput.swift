import Foundation

/// Independent platform inputs are combined before they reach the engine,
/// so a touch hold is not released by a keyboard or controller event.
enum ControlInputSource: Hashable {
    case touch
    case keyboard
    case gamepad
}

struct ControlInputState: Equatable {
    var leftHeld = false
    var rightHeld = false
    var batteryHeld = false
    var bandHeld = false
}

struct ControlInputMixer {
    private struct Contribution {
        var explicitLeftHeld = false
        var explicitRightHeld = false
        var energizeLeftHeld = false
        var energizeRightHeld = false
        var batteryWithoutDirectionHeld = false
        var bandHeld = false

        init(input: ControlInputState) {
            explicitLeftHeld = input.leftHeld
            explicitRightHeld = input.rightHeld
            batteryWithoutDirectionHeld = input.batteryHeld
            bandHeld = input.bandHeld
        }

        init(controls: ControlZoneSnapshot) {
            explicitLeftHeld = controls.activeZones.contains(.moveLeft)
            explicitRightHeld = controls.activeZones.contains(.moveRight)
            energizeLeftHeld = controls.activeZones.contains(.energizeLeft)
            energizeRightHeld = controls.activeZones.contains(.energizeRight)
            batteryWithoutDirectionHeld = controls.neutralEnergizeHeld
            bandHeld = controls.fireHeld
        }
    }

    private var inputs: [ControlInputSource: Contribution] = [:]

    mutating func set(_ input: ControlInputState, for source: ControlInputSource) {
        inputs[source] = Contribution(input: input)
    }

    mutating func set(_ controls: ControlZoneSnapshot, for source: ControlInputSource) {
        inputs[source] = Contribution(controls: controls)
    }

    mutating func clear(_ source: ControlInputSource) {
        inputs.removeValue(forKey: source)
    }

    mutating func reset() {
        inputs.removeAll()
    }

    var combined: ControlInputState {
        var result = ControlInputState()
        for input in inputs.values {
            result.leftHeld = result.leftHeld || input.explicitLeftHeld
            result.rightHeld = result.rightHeld || input.explicitRightHeld
            result.batteryHeld = result.batteryHeld
                || input.batteryWithoutDirectionHeld
                || input.energizeLeftHeld
                || input.energizeRightHeld
            result.bandHeld = result.bandHeld || input.bandHeld
        }

        let hasExplicitMovement = result.leftHeld || result.rightHeld
        if !hasExplicitMovement {
            for input in inputs.values {
                result.leftHeld = result.leftHeld || input.energizeLeftHeld
                result.rightHeld = result.rightHeld || input.energizeRightHeld
            }
        }
        return result
    }
}
