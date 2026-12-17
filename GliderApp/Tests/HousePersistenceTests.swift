import CryptoKit
import XCTest

@testable import Glider

final class HousePersistenceTests: XCTestCase {
    private var scratch: URL!
    private var defaults: UserDefaults!
    private let suite = "GliderTests.HousePersistence." + UUID().uuidString
    private let fm = FileManager.default
    private var library: ImportedHouseLibrary { ImportedHouseLibrary(directory: scratch.appendingPathComponent("library")) }
    private var saves: SavedGameStore { SavedGameStore(directory: scratch.appendingPathComponent("saves")) }

    override func setUpWithError() throws {
        scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try fm.removeItem(at: scratch)
    }

    private func pro(_ name: String) throws -> HouseBundle {
        try XCTUnwrap(AssetStore.bundledHouses.first { $0.name == name })
    }

    private func classic() throws -> HouseBundle {
        try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House" })
    }

    func testImportsAreDurableDeduplicatedAndDoNotOverwriteNamesakes() throws {
        let source = scratch.appendingPathComponent("Slumberland.gliderhouse")
        try fm.copyItem(at: pro("Slumberland").houseDataURL, to: source)
        let first = try library.importHouse(at: source)
        XCTAssertNotEqual(first.storageKey, "Slumberland", "Do not share the bundled house's score board.")
        XCTAssertEqual(try library.importHouse(at: source).storageKey, first.storageKey)
        try Data(contentsOf: pro("Fun House").houseDataURL).write(to: source, options: .atomic)
        let second = try library.importHouse(at: source)
        XCTAssertNotEqual(first.storageKey, second.storageKey)
        XCTAssertNotEqual(first.name, second.name)
        try Data("Not a house".utf8).write(to: source, options: .atomic)
        XCTAssertThrowsError(try library.importHouse(at: source))
        try fm.removeItem(at: source)
        XCTAssertEqual(library.houses.count, 2)
        XCTAssertEqual(try Data(contentsOf: first.houseDataURL), try Data(contentsOf: pro("Slumberland").houseDataURL))
        XCTAssertEqual(try Data(contentsOf: second.houseDataURL), try Data(contentsOf: pro("Fun House").houseDataURL))
        let session = try XCTUnwrap(GameSession(bundle: first, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.play.theScore = 721
        session.beginPlay()
        XCTAssertTrue(session.saveGame())
        session.quitGame()
        XCTAssertEqual(session.highScore, 721)
        let other = try XCTUnwrap(GameSession(bundle: second, savedGames: saves, defaults: defaults))
        XCTAssertEqual(other.highScore, 0)
        XCTAssertFalse(other.hasSavedGame)
        XCTAssertEqual(defaults.string(forKey: "lastPlayedHouse"), first.storageKey)
    }

    func testClassicImportPreservesChainAndUsesIndependentConversionDirectories() throws {
        let original = try classic()
        let imported = try library.importHouse(at: original.url)
        let converted = imported.resolvingGlider4()
        let second = imported.resolvingGlider4()
        XCTAssertNotEqual(converted.url, second.url)
        XCTAssertEqual(converted.storageKey, imported.storageKey)
        XCTAssertTrue(fm.fileExists(atPath: converted.url.appendingPathComponent("glider4.json").path))
        XCTAssertEqual(try Glider4Bundle.sourceFiles(startingAt: imported.url).count, 2)
        XCTAssertGreaterThan(try HouseFile.read(Data(contentsOf: converted.houseDataURL)).rooms.count, 30)
    }

    func testEveryLinkedPartUsesOneLibraryEntryAndTheOriginalScoreSource() throws {
        let bundled = AssetStore.bundledGlider4Houses
        let roots = AssetStore.startingGlider4Houses(from: bundled)
        var reached = Set<URL>()
        for root in roots {
            let parts = try Glider4Bundle.sourceFiles(startingAt: root.url, requireContinuations: true)
            // Open a continuation before the first file, including Glass House
            // whose second file calls its first file "Glass House 1".
            let last = try XCTUnwrap(parts.last)
            let installed = try library.importHouse(at: last.url)
            XCTAssertEqual(installed.url.lastPathComponent, root.url.lastPathComponent)
            XCTAssertEqual(installed.resolvingGlider4().originalSourceURL?.lastPathComponent,
                           root.url.lastPathComponent)
            for part in parts {
                reached.insert(part.url)
                let same = try library.importHouse(at: part.url)
                XCTAssertEqual(same.storageKey, installed.storageKey, part.url.lastPathComponent)
                XCTAssertEqual(same.name, installed.name)
            }
        }
        XCTAssertEqual(reached, Set(bundled.map(\.url)))
        XCTAssertEqual(library.houses.count, roots.count)
    }

    func testClassicContinuationWithoutFirstFileDoesNotInstallAFalseFinish() throws {
        let parts = try Glider4Bundle.sourceFiles(startingAt: classic().url)
        let second = scratch.appendingPathComponent(parts[1].url.lastPathComponent)
        try parts[1].data.write(to: second)
        XCTAssertThrowsError(try library.importHouse(at: second)) { error in
            guard case HouseImportIssue.missingContinuation("The House") = error else {
                return XCTFail("Expected missing first part, got \(error)")
            }
        }
        XCTAssertTrue(library.houses.isEmpty)
    }

    func testExistingContinuationImportKeepsItsIdentityNameAndProgress() throws {
        let parts = try Glider4Bundle.sourceFiles(startingAt: classic().url)
        let secondName = parts[1].url.lastPathComponent
        // Reconstruct the 1.6 catalog key: selected filename, then sorted
        // path / content-digest pairs. No original import is modified.
        var bytes = Data((secondName + "\0").utf8)
        for part in parts.sorted(by: { $0.url.lastPathComponent < $1.url.lastPathComponent }) {
            bytes.append(Data((part.url.lastPathComponent + "\0").utf8))
            bytes.append(contentsOf: SHA256.hash(data: part.data))
        }
        let id = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let entry = library.directory.appendingPathComponent(id)
        let files = entry.appendingPathComponent("source")
        try fm.createDirectory(at: files, withIntermediateDirectories: true)
        for part in parts {
            try part.data.write(to: files.appendingPathComponent(part.url.lastPathComponent))
        }
        let record = ["title": "My old house", "file": secondName]
        try JSONEncoder().encode(record).write(to: entry.appendingPathComponent("record.json"))
        let old = try XCTUnwrap(library.houses.first)
        let session = try XCTUnwrap(GameSession(bundle: old.resolvingGlider4(), savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        session.play.theScore = 92
        XCTAssertTrue(session.saveGame())
        session.togglePause()

        let installed = try library.importHouse(at: parts[0].url)
        XCTAssertEqual(installed.storageKey, old.storageKey)
        XCTAssertEqual(installed.name, old.name)
        XCTAssertEqual(installed.url.resolvingSymlinksInPath(), old.url.resolvingSymlinksInPath())
        XCTAssertEqual(library.houses.count, 1)
        XCTAssertEqual(saves.load(houseName: installed.storageKey)?.score, 92)
        XCTAssertEqual(installed.resolvingGlider4().originalSourceURL?.lastPathComponent, parts[0].url.lastPathComponent)
    }

    func testBrokenOrCyclicChainDoesNotImportAnUnrelatedHouse() throws {
        let parts = try Glider4Bundle.sourceFiles(startingAt: classic().url)
        let first = scratch.appendingPathComponent(parts[0].url.lastPathComponent)
        let second = scratch.appendingPathComponent(parts[1].url.lastPathComponent)
        try parts[1].data.write(to: second)
        let unrelated = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "House of Doom" })
        try fm.copyItem(at: unrelated.url, to: first)
        XCTAssertThrowsError(try library.importHouse(at: second))
        try parts[0].data.write(to: first)
        // A second "Part 1" under the name of Part 2 points to itself.
        try parts[0].data.write(to: second)
        XCTAssertThrowsError(try library.importHouse(at: first))
        XCTAssertTrue(library.houses.isEmpty)
    }

    func testLinkedImportsRejectOnlyChainsBeyondPackedRoomLimit() throws {
        let template = try Data(contentsOf: classic().url)
        let limit = Glider4Importer.maximumLinkedRooms
        XCTAssertEqual(limit, 328)
        // Eight full parts and a final partial part put the last room exactly
        // at the final encodable suite. nextFile is a 34-byte Pascal string.
        var parts: [Data] = []
        for index in 0...8 {
            var part = template
            let link = "Segment \(index + 1)"
            part[1202] = 0
            if index < 8 {
                part[1202] = UInt8(link.utf8.count)
                part.replaceSubrange(1203..<(1203 + link.utf8.count), with: link.utf8)
            } else {
                part[3] = 8
            }
            parts.append(part)
        }
        XCTAssertEqual(try Glider4Importer.importHouse(parts, name: "Limit").rooms.count, limit)
        parts[8][3] = 9
        XCTAssertThrowsError(try Glider4Importer.importHouse(parts, name: "Too many"))
        for (index, part) in parts.enumerated() {
            try part.write(to: scratch.appendingPathComponent("Segment \(index).glider4"))
        }
        XCTAssertThrowsError(try library.importHouse(at: scratch.appendingPathComponent("Segment 0.glider4"))) { error in
            guard case HouseImportIssue.tooManyRooms = error else { return XCTFail("Unexpected error: \(error)") }
            XCTAssertTrue(error.localizedDescription.contains(String(limit)))
        }
        XCTAssertTrue(library.houses.isEmpty)
    }

    func testChooseContainingFolderForLinkedFilesRatherThanInstallingPartialHouse() throws {
        let parts = try Glider4Bundle.sourceFiles(startingAt: classic().url)
        let folder = scratch.appendingPathComponent("Originals", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let first = folder.appendingPathComponent(parts[0].url.lastPathComponent)
        try parts[0].data.write(to: first)
        XCTAssertThrowsError(try library.importHouse(at: first)) { XCTAssertTrue($0 is HouseImportIssue) }
        XCTAssertTrue(library.houses.isEmpty)
        for part in parts.dropFirst() {
            try part.data.write(to: folder.appendingPathComponent(part.url.lastPathComponent))
        }
        let house = try library.importHouse(at: folder)
        XCTAssertEqual(try Glider4Bundle.sourceFiles(startingAt: house.url).count, parts.count)
        XCTAssertEqual(try library.importHouse(at: first).storageKey, house.storageKey)
    }

    func testLegacyImportProgressRequiresMatchingHouseAndKeepsOriginals() throws {
        let template = try pro("Fun House")
        let old = HouseBundle(name: "My imported house", url: template.url)
        let original = try XCTUnwrap(GameSession(bundle: old, savedGames: saves, defaults: defaults))
        original.startNewGame()
        original.beginPlay()
        original.play.theScore = 512
        XCTAssertTrue(original.saveGame())
        original.quitGame()
        let wrong = HouseBundle(name: old.name, url: try pro("Slumberland").url, persistenceID: "import-wrong")
        let unrelated = try XCTUnwrap(GameSession(bundle: wrong, savedGames: saves, defaults: defaults))
        XCTAssertFalse(unrelated.hasSavedGame)
        XCTAssertEqual(unrelated.highScore, 0)
        let right = HouseBundle(name: old.name, url: template.url, persistenceID: "import-right")
        let adopted = try XCTUnwrap(GameSession(bundle: right, savedGames: saves, defaults: defaults))
        XCTAssertTrue(adopted.hasSavedGame)
        XCTAssertEqual(adopted.highScore, 512)
        XCTAssertEqual(defaults.string(forKey: "lastPlayedHouse"), right.storageKey)
        XCTAssertTrue(saves.hasSave(for: old.storageKey))
    }

    func testRetiredDuplicateHouseRecoversProgressOnceWithoutReplacingANewerBoard() throws {
        let title = "House of the Rising Sun"
        let oldTitle = title + " 1"
        let source = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == title })
        let old = HouseBundle(name: oldTitle, url: source.url).resolvingGlider4()
        let previous = try XCTUnwrap(GameSession(bundle: old, savedGames: saves, defaults: defaults))
        previous.startNewGame()
        previous.beginPlay()
        previous.play.theScore = 3_000_000
        XCTAssertTrue(previous.saveGame())
        previous.quitGame()
        previous.renamePendingHighScore("Returning")
        let current = try XCTUnwrap(GameSession(bundle: source.resolvingGlider4(), savedGames: saves, defaults: defaults))
        current.startNewGame()
        current.beginPlay()
        current.play.theScore = 4_000_000
        current.quitGame()
        current.renamePendingHighScore("New")
        let existing = HighScoreStore.entries(for: title, defaults: defaults)
        saves.recoverRetiredBundledHouse(defaults: defaults)
        XCTAssertTrue(saves.hasSave(for: oldTitle))
        XCTAssertEqual(saves.load(houseName: title)?.score, 3_000_000)
        XCTAssertEqual(saves.load(houseName: title)?.highScoreEligible, false)
        XCTAssertEqual(defaults.string(forKey: "lastPlayedHouse"), title)
        let merged = HighScoreStore.entries(for: title, defaults: defaults)
        XCTAssertEqual(merged.prefix(2).map(\.playerName), ["New", "Returning"])
        XCTAssertEqual(merged.count, min(existing.count + 1, HighScoreStore.maximumEntries))
        XCTAssertEqual(merged.dropFirst(2).map(\.id), existing.dropFirst().prefix(merged.count - 2).map(\.id))
        saves.removeSave(for: title)
        saves.recoverRetiredBundledHouse(defaults: defaults)
        XCTAssertFalse(saves.hasSave(for: title), "Retiring a resumed flight must not restore the old one again")
    }

    func testStandalonePartTwoSaveReturnsToItsRoomInTheFullHouse() throws {
        let source = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House 2" })
        let partial = try Glider4Bundle.makeBundle(from: Data(contentsOf: source.url), name: source.name)
        let legacy = try XCTUnwrap(GameSession(bundle: partial, savedGames: saves, defaults: defaults))
        legacy.startNewGame()
        legacy.beginPlay()
        legacy.play.theScore = 786
        legacy.play.rt.house.rooms[0].visited = 1
        XCTAssertEqual(legacy.play.rt.house.rooms.count, 23)
        XCTAssertTrue(legacy.saveGame())
        legacy.togglePause()

        let restored = try XCTUnwrap(GameSession(bundle: source.resolvingGlider4(), savedGames: saves, defaults: defaults))
        XCTAssertTrue(restored.resumeSavedGame())
        restored.togglePause()
        XCTAssertEqual(restored.play.rt.house.rooms.count, 63)
        XCTAssertEqual(restored.play.thisRoomNumber, 40)
        XCTAssertEqual(restored.play.thisRoom.name.string, "Welcome to Part 2!")
        XCTAssertEqual(restored.play.thisRoom.visited, 1)
        XCTAssertEqual(restored.play.theScore, 786)
        XCTAssertTrue(restored.saveGame())
        XCTAssertEqual(saves.load(houseName: source.storageKey)?.roomNumber, 40)
    }

    func testG4CheckpointRestoresEntranceClockAndPracticeEligibility() throws {
        let bundle = try classic().resolvingGlider4()
        let session = try XCTUnwrap(GameSession(bundle: bundle, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        session.togglePause()
        session.play.forceThisRoom(2)
        session.play.g4EnteredLeft = false
        session.play.g4EntranceSide = 4
        session.play.g4LoopsThruRoom = 173
        let entry = QDRect(x: 407, y: 61, width: 48, height: 20)
        session.play.theGlider.enteredRect = entry
        XCTAssertTrue(session.saveGame())
        var state = try XCTUnwrap(saves.load(houseName: bundle.storageKey))
        state.highScoreEligible = false
        try saves.save(state, houseName: bundle.storageKey)
        let restored = try XCTUnwrap(GameSession(bundle: bundle, savedGames: saves, defaults: defaults))
        XCTAssertTrue(restored.resumeSavedGame())
        XCTAssertEqual(restored.play.thisRoomNumber, 2)
        XCTAssertEqual(restored.play.theGlider.enteredRect, entry)
        XCTAssertFalse(restored.play.g4EnteredLeft)
        XCTAssertEqual(restored.play.g4EntranceSide, 4)
        XCTAssertEqual(restored.play.g4LoopsThruRoom, 173)
        XCTAssertFalse(restored.isHighScoreEligible)
        restored.togglePause()
    }

    func testDamagedSaveAndFailedWriteDoNotDisplaceLastValidCheckpoint() throws {
        let house = try pro("Fun House")
        let session = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        XCTAssertTrue(session.saveGame())
        session.togglePause()
        var state = try XCTUnwrap(saves.load(houseName: house.storageKey))
        let room = state.roomNumber
        state.roomNumber = -1
        XCTAssertThrowsError(try saves.save(state, houseName: house.storageKey))
        XCTAssertEqual(saves.load(houseName: house.storageKey)?.roomNumber, room)
        let path = try XCTUnwrap(fm.contentsOfDirectory(at: saves.directory, includingPropertiesForKeys: nil).first)
        try Data("unfinished".utf8).write(to: path, options: .atomic)
        XCTAssertFalse(saves.hasSave(for: house.storageKey))
        XCTAssertFalse(session.resumeSavedGame())
        guard case .paused = session.phase else { return XCTFail("Failed resume changed flight") }
    }

    func testContinueRejectsMissingProgressBrokenRoomsAndOverflowingCounters() throws {
        let house = try pro("Fun House")
        let session = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.play.batteryTotal = -60 // Helium is a valid negative battery.
        XCTAssertTrue(session.saveGame())
        session.togglePause()
        let state = try XCTUnwrap(saves.load(houseName: house.storageKey))
        let path = try XCTUnwrap(fm.contentsOfDirectory(at: saves.directory, includingPropertiesForKeys: nil).first)
        let valid = try Data(contentsOf: path)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        for field in ["gliderDest", "facingRight", "score", "bands", "battery", "foil", "starsRemaining"] {
            var incomplete = json
            incomplete.removeValue(forKey: field)
            try JSONSerialization.data(withJSONObject: incomplete).write(to: path, options: .atomic)
            XCTAssertFalse(saves.hasSave(for: house.storageKey), field)
            XCTAssertNil(saves.load(houseName: house.storageKey), field)
        }

        let corruptions: [(inout SavedGameState) -> Void] = [
            { $0.house.rooms[0].objects = [] }, { $0.house.rooms[0].tiles = [] },
            { $0.battery = .min }, { $0.score = .max }, { $0.g4LoopsThruRoom = .max },
            { $0.foil = -1 }, { $0.bands = -1 }
        ]
        for corrupt in corruptions {
            var bad = state
            corrupt(&bad)
            XCTAssertThrowsError(try saves.save(bad, houseName: house.storageKey))
            try JSONEncoder().encode(bad).write(to: path, options: .atomic)
            XCTAssertFalse(saves.hasSave(for: house.storageKey))
            XCTAssertNil(saves.load(houseName: house.storageKey))
        }
        try valid.write(to: path, options: .atomic)
        XCTAssertTrue(saves.hasSave(for: house.storageKey))
        XCTAssertEqual(saves.load(houseName: house.storageKey)?.battery, -60)
    }

    func testBackgroundImmediatelyAfterResumeKeepsManualCheckpointForPractice() throws {
        let house = try pro("Fun House")
        let session = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.play.theScore = 718
        XCTAssertTrue(session.saveGame())
        session.togglePause()
        defaults.set("A different house", forKey: "lastPlayedHouse")
        let resumed = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        XCTAssertTrue(resumed.resumeSavedGame())
        XCTAssertEqual(defaults.string(forKey: "lastPlayedHouse"), house.storageKey)
        resumed.handleAppBackgrounded()
        XCTAssertEqual(saves.load(houseName: house.storageKey)?.automatic, false)
        resumed.quitGame()
        let retained = try XCTUnwrap(saves.load(houseName: house.storageKey))
        XCTAssertEqual(retained.score, 718)
        XCTAssertEqual(retained.highScoreEligible, false)
    }

    func testContinueFallsBackToMostRecentSaveIncludingHiddenClassicParts() throws {
        let older = try pro("Fun House")
        let part = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House 2" })
        let finished = try pro("Slumberland")
        let all = [older, part, finished]
        func picker() -> (savedKeys: Set<String>, continueHouse: HouseBundle?) {
            saves.pickerState(for: all, defaults: defaults)
        }
        XCTAssertNil(picker().continueHouse)
        let first = try XCTUnwrap(GameSession(bundle: older, savedGames: saves, defaults: defaults))
        first.startNewGame()
        XCTAssertTrue(first.saveGame())
        first.togglePause()
        let oldFile = try XCTUnwrap(fm.contentsOfDirectory(at: saves.directory, includingPropertiesForKeys: nil).first)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: oldFile.path)

        let classic = try XCTUnwrap(GameSession(bundle: part.resolvingGlider4(), savedGames: saves, defaults: defaults))
        classic.startNewGame()
        classic.beginPlay()
        XCTAssertTrue(classic.saveGame())
        classic.togglePause()
        let latest = try XCTUnwrap(GameSession(bundle: finished, savedGames: saves, defaults: defaults))
        latest.startNewGame()
        latest.beginPlay()
        latest.handleAppBackgrounded()
        XCTAssertEqual(picker().continueHouse, finished)
        latest.quitGame()
        XCTAssertEqual(picker().continueHouse, part)
        XCTAssertEqual(picker().savedKeys, [older.storageKey, part.storageKey])

        // Opening a manual save selects it even without a new disk write.
        XCTAssertTrue(first.resumeSavedGame())
        XCTAssertEqual(picker().continueHouse, older)
        first.togglePause()
        try Data("incomplete".utf8).write(to: oldFile, options: .atomic)
        XCTAssertEqual(picker().continueHouse, part)
        XCTAssertEqual(picker().savedKeys, [part.storageKey])
        saves.removeSave(for: part.storageKey)
        XCTAssertNil(picker().continueHouse)
    }

    func testOnlyCurrentRunAutomaticCheckpointsRetire() throws {
        let house = try pro("Slumberland")
        let session = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        XCTAssertTrue(session.saveGame())
        let explicit = try XCTUnwrap(saves.load(houseName: house.storageKey)?.runID)
        XCTAssertFalse(saves.retireAutosave(houseName: house.storageKey, runID: explicit))
        session.handleAppBackgrounded()
        XCTAssertEqual(saves.load(houseName: house.storageKey)?.automatic, false)
        session.togglePause()
        _ = session.play.stepFrame()
        session.handleAppBackgrounded()
        XCTAssertFalse(saves.retireAutosave(houseName: house.storageKey, runID: UUID()))
        XCTAssertTrue(saves.retireAutosave(houseName: house.storageKey, runID: explicit))
        XCTAssertFalse(saves.hasSave(for: house.storageKey))
    }

    func testFinishedCheckpointAndSecondWindowCannotRecordSameFlightTwice() throws {
        let house = try pro("Fun House")
        let first = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        first.startNewGame()
        first.beginPlay()
        first.play.theScore = 75
        XCTAssertTrue(first.saveGame())
        let parallel = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        XCTAssertTrue(parallel.resumeSavedGame())
        first.quitGame()
        first.renamePendingHighScore("Pilot")
        first.quitGame()
        parallel.play.theScore = 1000
        parallel.quitGame()
        XCTAssertEqual(HighScoreStore.entries(for: house.storageKey, defaults: defaults).map(\.playerName), ["Pilot"])
        XCTAssertEqual(HighScoreStore.entries(for: house.storageKey, defaults: defaults).map(\.score), [75])
        let reloaded = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        XCTAssertTrue(reloaded.resumeSavedGame(), "Keep the manual checkpoint available for practice")
        XCTAssertFalse(reloaded.isHighScoreEligible)
        reloaded.play.theScore = 2000
        reloaded.quitGame()
        XCTAssertEqual(reloaded.highScore, 75)
    }

    func testInputIsClearedAndNotReacquiredByPausedOrSuspendedSession() throws {
        let session = try XCTUnwrap(GameSession(bundle: pro("Fun House"), savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        session.setInput(ControlZoneSnapshot(activeZones: [.moveRight]), source: .touch)
        XCTAssertTrue(session.play.input.rightHeld)
        session.hardwareControlsSuspended = true
        XCTAssertFalse(session.play.input.rightHeld)
        session.setInput(left: true, right: false, battery: true, band: true)
        XCTAssertFalse(session.play.input.batteryHeld)
        session.hardwareControlsSuspended = false
        session.togglePause()
        session.setInput(ControlZoneSnapshot(activeZones: [.moveRight, .fireLeft]), source: .gamepad)
        session.togglePause()
        XCTAssertFalse(session.play.input.rightHeld)
        XCTAssertFalse(session.play.input.bandHeld)
        session.togglePause()
    }

    func testOpeningExternalFilesDoesNotDisplaceAnActiveDocument() throws {
        let original = try pro("Fun House")
        var opened: [String] = []
        let busy = library.receiveDocument(at: original.url, busy: true) { opened.append($0.name); return true }
        XCTAssertNotNil(busy)
        XCTAssertTrue(opened.isEmpty)
        XCTAssertEqual(library.houses.count, 1)
        let idle = library.receiveDocument(at: original.url, busy: false) { opened.append($0.name); return true }
        XCTAssertNil(idle)
        XCTAssertEqual(opened, library.houses.map(\.name))
        XCTAssertNotNil(library.receiveDocument(at: scratch.appendingPathComponent("absent"), busy: false) { _ in
            XCTFail("An unavailable file is never opened"); return false
        })
    }

    func testEmptyBannerHouseKeepsBannerWhenSavedGameExistsAndCanResume() throws {
        let house = try pro("Fun House")
        let session = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        XCTAssertTrue(session.bannerText.isEmpty)
        session.startNewGame()
        guard case .playing = session.phase else {
            return XCTFail("Empty-banner house with no save should jump straight into play")
        }
        session.play.theScore = 325
        XCTAssertTrue(session.saveGame())
        session.togglePause()

        let reopened = try XCTUnwrap(GameSession(bundle: house, savedGames: saves, defaults: defaults))
        XCTAssertTrue(reopened.hasSavedGame)
        reopened.startNewGame()
        guard case .banner = reopened.phase else {
            return XCTFail("Empty-banner house with a saved game must stay on .banner so the player can resume")
        }
        XCTAssertTrue(reopened.resumeSavedGame())
        XCTAssertEqual(reopened.play.theScore, 325)
        guard case .playing = reopened.phase else {
            return XCTFail("Expected .playing after resuming saved flight")
        }
        reopened.togglePause()
    }

    func testEditorMapBoundsClampSuiteMinusOneAndOutOfRangeFloors() throws {
        let editor = try XCTUnwrap(EditorModel(bundle: try pro("Slumberland")))
        XCTAssertFalse(editor.mapSuites.contains(-1), "MapStrip must never render suite == -1 (GC.roomIsEmpty)")
        XCTAssertEqual(editor.mapSuites.min(), 0)
        XCTAssertFalse(editor.mapFloors.contains(-9), "MapStrip must never pad below floor -8")
        XCTAssertGreaterThanOrEqual(editor.mapFloors.min() ?? 0, EditorModel.minFloor)

        XCTAssertFalse(editor.addRoom(floor: 0, suite: -1))
        XCTAssertFalse(editor.addRoom(floor: -9, suite: 0))
        XCTAssertFalse(editor.addRoom(floor: 56, suite: 0))
        XCTAssertFalse(editor.addRoom(floor: 0, suite: 128))

        XCTAssertTrue(editor.addRoom(floor: -8, suite: 127))
        XCTAssertEqual(editor.mapFloors.min(), -8)
        XCTAssertEqual(editor.mapSuites.max(), 127)

        let addedRoom = editor.roomIndex
        XCTAssertEqual(editor.roomIndex(floor: -8, suite: 127), addedRoom)
        editor.deleteCurrentRoom()
        XCTAssertEqual(editor.roomIndex(floor: -8, suite: 127), GC.roomIsEmpty)
        XCTAssertEqual(editor.roomIndex(floor: -8, suite: -1), GC.roomIsEmpty)
    }

    func testEditorLinkCleanupOnObjectAndRoomDeletePreservesSoundTriggersAndExitSentinel() throws {
        let editor = EditorModel.newHouse()
        XCTAssertTrue(editor.addRoom(floor: 0, suite: 1))
        let targetRoomIndex = editor.roomIndex
        editor.addObject(what: ObjectWhat.tableLamp)
        let lampSlot = try XCTUnwrap(editor.selectedObject)
        editor.addObject(what: ObjectWhat.soundTrigger)
        let soundSlot = try XCTUnwrap(editor.selectedObject)
        if case let .switchObj(_, _, where_, _, _) = editor.rt.house.rooms[targetRoomIndex].objects[soundSlot]?.data {
            XCTAssertEqual(where_, 3000)
        } else {
            XCTFail("Expected soundTrigger switchObj payload")
        }

        // Link a switch, a normal transport, and an exit-house transport in room 0 to room 1.
        editor.setRoom(0)
        let combo = Int16(editor.packFloorSuite(floor: 0, suite: 1))
        editor.addObject(what: ObjectWhat.lightSwitch)
        let switchSlot = try XCTUnwrap(editor.selectedObject)
        editor.updateObject(switchSlot) { obj in
            if case let .switchObj(p, d, _, _, t) = obj.data {
                obj.data = .switchObj(topLeft: p, delay: d, where_: combo, who: UInt8(lampSlot), type: t)
            }
        }
        editor.addObject(what: ObjectWhat.invisTrans)
        let transSlot = try XCTUnwrap(editor.selectedObject)
        editor.updateObject(transSlot) { obj in
            if case let .transport(p, t, _, _, w) = obj.data {
                obj.data = .transport(topLeft: p, tall: t, where_: combo, who: UInt8(lampSlot), wide: w)
            }
        }
        editor.addObject(what: ObjectWhat.invisTrans)
        let exitSlot = try XCTUnwrap(editor.selectedObject)
        editor.updateObject(exitSlot) { obj in
            if case let .transport(p, t, _, _, w) = obj.data {
                obj.data = .transport(topLeft: p, tall: t, where_: combo, who: Glider4Importer.exitHouseWho, wide: w)
            }
        }

        XCTAssertEqual(editor.incomingLinks(toRoom: targetRoomIndex, object: lampSlot).count, 2)

        // Delete target object -> both normal links must be cleared, exit sentinel preserved.
        editor.setRoom(targetRoomIndex)
        editor.deleteObject(lampSlot)
        if case let .switchObj(_, _, w, who, _) = editor.rt.house.rooms[0].objects[switchSlot]?.data {
            XCTAssertEqual(w, -1)
            XCTAssertEqual(who, 255)
        } else {
            XCTFail("Missing lightSwitch")
        }
        if case let .transport(_, _, w, who, _) = editor.rt.house.rooms[0].objects[transSlot]?.data {
            XCTAssertEqual(w, -1)
            XCTAssertEqual(who, 255)
        } else {
            XCTFail("Missing invisTrans")
        }
        if case let .transport(_, _, _, who, _) = editor.rt.house.rooms[0].objects[exitSlot]?.data {
            XCTAssertEqual(who, Glider4Importer.exitHouseWho)
        } else {
            XCTFail("Missing exit transport")
        }
        if case let .switchObj(_, _, w, _, _) = editor.rt.house.rooms[targetRoomIndex].objects[soundSlot]?.data {
            XCTAssertEqual(w, 3000)
        } else {
            XCTFail("Missing soundTrigger")
        }

        // Undo restores the deleted lamp and both incoming links; deleting the room unlinks them again.
        editor.undo()
        XCTAssertEqual(editor.incomingLinks(toRoom: targetRoomIndex, object: lampSlot).count, 2)
        editor.setRoom(targetRoomIndex)
        editor.deleteCurrentRoom()
        if case let .switchObj(_, _, w, who, _) = editor.rt.house.rooms[0].objects[switchSlot]?.data {
            XCTAssertEqual(w, -1)
            XCTAssertEqual(who, 255)
        }
        if case let .transport(_, _, w, who, _) = editor.rt.house.rooms[0].objects[transSlot]?.data {
            XCTAssertEqual(w, -1)
            XCTAssertEqual(who, 255)
        }
    }

    func testEditorUndoRedoDeluxeTransDefaultsWallEditingAndMacRomanSanitization() throws {
        let editor = EditorModel.newHouse()
        editor.addObject(what: ObjectWhat.deluxeTrans)
        let slot = try XCTUnwrap(editor.selectedObject)
        let initialRect = try XCTUnwrap(editor.objectRect(slot))
        XCTAssertEqual(initialRect.width, 64)
        XCTAssertEqual(initialRect.height, 64)
        if case let .transport(_, _, _, _, wide) = editor.currentRoom?.objects[slot]?.data {
            XCTAssertNotEqual(Int(wide) & 0xF0, 0, "deluxeTrans should default to initially ON")
            XCTAssertNotEqual(Int(wide) & 0x0F, 0, "deluxeTrans should default to active ON")
        } else {
            XCTFail("Expected deluxeTrans transport data")
        }

        editor.moveObject(slot, dh: 20, dv: 10)
        let movedRect = try XCTUnwrap(editor.objectRect(slot))
        XCTAssertEqual(Int(movedRect.left), Int(initialRect.left) + 20)
        XCTAssertEqual(Int(movedRect.top), Int(initialRect.top) + 10)
        XCTAssertTrue(editor.canUndo)
        XCTAssertFalse(editor.canRedo)

        editor.undo()
        XCTAssertEqual(editor.objectRect(slot), initialRect)
        XCTAssertTrue(editor.canRedo)

        editor.redo()
        XCTAssertEqual(editor.objectRect(slot), movedRect)

        // Wall editing & background tile conventions
        editor.setRightWallOpen(true)
        let openedRoom = try XCTUnwrap(editor.currentRoom)
        XCTAssertTrue(editor.rt.openings(for: openedRoom).rightOpen)
        editor.setRoomBackground(GC.meadow)
        let meadowRoom = try XCTUnwrap(editor.currentRoom)
        XCTAssertTrue(editor.rt.openings(for: meadowRoom).rightOpen)
        XCTAssertEqual(meadowRoom.tiles[0], 6, "Closed left meadow wall uses tile 6")

        // Non-MacRoman characters are stripped without erasing the room name.
        editor.setRoomName("Hall 🚀 1")
        XCTAssertEqual(editor.currentRoom?.name.string, "Hall  1")

        // Catalog includes customPict and soundTrigger.
        XCTAssertTrue(ObjectCatalog.entries.contains { $0.what == ObjectWhat.customPict })
        XCTAssertTrue(ObjectCatalog.entries.contains { $0.what == ObjectWhat.soundTrigger })
    }

    func testEditorTryOutReturnsToSameDirtyRoomAndExportsWithClassicResources() throws {
        let model = AppModel()
        model.editHouse(try classic())
        let editor = try XCTUnwrap(model.editorModel)
        editor.setRoom(2)
        editor.house.rooms[2].name = PascalString("Edited room", capacity: 28)
        let slot = try XCTUnwrap(editor.rt.glider4Rooms[2].objects.keys.sorted().first)
        let originalBounds = try XCTUnwrap(editor.rt.glider4Rooms[2].objects[slot]).bounds
        editor.moveObject(slot, dh: 12, dv: 5)
        let movedBounds = originalBounds.offsetBy(dh: 12, dv: 5)
        model.tryOutEditor()
        let session = try XCTUnwrap(model.session)
        XCTAssertTrue(session.isGlider4House)
        XCTAssertEqual(session.play.thisRoomNumber, 2)
        XCTAssertEqual(session.play.thisRoom.name.string, "Edited room")
        XCTAssertEqual(session.rt.glider4Rooms[2].objects[slot]?.bounds, movedBounds)
        XCTAssertFalse(session.isHighScoreEligible)
        XCTAssertFalse(session.saveGame())
        model.finishTryOut()
        XCTAssertTrue(model.editorModel === editor)
        XCTAssertTrue(editor.isDirty)
        let target = scratch.appendingPathComponent("Edited.glider-house", isDirectory: true)
        XCTAssertTrue(editor.save(to: target))
        XCTAssertFalse(editor.isDirty)
        let reopened = try XCTUnwrap(EditorModel(bundle: HouseBundle(name: "Edited", url: target)))
        XCTAssertFalse(reopened.rt.glider4Rooms.isEmpty)
        XCTAssertEqual(reopened.house.rooms[2].name.string, "Edited room")
        XCTAssertEqual(reopened.rt.glider4Rooms[2].objects[slot]?.bounds, movedBounds)
        reopened.setRoom(2)
        reopened.deleteObject(slot)
        XCTAssertNil(reopened.rt.glider4Rooms[2].objects[slot])
        editor.house.rooms[2].name = PascalString("Saved again", capacity: 28)
        XCTAssertTrue(editor.save(to: target))
        XCTAssertFalse(editor.isDirty)
        XCTAssertEqual(try HouseFile.read(Data(contentsOf: target.appendingPathComponent("house.dat"))).rooms[2].name.string, "Saved again")
    }
}
