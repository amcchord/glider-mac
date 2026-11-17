import Foundation

/// One row of the original Glider 4-style per-house score book.
struct HighScoreEntry: Codable, Equatable, Identifiable {
    var id: UUID
    var playerName: String
    var score: Int
    var roomsReached: Int
    var roomName: String
    var completedHouse: Bool
    var recordedAt: Date
}

struct HighScoreRecordResult {
    var entries: [HighScoreEntry]
    var insertedID: UUID
    var rank: Int
}

/// Persists the best twenty runs for each house. Glider 4 wrote these rows
/// back into the house file; modern app storage keeps imported houses
/// immutable while preserving the same per-house behavior.
enum HighScoreStore {
    static let maximumEntries = 20

    static func entries(
        for houseName: String, defaults: UserDefaults = .standard
    ) -> [HighScoreEntry] {
        if let data = defaults.data(forKey: boardKey(for: houseName)),
           let decoded = try? JSONDecoder().decode([HighScoreEntry].self, from: data) {
            return ranked(decoded)
        }

        // Preserve the single best score stored by earlier builds.
        let legacy = defaults.integer(forKey: legacyKey(for: houseName))
        if legacy > 0 {
            return [HighScoreEntry(
                id: UUID(), playerName: lastPlayerName(defaults: defaults),
                score: legacy, roomsReached: 0, roomName: "Earlier Run",
                completedHouse: false, recordedAt: .distantPast)]
        }
        return []
    }

    static func record(
        score: Int,
        roomsReached: Int,
        roomName: String,
        completedHouse: Bool,
        for houseName: String,
        defaults: UserDefaults = .standard,
        runID: UUID = UUID()
    ) -> HighScoreRecordResult? {
        guard score > 0 else { return nil }
        var current = entries(for: houseName, defaults: defaults)
        guard !current.contains(where: { $0.id == runID }) else { return nil }
        if current.count >= maximumEntries,
           let last = current.last,
           score <= last.score {
            return nil
        }

        let entry = HighScoreEntry(
            id: runID,
            playerName: lastPlayerName(defaults: defaults),
            score: score,
            roomsReached: roomsReached,
            roomName: roomName,
            completedHouse: completedHouse,
            recordedAt: Date())
        current.append(entry)
        current = Array(ranked(current).prefix(maximumEntries))
        guard let rank = current.firstIndex(where: { $0.id == entry.id }) else { return nil }
        save(current, for: houseName, defaults: defaults)
        defaults.set(max(score, defaults.integer(forKey: legacyKey(for: houseName))),
                     forKey: legacyKey(for: houseName))
        return HighScoreRecordResult(entries: current, insertedID: entry.id, rank: rank)
    }

    static func rename(
        _ id: UUID,
        to proposedName: String,
        for houseName: String,
        defaults: UserDefaults = .standard
    ) -> [HighScoreEntry] {
        var current = entries(for: houseName, defaults: defaults)
        let trimmed = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        var name = trimmed
        if name.isEmpty {
            name = "Player"
        }
        name = String(name.prefix(24))
        if let index = current.firstIndex(where: { $0.id == id }) {
            current[index].playerName = name
            save(current, for: houseName, defaults: defaults)
            defaults.set(name, forKey: playerNameKey)
        }
        return current
    }

    static func lastPlayerName(defaults: UserDefaults = .standard) -> String {
        let stored = defaults.string(forKey: playerNameKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let stored, !stored.isEmpty {
            return String(stored.prefix(24))
        }
        return "Player"
    }

    static func ranked(_ entries: [HighScoreEntry]) -> [HighScoreEntry] {
        entries.sorted { left, right in
            if left.score != right.score {
                return left.score > right.score
            }
            return left.recordedAt < right.recordedAt
        }
    }

    static func removeBoard(
        for houseName: String, defaults: UserDefaults = .standard
    ) {
        defaults.removeObject(forKey: boardKey(for: houseName))
        defaults.removeObject(forKey: legacyKey(for: houseName))
    }

    static func copyLegacyBoard(from old: String, to new: String, defaults: UserDefaults) {
        guard entries(for: new, defaults: defaults).isEmpty else { return }
        let board = entries(for: old, defaults: defaults)
        guard !board.isEmpty else { return }
        save(board, for: new, defaults: defaults)
    }

    private static let playerNameKey = "highScorePlayerName"

    private static func boardKey(for houseName: String) -> String {
        "highScoreBoard-\(houseName)"
    }

    private static func legacyKey(for houseName: String) -> String {
        "highScores-\(houseName)"
    }

    private static func save(
        _ entries: [HighScoreEntry],
        for houseName: String,
        defaults: UserDefaults
    ) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: boardKey(for: houseName))
    }
}
