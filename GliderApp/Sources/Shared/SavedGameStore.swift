import Foundation

/// The picker and full restore decode the same player fields. Only the
/// house payload differs: a room index for browsing, a full house for play.
struct SavedFlight<HouseContents: Decodable>: Decodable {
    var house: HouseContents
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

    var facingLeft: Bool { !facingRight }

    fileprivate var hasValidProgress: Bool {
        // Leave room for arithmetic on the next frame. Energy, unlike other
        // inventory, is negative while the glider is using helium.
        let counters = [mortals, bands, foil, starsRemaining, g4LoopsThruRoom ?? 0]
        return counters.allSatisfy { $0 >= 0 && Int32(exactly: $0) != nil }
            && Int32(exactly: battery) != nil && Int32(exactly: score) != nil
            && (0...4).contains(g4EntranceSide ?? 0)
    }
}

extension SavedFlight: Encodable where HouseContents: Encodable {}
typealias SavedGameState = SavedFlight<House>

struct SavedGameStore {
    static let standard: SavedGameStore = {
        #if os(tvOS)
        // tvOS allows local files only in purgeable storage.
        let location = FileManager.SearchPathDirectory.cachesDirectory
        #else
        let location = FileManager.SearchPathDirectory.applicationSupportDirectory
        #endif
        let directory = FileManager.default.urls(for: location, in: .userDomainMask)[0]
            .appendingPathComponent("Glider", isDirectory: true)
            .appendingPathComponent("SavedGames", isDirectory: true)
        let store = SavedGameStore(directory: directory)
        store.recoverRetiredBundledHouse(defaults: .standard)
        return store
    }()
    let directory: URL

    /// Lightweight metadata projection used by `hasSave` so existence and
    /// validity checks avoid decoding thousands of room objects on the main thread.
    private struct HouseHeader: Decodable {
        let rooms: [RoomHeader]

        struct RoomHeader: Decodable {
            let suite: Int16
            private enum CodingKeys: CodingKey { case suite, objects, tiles }

            init(from decoder: Decoder) throws {
                let fields = try decoder.container(keyedBy: CodingKeys.self)
                suite = try fields.decode(Int16.self, forKey: .suite)
                guard try fields.nestedUnkeyedContainer(forKey: .tiles).count == Room.numTiles,
                      try fields.nestedUnkeyedContainer(forKey: .objects).count == Room.maxObjects else {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
        }
    }

    private func url(for houseName: String) -> URL {
        var safe = houseName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "-")
        if safe.isEmpty || safe.hasPrefix(".") {
            safe = "_" + safe
        }
        return directory.appendingPathComponent("\(safe).glidergame.json")
    }

    func hasSave(for houseName: String) -> Bool {
        let path = url(for: houseName)
        guard FileManager.default.fileExists(atPath: path.path),
              let data = try? Data(contentsOf: path, options: .mappedIfSafe),
              let header = try? JSONDecoder().decode(SavedFlight<HouseHeader>.self, from: data) else {
            return false
        }
        guard header.hasValidProgress,
              header.house.rooms.indices.contains(header.roomNumber),
              Int(header.house.rooms[header.roomNumber].suite) != GC.roomIsEmpty else {
            return false
        }
        return true
    }

    /// The preferred flight may have ended, or its house may no longer be
    /// installed. In that case offer the most recently saved remaining house.
    func pickerState(for houses: [HouseBundle], defaults: UserDefaults = .standard)
        -> (savedKeys: Set<String>, continueHouse: HouseBundle?) {
        let saved = houses.filter { hasSave(for: $0.storageKey) }
        let keys = Set(saved.map(\.storageKey))
        if let preferred = defaults.string(forKey: "lastPlayedHouse"),
           let match = saved.first(where: { $0.storageKey == preferred }) {
            return (keys, match)
        }
        let dated = saved.map { house in
            let values = try? url(for: house.storageKey).resourceValues(forKeys: [.contentModificationDateKey])
            return (house, values?.contentModificationDate ?? Date.distantPast)
        }
        return (keys, dated.max { $0.1 < $1.1 }?.0)
    }

    func removeSave(for houseName: String) {
        try? FileManager.default.removeItem(at: url(for: houseName))
    }

    /// Version 1.6 removed the redundant first part from the bundle. Its
    /// original file and score board stay untouched for older app versions.
    func recoverRetiredBundledHouse(defaults: UserDefaults) {
        let title = "House of the Rising Sun"
        let oldTitle = title + " 1"
        let marker = "migratedSave-" + oldTitle
        guard !defaults.bool(forKey: marker) else { return }
        let legacyExists = FileManager.default.fileExists(atPath: url(for: oldTitle).path)
        guard legacyExists || !HighScoreStore.entries(for: oldTitle, defaults: defaults).isEmpty else { return }
        if legacyExists, !FileManager.default.fileExists(atPath: url(for: title).path) {
            guard let old = load(houseName: oldTitle),
                  let raw = AssetStore.bundledGlider4Houses.first(where: { $0.name == title }),
                  let parts = try? Glider4Bundle.sourceFiles(startingAt: raw.url),
                  let current = try? Glider4Importer.importHouse(parts.map(\.data), name: title),
                  Self.housesMatchForLegacyAdoption(old.house, current: current) else { return }
            do { try save(old, houseName: title) }
            catch { return } // Retry on next launch; the original is still intact.
            if let id = defaults.string(forKey: "finishedCheckpoint-" + oldTitle) {
                defaults.set(id, forKey: "finishedCheckpoint-" + title)
            }
        }
        HighScoreStore.mergeRetiredBoard(from: oldTitle, into: title, defaults: defaults)
        if defaults.string(forKey: "lastPlayedHouse") == oldTitle, hasSave(for: title) {
            defaults.set(title, forKey: "lastPlayedHouse")
        }
        defaults.set(true, forKey: marker)
    }

    /// Earlier versions used just the display title for an external house.
    /// A title alone cannot establish ownership. Compare the house with
    /// visit flags and switch/item state reset (or Glider 4 room signatures
    /// after an importer upgrade), and leave the old file alone.
    func adoptLegacySave(for bundle: HouseBundle, house: House, defaults: UserDefaults) {
        let key = bundle.storageKey
        guard bundle.persistenceID != nil, key != bundle.name,
              !defaults.bool(forKey: "migratedSave-" + key),
              !FileManager.default.fileExists(atPath: url(for: key).path),
              !(AssetStore.bundledHouses + AssetStore.bundledGlider4Houses).contains(where: {
                  $0.name.caseInsensitiveCompare(bundle.name) == .orderedSame
              }) else { return }

        if let legacy = load(houseName: bundle.name) {
            guard Self.housesMatchForLegacyAdoption(legacy.house, current: house) else { return }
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
            return
        }

        // Score-only legacy imports (no active save file): adopt their board
        // when at least one entry plausibly belongs to this house.
        let legacyBoard = HighScoreStore.entries(for: bundle.name, defaults: defaults)
        guard !legacyBoard.isEmpty else { return }
        let roomNames = Set(house.rooms.map { $0.name.string.lowercased() })
        let plausible = legacyBoard.contains { entry in
            entry.completedHouse
                || entry.roomName == "Earlier Run"
                || entry.roomName.isEmpty
                || roomNames.contains(entry.roomName.lowercased())
        }
        guard plausible else { return }
        HighScoreStore.copyLegacyBoard(from: bundle.name, to: key, defaults: defaults)
        if defaults.string(forKey: "lastPlayedHouse") == bundle.name {
            defaults.set(key, forKey: "lastPlayedHouse")
        }
        defaults.set(true, forKey: "migratedSave-" + key)
    }

    private static func housesMatchForLegacyAdoption(_ legacy: House, current: House) -> Bool {
        func normalized(_ input: House) -> House {
            let runtime = HouseRuntime(house: input)
            runtime.setObjectsToDefaults(isPlayMusicGame: false)
            for i in runtime.house.rooms.indices { runtime.house.rooms[i].rawObjectSlots = [] }
            return runtime.house
        }
        if normalized(legacy) == normalized(current) {
            return true
        }
        // An upgraded Glider4Importer may refine converted object slots or
        // include continuation rooms while preserving the original rooms/names.
        guard !legacy.rooms.isEmpty,
              current.rooms.count >= legacy.rooms.count else {
            return false
        }
        let legacyIsG4 = legacy.rooms.allSatisfy { (3000...3009).contains($0.background) }
        let currentIsG4 = current.rooms.allSatisfy { (3000...3009).contains($0.background) }
        guard legacyIsG4 && currentIsG4 else { return false }
        for index in legacy.rooms.indices {
            if legacy.rooms[index].name != current.rooms[index].name {
                return false
            }
        }
        return true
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

    static func isUsable(_ state: SavedGameState) -> Bool {
        guard state.hasValidProgress else { return false }
        let rooms = state.house.rooms
        return rooms.indices.contains(state.roomNumber)
            && Int(rooms[state.roomNumber].suite) != GC.roomIsEmpty
            && rooms.allSatisfy { $0.objects.count == Room.maxObjects && $0.tiles.count == Room.numTiles }
    }

    /// Before 1.6 an opened Part 2 could be saved as a standalone house.
    /// Match the complete suffix, not just a common first-room name, before
    /// rebasing its checkpoint onto the full chain and shared room metadata.
    static func realignContinuation(_ state: inout SavedGameState, using current: House,
                                    metadata: [Glider4Importer.RoomMetadata]) {
        let count = state.house.rooms.count
        let offset = current.rooms.count - count
        guard offset > 0, metadata.indices.contains(offset), metadata[offset].localRoomNumber == 1 else { return }
        func matches(_ a: Room, _ b: Room) -> Bool {
            a.name == b.name && a.background == b.background && a.tiles == b.tiles
        }
        guard !current.rooms.prefix(count).elementsEqual(state.house.rooms, by: matches),
              current.rooms.suffix(count).elementsEqual(state.house.rooms, by: matches) else { return }
        state.house.rooms.insert(contentsOf: current.rooms.prefix(offset), at: 0)
        state.roomNumber += offset
    }

    /// Carries mutable room/object state from a saved house onto the current
    /// on-disk house topology. Structural transports come from the current
    /// house so corrected links are not overwritten by older saved copies.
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
                case let (.transport(p, tall, where_, who, wide), .transport(oldP, _, _, _, oldWide))
                    where currentObject.what == ObjectWhat.deluxeTrans && p == oldP:
                    let oldInitial = UInt8((Int(oldWide) & 0xF0) >> 4)
                    let oldState = UInt8(Int(oldWide) & 0x0F)
                    let newInitial = UInt8((Int(wide) & 0xF0) >> 4)
                    let restored = restoredState(oldState, oldInitial, newInitial)
                    let mergedWide = UInt8((Int(wide) & 0xF0) | (Int(restored) & 0x0F))
                    currentObject.data = .transport(topLeft: p, tall: tall, where_: where_, who: who, wide: mergedWide)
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
