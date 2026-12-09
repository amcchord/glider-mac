import Foundation
import XCTest
@testable import Glider

final class AudioAndSessionTests: XCTestCase {
    private var scratch: URL!
    private var defaults: UserDefaults!
    private let suite = "GliderTests.AudioAndSession." + UUID().uuidString
    private let fm = FileManager.default

    override func setUpWithError() throws {
        scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? fm.removeItem(at: scratch)
    }

    private func makeIsolatedMusicPlayer() -> MusicPlayer {
        let soundsDir = Bundle.main.resourceURL?
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Sounds")
        return MusicPlayer(urlForSegment: { id in
            soundsDir?.appendingPathComponent("\(id).wav")
        }, defaults: nil)
    }

    func testMusicPlayerPROSequencerKickProdAndOwnership() {
        let player = makeIsolatedMusicPlayer()
        let ownerA = NSObject()
        let ownerB = NSObject()

        player.play(mode: .gameScore, owner: ownerA)
        XCTAssertTrue(player.isPlaying)
        XCTAssertTrue(player.owns(ownerA))
        XCTAssertFalse(player.owns(ownerB))

        // Another window's session must not stop the active owner's music.
        player.stop(owner: ownerB)
        XCTAssertTrue(player.isPlaying)

        player.kick(owner: ownerA)
        XCTAssertEqual(player.cursor, 2)
        let afterKick = player.advance()
        XCTAssertEqual(afterKick, 6)

        player.prod(owner: ownerA)
        XCTAssertEqual(player.cursor, -1)
        let afterProd = player.advance()
        XCTAssertEqual(afterProd, 6)

        player.pause(owner: ownerA)
        XCTAssertTrue(player.isPaused)
        XCTAssertFalse(player.isEngineRunning)

        player.stop(owner: ownerA)
        XCTAssertFalse(player.isPlaying)
        XCTAssertFalse(player.isPaused)
    }

    func testMusicPlayerGlider4TakesOwnershipFromPriorPROOwner() throws {
        let player = makeIsolatedMusicPlayer()
        let proOwner = NSObject()
        let g4Owner = NSObject()

        player.play(mode: .gameScore, owner: proOwner)
        XCTAssertTrue(player.owns(proOwner))

        let g4House = try XCTUnwrap(AssetStore.bundledGlider4Houses.first)
        let bundle = try Glider4Bundle.makeBundle(from: g4House.url, name: g4House.name)
        let themeURL = bundle.url.appendingPathComponent("g4music.wav")
        let bassURL = bundle.url.appendingPathComponent("g4bass.wav")
        XCTAssertTrue(fm.fileExists(atPath: themeURL.path))
        player.playGlider4(theme: themeURL, bass: bassURL, owner: g4Owner)
        XCTAssertTrue(player.owns(g4Owner))
        XCTAssertFalse(player.owns(proOwner))
        XCTAssertTrue(player.isPlaying)

        // Prior owner's late stop must not silence the new G4 owner.
        player.stop(owner: proOwner)
        XCTAssertTrue(player.isPlaying)
        XCTAssertTrue(player.owns(g4Owner))

        player.stop(owner: g4Owner)
        XCTAssertFalse(player.isPlaying)
    }

    func testMusicPlayerGlider4TempoAcceleratesAcrossLoops() {
        let slow = MusicPlayer.glider4BassInterval(forLoops: 0)
        let mid = MusicPlayer.glider4BassInterval(forLoops: 128)
        let fast = MusicPlayer.glider4BassInterval(forLoops: 300)

        XCTAssertGreaterThan(slow, mid)
        XCTAssertGreaterThan(mid, fast)
        XCTAssertEqual(fast, 14.0 / GC.framesPerSecond, accuracy: 0.0001)
    }

    func testSoundPlayerMuteAndResourcePlaybackDoNotCrash() throws {
        let soundsDir = try XCTUnwrap(Bundle.main.resourceURL)
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Sounds")
        let player = SoundPlayer(urlForID: { id in
            let url = soundsDir.appendingPathComponent("\(id).wav")
            if FileManager.default.fileExists(atPath: url.path) { return url }
            return nil
        })
        player.isMuted = true
        player.playResource(id: 1000, priority: 50)
        XCTAssertFalse(player.isEngineRunning)

        player.isMuted = false
        XCTAssertNotNil(player.selectVoiceIndex(forPriority: 10))
        player.stopEngine()
        XCTAssertFalse(player.isEngineRunning)
    }

    func testSavedGameStoreRejectsNegativeMortalsAndBlocksGameOverCountdownSave() throws {
        let saves = SavedGameStore(directory: scratch.appendingPathComponent("saves"))
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first(where: { $0.name == "Slumberland" }))
        let session = try XCTUnwrap(GameSession(bundle: bundle, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()

        // Valid save succeeds.
        XCTAssertTrue(session.saveGame())
        var state = try XCTUnwrap(saves.load(houseName: bundle.storageKey))
        XCTAssertEqual(state.facingLeft, !state.facingRight)

        // Negative mortals must be rejected by validation and save().
        state.mortals = -1
        XCTAssertFalse(SavedGameStore.isUsable(state))
        XCTAssertThrowsError(try saves.save(state, houseName: "bad-mortals"))

        // During the 16-frame game-over countdown, saveGame() must refuse.
        session.play.flagGameOver(.died)
        XCTAssertFalse(session.play.isSafeToSave)
        XCTAssertFalse(session.saveGame())
        session.togglePause()
    }

    func testRoomsReachedCountsUniqueRoomsWithoutOvercountingRevisits() throws {
        let saves = SavedGameStore(directory: scratch.appendingPathComponent("saves"))
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first(where: { $0.name == "Slumberland" }))
        let session = try XCTUnwrap(GameSession(bundle: bundle, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()

        let startRoom = session.play.thisRoomNumber
        let secondRoom = (startRoom + 1) % session.play.rt.house.rooms.count
        // Simulate visiting room 1 -> room 2 -> returning to room 1 (both rooms marked visited).
        session.play.rt.house.rooms[startRoom].visited = 1
        session.play.rt.house.rooms[secondRoom].visited = 1
        session.play.forceThisRoom(startRoom)
        session.play.theScore = 1500
        session.quitGame()

        let entry = try XCTUnwrap(session.highScores.first)
        XCTAssertEqual(entry.roomsReached, 2, "Revisiting an already-visited room must not overcount by +1")
    }

    func testImportedHouseLibraryDeleteRenameAndSweepStagingDirectories() throws {
        let libraryDir = scratch.appendingPathComponent("library", isDirectory: true)
        let library = ImportedHouseLibrary(directory: libraryDir)
        let saves = SavedGameStore(directory: scratch.appendingPathComponent("saves"))
        let funHouse = try XCTUnwrap(AssetStore.bundledHouses.first(where: { $0.name == "Fun House" }))

        // Copy to a custom filename to verify clean rename/delete.
        let source = scratch.appendingPathComponent("Custom Test House.gliderhouse")
        try fm.copyItem(at: funHouse.houseDataURL, to: source)
        let imported = try library.importHouse(at: source)
        XCTAssertEqual(imported.name, "Custom Test House")

        // Create an orphaned hidden .UUID staging dir and a normal hidden file.
        let orphan = libraryDir.appendingPathComponent("." + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: orphan, withIntermediateDirectories: true)
        let unrelatedHidden = libraryDir.appendingPathComponent(".keep")
        try Data("ok".utf8).write(to: unrelatedHidden)
        library.sweepOrphanedStagingDirectories()
        XCTAssertFalse(fm.fileExists(atPath: orphan.path))
        XCTAssertTrue(fm.fileExists(atPath: unrelatedHidden.path))

        // Record a save and high score for the imported house.
        let session = try XCTUnwrap(GameSession(bundle: imported, savedGames: saves, defaults: defaults))
        session.startNewGame()
        session.beginPlay()
        session.play.theScore = 640
        XCTAssertTrue(session.saveGame())
        session.quitGame()
        XCTAssertTrue(saves.hasSave(for: imported.storageKey))
        XCTAssertEqual(HighScoreStore.entries(for: imported.storageKey, defaults: defaults).count, 1)
        XCTAssertEqual(defaults.string(forKey: "lastPlayedHouse"), imported.storageKey)

        // Rename rejects blank names and deduplicates against bundled names.
        XCTAssertThrowsError(try library.renameHouse(imported, to: "   "))
        let renamed = try library.renameHouse(imported, to: "Slumberland")
        XCTAssertEqual(renamed.name, "Slumberland (2)")
        XCTAssertEqual(renamed.storageKey, imported.storageKey)
        XCTAssertTrue(saves.hasSave(for: renamed.storageKey))

        // Delete removes directory, save file, high score board, and lastPlayedHouse.
        try library.deleteHouse(renamed, savedGames: saves, defaults: defaults)
        XCTAssertTrue(library.houses.isEmpty)
        XCTAssertFalse(saves.hasSave(for: renamed.storageKey))
        XCTAssertTrue(HighScoreStore.entries(for: renamed.storageKey, defaults: defaults).isEmpty)
        XCTAssertNil(defaults.string(forKey: "lastPlayedHouse"))
    }

    func testFrameStoreAndHUDRevisionUpdateCleanly() throws {
        let bundle = try XCTUnwrap(AssetStore.bundledHouses.first(where: { $0.name == "Slumberland" }))
        let session = try XCTUnwrap(GameSession(bundle: bundle, defaults: defaults))
        session.startNewGame()
        XCTAssertNotNil(session.frameStore.image)
        XCTAssertEqual(session.frame?.width, session.frameStore.image?.width)
        let initialRevision = session.hudRevision
        XCTAssertGreaterThan(initialRevision, 0)

        #if DEBUG
        session.prepareStatusPreview()
        XCTAssertGreaterThan(session.hudRevision, initialRevision)
        #endif
    }

    func testBundledLicensesAndGlider4WinAssetsLoad() {
        let gpl = LicensesSheetView.loadBundledLicense(filename: "GliderPRO-GPLv2.md", fallback: "")
        let mit = LicensesSheetView.loadBundledLicense(filename: "Glider4-MIT.txt", fallback: "")
        XCTAssertTrue(gpl.contains("GNU General Public License"))
        XCTAssertTrue(mit.contains("MIT License"))

        XCTAssertNotNil(Glider4GameOverArtwork.winImage)
        XCTAssertEqual(Glider4GameOverArtwork.winImage?.width, 512)
        XCTAssertEqual(Glider4GameOverArtwork.winImage?.height, 342)
        XCTAssertNotNil(Glider4GameOverArtwork.typewriterSoundURL)
    }
}
