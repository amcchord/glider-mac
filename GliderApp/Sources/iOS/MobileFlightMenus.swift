import SwiftUI

private enum FlightMenu: String {
    case help, keyboard, keyboardFromHelp, scores, endRun, practice, results
    static var launchSelection: FlightMenu? {
        #if DEBUG
        if let value = UserDefaults.standard.string(forKey: "automodal") { return FlightMenu(rawValue: value) }
        if UserDefaults.standard.bool(forKey: "autohighscores") { return .scores }
        #endif
        return nil
    }
}

/// Reusable "How to fly" dialog shared between active flights and the house picker.
struct MobileHelpDialog: View {
    let onClose: () -> Void
    var onOpenKeyboard: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var keyboard = MobileKeyboardSettings.shared

    var body: some View {
        FlightDialog(title: "How to fly", onClose: onClose) { wide in
            let sectionSpacing: CGFloat
            if wide && !typeSize.isAccessibilitySize {
                sectionSpacing = 10
            } else {
                sectionSpacing = 16
            }
            return VStack(alignment: .leading, spacing: sectionSpacing) {
                let layout = helpLayout(wide: wide)
                layout {
                    helpSection(
                        "Touch", symbol: "hand.draw", compact: wide && !typeSize.isAccessibilitySize,
                        text: "Move with the middle pads. Fire rubber bands above; energize below. Hold a direction, then press either energize pad with your other thumb to boost that way.\nBalloon means Helium; shield means Foil armor.")
                    helpSection(
                        "Keyboard", symbol: "keyboard", compact: wide && !typeSize.isAccessibilitySize,
                        text: keyboardHelp)
                    helpSection(
                        "Gamepad", symbol: "gamecontroller", compact: wide && !typeSize.isAccessibilitySize,
                        text: "Stick or D-pad   Move\nX / A or triggers   Energize\nShoulder buttons   Fire\nMenu   Pause")
                }
                FlightRule()
                footer(wide: wide)
            }
        }
    }

    @ViewBuilder
    private func footer(wide: Bool) -> some View {
        let tip = Text("Tap inside the room or press Pause to pause. Save your flight to return to this room later.")
            .font(.subheadline)
            .foregroundStyle(FlightTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
        if let onOpenKeyboard {
            if wide && !typeSize.isAccessibilitySize {
                HStack(alignment: .center, spacing: 14) {
                    tip.frame(maxWidth: .infinity, alignment: .leading)
                    FlightAction(title: "Customize keyboard controls", symbol: "keyboard", id: "menu.keyboard",
                                 action: onOpenKeyboard)
                        .frame(maxWidth: 280)
                }
            } else {
                FlightAction(title: "Customize keyboard controls", symbol: "keyboard", id: "menu.keyboard",
                             action: onOpenKeyboard)
                tip
            }
        } else {
            tip
        }
    }

    private var keyboardHelp: String {
        MobileKeyboardAction.allCases.map { action in
            keyboard.bindings.keys(for: action).map(\.label).joined(separator: " / ") + "   " + action.title
        }.joined(separator: "\n") + "\nEsc / Tab   Pause\nReturn   Start or resume"
    }

    private func helpSection(_ title: String, symbol: String, compact: Bool, text: String) -> some View {
        let innerSpacing: CGFloat
        let lineGap: CGFloat
        if compact {
            innerSpacing = 6
            lineGap = 2
        } else {
            innerSpacing = 10
            lineGap = 4
        }
        return VStack(alignment: .leading, spacing: innerSpacing) {
            Label(title, systemImage: symbol).font(.headline)
            Text(text).font(.subheadline).lineSpacing(lineGap).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func helpLayout(wide: Bool) -> AnyLayout {
        if wide && !typeSize.isAccessibilitySize {
            return AnyLayout(HStackLayout(alignment: .top, spacing: 18))
        }
        return AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
    }
}

/// Compact inline setting toggle used on wide landscape pause dialogs so all
/// four flight toggles fit in a single row without vertical clipping.
private struct CompactFlightSetting: View {
    let title: String
    let accessibilityTitle: String
    let symbol: String
    let id: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        Image(systemName: symbol).accessibilityHidden(true)
                        Text(title)
                    }
                    .fixedSize()
                    Text(title).fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption.weight(.semibold))
                Spacer(minLength: 2)
                Text(stateLabel)
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .fixedSize()
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(stateColor, in: RoundedRectangle(cornerRadius: 3))
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.white.opacity(0.35), in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(FlightTheme.rule, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(accessibilityTitle, isOn: $isOn)
                .accessibilityIdentifier(id)
        }
        .accessibilityIdentifier(id)
    }

    private var stateLabel: String {
        if isOn { return "ON" }
        return "OFF"
    }

    private var stateColor: Color {
        if isOn { return FlightTheme.accent }
        return FlightTheme.rule.opacity(0.5)
    }
}

struct MobileFlightMenus: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    let menuBridge: MobileMenuBridge
    @ObservedObject private var settings = AppSettings.shared
    @State private var menu = FlightMenu.launchSelection
    @State private var explorer: HouseExplorerDocument?
    @State private var saveMessage = ""
    @State private var saveFailed = false
    @State private var didConfirmHighScore = false
    @FocusState private var editingName: Bool

    init(session: GameSession, menuBridge: MobileMenuBridge = MobileMenuBridge()) {
        self.session = session
        self.menuBridge = menuBridge
    }

    var body: some View {
        Group {
            switch menu {
            case .help:
                MobileHelpDialog(onClose: { menu = nil }) { menu = .keyboardFromHelp }
            case .keyboard: MobileKeyboardControls { menu = nil }
            case .keyboardFromHelp: MobileKeyboardControls { menu = .help }
            case .scores: scoresPanel
            case .endRun: endRunPanel
            case .practice: practicePanel
            case .results: resultsPanel
            case nil: phasePanel
            }
        }
        .onAppear {
            wireMenuBridge()
            updateHardwareGate()
        }
        .onChange(of: menu) { _, _ in updateHardwareGate() }
        .onChange(of: explorer != nil) { _, _ in updateHardwareGate() }
        .onChange(of: editingName) { oldValue, newValue in
            if oldValue && !newValue && session.pendingHighScoreRank != nil {
                didConfirmHighScore = true
            }
            updateHardwareGate()
        }
        .onReceive(session.$phase) { phase in
            switch phase {
            case .playing:
                saveMessage = ""
                saveFailed = false
                didConfirmHighScore = false
            case .banner:
                didConfirmHighScore = false
            case .gameOver:
                didConfirmHighScore = false
            case .paused:
                break
            }
            updateHardwareGate()
        }
        .onDisappear {
            session.hardwareControlsSuspended = false
            menuBridge.controlsSuspended = false
            menuBridge.yieldResponder = false
            menuBridge.handlePrimaryControl = nil
            menuBridge.handleCancelControl = nil
            menuBridge.handleMenuAction = nil
        }
        .fullScreenCover(item: $explorer) { document in
            HouseExplorerSheet(document: document, onDismiss: { explorer = nil })
        }
    }

    @ViewBuilder private var phasePanel: some View {
        switch session.phase {
        case .banner: welcomePanel
        case .paused: pausePanel
        case let .gameOver(outcome, score):
            if session.isGlider4House {
                switch outcome {
                case .died:
                    classicResults(score: score, won: false)
                case .wonHouse:
                    classicResults(score: score, won: true)
                case .quit:
                    resultsPanel
                }
            } else {
                resultsPanel
            }
        case .playing: EmptyView()
        }
    }

    private var pairedButtonsLayout: AnyLayout {
        if typeSize.isAccessibilitySize {
            return AnyLayout(VStackLayout(spacing: 8))
        }
        return AnyLayout(HStackLayout(spacing: 8))
    }

    private var welcomePanel: some View {
        FlightDialog(title: session.bundle.name) { wide in
            let pair = pairedButtonsLayout
            return FlightColumns(wide: wide) {
                VStack(alignment: .leading, spacing: 14) {
                    if !session.bannerText.isEmpty {
                        Text(session.bannerText).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                    if !saveMessage.isEmpty {
                        Text(saveMessage).font(.subheadline).foregroundStyle(FlightTheme.warning)
                            .fixedSize(horizontal: false, vertical: true)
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
                    pair {
                        FlightAction(title: "House map", id: "menu.map", action: showExplorer)
                        FlightAction(title: "High scores", id: "menu.scores") { menu = .scores }
                    }
                    FlightAction(title: "Choose a house", kind: .quiet, id: "flight.houses") { model.backToPicker() }
                }
            }
        }
    }

    private var pausePanel: some View {
        // The compact actions fit in two 245-point columns. Keeping them
        // stacked pushes the settings off the bottom of a short cover screen.
        FlightDialog(title: "Flight paused",
                     subtitle: session.bundle.name + " · " + session.play.displayedRoomName,
                     twoColumnWidth: 550) { wide in
            let compactWide = wide && !typeSize.isAccessibilitySize
            let compactPortrait = !wide && !typeSize.isAccessibilitySize
            let pair = pairedButtonsLayout
            let stackSpacing: CGFloat
            if compactWide {
                stackSpacing = 8
            } else if compactPortrait {
                stackSpacing = 10
            } else {
                stackSpacing = 12
            }
            return VStack(spacing: stackSpacing) {
                FlightColumns(wide: wide) {
                    VStack(spacing: 8) {
                        FlightAction(title: "Resume flight", symbol: "play.fill", kind: .primary,
                                     id: "flight.resume") { saveMessage = ""; session.togglePause() }
                        if compactPortrait {
                            pair {
                                FlightAction(title: "Save & leave", symbol: "tray.and.arrow.down",
                                             id: "flight.saveLeave") { save(leave: true) }
                                FlightAction(title: "Save progress", kind: .quiet,
                                             id: "flight.save") { save(leave: false) }
                            }
                        } else {
                            FlightAction(title: "Save & leave", symbol: "tray.and.arrow.down",
                                         id: "flight.saveLeave") { save(leave: true) }
                            FlightAction(title: "Save progress", kind: .quiet, id: "flight.save") { save(leave: false) }
                        }
                    }
                } trailing: {
                    VStack(spacing: 8) {
                        pair {
                            FlightAction(title: "House map", id: "menu.map", action: showExplorer)
                            FlightAction(title: "High scores", id: "menu.scores") { menu = .scores }
                        }
                        if compactWide || compactPortrait {
                            HStack(spacing: 8) {
                                FlightAction(title: "How to fly", symbol: "questionmark.circle", id: "menu.help") {
                                    menu = .help
                                }
                                FlightAction(title: "Keyboard", symbol: "keyboard", id: "menu.keyboard") {
                                    menu = .keyboard
                                }
                                .accessibilityLabel("Keyboard controls")
                            }
                        } else {
                            FlightAction(title: "How to fly", symbol: "questionmark.circle", id: "menu.help") {
                                menu = .help
                            }
                            FlightAction(title: "Keyboard controls", symbol: "keyboard", id: "menu.keyboard") {
                                menu = .keyboard
                            }
                        }
                        FlightAction(title: "End this run…", kind: .destructive, id: "flight.end") { menu = .endRun }
                    }
                }
                if !saveMessage.isEmpty {
                    Label(saveMessage, systemImage: saveFeedbackSymbol).font(.subheadline)
                        .foregroundStyle(saveFeedbackColor).frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("save.feedback")
                }
                FlightRule()
                pauseSettings(compactWide: compactWide, compactPortrait: compactPortrait)
            }
        }
    }

    @ViewBuilder
    private func pauseSettings(compactWide: Bool, compactPortrait: Bool) -> some View {
        if compactWide {
            HStack(spacing: 6) {
                CompactFlightSetting(title: "Music", accessibilityTitle: "Music", symbol: "music.note",
                                     id: "setting.music", isOn: $settings.musicEnabled)
                CompactFlightSetting(title: "Airflow", accessibilityTitle: "Airflow guide", symbol: "wind",
                                     id: "setting.airflow", isOn: $settings.showAirflow)
                CompactFlightSetting(title: "Haptics", accessibilityTitle: "Haptics", symbol: "iphone.radiowaves.left.and.right",
                                     id: "setting.haptics", isOn: $settings.hapticsEnabled)
                CompactFlightSetting(title: "Touch pads", accessibilityTitle: "Always show touch pads", symbol: "hand.tap",
                                     id: "setting.touchPads", isOn: $settings.alwaysShowTouchControls)
            }
        } else if compactPortrait {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    CompactFlightSetting(title: "Music", accessibilityTitle: "Music", symbol: "music.note",
                                         id: "setting.music", isOn: $settings.musicEnabled)
                    CompactFlightSetting(title: "Airflow", accessibilityTitle: "Airflow guide", symbol: "wind",
                                         id: "setting.airflow", isOn: $settings.showAirflow)
                }
                HStack(spacing: 6) {
                    CompactFlightSetting(title: "Haptics", accessibilityTitle: "Haptics", symbol: "iphone.radiowaves.left.and.right",
                                         id: "setting.haptics", isOn: $settings.hapticsEnabled)
                    CompactFlightSetting(title: "Touch pads", accessibilityTitle: "Always show touch pads", symbol: "hand.tap",
                                         id: "setting.touchPads", isOn: $settings.alwaysShowTouchControls)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                FlightSetting(title: "Music", symbol: "music.note", isOn: $settings.musicEnabled)
                    .accessibilityIdentifier("setting.music")
                FlightSetting(title: "Airflow guide", symbol: "wind", isOn: $settings.showAirflow)
                    .accessibilityIdentifier("setting.airflow")
                FlightSetting(title: "Haptics", symbol: "iphone.radiowaves.left.and.right", isOn: $settings.hapticsEnabled)
                    .accessibilityIdentifier("setting.haptics")
                FlightSetting(title: "Always show touch pads", symbol: "hand.tap", isOn: $settings.alwaysShowTouchControls)
                    .accessibilityIdentifier("setting.touchPads")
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
                     onClose: { closeSecondaryToResults() }) { _ in
            VStack(alignment: .leading, spacing: 16) {
                Text("Start this room with fresh gliders. Practice scores don’t count toward high scores.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("Any qualifying score from your finished run is already saved.")
                    .font(.subheadline).foregroundStyle(FlightTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                FlightAction(title: "Continue in practice mode", symbol: "paperplane.fill", kind: .primary,
                             id: "practice.confirm") {
                    menu = nil
                    session.continueFromCurrentRoom()
                }
                FlightAction(title: "Back to results", kind: .quiet, id: "practice.cancel") {
                    closeSecondaryToResults()
                }
            }
        }
    }

    private func classicResults(score: Int, won: Bool) -> some View {
        GeometryReader { geo in
            let regions = geo.gliderDisplayRegions
            ZStack(alignment: .topLeading) {
                Color.black.ignoresSafeArea()
                if let panes = regions.panes, panes.horizontal {
                    let top = regions.unobstructed(panes.first)
                    let bottom = regions.unobstructed(panes.second)
                    classicArtwork(score: score, won: won)
                        .frame(width: top.width, height: top.height)
                        .position(x: top.midX, y: top.midY)
                    classicActionCard(won: won, availableWidth: bottom.width)
                        .frame(width: bottom.width, height: bottom.height)
                        .position(x: bottom.midX, y: bottom.midY)
                } else {
                    let pane = geo.gliderPreferredPane(layoutDirection: layoutDirection)
                    VStack(spacing: 0) {
                        classicArtwork(score: score, won: won)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        classicActionCard(won: won, availableWidth: pane.width)
                    }
                    .frame(width: pane.width, height: pane.height)
                    .position(x: pane.midX, y: pane.midY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(.container, edges: .horizontal)
    }

    @ViewBuilder
    private func classicArtwork(score: Int, won: Bool) -> some View {
        if won {
            Glider4WinScreen(score: score, houseName: session.bundle.name)
        } else {
            Glider4GameOverScreen(score: score) { session.sounds.play(Snd.scoreTik, priority: 101) }
        }
    }

    private func classicActionCard(won: Bool, availableWidth: CGFloat) -> some View {
        let stackVertically = typeSize.isAccessibilitySize || availableWidth < 360
        let actionLayout: AnyLayout
        if stackVertically {
            actionLayout = AnyLayout(VStackLayout(spacing: 8))
        } else {
            actionLayout = AnyLayout(HStackLayout(spacing: 12))
        }
        return FlightPaper {
            actionLayout {
                FlightAction(title: "Flight results", symbol: "list.number", kind: .primary,
                             id: "menu.results") { menu = .results }
                if won {
                    FlightAction(title: "Start a new flight", id: "flight.restart") {
                        menu = nil
                        session.startNewGame()
                    }
                } else {
                    FlightAction(title: "Continue here…", id: "flight.practice") { menu = .practice }
                }
            }
            .padding(12)
        }
        .frame(maxWidth: min(620, max(1, availableWidth - 32)))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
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
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if case .gameOver(.wonHouse, _) = session.phase, !session.trailerText.isEmpty {
                            Text(session.trailerText).font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    highScoreNameEditor
                }
            } trailing: {
                if editingName {
                    FlightAction(title: "Done", symbol: "checkmark", kind: .primary,
                                 id: "score.done") {
                        editingName = false
                        didConfirmHighScore = true
                    }
                } else {
                    resultActions
                }
            }
        }
    }

    private var resultActions: some View {
        let pair = pairedButtonsLayout
        return VStack(spacing: 8) {
            if case .gameOver(.died, _) = session.phase {
                FlightAction(title: "Continue from this room…", symbol: "paperplane.fill", kind: .primary,
                             id: "flight.practice") { editingName = false; menu = .practice }
                Text("Practice scores don’t count.").font(.caption).foregroundStyle(FlightTheme.muted)
            }
            FlightAction(title: "Start a new flight", id: "flight.restart") {
                editingName = false; menu = nil; session.startNewGame()
            }
            pair {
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
                    .focused($editingName).submitLabel(.done).onSubmit {
                        editingName = false
                        didConfirmHighScore = true
                    }
                    .accessibilityLabel("Pilot name").accessibilityIdentifier("score.name")
                if !editingName {
                    Text("Your name is saved as you type.").font(.caption).foregroundStyle(FlightTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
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
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(session.highScores.enumerated()), id: \.element.id) { index, entry in
                        scoreRow(index: index, entry: entry)
                        FlightRule()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func scoreRow(index: Int, entry: HighScoreEntry) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("#\(index + 1)")
                        .font(.system(.subheadline, design: .monospaced).bold())
                        .foregroundStyle(FlightTheme.muted)
                    Text(entry.playerName)
                        .font(.subheadline.bold())
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(entry.roomName)
                    .font(.caption)
                    .foregroundStyle(FlightTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text(entry.score.formatted())
                    .font(.system(.body, design: .monospaced).bold())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 52)
            .background(scoreHighlight(entry)).accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 14) {
                Text("\(index + 1)")
                    .font(.system(.subheadline, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(FlightTheme.muted)
                    .frame(minWidth: 26, alignment: .trailing)
                    .fixedSize()
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.playerName).font(.subheadline.bold())
                    Text(entry.roomName).font(.caption).foregroundStyle(FlightTheme.muted)
                }
                Spacer(minLength: 8)
                Text(entry.score.formatted())
                    .font(.system(.body, design: .monospaced).bold())
                    .fixedSize()
            }
            .padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 52)
            .background(scoreHighlight(entry)).accessibilityElement(children: .combine)
        }
    }

    private func scoreHighlight(_ entry: HighScoreEntry) -> Color {
        if entry.id == session.pendingHighScoreID { return FlightTheme.accent.opacity(0.25) }
        return .clear
    }

    private func closeScores() {
        closeSecondaryToResults()
    }

    private func closeSecondaryToResults() {
        if case let .gameOver(outcome, _) = session.phase {
            if session.isGlider4House && outcome != .quit {
                menu = .results
            } else {
                menu = nil
            }
        } else {
            menu = nil
        }
    }

    @discardableResult
    private func dismissActiveMenu() -> Bool {
        switch menu {
        case .keyboardFromHelp:
            menu = .help
            return true
        case .scores, .practice:
            closeSecondaryToResults()
            return true
        case .help, .keyboard, .endRun:
            menu = nil
            return true
        case .results, nil:
            return false
        }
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

    private func wireMenuBridge() {
        menuBridge.handlePrimaryControl = {
            handlePrimaryKey()
        }
        menuBridge.handleCancelControl = {
            if explorer != nil || editingName { return false }
            return dismissActiveMenu()
        }
        menuBridge.handleMenuAction = { action in
            handleControllerAction(action)
        }
    }

    private func handlePrimaryKey() -> Bool {
        if explorer != nil || editingName { return true }
        if let activeMenu = menu, activeMenu != .results { return true }
        if case let .gameOver(outcome, _) = session.phase {
            if menu == nil && session.isGlider4House && outcome != .quit {
                menu = .results
                return true
            }
            if session.pendingHighScoreRank != nil && !didConfirmHighScore {
                return true
            }
            menu = nil
            session.startNewGame()
            if case .banner = session.phase {
                session.beginPlay()
            }
            return true
        }
        return false
    }

    private func handleControllerAction(_ action: GameControllerMenuAction) -> Bool {
        if explorer != nil || editingName { return true }
        if let activeMenu = menu, activeMenu != .results {
            if action == .cancel || action == .menu {
                dismissActiveMenu()
                return true
            }
            if action == .confirm {
                if activeMenu == .practice {
                    menu = nil
                    session.continueFromCurrentRoom()
                    return true
                }
                if activeMenu == .endRun {
                    menu = nil
                    session.quitGame()
                    return true
                }
            }
            return true
        }
        switch session.phase {
        case .playing:
            if action == .menu {
                session.togglePause()
                return true
            }
            return false
        case .banner:
            if action == .confirm {
                if session.hasSavedGame {
                    if !session.resumeSavedGame() {
                        saveMessage = "Couldn’t open the saved flight."
                    }
                } else {
                    session.beginPlay()
                }
                return true
            }
            if action == .cancel {
                model.backToPicker()
                return true
            }
            return true
        case .paused:
            if action == .confirm || action == .cancel || action == .menu {
                saveMessage = ""
                session.togglePause()
                return true
            }
            return true
        case let .gameOver(outcome, _):
            if menu == nil && session.isGlider4House && outcome != .quit {
                if action == .confirm {
                    menu = .results
                    return true
                }
                return true
            }
            if action == .confirm {
                if session.pendingHighScoreRank != nil && !didConfirmHighScore {
                    return true
                }
                if case .died = outcome {
                    menu = .practice
                    return true
                }
                menu = nil
                session.startNewGame()
                if case .banner = session.phase {
                    session.beginPlay()
                }
                return true
            }
            return true
        }
    }

    private func updateHardwareGate() {
        let secondaryMenuOpen = menu != nil && menu != .results
        let yield = explorer != nil || editingName
        let suspended = secondaryMenuOpen || yield
        session.hardwareControlsSuspended = suspended
        menuBridge.controlsSuspended = suspended
        menuBridge.yieldResponder = yield
        if suspended { session.clearAllInput() }
    }
}
