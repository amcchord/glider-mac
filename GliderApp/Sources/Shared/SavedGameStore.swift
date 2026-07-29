import Foundation

/// A modern saved game: the full house state (object states and visited
/// flags included) plus the player's progress, stored as JSON per house.
struct SavedGameState: Codable {
    var house: House
    var roomNumber: Int
    var gliderDest: QDRect
    var facingRight: Bool
    var score: Int
    var mortals: Int
    var battery: Int
    var bands: Int
    var foil: Int
    var starsRemaining: Int
    /// Optional so saved games written before practice continues still load.
    var highScoreEligible: Bool?
}

enum SavedGameStore {
    private static func directory() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glider", isDirectory: true)
            .appendingPathComponent("SavedGames", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func url(for houseName: String) -> URL {
        let safe = houseName.replacingOccurrences(of: "/", with: "-")
        return directory().appendingPathComponent("\(safe).glidergame.json")
    }

    static func hasSave(for houseName: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: houseName).path)
    }

    static func save(_ state: SavedGameState, houseName: String) throws {
        let data = try JSONEncoder().encode(state)
        try data.write(to: url(for: houseName))
    }

    static func load(houseName: String) -> SavedGameState? {
        guard let data = try? Data(contentsOf: url(for: houseName)) else { return nil }
        return try? JSONDecoder().decode(SavedGameState.self, from: data)
    }

    static func delete(houseName: String) {
        try? FileManager.default.removeItem(at: url(for: houseName))
    }
}
