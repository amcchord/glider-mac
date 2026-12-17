import CryptoKit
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

        // Preserve the single best score stored by earlier builds using a
        // stable deterministic ID so SwiftUI lists keep row identity.
        let legacy = defaults.integer(forKey: legacyKey(for: houseName))
        if legacy > 0 {
            return [HighScoreEntry(
                id: deterministicUUID(for: "legacy-score-\(houseName)"),
                playerName: lastPlayerName(defaults: defaults),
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
            // Never clobber a remembered player name with "Player" while
            // backspacing an input field to empty before typing a new name.
            if !trimmed.isEmpty {
                defaults.set(name, forKey: playerNameKey)
            }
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
        defaults.removeObject(forKey: seededKey(for: houseName))
    }

    static func copyLegacyBoard(from old: String, to new: String, defaults: UserDefaults) {
        guard entries(for: new, defaults: defaults).isEmpty else { return }
        let board = entries(for: old, defaults: defaults)
        guard !board.isEmpty else { return }
        save(board, for: new, defaults: defaults)
    }

    /// A retired alias can have real player runs alongside identical seeded
    /// rows. The seed UUID includes the former title; compare those rows using
    /// the new title's deterministic IDs before combining the two boards.
    static func mergeRetiredBoard(from old: String, into new: String, defaults: UserDefaults) {
        let previous = entries(for: old, defaults: defaults)
        guard !previous.isEmpty else { return }
        var merged = entries(for: new, defaults: defaults)
        for var entry in previous {
            if let slot = Int(exactly: entry.recordedAt.timeIntervalSince1970),
               (0..<maximumEntries).contains(slot), entry.id == seedID(for: old, slot: slot, score: entry.score) {
                entry.id = seedID(for: new, slot: slot, score: entry.score)
            }
            if !merged.contains(where: { $0.id == entry.id }) { merged.append(entry) }
        }
        save(Array(ranked(merged).prefix(maximumEntries)), for: new, defaults: defaults)
    }

    /// Seeds the classic built-in `hiScores` rows stored inside a Glider 4
    /// house file when the user has no board yet for that house.
    static func seedGlider4ScoresIfNeeded(
        from sourceURL: URL,
        for houseName: String,
        defaults: UserDefaults = .standard
    ) {
        guard defaults.data(forKey: boardKey(for: houseName)) == nil,
              defaults.integer(forKey: legacyKey(for: houseName)) == 0,
              !defaults.bool(forKey: seededKey(for: houseName)) else {
            return
        }
        guard let data = try? Data(contentsOf: sourceURL, options: .mappedIfSafe),
              Glider4Importer.looksLikeGlider4House(data) else { return }
        let seeded = parseGlider4Scores(from: data, houseKey: houseName)
        if !seeded.isEmpty { save(seeded, for: houseName, defaults: defaults) }
        defaults.set(true, forKey: seededKey(for: houseName))
    }

    /// Parses the 20 classic Glider 4 high-score rows from a 13,830-byte file.
    static func parseGlider4Scores(from data: Data, houseKey: String) -> [HighScoreEntry] {
        guard Glider4Importer.looksLikeGlider4House(data) else { return [] }
        var reader = BinaryReader(data)
        do {
            _ = try reader.s16()  // version
            _ = try reader.s16()  // numberOfRooms
            _ = try reader.s32()  // timeStamp
            var scores: [Int] = []
            for _ in 0..<20 {
                scores.append(Int(try reader.s32()))
            }
            var levels: [Int] = []
            for _ in 0..<20 {
                levels.append(Int(try reader.s16()))
            }
            var names: [String] = []
            for _ in 0..<20 {
                names.append(decodePascal24(try reader.bytes(26)))
            }
            var rooms: [String] = []
            for _ in 0..<20 {
                rooms.append(decodePascal24(try reader.bytes(26)))
            }

            var entries: [HighScoreEntry] = []
            for slot in 0..<20 {
                let score = scores[slot]
                guard score > 0 else { continue }
                let level = levels[slot]
                let completed = level == 0
                var name = names[slot].trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty {
                    name = "Player"
                }
                name = String(name.prefix(24))
                var room = rooms[slot].trimmingCharacters(in: .whitespacesAndNewlines)
                if room.isEmpty {
                    if completed {
                        room = "Completed the House"
                    } else {
                        room = "Room \(max(1, level))"
                    }
                }
                entries.append(HighScoreEntry(
                    id: seedID(for: houseKey, slot: slot, score: score),
                    playerName: name,
                    score: score,
                    roomsReached: max(0, level),
                    roomName: room,
                    completedHouse: completed,
                    recordedAt: Date(timeIntervalSince1970: Double(slot))))
            }
            return Array(ranked(entries).prefix(maximumEntries))
        } catch {
            return []
        }
    }

    private static func decodePascal24(_ bytes: [UInt8]) -> String {
        guard !bytes.isEmpty else { return "" }
        let length = min(Int(bytes[0]), min(24, bytes.count - 1))
        guard length > 0 else { return "" }
        return String(bytes: bytes[1...length], encoding: .macOSRoman) ?? ""
    }

    private static func seedID(for houseKey: String, slot: Int, score: Int) -> UUID {
        deterministicUUID(for: "glider4-seed-\(houseKey)-\(slot)-\(score)")
    }

    private static func deterministicUUID(for seed: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(seed.utf8)))
        var bytes: uuid_t = (
            digest[0], digest[1], digest[2], digest[3],
            digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11],
            digest[12], digest[13], digest[14], digest[15]
        )
        bytes.6 = (bytes.6 & 0x0F) | 0x50
        bytes.8 = (bytes.8 & 0x3F) | 0x80
        return UUID(uuid: bytes)
    }

    private static let playerNameKey = "highScorePlayerName"

    private static func boardKey(for houseName: String) -> String {
        "highScoreBoard-\(houseName)"
    }

    private static func legacyKey(for houseName: String) -> String {
        "highScores-\(houseName)"
    }

    private static func seededKey(for houseName: String) -> String {
        "highScoreSeeded-\(houseName)"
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
