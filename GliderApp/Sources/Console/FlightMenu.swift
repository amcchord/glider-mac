#if os(watchOS)
import SwiftUI

struct FlightMenu: View {
    @ObservedObject var session: GameSession
    let leave: () -> Void
    @ObservedObject private var settings = AppSettings.shared
    @State private var message: String?
    @State private var confirmExit = false
    @State private var scores = false

    var body: some View {
        choices
    }

    private func resetMenu() {
        confirmExit = false
        scores = false
        message = nil
    }

    private var choices: some View {
        ScrollView {
            VStack(alignment: .center, spacing: 6) {
                if scores {
                    Text("High scores").font(.headline)
                    Button("Back", action: resetMenu)
                    ForEach(session.highScores) { entry in
                        HStack {
                            Text(entry.playerName).lineLimit(1)
                            Spacer()
                            Text(String(entry.score)).monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(scoreColor(entry))
                    }
                } else if confirmExit {
                    Text("Leave without saving?").font(.headline)
                    Button("Cancel", action: resetMenu)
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
                }
            }
            .padding(.horizontal, 6)
        }
        .id([scores, confirmExit])
    }

    private func scoreColor(_ entry: HighScoreEntry) -> Color {
        if entry.id == session.pendingHighScoreID { return .yellow }
        return .primary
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
            }
            Button("New game", action: session.beginPlay)
                .accessibilityIdentifier("new-game")
            if !session.bannerText.isEmpty {
                Text(session.bannerText).font(.caption)
            }
        case .paused:
            Text("Paused").font(.headline)
                #if DEBUG
                .accessibilityIdentifier("paused")
                .accessibilityValue(String(session.furthestX))
                #endif
            Text(session.play.displayedRoomName).font(.footnote).foregroundStyle(.yellow)
            if let message { Text(message).foregroundStyle(.orange) }
            Button("Resume", action: session.togglePause)
                .accessibilityIdentifier("resume")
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
        case .playing: EmptyView()
        }
    }
}
#endif
