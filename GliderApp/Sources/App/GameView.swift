import SwiftUI

/// The in-game screen: crisp integer-scaled frame plus banner and
/// game-over overlays.
struct GameView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: GameSession
    @State private var showHighScores = false
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var confirmEnd = false
    @State private var feedback = ""
    @FocusState private var editingName: Bool
    @ObservedObject private var settings = AppSettings.shared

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
                                if !session.resumeSavedGame() { feedback = "Couldn’t open the saved flight." }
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
                    if !feedback.isEmpty { Text(feedback).font(.callout) }
                }
            case .paused:
                overlayCard {
                    Text("Paused")
                        .font(.largeTitle.bold())
                    HStack {
                        Button("Resume") { session.togglePause() }
                            .keyboardShortcut(.defaultAction)
                        if !session.isEditorPreview {
                            Button("Save Game") {
                                if session.saveGame() { feedback = "Flight saved in this room." }
                                else { feedback = "Couldn’t save. Your flight is still paused. Try again." }
                            }
                        }
                        if model.editorModel != nil {
                            Button("Return to Editor") { model.finishTryOut() }
                        } else {
                            Button("End Run…") { confirmEnd = true }
                        }
                    }
                    if !feedback.isEmpty { Text(feedback).font(.callout) }
                    HStack {
                        if !session.isEditorPreview {
                            Button("High Scores") { showHighScores = true }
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
        .onReceive(session.$phase) { phase in
            if case .playing = phase { feedback = "" }
        }
        .onChange(of: secondaryPanelOpen) { _, open in
            session.hardwareControlsSuspended = open
            if open {
                session.clearAllInput()
                if case .playing = session.phase { session.togglePause() }
            }
        }
        .onDisappear { session.hardwareControlsSuspended = false }
        .confirmationDialog("End this run?", isPresented: $confirmEnd) {
            Button("End Run", role: .destructive) { session.quitGame() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Any qualifying score will be recorded.") }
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

    private var secondaryPanelOpen: Bool {
        showHighScores || explorerDocument != nil || editingName || confirmEnd || settings.showControlsSheet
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
                Text("Practice scores don’t count toward high scores.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                if case .died = outcome {
                    Button("Continue from This Room") {
                        session.continueFromCurrentRoom()
                    }
                }
                if !session.isEditorPreview {
                    Button("High Scores") { showHighScores = true }
                }
                Button("Explore House") {
                    showExplorer()
                }
                Button("Play Again") {
                    session.startNewGame()
                }
                if model.editorModel != nil {
                    Button("Return to Editor") { model.finishTryOut() }
                } else {
                    Button("Choose a House") { model.backToPicker() }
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
                    .focused($editingName)
                    .onSubmit { editingName = false }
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
        context.coordinator.update(session: session, view: nsView)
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
        private var wasPlaying = false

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
            view.onInputLost = { [weak self] in self?.clear() }
            view.onWindowActive = { [weak self] in
                if let self { GameControllerInput.shared.attach(session: self.session) }
            }
            view.onWindowInactive = { [weak self] in
                guard let self else { return }
                GameControllerInput.shared.detach(session: self.session)
                self.clear()
                if case .playing = self.session.phase { self.session.togglePause() }
            }
        }

        func update(session: GameSession, view: PixelScreenNSView) {
            if self.session !== session {
                GameControllerInput.shared.detach(session: self.session)
                clear()
                self.session = session
                if view.window?.isKeyWindow == true { GameControllerInput.shared.attach(session: session) }
                wasPlaying = false
            }
            if case .playing = session.phase {
                if !wasPlaying, let window = view.window, window.isKeyWindow, window.attachedSheet == nil {
                    window.makeFirstResponder(view)
                }
                wasPlaying = true
            } else if wasPlaying {
                clear()
                wasPlaying = false
            }
        }

        private func clear() {
            keysDown.removeAll()
            session.clearInput(.keyboard)
        }

        func handleKey(_ event: NSEvent, down: Bool) {
            guard !event.isARepeat, !session.hardwareControlsSuspended else { return }
            let keyCode = event.keyCode
            if !down {
                if keysDown.remove(keyCode) != nil { updateInput() }
                return
            }
            guard !event.modifierFlags.contains(.command) else { return }
            if keyCode == 36 || keyCode == 76 {
                session.handlePrimaryControl()
                return
            }
            if keyCode == 48 || keyCode == 53 {
                clear()
                session.togglePause()
                return
            }
            let bindings = KeyBindings.current
            guard KeyBindings.Control.allCases.contains(where: { bindings[keyPath: $0.key] == keyCode }) else { return }
            session.handleGameplayControl()
            guard case .playing = session.phase else { return }
            keysDown.insert(keyCode)
            updateInput()
        }

        private func updateInput() {
            let bindings = KeyBindings.current
            let left = keysDown.contains(bindings.left)
            let right = keysDown.contains(bindings.right)
            let battery = keysDown.contains(bindings.battery)
            let band = keysDown.contains(bindings.band)
            session.setInput(left: left, right: right, battery: battery, band: band)
        }
    }
}
