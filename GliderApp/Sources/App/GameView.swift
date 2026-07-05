import SwiftUI

/// The in-game screen: crisp integer-scaled frame plus banner and
/// game-over overlays.
struct GameView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: GameSession

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GameScreenRepresentable(session: session)
                .aspectRatio(CGSize(width: GC.roomWide, height: GC.tileHigh + GC.scoreboardTall), contentMode: .fit)

            switch session.phase {
            case .banner:
                overlayCard {
                    Text(session.bundle.name)
                        .font(.largeTitle.bold())
                    if !session.bannerText.isEmpty {
                        Text(session.bannerText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                    HStack {
                        Button("Begin") {
                            session.beginPlay()
                        }
                        .keyboardShortcut(.defaultAction)
                        if session.hasSavedGame {
                            Button("Resume Saved Game") {
                                session.resumeSavedGame()
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            case .paused:
                overlayCard {
                    Text("Paused")
                        .font(.largeTitle.bold())
                    Text("Press Tab to resume")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Save Game") {
                            session.saveGame()
                        }
                        Button("End Game") {
                            session.quitGame()
                        }
                    }
                    .padding(.top, 8)
                }
            case let .gameOver(outcome, score):
                overlayCard {
                    switch outcome {
                    case .wonHouse:
                        Text("Congratulations!")
                            .font(.largeTitle.bold())
                        if !session.trailerText.isEmpty {
                            Text(session.trailerText)
                                .multilineTextAlignment(.center)
                        }
                    case .died:
                        Text("Game Over")
                            .font(.largeTitle.bold())
                    case .quit:
                        Text("Game Ended")
                            .font(.largeTitle.bold())
                    }
                    Text("Score: \(score)")
                        .font(.title2)
                    if session.highScore > 0 {
                        Text("Best: \(session.highScore)")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Play Again") {
                            session.startNewGame()
                        }
                        .keyboardShortcut(.defaultAction)
                        Button("House Select") {
                            model.backToPicker()
                        }
                    }
                    .padding(.top, 8)
                }
            default:
                EmptyView()
            }
        }
        .navigationTitle(session.bundle.name)
    }

    @ViewBuilder
    private func overlayCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 12) {
            content()
        }
        .padding(32)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 20)
    }
}

/// Bridges the frame buffer + keyboard handling into SwiftUI.
struct GameScreenRepresentable: NSViewRepresentable {
    @ObservedObject var session: GameSession

    func makeNSView(context: Context) -> PixelScreenNSView {
        let view = PixelScreenNSView(frame: .zero)
        context.coordinator.attach(view: view)
        return view
    }

    func updateNSView(_ nsView: PixelScreenNSView, context: Context) {
        context.coordinator.session = session
        if let frame = session.frame {
            nsView.present(frame)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    final class Coordinator {
        var session: GameSession
        private var keysDown = Set<UInt16>()

        init(session: GameSession) {
            self.session = session
        }

        func attach(view: PixelScreenNSView) {
            view.onKeyDown = { [weak self] event in
                self?.handleKey(event, down: true)
            }
            view.onKeyUp = { [weak self] event in
                self?.handleKey(event, down: false)
            }
            view.onFlagsChanged = { [weak self] event in
                self?.updateInput(flags: event.modifierFlags)
            }
        }

        private func handleKey(_ event: NSEvent, down: Bool) {
            guard !event.isARepeat else { return }
            let keyCode = event.keyCode
            if down {
                keysDown.insert(keyCode)
            } else {
                keysDown.remove(keyCode)
            }

            // Any key starts play from the banner; Return restarts after a
            // game ends (the game view is first responder, so SwiftUI
            // keyboard shortcuts never see these events).
            if down {
                switch session.phase {
                case .banner:
                    session.beginPlay()
                    return
                case .gameOver:
                    if keyCode == 36 || keyCode == 49 {
                        session.startNewGame()
                        if case .banner = session.phase {
                            session.beginPlay()
                        }
                    }
                    return
                default:
                    break
                }
            }

            // Tab or Escape pauses (kEscPauseKey behavior).
            if down, keyCode == 48 || keyCode == 53 {
                session.togglePause()
                return
            }
            updateInput(flags: NSEvent.modifierFlags)
        }

        private func updateInput(flags: NSEvent.ModifierFlags) {
            // Classic controls: left/right arrows steer, down arrow is the
            // battery, space (or up arrow) fires rubber bands.
            let left = keysDown.contains(123)
            let right = keysDown.contains(124)
            let battery = keysDown.contains(125)
            let band = keysDown.contains(49) || keysDown.contains(126)
            session.setInput(left: left, right: right, battery: battery, band: band)
        }
    }
}
