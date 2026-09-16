import SwiftUI

/// The in-game screen for iPhone and iPad: the classic frame surrounded by
/// adaptive control panels, with a full-screen touch layer on top and
/// SwiftUI overlays for banner / pause / game over.
struct MobileGameView: View {
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var touch = TouchControlsModel()
    @StateObject private var gameController = GameControllerInput()
    @State private var showHighScores = UserDefaults.standard.bool(forKey: "autohighscores")
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var saveMessage = ""

    var body: some View {
        GeometryReader { geo in
            // One layout drives the pad legend and the hit testing, so the
            // labels always sit on the regions that trigger them.
            let layout = TouchLayout.standard(
                for: geo.size, tablet: UIDevice.current.userInterfaceIdiom == .pad,
                leadingInset: geo.safeAreaInsets.leading, trailingInset: geo.safeAreaInsets.trailing)
            ZStack {
                PanelTheme.base
                ControlPanelView()
                GameScreenView(session: session)
                    .frame(width: layout.gameSize.width, height: layout.gameSize.height)
                    .overlay(ScreenBevel())
                    .position(x: layout.gameRect.midX, y: layout.gameRect.midY)

                ControlPadsView(layout: layout, activeZones: touch.activeZones)

                TouchControlsView(session: session, model: touch, layout: layout)

                MobileScoreboardView(session: session)
                    .frame(width: layout.gameSize.width, height: layout.gameSize.height
                        * CGFloat(GC.scoreboardTall) / CGFloat(GC.tileHigh + GC.scoreboardTall))
                    .position(x: geo.size.width / 2, y: layout.gameRect.minY
                        + layout.gameSize.height * CGFloat(GC.scoreboardTall)
                        / CGFloat(GC.tileHigh + GC.scoreboardTall) / 2)

                if layout.isTablet {
                    Text("GLIDER")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .tracking(6)
                        .foregroundStyle(PanelTheme.idleGlyph)
                        .position(x: geo.size.width / 2, y: max(20, layout.gameRect.minY / 2))
                        .allowsHitTesting(false)
                }
                overlay
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .background(PanelTheme.base.ignoresSafeArea())
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gameController.attach(session: session, controlsModel: touch)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            gameController.detach()
        }
        .fullScreenCover(item: $explorerDocument) { document in
            HouseExplorerSheet(
                document: document,
                onDismiss: { explorerDocument = nil })
        }
    }

    @ViewBuilder
    private var overlay: some View {
        if showHighScores {
            highScoresOverlay
        } else {
            phaseOverlay
        }
    }

    @ViewBuilder
    private var phaseOverlay: some View {
        switch session.phase {
        case .banner:
            overlayCard {
                Text(session.bundle.name)
                    .font(.title.bold())
                if !session.bannerText.isEmpty {
                    Text(session.bannerText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
                Text("Fire above, move in the middle, energize below. "
                     + "A held move sets the direction for either energize button.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.75))
                Text("Keyboard: arrows or A/D move, Q/E energize, Space fires. "
                     + "Controller: stick or D-pad moves, X/A energize, shoulders fire.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.75))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: 8) {
                    Button("Begin") {
                        session.beginPlay()
                    }
                    .buttonStyle(.borderedProminent)
                    if session.hasSavedGame {
                        Button("Resume Saved Game") {
                            session.resumeSavedGame()
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("High Scores") {
                        showHighScores = true
                    }
                    .buttonStyle(.bordered)
                    Button("Explore") {
                        showExplorer()
                    }
                    .buttonStyle(.bordered)
                    Button("Houses") { model.backToPicker() }
                        .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
        case .paused:
            overlayCard {
                Text("Paused")
                    .font(.title.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: 8) {
                    Button("Resume") {
                        session.togglePause()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Save Game") {
                        if session.saveGame() {
                            saveMessage = "Progress saved"
                        } else {
                            saveMessage = "Could not save progress. Please try again."
                        }
                    }
                    .buttonStyle(.bordered)
                    Button("End Game") {
                        session.quitGame()
                    }
                    .buttonStyle(.bordered)
                    Button("High Scores") {
                        showHighScores = true
                    }
                    .buttonStyle(.bordered)
                    Button("Explore") {
                        showExplorer()
                    }
                    .buttonStyle(.bordered)
                    Button("Save & Houses") {
                        if session.saveGame() {
                            model.backToPicker()
                        } else {
                            saveMessage = "Could not save progress. Please try again."
                        }
                    }
                    .buttonStyle(.bordered)
                }
                if !saveMessage.isEmpty {
                    Text(saveMessage).font(.caption).foregroundStyle(.secondary)
                }
                Text("Tap the room or use the pause button to pause. Escape or controller Menu also works.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 24) {
                    Toggle("Music", isOn: $settings.musicEnabled)
                    Toggle("Show Airflow", isOn: $settings.showAirflow)
                }
                .fixedSize()
                .padding(.top, 4)
            }
        case let .gameOver(outcome, score):
            if session.isGlider4House, case .died = outcome {
                glider4GameOver(score: score)
            } else {
                standardGameOver(outcome: outcome, score: score)
            }
        case .playing:
            EmptyView()
        }
    }

    private func glider4GameOver(score: Int) -> some View {
        ZStack(alignment: .bottom) {
            Glider4GameOverScreen(score: score) {
                session.sounds.play(Snd.scoreTik, priority: 101)
            }
            resultsControls(outcome: .died)
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    private func standardGameOver(outcome: GameOutcome, score: Int) -> some View {
        overlayCard {
            switch outcome {
            case .wonHouse:
                Text("Congratulations!")
                    .font(.title.bold())
                if !session.trailerText.isEmpty {
                    Text(session.trailerText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
            case .died:
                Text("Game Over")
                    .font(.title.bold())
            case .quit:
                Text("Game Ended")
                    .font(.title.bold())
            }
            Text("Score: \(score)")
                .font(.title3)
            resultsControls(outcome: outcome)
        }
    }

    private func resultsControls(outcome: GameOutcome) -> some View {
        VStack(spacing: 8) {
            highScoreNameEditor
            if !session.isHighScoreEligible {
                Text("Practice run — further scores are not eligible for the board.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if case .died = outcome {
                Button("Continue from This Room") {
                    session.continueFromCurrentRoom()
                }
                .buttonStyle(.borderedProminent)
            }
            HStack(spacing: 8) {
                Button("High Scores") {
                    showHighScores = true
                }
                .buttonStyle(.bordered)
                Button("Explore") {
                    showExplorer()
                }
                .buttonStyle(.bordered)
                Button("Play Again") {
                    session.startNewGame()
                }
                .buttonStyle(.bordered)
                Button("Houses") {
                    model.backToPicker()
                }
                .buttonStyle(.bordered)
            }
            .font(.caption)
        }
        .padding(10)
        .foregroundStyle(Color.white)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var highScoreNameEditor: some View {
        if let rank = session.pendingHighScoreRank {
            HStack(spacing: 8) {
                Text("New high score #\(rank + 1)")
                    .font(.caption.bold())
                TextField(
                    "Name",
                    text: Binding(
                        get: { session.pendingHighScoreName },
                        set: { session.renamePendingHighScore($0) }))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                    .submitLabel(.done)
            }
        }
    }

    private var highScoresOverlay: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 8) {
                HighScoresBoardView(
                    houseName: session.bundle.name,
                    entries: session.highScores,
                    highlightedID: session.pendingHighScoreID)
                Button("Done") {
                    showHighScores = false
                }
                .buttonStyle(.borderedProminent)
                .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func overlayCard<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        GeometryReader { geo in
            let card = VStack(spacing: 12) { content() }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .shadow(radius: 20)
            ZStack {
                Color.black.opacity(0.45)
                ViewThatFits(in: .vertical) {
                    card
                    ScrollView { card }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .frame(width: min(620, geo.size.width - 48))
                .padding(.vertical, 16)
            }
        }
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
