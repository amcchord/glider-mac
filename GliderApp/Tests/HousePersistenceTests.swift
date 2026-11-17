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
        XCTAssertEqual(opened, [original.name])
        XCTAssertNotNil(library.receiveDocument(at: scratch.appendingPathComponent("absent"), busy: false) { _ in
            XCTFail("An unavailable file is never opened"); return false
        })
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
