#if os(tvOS)
import GameController
import SwiftUI

struct TVFlight: View {
    @ObservedObject var session: GameSession

    @AppStorage("tvFillScreen") private var fillScreen = false

    var body: some View {
        GeometryReader { proxy in
            // The scoreboard is already cropped out of RoomImage. Never zoom
            // past a doorway or cover a hazard, even on the first frame.
            let aspect = CGFloat(GC.roomWide) / CGFloat(GC.tileHigh)
            let spare = proxy.size.width - proxy.size.height * aspect
            if fillScreen || spare < 176 {
                RoomImage(frames: session.frameStore, stretch: fillScreen)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(session.play.displayedRoomName)
                    .accessibilityIdentifier("game-room")
            } else {
                HStack(spacing: 0) {
                    RoomImage(frames: session.frameStore)
                        .frame(width: proxy.size.width - spare, height: proxy.size.height)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(session.play.displayedRoomName)
                        .accessibilityIdentifier("game-room")
                    TVInstruments(session: session)
                        .frame(width: spare)
                }
            }
        }
        .background(TVInk.navy)
        .ignoresSafeArea()
        .overlay { TVReceiver(session: session) }
        .onExitCommand { session.handlePauseControl() }
    }
}

private struct TVInstruments: View {
    @ObservedObject var session: GameSession

    var body: some View {
        let play = session.play
        VStack(spacing: 0) {
            Text("SCORE").tracking(3).font(TVInk.caption)
                .foregroundStyle(TVInk.gold)
            Text(String(play.displayedScore))
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.58)
                .accessibilityIdentifier("flight-score")
                .padding(.top, 6)
            Spacer()
            TVInk.light.frame(height: 2)
            Spacer()
            metric("Gliders", play.mortals, "paperplane.fill", TVInk.paper)
            Spacer()
            if play.batteryTotal < 0 {
                metric("Helium", -play.batteryTotal, "balloon.fill", TVInk.red)
            } else {
                metric("Energy", play.batteryTotal, "bolt.fill", TVInk.gold)
            }
            Spacer()
            metric("Bands", play.bandsTotal, "oval", TVInk.mint)
            if play.foilTotal > 0 {
                Spacer()
                metric("Foil", play.foilTotal, "shield.fill", TVInk.muted)
            }
            if !session.isGlider4House {
                Spacer()
                metric("Stars left", play.numStarsRemaining, "star.fill", TVInk.orange)
            }
            Spacer()
            TVInk.light.frame(height: 2)
            Spacer()
            Text(play.displayedRoomName)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.8)
        }
        .foregroundStyle(TVInk.paper)
        .padding(.horizontal, 16)
        .padding(.vertical, 78)
        .background(LinearGradient(colors: [TVInk.panel, TVInk.navy], startPoint: .top, endPoint: .bottom))
    }

    private func metric(_ name: String, _ count: Int, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 36, weight: .semibold))
                .foregroundStyle(color)
            Text(String(max(count, 0))).monospacedDigit()
                .font(.system(size: 44, weight: .bold, design: .rounded))
            Text(name).font(TVInk.caption).foregroundStyle(TVInk.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(max(count, 0))")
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
