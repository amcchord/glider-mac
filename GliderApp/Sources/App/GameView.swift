import SwiftUI

/// The in-game screen: crisp integer-scaled frame plus banner and
/// game-over overlays.
struct GameView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: GameSession
    @State private var showHighScores = false
    @State private var explorerDocument: HouseExplorerDocument?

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
                        Button("High Scores") {
                            showHighScores = true
                        }
                        Button("Explore House") {
                            showExplorer()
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
                        Button("High Scores") {
                            showHighScores = true
                        }
                        Button("Explore House") {
                            showExplorer()
                        }
                    }
                    .padding(.top, 8)
                }
            case let .gameOver(outcome, score):
                if session.isGlider4House, case .died = outcome {
                    glider4GameOver(score: score)
                } else {
                    standardGameOver(outcome: outcome, score: score)
                }
            default:
                EmptyView()
            }
        }
        .navigationTitle(session.bundle.name)
        .sheet(isPresented: $showHighScores) {
            VStack(spacing: 12) {
                HighScoresBoardView(
                    houseName: session.bundle.name,
                    entries: session.highScores,
                    highlightedID: session.pendingHighScoreID)
                Button("Done") {
                    showHighScores = false
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(16)
            .frame(width: 760, height: 540)
            .background(Color.black)
        }
        .sheet(item: $explorerDocument) { document in
            HouseExplorerSheet(
                document: document,
                onDismiss: { explorerDocument = nil })
                .frame(
                    idealWidth: 1040,
                    maxWidth: .infinity,
                    idealHeight: 720,
                    maxHeight: .infinity)
        }
    }

    private func glider4GameOver(score: Int) -> some View {
        ZStack(alignment: .bottom) {
            Glider4GameOverScreen(score: score) {
                session.sounds.play(Snd.scoreTik, priority: 101)
            }
            resultsControls(outcome: .died)
                .padding(16)
        }
        .background(Color.black)
    }

    private func standardGameOver(outcome: GameOutcome, score: Int) -> some View {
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
            resultsControls(outcome: outcome)
        }
    }

    private func resultsControls(outcome: GameOutcome) -> some View {
        VStack(spacing: 10) {
            highScoreNameEditor
            if !session.isHighScoreEligible {
                Text("Practice run — further scores are not eligible for the board.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                if case .died = outcome {
                    Button("Continue from This Room") {
                        session.continueFromCurrentRoom()
                    }
                }
                Button("High Scores") {
                    showHighScores = true
                }
                Button("Explore House") {
                    showExplorer()
                }
                Button("Play Again") {
                    session.startNewGame()
                }
                .keyboardShortcut(.defaultAction)
                Button("House Select") {
                    model.backToPicker()
                }
            }
        }
        .padding(12)
        .foregroundStyle(Color.white)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var highScoreNameEditor: some View {
        if let rank = session.pendingHighScoreRank {
            HStack {
                Text("New high score #\(rank + 1)")
                    .fontWeight(.semibold)
                TextField(
                    "Name",
                    text: Binding(
                        get: { session.pendingHighScoreName },
                        set: { session.renamePendingHighScore($0) }))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
            }
        }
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

    private func showExplorer() {
        explorerDocument = HouseExplorerDocument(
            bundle: session.bundle,
            runtime: session.rt,
            sprites: session.sprites,
            isGlider4: session.isGlider4House,
            currentRoom: session.play.thisRoomNumber)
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
            let bindings = KeyBindings.current
            let left = keysDown.contains(bindings.left)
            let right = keysDown.contains(bindings.right)
            let battery = keysDown.contains(bindings.battery)
            let band = keysDown.contains(bindings.band)
            session.setInput(left: left, right: right, battery: battery, band: band)
        }
    }
}
