import AppKit
import Combine
import SwiftUI

/// The in-game screen: crisp integer-scaled frame plus banner, pause, and
/// game-over overlays.
struct GameView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: GameSession
    @Environment(\.displayScale) private var displayScale

    @State private var showHighScores = false
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var confirmEnd = false
    @State private var confirmLoadSaved = false
    @State private var feedback = ""
    @State private var feedbackIsError = false
    @FocusState private var editingName: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geo in
                let size = scaledFrameSize(in: geo.size)
                GameScreenRepresentable(
                    session: session,
                    secondaryPanelOpen: secondaryPanelOpen
                )
                .frame(width: size.width, height: size.height)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }

            switch session.phase {
            case .banner:
                bannerOverlay
            case .paused:
                pausedOverlay
            case let .gameOver(outcome, score):
                if session.isGlider4House, case .died = outcome {
                    glider4GameOver(score: score)
                } else if session.isGlider4House, case .wonHouse = outcome {
                    glider4Win(score: score)
                } else {
                    standardGameOver(outcome: outcome, score: score)
                }
            default:
                EmptyView()
            }
        }
        .navigationTitle(session.bundle.name)
        .onReceive(session.$phase) { phase in
            switch phase {
            case .playing:
                feedback = ""
                feedbackIsError = false
            case .paused:
                AccessibilityNotification.Announcement("Flight paused.").post()
            case let .gameOver(outcome, score):
                let summary: String
                switch outcome {
                case .wonHouse:
                    summary = "Congratulations! Completed house with score \(score)."
                case .died:
                    summary = "Game over. Score \(score)."
                case .quit:
                    summary = "Game ended. Score \(score)."
                }
                AccessibilityNotification.Announcement(summary).post()
            case .banner:
                break
            }
        }
        .onChange(of: secondaryPanelOpen) { _, open in
            session.hardwareControlsSuspended = open
            if open {
                session.clearAllInput()
                if case .playing = session.phase { session.togglePause() }
            }
        }
        .onDisappear {
            session.hardwareControlsSuspended = false
        }
        .confirmationDialog("Restart this house?", isPresented: $model.confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive) { session.startNewGame() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You’ll lose any progress since your last save.")
        }
        .confirmationDialog("End this run?", isPresented: $confirmEnd) {
            Button("End Run", role: .destructive) { session.quitGame() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Any qualifying score will be recorded.")
        }
        .confirmationDialog("Resume saved flight?", isPresented: $confirmLoadSaved) {
            Button("Load Saved Game", role: .destructive) {
                if !session.resumeSavedGame() {
                    feedback = "Couldn’t open the saved flight."
                    feedbackIsError = true
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your current paused flight will be replaced by the saved checkpoint.")
        }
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
            .preferredColorScheme(.dark)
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
        showHighScores
            || explorerDocument != nil
            || editingName
            || confirmEnd
            || confirmLoadSaved
            || model.confirmRestart
            || model.showControlsSheet
            || model.showLicensesSheet
    }

    private func scaledFrameSize(in available: CGSize) -> CGSize {
        let sourceW = CGFloat(GC.roomWide)
        let sourceH = CGFloat(GC.tileHigh + GC.scoreboardTall)
        guard available.width > 0, available.height > 0 else {
            return CGSize(width: sourceW, height: sourceH)
        }
        let scale = max(1.0, displayScale)
        let availPxW = available.width * scale
        let availPxH = available.height * scale
        let fitPx = min(availPxW / sourceW, availPxH / sourceH)
        if model.integerScalingEnabled && fitPx >= 1.0 {
            let integerScalePx = floor(fitPx)
            return CGSize(
                width: (sourceW * integerScalePx) / scale,
                height: (sourceH * integerScalePx) / scale
            )
        }
        let fitPt = min(available.width / sourceW, available.height / sourceH)
        return CGSize(width: sourceW * fitPt, height: sourceH * fitPt)
    }

    // MARK: - Overlays

    private var bannerOverlay: some View {
        overlayCard {
            Text(session.bundle.name)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            if !session.bannerText.isEmpty {
                Text(session.bannerText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            if session.hasSavedGame && !session.isEditorPreview {
                Label("A saved flight is available for this house.", systemImage: "bookmark.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    if session.hasSavedGame && !session.isEditorPreview {
                        Button("Resume Saved Game") {
                            if !session.resumeSavedGame() {
                                feedback = "Couldn’t open the saved flight."
                                feedbackIsError = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Button(bannerBeginLabel) {
                        session.beginPlay()
                    }
                    .keyboardShortcut(.defaultAction)
                }
                HStack(spacing: 10) {
                    if !session.isEditorPreview {
                        Button("High Scores") {
                            showHighScores = true
                        }
                    }
                    Button("Explore House") {
                        showExplorer()
                    }
                    if model.editorModel != nil {
                        Button("Return to Editor") {
                            model.finishTryOut()
                        }
                    } else {
                        Button("Choose a House") {
                            model.backToPicker()
                        }
                    }
                }
            }
            .padding(.top, 6)
            feedbackLabel
        }
    }

    private var bannerBeginLabel: String {
        if session.hasSavedGame && !session.isEditorPreview {
            return "New Game"
        }
        return "Begin"
    }

    private var pausedOverlay: some View {
        overlayCard {
            Text("Paused")
                .font(.largeTitle.bold())
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Button("Resume") { session.togglePause() }
                        .keyboardShortcut(.defaultAction)
                    if !session.isEditorPreview {
                        Button("Save Game") {
                            if session.saveGame() {
                                feedback = "Flight saved in this room."
                                feedbackIsError = false
                            } else {
                                feedback = "Couldn’t save right now. Your flight is still paused."
                                feedbackIsError = true
                            }
                        }
                    }
                    if model.editorModel != nil {
                        Button("Return to Editor") { model.finishTryOut() }
                    } else {
                        Button("End Run…") { confirmEnd = true }
                    }
                }
                HStack(spacing: 10) {
                    if !session.isEditorPreview && session.hasSavedGame {
                        Button("Resume Saved Game…") {
                            confirmLoadSaved = true
                        }
                    }
                    if !session.isEditorPreview {
                        Button("High Scores") { showHighScores = true }
                    }
                    Button("Explore House") {
                        showExplorer()
                    }
                }
            }
            .padding(.top, 4)
            feedbackLabel
        }
    }

    @ViewBuilder
    private var feedbackLabel: some View {
        if !feedback.isEmpty {
            HStack(spacing: 6) {
                if feedbackIsError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Text(feedback)
                    .font(.callout)
            }
            .padding(.top, 2)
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

    private func glider4Win(score: Int) -> some View {
        ZStack(alignment: .bottom) {
            Glider4WinScreen(score: score, houseName: session.bundle.name)
            resultsControls(outcome: .wonHouse)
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
                        .frame(maxWidth: 380)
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
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    if case .died = outcome {
                        Button("Continue from This Room") {
                            session.continueFromCurrentRoom()
                        }
                    }
                    Button("Play Again") {
                        session.startNewGame()
                    }
                }
                HStack(spacing: 10) {
                    if !session.isEditorPreview {
                        Button("High Scores") { showHighScores = true }
                    }
                    Button("Explore House") {
                        showExplorer()
                    }
                    if model.editorModel != nil {
                        Button("Return to Editor") { model.finishTryOut() }
                    } else {
                        Button("Choose a House") { model.backToPicker() }
                    }
                }
            }
        }
        .padding(14)
        .background(Color.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 12))
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var highScoreNameEditor: some View {
        if let rank = session.pendingHighScoreRank {
            HStack(spacing: 8) {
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
        .padding(24)
        .frame(maxWidth: 460)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 20)
        .padding(16)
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

/// Bridges the frame buffer + keyboard handling into SwiftUI without forcing
/// 30 Hz SwiftUI diffs across the parent view tree.
struct GameScreenRepresentable: NSViewRepresentable {
    let session: GameSession
    let secondaryPanelOpen: Bool

    func makeNSView(context: Context) -> PixelScreenNSView {
        let view = PixelScreenNSView(frame: .zero)
        context.coordinator.attach(view: view)
        return view
    }

    func updateNSView(_ nsView: PixelScreenNSView, context: Context) {
        context.coordinator.update(session: session, view: nsView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    final class Coordinator {
        var session: GameSession
        private var keysDown = Set<UInt16>()
        private var hasClaimedFocusForPlay = false
        private var frameCancellable: AnyCancellable?
        private weak var attachedView: PixelScreenNSView?

        init(session: GameSession) {
            self.session = session
        }

        func attach(view: PixelScreenNSView) {
            attachedView = view
            view.accessibleDescription = "Glider game screen: \(session.bundle.name)"
            view.onKeyDown = { [weak self] event in
                guard let self else { return false }
                return self.handleKey(event, down: true)
            }
            view.onKeyUp = { [weak self] event in
                guard let self else { return false }
                return self.handleKey(event, down: false)
            }
            view.onFlagsChanged = { [weak self] event in
                if event.modifierFlags.contains(.command) {
                    self?.clear()
                }
            }
            view.onInputLost = { [weak self] in
                self?.clear()
                self?.hasClaimedFocusForPlay = false
            }
            view.onWindowActive = { [weak self, weak view] in
                guard let self else { return }
                GameControllerInput.shared.attach(session: self.session)
                if let view {
                    self.claimFocusIfPlaying(view: view)
                }
            }
            view.onWindowInactive = { [weak self] in
                guard let self else { return }
                GameControllerInput.shared.detach(session: self.session)
                self.clear()
                self.hasClaimedFocusForPlay = false
                if case .playing = self.session.phase {
                    self.session.togglePause()
                }
            }
            view.onSheetDidEnd = { [weak self, weak view] in
                guard let self, let view else { return }
                self.claimFocusIfPlaying(view: view)
            }
            subscribeToFrames(session: session, view: view)
        }

        private func subscribeToFrames(session: GameSession, view: PixelScreenNSView) {
            frameCancellable = session.frameStore.$image.sink { [weak view] image in
                if let image {
                    view?.present(image)
                }
            }
        }

        func update(session: GameSession, view: PixelScreenNSView) {
            attachedView = view
            if self.session !== session {
                GameControllerInput.shared.detach(session: self.session)
                clear()
                self.session = session
                subscribeToFrames(session: session, view: view)
                if view.window?.isKeyWindow == true {
                    GameControllerInput.shared.attach(session: session)
                }
                hasClaimedFocusForPlay = false
            }
            view.accessibleDescription = "Glider game screen: \(session.bundle.name)"
            if case .playing = session.phase {
                claimFocusIfPlaying(view: view)
            } else {
                if hasClaimedFocusForPlay || !keysDown.isEmpty {
                    clear()
                }
                hasClaimedFocusForPlay = false
            }
        }

        func claimFocusIfPlaying(view: PixelScreenNSView) {
            guard case .playing = session.phase, !session.hardwareControlsSuspended else { return }
            guard !hasClaimedFocusForPlay else { return }
            guard let window = view.window, window.isKeyWindow, window.attachedSheet == nil else {
                return
            }
            if window.makeFirstResponder(view), window.firstResponder === view {
                hasClaimedFocusForPlay = true
            }
        }

        private func clear() {
            keysDown.removeAll()
            session.clearInput(.keyboard)
        }

        @discardableResult
        func handleKey(_ event: NSEvent, down: Bool) -> Bool {
            guard !session.hardwareControlsSuspended else { return false }
            let keyCode = event.keyCode
            if event.isARepeat {
                if !down { return false }
                if case .playing = session.phase {
                    let bindings = KeyBindings.current
                    if KeyBindings.Control.allCases.contains(where: { bindings[keyPath: $0.key] == keyCode })
                        || keyCode == 48 || keyCode == 53 {
                        return true
                    }
                }
                return false
            }
            if !down {
                if keysDown.remove(keyCode) != nil {
                    updateInput()
                    return true
                }
                return false
            }
            if event.modifierFlags.contains(.command) {
                clear()
                return false
            }
            if keyCode == 36 || keyCode == 76 {
                if case .gameOver = session.phase, session.pendingHighScoreRank != nil {
                    return false
                }
                if case .playing = session.phase {
                    return false
                }
                session.handlePrimaryControl()
                return true
            }
            if keyCode == 53 {
                switch session.phase {
                case .playing, .paused:
                    clear()
                    session.togglePause()
                    return true
                default:
                    return false
                }
            }
            if keyCode == 48 {
                if case .playing = session.phase {
                    clear()
                    session.togglePause()
                    return true
                }
                return false
            }
            let bindings = KeyBindings.current
            guard KeyBindings.Control.allCases.contains(where: { bindings[keyPath: $0.key] == keyCode }) else {
                return false
            }
            if case .banner = session.phase {
                session.handleGameplayControl()
                return true
            }
            guard case .playing = session.phase else {
                return false
            }
            keysDown.insert(keyCode)
            updateInput()
            return true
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
