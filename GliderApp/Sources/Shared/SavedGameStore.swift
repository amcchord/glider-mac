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

    /// Carries mutable room/object state from an older converted house into
    /// a newer topology. Structural transports come from the new house so
    /// corrected links are not overwritten by a saved conversion bug.
    static func upgradeHouseState(_ saved: House, using current: House) -> House {
        guard current.rooms.count >= saved.rooms.count,
              current.rooms.first?.name == saved.rooms.first?.name else {
            return saved
        }

        var upgraded = current
        for roomIndex in saved.rooms.indices {
            let savedRoom = saved.rooms[roomIndex]
            guard savedRoom.name == upgraded.rooms[roomIndex].name else { continue }
            upgraded.rooms[roomIndex].visited = savedRoom.visited
            for slot in savedRoom.objects.indices {
                guard let savedObject = savedRoom.objects[slot],
                      var currentObject = upgraded.rooms[roomIndex].objects[slot],
                      savedObject.what == currentObject.what else {
                    continue
                }
                // Preserve progress, not old conversion geometry or links.
                // A corrected initial state wins if the old object was
                // still at its old default (e.g. formerly always-on shredders).
                func restoredState(_ state: UInt8, _ oldInitial: UInt8, _ newInitial: UInt8) -> UInt8 {
                    if state == oldInitial { return newInitial }
                    return state
                }
                switch (currentObject.data, savedObject.data) {
                case let (.blower(p, d, initial, _, vector, tall), .blower(oldP, _, oldInitial, state, _, _)) where p == oldP:
                    currentObject.data = .blower(topLeft: p, distance: d, initial: initial,
                        state: restoredState(state, oldInitial, initial), vector: vector, tall: tall)
                case let (.bonus(p, length, points, _, initial), .bonus(oldP, _, _, state, oldInitial)) where p == oldP:
                    currentObject.data = .bonus(topLeft: p, length: length, points: points,
                        state: restoredState(state, oldInitial, initial), initial: initial)
                case let (.light(p, length, b0, b1, initial, _), .light(oldP, _, _, _, oldInitial, state)) where p == oldP:
                    currentObject.data = .light(topLeft: p, length: length, byte0: b0, byte1: b1,
                        initial: initial, state: restoredState(state, oldInitial, initial))
                case let (.appliance(p, height, b0, delay, initial, _), .appliance(oldP, _, _, _, oldInitial, state)) where p == oldP:
                    currentObject.data = .appliance(topLeft: p, height: height, byte0: b0, delay: delay,
                        initial: initial, state: restoredState(state, oldInitial, initial))
                case let (.enemy(p, length, delay, b0, initial, _), .enemy(oldP, _, _, _, oldInitial, state)) where p == oldP:
                    currentObject.data = .enemy(topLeft: p, length: length, delay: delay, byte0: b0,
                        initial: initial, state: restoredState(state, oldInitial, initial))
                default:
                    break
                }
                upgraded.rooms[roomIndex].objects[slot] = currentObject
            }
            upgraded.rooms[roomIndex].objectsDidChange()
        }
        return upgraded
    }
}
