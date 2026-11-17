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
    var enteredRect: QDRect?
    var g4EntranceSide: Int?
    var g4EnteredLeft: Bool?
    var g4LoopsThruRoom: Int?
    var runID: UUID?
    var automatic: Bool?
}

struct SavedGameStore {
    static let standard = Self(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glider", isDirectory: true)
            .appendingPathComponent("SavedGames", isDirectory: true))
    let directory: URL

    private func url(for houseName: String) -> URL {
        let safe = houseName.replacingOccurrences(of: "/", with: "-")
        return directory.appendingPathComponent("\(safe).glidergame.json")
    }

    func hasSave(for houseName: String) -> Bool {
        load(houseName: houseName) != nil
    }

    /// Earlier versions used just the display title for an external house.
    /// A title alone cannot establish ownership. Compare the house with
    /// visit flags and switch/item state reset, and leave the old file alone.
    func adoptLegacySave(for bundle: HouseBundle, house: House, defaults: UserDefaults) {
        let key = bundle.storageKey
        guard bundle.persistenceID != nil, key != bundle.name,
              !defaults.bool(forKey: "migratedSave-" + key),
              !FileManager.default.fileExists(atPath: url(for: key).path),
              let legacy = load(houseName: bundle.name),
              !(AssetStore.bundledHouses + AssetStore.bundledGlider4Houses).contains(where: {
                  $0.name.caseInsensitiveCompare(bundle.name) == .orderedSame
              }) else { return }
        func normalized(_ input: House) -> House {
            let runtime = HouseRuntime(house: input)
            runtime.setObjectsToDefaults(isPlayMusicGame: false)
            for i in runtime.house.rooms.indices { runtime.house.rooms[i].rawObjectSlots = [] }
            return runtime.house
        }
        guard normalized(legacy.house) == normalized(house) else { return }
        do {
            try save(legacy, houseName: key)
            HighScoreStore.copyLegacyBoard(from: bundle.name, to: key, defaults: defaults)
            if defaults.string(forKey: "lastPlayedHouse") == bundle.name {
                defaults.set(key, forKey: "lastPlayedHouse")
            }
            defaults.set(true, forKey: "migratedSave-" + key)
        } catch {
            // Read-only or full disk: the original is untouched. Try again on next open.
            return
        }
    }

    func save(_ state: SavedGameState, houseName: String) throws {
        guard Self.isUsable(state) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(state)
        try data.write(to: url(for: houseName), options: .atomic)
    }

    func load(houseName: String) -> SavedGameState? {
        guard let data = try? Data(contentsOf: url(for: houseName)),
              let state = try? JSONDecoder().decode(SavedGameState.self, from: data),
              Self.isUsable(state) else { return nil }
        return state
    }

    /// A finished flight should no longer appear under Continue. Explicit
    /// checkpoints, earlier builds' saves, and a different run are kept.
    func retireAutosave(houseName: String, runID: UUID) -> Bool {
        guard let state = load(houseName: houseName), state.automatic == true, state.runID == runID else { return false }
        do {
            try FileManager.default.removeItem(at: url(for: houseName))
            return true
        } catch {
            return false
        }
    }

    private static func isUsable(_ state: SavedGameState) -> Bool {
        let rooms = state.house.rooms
        return rooms.indices.contains(state.roomNumber)
            && Int(rooms[state.roomNumber].suite) != GC.roomIsEmpty
            && rooms.allSatisfy { $0.objects.count == Room.maxObjects && $0.tiles.count == Room.numTiles }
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
                guard upgraded.rooms[roomIndex].objects.indices.contains(slot),
                      let savedObject = savedRoom.objects[slot],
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
