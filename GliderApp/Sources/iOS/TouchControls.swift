import Combine
import SwiftUI
import UIKit

/// Publishes which zones currently have a finger down, so the side panels
/// can light up the matching glyphs.
final class TouchControlsModel: ObservableObject {
    @Published var activeZones: Set<TouchZone> = []
}

/// Full-screen multi-touch layer. Each touch is bound to a thumb pad at
/// touch-down and then tracks within it, so the left thumb can slide
/// between left and right and the right thumb between fire and energize -
/// and holds on both pads coexist, which is what makes "energize while
/// moving" and "fire while moving" work at all.
final class TouchControlsUIView: UIView {
    private var state = TouchZoneState()
    var layout = TouchLayout(size: .zero, padWidth: 0)
    var onZoneDown: ((TouchZone) -> Void)?
    var onPauseTap: (() -> Void)?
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
                ObjectIdentifier(touch), to: touch.location(in: self), in: layout) {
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
}

/// Hooks the touch layer up to the running game: zone holds feed the
/// engine's input snapshot, taps drive phase changes (begin/pause/restart).
struct TouchControlsView: UIViewRepresentable {
    @ObservedObject var session: GameSession
    let model: TouchControlsModel
    let layout: TouchLayout

    func makeUIView(context: Context) -> TouchControlsUIView {
        let view = TouchControlsUIView(frame: .zero)
        view.layout = layout
        view.onZoneDown = { zone in
            context.coordinator.zoneDown(zone)
        }
        view.onPauseTap = {
            context.coordinator.pauseTapped()
        }
        view.onStateChanged = { state in
            context.coordinator.stateChanged(state)
        }
        return view
    }

    func updateUIView(_ uiView: TouchControlsUIView, context: Context) {
        context.coordinator.session = session
        uiView.layout = layout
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

        /// Touch-down anywhere dismisses the banner and the pause card -
        /// those are modal, so there is nothing to hit by accident.
        func zoneDown(_ zone: TouchZone) {
            switch session.phase {
            case .banner:
                session.beginPlay()
            case .paused:
                session.togglePause()
            case .gameOver, .playing:
                break
            }
        }

        /// A deliberate tap in the middle of the screen: pause, or start
        /// over from the game-over card.
        func pauseTapped() {
            switch session.phase {
            case .playing:
                session.togglePause()
            case .gameOver:
                session.startNewGame()
                if case .banner = session.phase {
                    session.beginPlay()
                }
            case .banner, .paused:
                break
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
