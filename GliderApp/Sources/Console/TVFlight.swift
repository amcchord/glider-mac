#if os(tvOS)
import GameController
import SwiftUI

struct TVFlight: View {
    @ObservedObject var session: GameSession

    var body: some View {
        VStack(spacing: 16) {
            Instruments(session: session)
                .font(.headline)
            RoomImage(frames: session.frameStore)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.flightInk.ignoresSafeArea())
        .overlay { TVReceiver(session: session) }
        .onExitCommand { session.handlePauseControl() }
    }
}

private struct TVReceiver: UIViewControllerRepresentable {
    let session: GameSession

    func makeUIViewController(context: Context) -> Receiver {
        let receiver = Receiver()
        receiver.session = session
        return receiver
    }

    func updateUIViewController(_ receiver: Receiver, context: Context) {}

    final class Receiver: GCEventViewController {
        weak var session: GameSession?
        private var held = Set<UIPress.PressType>()
        override var canBecomeFirstResponder: Bool { true }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let session else { return }
            becomeFirstResponder()
            GameControllerInput.shared.attach(session: session)
        }

        override func viewWillDisappear(_ animated: Bool) {
            if let session {
                GameControllerInput.shared.detach(session: session)
                session.clearInput(.keyboard)
            }
            held.removeAll()
            resignFirstResponder()
            super.viewWillDisappear(animated)
        }

        // Physical remotes/gamepads use GameController. Simulator and
        // keyboard presses can arrive directly through the responder chain.
        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            if presses.contains(where: { $0.type == .menu }) {
                if case .playing = session?.phase { session?.togglePause() }
                return
            }
            held.formUnion(presses.map(\.type))
            publish()
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            held.subtract(presses.map(\.type))
            publish()
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            pressesEnded(presses, with: event)
        }

        private func publish() {
            let left = held.contains(.leftArrow)
            let boost = held.contains(.select)
            session?.setInput(left: left, right: held.contains(.rightArrow) || (boost && !left),
                              battery: boost, band: held.contains(.playPause), source: .keyboard)
        }
    }
}
#endif
