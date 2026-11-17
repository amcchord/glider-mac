import SwiftUI

private enum FlightMenu: String {
    case help, keyboard, keyboardFromHelp, scores, endRun, practice, results
    static var launchSelection: FlightMenu? {
        #if DEBUG
        if let value = UserDefaults.standard.string(forKey: "automodal") { return FlightMenu(rawValue: value) }
        #endif
        if UserDefaults.standard.bool(forKey: "autohighscores") { return .scores }
        return nil
    }
}

struct MobileFlightMenus: View {
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    @ObservedObject private var keyboard = MobileKeyboardSettings.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var menu = FlightMenu.launchSelection
    @State private var explorer: HouseExplorerDocument?
    @State private var saveMessage = ""
    @State private var saveFailed = false
    @FocusState private var editingName: Bool

    var body: some View {
        Group {
            switch menu {
            case .help: helpPanel
            case .keyboard: MobileKeyboardControls { menu = nil }
            case .keyboardFromHelp: MobileKeyboardControls { menu = .help }
            case .scores: scoresPanel
            case .endRun: endRunPanel
            case .practice: practicePanel
            case .results: resultsPanel
            case nil: phasePanel
            }
        }
        .onAppear { updateHardwareGate() }
        .onChange(of: menu) { _, _ in updateHardwareGate() }
        .onChange(of: explorer != nil) { _, _ in updateHardwareGate() }
        .onChange(of: editingName) { _, _ in updateHardwareGate() }
        .onReceive(session.$phase) { phase in
            if case .playing = phase { saveMessage = ""; saveFailed = false }
        }
        .onDisappear { session.hardwareControlsSuspended = false }
        .fullScreenCover(item: $explorer) { document in
            HouseExplorerSheet(document: document, onDismiss: { explorer = nil })
        }
    }

    @ViewBuilder private var phasePanel: some View {
        switch session.phase {
        case .banner: welcomePanel
        case .paused: pausePanel
        case let .gameOver(outcome, score):
            if session.isGlider4House, case .died = outcome { classicResults(score: score) }
            else { resultsPanel }
        case .playing: EmptyView()
        }
    }

    private var welcomePanel: some View {
        FlightDialog(title: session.bundle.name) { wide in
            FlightColumns(wide: wide) {
                VStack(alignment: .leading, spacing: 14) {
                    if !session.bannerText.isEmpty {
                        Text(session.bannerText).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                    if !saveMessage.isEmpty {
                        Text(saveMessage).font(.subheadline).foregroundStyle(FlightTheme.warning)
                    }
                    FlightAction(title: "How to fly", symbol: "questionmark.circle", kind: .quiet,
                                 id: "menu.help") { menu = .help }
                }
            } trailing: {
                VStack(spacing: 8) {
                    if session.hasSavedGame {
                        FlightAction(title: "Resume saved flight", symbol: "play.fill", kind: .primary,
                                     id: "flight.restore") {
                            if !session.resumeSavedGame() { saveMessage = "Couldn’t open the saved flight." }
                        }
                        FlightAction(title: "Start a new flight", id: "flight.start") { session.beginPlay() }
                    } else {
                        FlightAction(title: "Start flying", symbol: "paperplane.fill", kind: .primary,
                                     id: "flight.start") { session.beginPlay() }
                    }
                    HStack(spacing: 8) {
                        FlightAction(title: "House map", id: "menu.map", action: showExplorer)
                        FlightAction(title: "High scores", id: "menu.scores") { menu = .scores }
                    }
                    FlightAction(title: "Choose a house", kind: .quiet, id: "flight.houses") { model.backToPicker() }
                }
            }
        }
    }

    private var pausePanel: some View {
        FlightDialog(title: "Flight paused",
                     subtitle: session.bundle.name + " · " + session.play.thisRoom.name.string) { wide in
            VStack(spacing: 12) {
                FlightColumns(wide: wide) {
                    VStack(spacing: 8) {
                        FlightAction(title: "Resume flight", symbol: "play.fill", kind: .primary,
                                     id: "flight.resume") { saveMessage = ""; session.togglePause() }
                        FlightAction(title: "Save & leave", symbol: "tray.and.arrow.down",
                                     id: "flight.saveLeave") { save(leave: true) }
                        FlightAction(title: "Save progress", kind: .quiet, id: "flight.save") { save(leave: false) }
                    }
                } trailing: {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            FlightAction(title: "House map", id: "menu.map", action: showExplorer)
                            FlightAction(title: "High scores", id: "menu.scores") { menu = .scores }
                        }
                        FlightAction(title: "How to fly", symbol: "questionmark.circle", id: "menu.help") { menu = .help }
                        FlightAction(title: "Keyboard controls", symbol: "keyboard", id: "menu.keyboard") { menu = .keyboard }
                        FlightAction(title: "End this run…", kind: .destructive, id: "flight.end") { menu = .endRun }
                    }
                }
                if !saveMessage.isEmpty {
                    Label(saveMessage, systemImage: saveFeedbackSymbol).font(.subheadline)
                        .foregroundStyle(saveFeedbackColor).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("save.feedback")
                }
                FlightRule()
                let settingsLayout = helpLayout(wide: wide)
                settingsLayout {
                    FlightSetting(title: "Music", symbol: "music.note", isOn: $settings.musicEnabled)
                    FlightSetting(title: "Airflow guide", symbol: "wind", isOn: $settings.showAirflow)
                }
            }
        }
    }

    private var endRunPanel: some View {
        FlightDialog(title: "End this run?", maxWidth: 520,
                     onClose: { menu = nil }) { _ in
            VStack(alignment: .leading, spacing: 18) {
                Text("This finishes your flight and records any qualifying score. To come back later, choose Save & leave from the pause menu.")
                    .fixedSize(horizontal: false, vertical: true)
                FlightAction(title: "Back to pause", kind: .primary, id: "end.cancel") { menu = nil }
                FlightAction(title: "End run", kind: .destructive, id: "end.confirm") {
                    menu = nil
                    session.quitGame()
                }
            }
        }
    }

    private var practicePanel: some View {
        FlightDialog(title: "Continue from this room?", maxWidth: 540,
                     onClose: { menu = .results }) { _ in
            VStack(alignment: .leading, spacing: 16) {
                Text("Start this room with fresh gliders. Practice scores don’t count toward high scores.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("Any qualifying score from your finished run is already saved.")
                    .font(.subheadline).foregroundStyle(FlightTheme.muted)
                FlightAction(title: "Continue in practice mode", symbol: "paperplane.fill", kind: .primary,
                             id: "practice.confirm") {
                    menu = nil
                    session.continueFromCurrentRoom()
                }
                FlightAction(title: "Back to results", kind: .quiet, id: "practice.cancel") { menu = .results }
            }
        }
    }

    private var helpPanel: some View {
        FlightDialog(title: "How to fly", onClose: { menu = nil }) { wide in
            VStack(alignment: .leading, spacing: 16) {
                let layout = helpLayout(wide: wide)
                layout {
                    helpSection("Touch", symbol: "hand.draw", text:
                        "Move with the middle buttons. Fire rubber bands above; energize below.\n\nHold a direction, then press either energize button with your other thumb to boost that way.")
                    helpSection("Keyboard", symbol: "keyboard", text:
                        keyboardHelp)
                    helpSection("Gamepad", symbol: "gamecontroller", text:
                        "Stick or D-pad   Move\nX / A or triggers   Energize\nShoulder buttons   Fire\nMenu   Pause")
                }
                FlightRule()
                FlightAction(title: "Customize keyboard controls", symbol: "keyboard", id: "menu.keyboard") { menu = .keyboardFromHelp }
                Text("Tap the room or the pause button to pause. Save your flight to return to this room later.")
                    .font(.subheadline).foregroundStyle(FlightTheme.muted)
            }
        }
    }

    private var keyboardHelp: String {
        MobileKeyboardAction.allCases.map { action in
            keyboard.bindings.keys(for: action).map(\.label).joined(separator: " / ") + "   " + action.title
        }.joined(separator: "\n") + "\nEsc / Tab   Pause\nReturn   Start or resume"
    }

    private func helpSection(_ title: String, symbol: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.headline)
            Text(text).font(.subheadline).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private func helpLayout(wide: Bool) -> AnyLayout {
        if wide { return AnyLayout(HStackLayout(alignment: .top, spacing: 24)) }
        return AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
    }

    private func classicResults(score: Int) -> some View {
        VStack(spacing: 0) {
            Glider4GameOverScreen(score: score) { session.sounds.play(Snd.scoreTik, priority: 101) }
            FlightPaper {
                HStack(spacing: 12) {
                    FlightAction(title: "Flight results", symbol: "list.number", kind: .primary,
                                 id: "menu.results") { menu = .results }
                    FlightAction(title: "Continue here…", id: "flight.practice") { menu = .practice }
                }.padding(12)
            }
            .frame(maxWidth: 620).padding(.horizontal, 16).padding(.bottom, 8)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var resultsPanel: some View {
        FlightDialog(title: resultTitle,
                     subtitle: resultsSubtitle) { wide in
            FlightColumns(wide: wide) {
                VStack(alignment: .leading, spacing: 12) {
                    if !editingName {
                        Text(session.play.theScore.formatted()).font(.system(.largeTitle, design: .rounded).bold())
                            .monospacedDigit().accessibilityLabel("Score \(session.play.theScore)")
                        if !session.isHighScoreEligible {
                            Text("Practice flight · not eligible for high scores")
                                .font(.subheadline).foregroundStyle(FlightTheme.muted)
                        }
                        if case .gameOver(.wonHouse, _) = session.phase, !session.trailerText.isEmpty {
                            Text(session.trailerText).font(.subheadline)
                        }
                    }
                    highScoreNameEditor
                }
            } trailing: {
                if editingName {
                    FlightAction(title: "Done", symbol: "checkmark", kind: .primary,
                                 id: "score.done") { editingName = false }
                } else {
                    resultActions
                }
            }
        }
    }

    private var resultActions: some View {
        VStack(spacing: 8) {
            if case .gameOver(.died, _) = session.phase {
                FlightAction(title: "Continue from this room…", symbol: "paperplane.fill", kind: .primary,
                             id: "flight.practice") { editingName = false; menu = .practice }
                Text("Practice scores don’t count.").font(.caption).foregroundStyle(FlightTheme.muted)
            }
            FlightAction(title: "Start a new flight", id: "flight.restart") {
                editingName = false; menu = nil; session.startNewGame()
            }
            HStack(spacing: 8) {
                FlightAction(title: "House map", id: "menu.map", action: showExplorer)
                FlightAction(title: "High scores", id: "menu.scores") { editingName = false; menu = .scores }
            }
            FlightAction(title: "Choose a house", kind: .quiet, id: "flight.houses") { model.backToPicker() }
        }
    }

    private var resultsSubtitle: String {
        if editingName { return "" }
        return session.bundle.name + " · " + session.play.thisRoom.name.string
    }

    private var resultTitle: String {
        if editingName { return "Pilot name" }
        if case .gameOver(.wonHouse, _) = session.phase { return "House complete!" }
        if case .gameOver(.quit, _) = session.phase { return "Flight finished" }
        return "Out of gliders"
    }

    @ViewBuilder private var highScoreNameEditor: some View {
        if let rank = session.pendingHighScoreRank {
            VStack(alignment: .leading, spacing: 8) {
                if !editingName {
                    Label("High score · No. \(rank + 1)", systemImage: "star.fill").font(.subheadline.bold())
                }
                TextField("Pilot name", text: Binding(get: { session.pendingHighScoreName },
                    set: { session.renamePendingHighScore($0) }))
                    .textFieldStyle(.plain).font(.body).padding(12).frame(minHeight: 44)
                    .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(FlightTheme.rule))
                    .autocorrectionDisabled().textInputAutocapitalization(.words)
                    .focused($editingName).submitLabel(.done).onSubmit { editingName = false }
                    .accessibilityLabel("Pilot name").accessibilityIdentifier("score.name")
                if !editingName {
                    Text("Your name is saved as you type.").font(.caption).foregroundStyle(FlightTheme.muted)
                }
            }
        }
    }

    private var scoresPanel: some View {
        FlightDialog(title: "High scores", subtitle: session.bundle.name,
                     maxWidth: 680, onClose: closeScores) { _ in
            VStack(alignment: .leading, spacing: 0) {
                if session.highScores.isEmpty {
                    Text("No scores yet").font(.headline).padding(.bottom, 8)
                    Text("Finish a run to put your name on the board. Practice flights don’t count toward high scores.")
                        .font(.subheadline).foregroundStyle(FlightTheme.muted)
                } else {
                    ForEach(Array(session.highScores.enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: 14) {
                            Text("\(index + 1)").font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(FlightTheme.muted).frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.playerName).font(.subheadline.bold())
                                Text(entry.roomName).font(.caption).foregroundStyle(FlightTheme.muted)
                            }
                            Spacer(minLength: 8)
                            Text(entry.score.formatted()).font(.system(.body, design: .monospaced).bold())
                        }
                        .padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 52)
                        .background(scoreHighlight(entry)).accessibilityElement(children: .combine)
                        FlightRule()
                    }
                }
            }
        }
    }

    private func scoreHighlight(_ entry: HighScoreEntry) -> Color {
        if entry.id == session.pendingHighScoreID { return FlightTheme.accent.opacity(0.25) }
        return .clear
    }
    private func closeScores() {
        if case .gameOver = session.phase { menu = .results }
        else { menu = nil }
    }
    private func save(leave: Bool) {
        saveFailed = !session.saveGame()
        if saveFailed { saveMessage = "Couldn’t save. Your flight is still paused. Try again." }
        else if leave { model.backToPicker() }
        else { saveMessage = "Flight saved in this room." }
    }
    private var saveFeedbackColor: Color {
        if saveFailed { return FlightTheme.warning }
        return FlightTheme.ink
    }
    private var saveFeedbackSymbol: String {
        if saveFailed { return "exclamationmark.triangle" }
        return "checkmark.circle"
    }
    private func showExplorer() {
        editingName = false
        explorer = HouseExplorerDocument(bundle: session.bundle, runtime: session.rt,
            sprites: session.sprites, isGlider4: session.isGlider4House, currentRoom: session.play.thisRoomNumber)
    }
    private func updateHardwareGate() {
        session.hardwareControlsSuspended = menu != nil || explorer != nil || editingName
        if session.hardwareControlsSuspended { session.clearAllInput() }
    }
}
