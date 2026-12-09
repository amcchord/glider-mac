import SwiftUI

/// The original Glider 4 death screen: yellow score on black followed by
/// sprite-sheet letters that tumble down the display. Respects Reduce Motion
/// by showing the final banner immediately without tumbling trails.
struct Glider4GameOverScreen: View {
    let score: Int
    var onLetter: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleLetters = 0
    @State private var trailLetters = 0
    @State private var typewriterPlayer: SoundPlayer?

    init(score: Int, onLetter: (() -> Void)? = nil) {
        self.score = score
        self.onLetter = onLetter
    }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 512, geo.size.height / 342)
            originalCanvas
                .frame(width: 512, height: 342)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .clipped()
        .task(id: score) {
            if reduceMotion {
                visibleLetters = Glider4GameOverArtwork.wordSequence.count
                trailLetters = 0
                return
            }
            visibleLetters = 0
            trailLetters = 0
            for count in 1...Glider4GameOverArtwork.wordSequence.count {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
                visibleLetters = count
                playLetterTick()
            }
            // GameOver draws eight letters per row, one per 60 Hz tick.
            for count in 1...160 {
                try? await Task.sleep(for: .nanoseconds(16_666_667))
                if Task.isCancelled { return }
                trailLetters = count
            }
        }
        .onDisappear {
            typewriterPlayer?.stopEngine()
            typewriterPlayer = nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Game Over. Score \(score)")
    }

    private func playLetterTick() {
        if let onLetter {
            onLetter()
            return
        }
        guard let url = Glider4GameOverArtwork.typewriterSoundURL else { return }
        if typewriterPlayer == nil {
            typewriterPlayer = SoundPlayer(urlForID: { id in
                if id == 1027 { return url }
                return nil
            })
        }
        typewriterPlayer?.playResource(id: 1027, priority: 101)
    }

    private var originalCanvas: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            Text(verbatim: String(score))
                .font(.system(size: 32, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.yellow)
                .offset(x: 120, y: 42)

            if Glider4GameOverArtwork.letters.count == 7 {
                letterRow(row: 0, visibleCount: visibleLetters)
                    .offset(x: 113, y: 100)
                if !reduceMotion && trailLetters > 0 {
                    ForEach(1...20, id: \.self) { row in
                        letterRow(
                            row: row,
                            visibleCount: max(0, min(8, trailLetters - (row - 1) * 8)))
                            .offset(x: 113, y: CGFloat(100 + row * 8))
                    }
                }
            } else {
                Text("GAME OVER")
                    .font(.system(size: 36, weight: .black, design: .rounded))
                    .foregroundStyle(Color.blue)
                    .offset(x: 113, y: 100)
            }
        }
    }

    private func letterRow(row: Int, visibleCount: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(
                Array(Glider4GameOverArtwork.wordSequence.enumerated()),
                id: \.offset
            ) { index, letterIndex in
                if index < visibleCount {
                    Image(
                        decorative: Glider4GameOverArtwork.letters[letterIndex],
                        scale: 1)
                        .interpolation(.none)
                        .frame(width: 34, height: 45)
                        .offset(x: jitter(row: row, letter: index))
                } else {
                    Color.clear.frame(width: 34, height: 45)
                }
            }
        }
    }

    private func jitter(row: Int, letter: Int) -> CGFloat {
        guard row > 0 else { return 0 }
        let width = row * 2 + 1
        // Pascal offsets the current destination before each letter, so
        // the jitter accumulates across each row rather than resetting.
        return CGFloat((0...letter).reduce(0) { offset, index in
            offset + (row * 17 + index * 11) % width - row
        })
    }
}

/// The original Glider 4 victory illustration (`Glider4/images/130.png`)
/// paired with the player's final score.
struct Glider4WinScreen: View {
    let score: Int
    var houseName: String = ""

    init(score: Int, houseName: String = "") {
        self.score = score
        self.houseName = houseName
    }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 512, geo.size.height / 342)
            originalCanvas
                .frame(width: 512, height: 342)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if houseName.isEmpty {
            return "House complete! Congratulations, you have made it through the entire house. Score \(score)."
        }
        return "House complete! \(houseName). Score \(score)."
    }

    private var originalCanvas: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            if let winImage = Glider4GameOverArtwork.winImage {
                Image(decorative: winImage, scale: 1)
                    .interpolation(.none)
                    .frame(width: 512, height: 342)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Congratulations, you have made it through the entire house!")
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(Color.blue)
                }
                .padding(24)
                .frame(width: 512, height: 342, alignment: .bottomLeading)
            }

            VStack(alignment: .leading, spacing: 4) {
                if !houseName.isEmpty {
                    Text(houseName)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Text("SCORE \(score.formatted())")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.yellow)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 4))
            .offset(x: 18, y: 16)
        }
    }
}

/// Glider 4's two-page score book, including all twenty per-house rows.
struct HighScoresBoardView: View {
    let houseName: String
    let entries: [HighScoreEntry]
    var highlightedID: UUID?

    init(houseName: String, entries: [HighScoreEntry], highlightedID: UUID? = nil) {
        self.houseName = houseName
        self.entries = entries
        self.highlightedID = highlightedID
    }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 512, geo.size.height / 342)
            originalBoard
                .frame(width: 512, height: 342)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .accessibilityElement(children: .contain)
    }

    private var originalBoard: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            Text("High Scores — \(houseName)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .frame(width: 512)
                .offset(y: 7)

            scorePage(isLeftPage: true)
                .frame(width: 241, height: 302)
                .offset(x: 10, y: 30)
            scorePage(isLeftPage: false)
                .frame(width: 241, height: 302)
                .offset(x: 261, y: 30)
        }
    }

    private func scorePage(isLeftPage: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            NotebookPaper()
            VStack(spacing: 0) {
                if isLeftPage {
                    leftHeader
                } else {
                    rightHeader
                }
                ForEach(0..<HighScoreStore.maximumEntries, id: \.self) { index in
                    scoreRow(index: index, isLeftPage: isLeftPage)
                }
            }
            .offset(x: 32)
        }
    }

    private var leftHeader: some View {
        HStack(spacing: 0) {
            boardText("Rank", width: 34, alignment: .leading)
            boardText("Name", width: 113, alignment: .leading)
            boardText("Room #", width: 60, alignment: .leading)
        }
        .foregroundStyle(ScoreBookTheme.heading)
        .frame(height: 36, alignment: .bottom)
    }

    private var rightHeader: some View {
        HStack(spacing: 0) {
            boardText("Score", width: 58, alignment: .leading)
            boardText("Room Name", width: 149, alignment: .leading)
        }
        .foregroundStyle(ScoreBookTheme.heading)
        .frame(height: 36, alignment: .bottom)
    }

    private func scoreRow(index: Int, isLeftPage: Bool) -> some View {
        ZStack {
            if index < entries.count, entries[index].id == highlightedID {
                ScoreBookTheme.highlight
            }
            if index < entries.count {
                let entry = entries[index]
                if isLeftPage {
                    HStack(spacing: 0) {
                        boardText("\(index + 1)", width: 34, alignment: .leading)
                        boardText(entry.playerName, width: 113, alignment: .leading)
                        boardText(roomMarker(entry), width: 60, alignment: .leading)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(rowAccessibilityLabel(rank: index + 1, entry: entry))
                } else {
                    HStack(spacing: 0) {
                        boardText("\(entry.score)", width: 58, alignment: .leading)
                        boardText(entry.roomName, width: 149, alignment: .leading)
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(Color.black)
        .frame(width: 207, height: 13)
    }

    private func rowAccessibilityLabel(rank: Int, entry: HighScoreEntry) -> String {
        if entry.completedHouse {
            return "Rank \(rank), \(entry.playerName), \(entry.score) points, completed the house."
        }
        if entry.roomsReached > 0 {
            return "Rank \(rank), \(entry.playerName), \(entry.score) points, room \(entry.roomsReached), \(entry.roomName)."
        }
        return "Rank \(rank), \(entry.playerName), \(entry.score) points, \(entry.roomName)."
    }

    private func roomMarker(_ entry: HighScoreEntry) -> String {
        if entry.completedHouse {
            return "+"
        }
        if entry.roomsReached <= 0 {
            return "—"
        }
        return "\(entry.roomsReached)"
    }

    private func boardText(
        _ text: String, width: CGFloat, alignment: Alignment
    ) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .medium, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(width: width, height: 13, alignment: alignment)
    }
}

private struct NotebookPaper: View {
    var body: some View {
        Canvas { context, size in
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(ScoreBookTheme.paper))
            context.stroke(
                Path(CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)),
                with: .color(Color.black), lineWidth: 1)

            for row in 0...20 {
                let y = CGFloat(35 + row * 13)
                var rule = Path()
                rule.move(to: CGPoint(x: 1, y: y))
                rule.addLine(to: CGPoint(x: size.width - 2, y: y))
                context.stroke(rule, with: .color(ScoreBookTheme.rule), lineWidth: 0.7)
            }

            var margin = Path()
            margin.move(to: CGPoint(x: 30, y: 1))
            margin.addLine(to: CGPoint(x: 30, y: size.height - 1))
            context.stroke(margin, with: .color(ScoreBookTheme.margin), lineWidth: 1)

            for y in [30, 60, 145, 230, 260] {
                let hole = CGRect(x: 10, y: y, width: 12, height: 12)
                context.fill(Path(ellipseIn: hole), with: .color(Color.black))
            }
        }
    }
}

private enum ScoreBookTheme {
    static let paper = Color(red: 0.97, green: 0.96, blue: 0.87)
    static let rule = Color(red: 0.28, green: 0.78, blue: 0.92).opacity(0.65)
    static let margin = Color(red: 0.74, green: 0.25, blue: 0.82)
    static let heading = Color(red: 0.85, green: 0.12, blue: 0.12)
    static let highlight = Color.yellow.opacity(0.55)
}
