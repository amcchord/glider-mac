import Combine
import SwiftUI
import UIKit

/// Publishes which zones currently have a finger down, so the side panels
/// can light up the matching glyphs.
final class TouchControlsModel: ObservableObject {
    @Published var activeZones: Set<TouchZone> = []
}

/// Full-screen multi-touch layer. Every touch is bound to its zone at
/// touch-down (left/right columns, top/bottom rows, center), so holding a
/// movement zone while tapping energize or fire works naturally.
final class TouchControlsUIView: UIView {
    private var state = TouchZoneState()
    var onZoneDown: ((TouchZone) -> Void)?
    var onStateChanged: ((TouchZoneState) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let zone = state.touchBegan(
                ObjectIdentifier(touch),
                at: touch.location(in: self),
                in: bounds.size)
            onZoneDown?(zone)
        }
        onStateChanged?(state)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            state.touchEnded(ObjectIdentifier(touch))
        }
        onStateChanged?(state)
    }
}

/// Hooks the touch layer up to the running game: zone holds feed the
/// engine's input snapshot, taps drive phase changes (begin/pause/restart).
struct TouchControlsView: UIViewRepresentable {
    @ObservedObject var session: GameSession
    let model: TouchControlsModel

    func makeUIView(context: Context) -> TouchControlsUIView {
        let view = TouchControlsUIView(frame: .zero)
        view.onZoneDown = { zone in
            context.coordinator.zoneDown(zone)
        }
        view.onStateChanged = { state in
            context.coordinator.stateChanged(state)
        }
        return view
    }

    func updateUIView(_ uiView: TouchControlsUIView, context: Context) {
        context.coordinator.session = session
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

        func zoneDown(_ zone: TouchZone) {
            switch session.phase {
            case .banner:
                session.beginPlay()
            case .gameOver:
                if zone == .center {
                    session.startNewGame()
                    if case .banner = session.phase {
                        session.beginPlay()
                    }
                }
            case .paused:
                session.togglePause()
            case .playing:
                if zone == .center {
                    session.togglePause()
                }
            }
        }

        func stateChanged(_ state: TouchZoneState) {
            session.setInput(
                left: state.moveLeftHeld,
                right: state.moveRightHeld,
                battery: state.energizeHeld,
                band: state.fireHeld)
            let zones = state.activeZones
            DispatchQueue.main.async { [model] in
                model.activeZones = zones
            }
        }
    }
}
