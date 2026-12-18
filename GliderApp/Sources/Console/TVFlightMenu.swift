#if os(tvOS)
import SwiftUI

struct FlightMenu: View {
    private enum Panel { case actions, options, controls, scores, exit, replace }
    private enum Key: String {
        case start = "new-game", resume, load, save = "save-exit", retry
        case scores, controls, options, exit, back, confirm, display, music, air
    }

    @ObservedObject var session: GameSession
    let leave: () -> Void
    @ObservedObject private var settings = AppSettings.shared
    @AppStorage("tvFillScreen") private var fillScreen = false
    @State private var panel: Panel = .actions
    @State private var message: String?
    @FocusState private var focus: Key?
    @State private var origin: Key?

    private var primary: Key {
        switch panel {
        case .options: return .display
        case .controls, .scores, .exit, .replace: return .back
        case .actions:
            switch session.phase {
            case .paused: return .resume
            case .banner where session.hasSavedGame: return .load
            case .gameOver(.died, _): return .retry
            default: return .start
            }
        }
    }

    private var heading: String {
        switch panel {
        case .options: return "Display & sound"
        case .controls: return "Controls"
        case .scores: return "High scores"
        case .exit: return "Leave without saving?"
        case .replace: return "Start over?"
        case .actions:
            switch session.phase {
            case .banner: return "Play"
            case .paused: return "Paused"
            case .gameOver(.wonHouse, _): return "House complete"
            case .gameOver: return "Out of gliders"
            case .playing: return ""
            }
        }
    }

    private var edition: String {
        if session.isGlider4House { return "Glider 4" }
        return "Glider PRO"
    }

    private func show(_ next: Panel) {
        message = nil
        origin = focus
        panel = next
    }

    private func back() {
        message = nil
        if panel != .actions {
            panel = .actions
        } else if case .paused = session.phase {
            session.togglePause()
        } else {
            leave()
        }
    }

    private func button(_ key: Key, _ title: String, _ icon: String,
                        detail: String? = nil, more: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TVKeyLabel(title: title, icon: icon, detail: detail, disclosure: more)
        }
        .buttonStyle(TVKeyStyle())
        .focused($focus, equals: key)
        .accessibilityIdentifier(key.rawValue)
    }

    var body: some View {
        VStack(spacing: 30) {
            TVMasthead {
                if !session.isHighScoreEligible {
                    Label("Practice", systemImage: "repeat")
                        .font(TVInk.body).foregroundStyle(TVInk.gold)
                }
                Text(edition).font(TVInk.body.bold())
                    .foregroundStyle(TVInk.muted)
            }
            if panel == .scores {
                TVScoreboard(session: session)
                button(.back, "Back", "chevron.left", action: back)
                    .frame(width: 320)
            } else {
                HStack(spacing: 78) {
                    postcard.frame(width: 984)
                    choices.frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)
                footer
            }
        }
        .padding(.horizontal, 26).padding(.vertical, 12)
        .background { TVSky() }
        .onExitCommand(perform: back)
        .defaultFocus($focus, primary, priority: .userInitiated)
        .onChange(of: panel, initial: true) { _, next in
            focus = primary
            if next == .actions, let origin {
                focus = origin
                self.origin = nil
            }
        }
    }

    private var postcard: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVRoomFrame { RoomImage(frames: session.frameStore) }
            HStack {
                Text(session.bundle.name).font(TVInk.title)
                    .lineLimit(1).minimumScaleFactor(0.66)
                Spacer()
                if case .banner = session.phase {
                    if session.highScore > 0 {
                        Label(String(session.highScore), systemImage: "trophy.fill")
                            .font(TVInk.body.bold()).foregroundStyle(TVInk.gold)
                            .accessibilityLabel("Best score \(session.highScore)")
                    }
                }
            }
            HStack(spacing: 32) {
                let play = session.play
                Text(play.displayedRoomName).lineLimit(1)
                Spacer(minLength: 0)
                if case .banner = session.phase {
                    Text("\(session.rt.house.rooms.filter { Int($0.suite) != GC.roomIsEmpty }.count) rooms")
                } else {
                    counters(play).layoutPriority(1)
                }
            }
            .font(.system(size: 29, weight: .semibold, design: .rounded))
            .foregroundStyle(TVInk.muted)
        }
        .foregroundStyle(TVInk.paper)
    }

    @ViewBuilder private func counters(_ play: GamePlay) -> some View {
        counter(play.mortals, "paperplane.fill", "Gliders", TVInk.paper)
        if play.foilTotal > 0 { counter(play.foilTotal, "shield.fill", "Foil", TVInk.muted) }
        if play.batteryTotal < 0 { counter(-play.batteryTotal, "balloon.fill", "Helium", TVInk.red) }
        else { counter(play.batteryTotal, "bolt.fill", "Energy", TVInk.gold) }
        counter(play.bandsTotal, "oval", "Bands", TVInk.mint)
        if !session.isGlider4House { counter(play.numStarsRemaining, "star.fill", "Stars left", TVInk.orange) }
    }

    private func counter(_ count: Int, _ icon: String, _ name: String, _ color: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).foregroundStyle(color)
            Text(String(max(count, 0))).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(max(count, 0))")
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 40) {
            if panel != .actions {
                TVHint(icon: "chevron.backward", text: "Back")
            } else if case .gameOver = session.phase {
                if session.pendingHighScoreRank != nil {
                    TVHint(icon: "arrow.up", text: "Edit player name")
                }
                TVHint(icon: "chevron.backward", text: "Houses")
            } else if case .paused = session.phase {
                TVHint(icon: "chevron.backward", text: "Resume")
            } else {
                TVHint(icon: "arrow.left.and.right", text: "Steer")
                TVHint(icon: "circle.inset.filled", text: "Energize")
                TVHint(icon: "playpause.fill", text: "Fire band")
                TVHint(icon: "chevron.backward", text: "Pause")
            }
            Spacer()
            if case .paused = session.phase {
                Text("Apple TV may clear saves when storage is low.").font(TVInk.caption)
                    .foregroundStyle(TVInk.muted)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(heading).font(TVInk.title)
                .minimumScaleFactor(0.75).lineLimit(1)
                .foregroundStyle(TVInk.paper)
                .accessibilityIdentifier(heading.lowercased())
                #if DEBUG
                .accessibilityValue(String(session.furthestX))
                #endif
                .padding(.bottom, 4)
            if let message {
                Text(message).font(TVInk.caption).foregroundStyle(TVInk.red)
            }
            switch panel {
            case .actions:
                actions
            case .exit, .replace:
                if panel == .exit {
                    note("You’ll lose progress since your last save.")
                } else {
                    note("Saving the new game will replace your current save.")
                }
                button(.back, "Cancel", "chevron.left", action: back)
                if panel == .exit {
                    button(.confirm, "Leave house", "door.left.hand.open", action: leave)
                } else {
                    button(.confirm, "New game", "play.fill", action: session.beginPlay)
                }
            case .options:
                options
            case .controls:
                TVControls()
                button(.back, "Back", "chevron.left", action: back)
            case .scores: EmptyView()
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text.split(whereSeparator: \.isNewline).joined(separator: " "))
            .font(.system(size: 28, weight: .medium, design: .rounded))
            .foregroundStyle(TVInk.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 6)
    }

    private func score(_ value: Int) -> some View {
        HStack(spacing: 16) {
            Text("SCORE").tracking(2).font(TVInk.caption)
            Text(String(value)).font(.system(size: 45, weight: .bold, design: .rounded))
                .monospacedDigit()
                .accessibilityIdentifier("menu-score")
        }
        .foregroundStyle(TVInk.gold)
    }

    @ViewBuilder private var actions: some View {
        switch session.phase {
        case .banner:
            if session.isGlider4House {
                note("Ride the vents and find the exit. Pick up clocks for points and stop enemies with rubber bands.")
            } else if !session.bannerText.isEmpty {
                note(session.bannerText)
            } else {
                note("Collect every star in the house. Use vents to climb and avoid the hazards.")
            }
            if session.hasSavedGame {
                button(.load, "Continue", "bookmark.fill") {
                    if !session.resumeSavedGame() {
                        message = "Couldn’t load this save. Start a new game."
                        focus = .start
                    }
                }
            }
            button(.start, "New game", "play.fill") {
                if session.hasSavedGame { show(.replace) }
                else { session.beginPlay() }
            }
            links
            button(.exit, "Houses", "square.grid.2x2.fill", action: leave)
        case .paused:
            score(session.play.theScore)
            button(.resume, "Resume", "play.fill", action: session.togglePause)
            button(.save, "Save and exit", "bookmark.fill") {
                if session.saveGame() { leave() }
                else { message = "Couldn’t save. Resume and try again in flight." }
            }
            links
            button(.exit, "Leave without saving", "door.left.hand.open") { show(.exit) }
        case let .gameOver(outcome, finalScore):
            score(finalScore)
            if let rank = session.pendingHighScoreRank {
                Text("High score #\(rank + 1)  ·  Player name")
                    .font(TVInk.caption).foregroundStyle(TVInk.gold)
                    .accessibilityIdentifier("result-rank")
                TextField("Name", text: Binding(get: { session.pendingHighScoreName },
                                                set: session.renamePendingHighScore))
                    .accessibilityIdentifier("player-name")
            }
            if case .wonHouse = outcome, !session.trailerText.isEmpty { note(session.trailerText) }
            if case .died = outcome {
                button(.retry, "Retry room", "arrow.counterclockwise", detail: "Practice",
                       action: session.continueFromCurrentRoom)
                note("Keep your points. Retries don’t count for high scores.")
            }
            button(.start, "New game", "play.fill") {
                session.confirmHighScoreIfNeeded()
                session.startNewGame()
                session.beginPlay()
            }
            boardButton
            button(.exit, "Houses", "square.grid.2x2.fill", action: leave)
        case .playing: EmptyView()
        }
    }

    private var boardButton: some View {
        button(.scores, "High scores", "trophy.fill", more: true) { show(.scores) }
    }

    @ViewBuilder private var links: some View {
        button(.options, "Display & sound", "slider.horizontal.3", more: true) { show(.options) }
        button(.controls, "Controls", "gamecontroller.fill", more: true) { show(.controls) }
        boardButton
    }

    private func state(_ enabled: Bool) -> String {
        if enabled { return "On" }
        return "Off"
    }

    @ViewBuilder private var options: some View {
        button(.display, "Full screen", "arrow.up.left.and.arrow.down.right", detail: state(fillScreen)) {
            fillScreen.toggle()
        }
        if fillScreen {
            note("The room stretches to fill the TV. Pause to check your score and supplies.")
        } else {
            note("The room keeps its original shape. Your score and supplies appear on the right.")
        }
        button(.air, "Show airflow", "wind", detail: state(settings.showAirflow)) {
            settings.showAirflow.toggle()
            session.setAirflowVisible(settings.showAirflow)
        }
        button(.music, "Music", "music.note", detail: state(settings.musicEnabled)) {
            settings.musicEnabled.toggle()
            if settings.musicEnabled { session.resumeMusicForCurrentPhase() }
        }
        button(.back, "Back", "chevron.left", action: back)
    }
}

private struct TVControls: View {
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 38, verticalSpacing: 28) {
            GridRow {
                Text("Action")
                Label("Remote", systemImage: "appletvremote.gen4.fill")
                Label("Gamepad", systemImage: "gamecontroller.fill")
            }
            .font(TVInk.caption).foregroundStyle(TVInk.gold)
            line("Steer", "Left / Right", "Stick or D-pad")
            line("Energize", "Select", "X / A or triggers")
            line("Fire band", "Play/Pause", "Y / B or L1 / R1")
            line("Pause", "Back", "Menu")
        }
        .font(.system(size: 27, weight: .medium, design: .rounded))
        .foregroundStyle(TVInk.paper)
        .lineLimit(1).minimumScaleFactor(0.8)
        .padding(.vertical, 16)
        Text("Hold a direction while energizing. With no direction held, Select boosts to the right.")
            .font(TVInk.caption).foregroundStyle(TVInk.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 14)
    }

    private func line(_ label: String, _ remote: String, _ controller: String) -> some View {
        GridRow {
            Text(label).bold()
            Text(remote)
            Text(controller)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TVScoreboard: View {
    @ObservedObject var session: GameSession

    var body: some View {
        VStack(spacing: 26) {
            HStack {
                Label("High scores", systemImage: "trophy.fill")
                    .font(TVInk.title).foregroundStyle(TVInk.gold)
                Spacer()
                Text(session.bundle.name).lineLimit(1)
                    .font(TVInk.body.bold()).foregroundStyle(TVInk.paper)
            }
            if session.highScores.isEmpty {
                Spacer()
                Text("No scores yet").font(TVInk.title)
                Text("Finish a game with points to appear here. Practice runs don’t count.")
                    .font(TVInk.body).foregroundStyle(TVInk.muted)
            } else {
                HStack(alignment: .top, spacing: 32) {
                    let count = session.highScores.count
                    if count > 10 {
                        let middle = (count + 1) / 2
                        column(0..<middle)
                        column(middle..<count)
                    } else {
                        column(0..<count).frame(maxWidth: 1250)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(TVInk.paper)
    }

    private func column(_ range: Range<Int>) -> some View {
        VStack(spacing: 6) {
            ForEach(range, id: \.self) { index in
                let entry = session.highScores[index]
                let highlighted = entry.id == session.pendingHighScoreID
                HStack(spacing: 16) {
                    Text(String(index + 1)).frame(width: 48).opacity(0.68)
                    Text(entry.playerName).fontWeight(.semibold)
                    Spacer(minLength: 6)
                    if entry.completedHouse { Image(systemName: "flag.checkered") }
                    Text(entry.roomName).font(TVInk.caption).opacity(0.82)
                    Text(String(entry.score)).fontWeight(.bold)
                        .frame(minWidth: 154, alignment: .trailing).layoutPriority(1)
                }
                .font(.system(size: 28, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
                .padding(.horizontal, 16).frame(height: 52)
                .foregroundStyle(ink(highlighted))
                .background {
                    if highlighted { RoundedRectangle(cornerRadius: 12).fill(TVInk.gold) }
                    else { RoundedRectangle(cornerRadius: 12).fill(TVInk.panel) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func ink(_ highlighted: Bool) -> Color {
        if highlighted { return TVInk.navy }
        return TVInk.paper
    }
}
#endif
