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
        XCTAssertFalse(saves.retireAutosave(houseName: house.storageKey, runID: UUID()))
        XCTAssertTrue(saves.retireAutosave(houseName: house.storageKey, runID: explicit))
        XCTAssertFalse(saves.hasSave(for: house.storageKey))
    }

    func testEditorTryOutReturnsToSameDirtyRoomAndExportsWithClassicResources() throws {
        let model = AppModel()
        model.editHouse(try classic())
        let editor = try XCTUnwrap(model.editorModel)
        editor.setRoom(2)
        editor.house.rooms[2].name = PascalString("Edited room", capacity: 28)
        model.tryOutEditor()
        let session = try XCTUnwrap(model.session)
        XCTAssertTrue(session.isGlider4House)
        XCTAssertEqual(session.play.thisRoomNumber, 2)
        XCTAssertEqual(session.play.thisRoom.name.string, "Edited room")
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
        editor.house.rooms[2].name = PascalString("Saved again", capacity: 28)
        XCTAssertTrue(editor.save(to: target))
        XCTAssertFalse(editor.isDirty)
        XCTAssertEqual(try HouseFile.read(Data(contentsOf: target.appendingPathComponent("house.dat"))).rooms[2].name.string, "Saved again")
    }
}
