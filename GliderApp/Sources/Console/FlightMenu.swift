import SwiftUI

struct FlightMenu: View {
    @ObservedObject var session: GameSession
    let leave: () -> Void
    @ObservedObject private var settings = AppSettings.shared
    @State private var message: String?
    @State private var confirmExit = false
    @State private var scores = false
    #if os(tvOS)
    private enum Action { case resume, newGame, load, back }
    @FocusState private var focus: Action?
    private var primary: Action {
        if scores || confirmExit { return .back }
        if case .paused = session.phase { return .resume }
        if case .banner = session.phase, session.hasSavedGame { return .load }
        return .newGame
    }
    #endif

    var body: some View {
        #if os(tvOS)
        HStack(spacing: 90) {
            VStack(alignment: .leading, spacing: 32) {
                Text(session.bundle.name).font(.title2.bold())
                RoomImage(frames: session.frameStore).clipShape(RoundedRectangle(cornerRadius: 14))
                Instruments(session: session).font(.callout)
            }
            .frame(maxWidth: .infinity)
            choices.frame(width: 700)
                .defaultFocus($focus, primary, priority: .userInitiated)
                .onChange(of: primary, initial: true) { _, action in focus = action }
        }
        .background(Color.flightInk.ignoresSafeArea())
        .onExitCommand {
            if scores || confirmExit { resetMenu() }
            else if case .paused = session.phase { session.togglePause() }
            else { leave() }
        }
        #else
        choices
        #endif
    }

    private func resetMenu() {
        confirmExit = false
        scores = false
        message = nil
    }

    private var choices: some View {
        ScrollView {
            VStack(alignment: menuAlignment, spacing: spacing) {
                if scores {
                    Text("High scores").font(.headline)
                    Button("Back", action: resetMenu)
                        #if os(tvOS)
                        .focused($focus, equals: .back)
                        #endif
                    ForEach(session.highScores) { entry in
                        HStack {
                            Text(entry.playerName).lineLimit(1)
                            Spacer()
                            Text(String(entry.score)).monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(scoreColor(entry))
                        #if os(tvOS)
                        .focusable()
                        #endif
                    }
                } else if confirmExit {
                    Text("Leave without saving?").font(.headline)
                    Button("Cancel", action: resetMenu)
                        #if os(tvOS)
                        .focused($focus, equals: .back)
                        #endif
                    Button("Leave house", action: leave)
                } else {
                    actions
                    if !session.highScores.isEmpty {
                        Button("High scores") { scores = true }
                    }
                    if case .paused = session.phase {
                        Button("Leave without saving") { confirmExit = true }
                    } else {
                        Button("Houses", action: leave)
                    }
                    Toggle("Show airflow", isOn: $settings.showAirflow)
                        .onChange(of: settings.showAirflow) { _, value in session.setAirflowVisible(value) }
                    Toggle("Music", isOn: $settings.musicEnabled)
                        .onChange(of: settings.musicEnabled) { _, enabled in
                            if enabled { session.resumeMusicForCurrentPhase() }
                        }
                    ControlGuide()
                    #if os(tvOS)
                    Text("Apple TV may clear local saves when storage is low.")
                        .font(.caption).foregroundStyle(.secondary)
                    #endif
                }
            }
            #if os(tvOS)
            .padding(46)
            .buttonStyle(.bordered)
            #else
            .padding(.horizontal, 6)
            #endif
        }
        .id([scores, confirmExit])
    }

    private var menuAlignment: HorizontalAlignment {
        #if os(tvOS)
        return .leading
        #else
        return .center
        #endif
    }

    private func scoreColor(_ entry: HighScoreEntry) -> Color {
        if entry.id == session.pendingHighScoreID { return .yellow }
        return .primary
    }

    private var spacing: CGFloat {
        #if os(tvOS)
        return 28
        #else
        return 6
        #endif
    }

    @ViewBuilder private var actions: some View {
        switch session.phase {
        case .banner:
            Text(session.bundle.name).font(.headline)
            if let message { Text(message).foregroundStyle(.orange) }
            if session.hasSavedGame {
                Button("Continue") {
                    if !session.resumeSavedGame() { message = "Couldn’t load the saved game." }
                }
                #if os(tvOS)
                .focused($focus, equals: .load)
                #endif
            }
            Button("New game", action: session.beginPlay)
                .accessibilityIdentifier("new-game")
                #if os(tvOS)
                .focused($focus, equals: .newGame)
                #endif
            if !session.bannerText.isEmpty {
                Text(session.bannerText).font(.caption)
                    #if os(tvOS)
                    .focusable()
                    #endif
            }
        case .paused:
            Text("Paused").font(.headline)
                #if DEBUG
                .accessibilityIdentifier("paused")
                .accessibilityValue(String(session.furthestX))
                #endif
            #if os(watchOS)
            Text(session.play.displayedRoomName).font(.footnote).foregroundStyle(.yellow)
            #endif
            if let message { Text(message).foregroundStyle(.orange) }
            Button("Resume", action: session.togglePause)
                .accessibilityIdentifier("resume")
                #if os(tvOS)
                .focused($focus, equals: .resume)
                #endif
            Button("Save and exit") {
                if session.saveGame() { leave() }
                else { message = "Couldn’t save. Resume and try again in flight." }
            }
            .accessibilityIdentifier("save-exit")
        case let .gameOver(outcome, score):
            if case .wonHouse = outcome {
                Text("House complete").font(.headline)
                if !session.trailerText.isEmpty { Text(session.trailerText).font(.caption) }
            } else {
                Text("Out of gliders").font(.headline)
            }
            Text("Score: \(score)").foregroundStyle(.yellow).bold()
            if let rank = session.pendingHighScoreRank {
                Text("High score #\(rank)").font(.caption)
                TextField("Name", text: Binding(get: { session.pendingHighScoreName },
                                                set: session.renamePendingHighScore))
            }
            if case .died = outcome {
                Button("Retry room", action: session.continueFromCurrentRoom)
                Text("Retries don’t count for high scores.").font(.caption)
            }
            Button("New game") {
                session.confirmHighScoreIfNeeded()
                session.startNewGame()
                session.beginPlay()
            }
            #if os(tvOS)
            .focused($focus, equals: .newGame)
            #endif
        case .playing: EmptyView()
        }
    }
}
