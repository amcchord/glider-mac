import XCTest

@testable import Glider

final class HighScoreStoreTests: XCTestCase {
    private func makeDefaults() -> (String, UserDefaults) {
        let suite = "GliderTests.HighScores.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (suite, defaults)
    }

    func testBoardKeepsBestTwentyInScoreOrder() throws {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let house = "Sorting House"

        for score in 1...25 {
            _ = HighScoreStore.record(
                score: score * 100,
                roomsReached: score,
                roomName: "Room \(score)",
                completedHouse: false,
                for: house,
                defaults: defaults)
        }

        let entries = HighScoreStore.entries(for: house, defaults: defaults)
        XCTAssertEqual(entries.count, 20)
        XCTAssertEqual(entries.first?.score, 2500)
        XCTAssertEqual(entries.last?.score, 600)
        XCTAssertEqual(entries.map(\.score), entries.map(\.score).sorted(by: >))
    }

    func testQualifyingNameCanBeChangedAndPersists() throws {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let house = "Name House"
        let result = try XCTUnwrap(HighScoreStore.record(
            score: 9000,
            roomsReached: 12,
            roomName: "More enemies…",
            completedHouse: false,
            for: house,
            defaults: defaults))

        let renamed = HighScoreStore.rename(
            result.insertedID,
            to: "Austin",
            for: house,
            defaults: defaults)

        XCTAssertEqual(renamed.first?.playerName, "Austin")
        XCTAssertEqual(
            HighScoreStore.entries(for: house, defaults: defaults).first?.playerName,
            "Austin")
        XCTAssertEqual(HighScoreStore.lastPlayerName(defaults: defaults), "Austin")
    }

    func testClearingTextFieldDoesNotOverwriteRememberedPlayerName() throws {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let house = "Backspace House"
        let result = try XCTUnwrap(HighScoreStore.record(
            score: 4200,
            roomsReached: 4,
            roomName: "Entry",
            completedHouse: false,
            for: house,
            defaults: defaults))

        _ = HighScoreStore.rename(result.insertedID, to: "Austin", for: house, defaults: defaults)
        XCTAssertEqual(HighScoreStore.lastPlayerName(defaults: defaults), "Austin")

        let cleared = HighScoreStore.rename(result.insertedID, to: "", for: house, defaults: defaults)
        XCTAssertEqual(cleared.first?.playerName, "Player")
        XCTAssertEqual(
            HighScoreStore.lastPlayerName(defaults: defaults),
            "Austin",
            "Clearing a field mid-edit must not erase the saved pilot name")
    }

    func testLegacyBestScoreAppearsOnNewBoardWithStableUUID() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let house = "Legacy House"
        defaults.set(7654, forKey: "highScores-\(house)")

        let first = HighScoreStore.entries(for: house, defaults: defaults)
        let second = HighScoreStore.entries(for: house, defaults: defaults)

        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first[0].score, 7654)
        XCTAssertEqual(first[0].roomName, "Earlier Run")
        XCTAssertEqual(first[0].id, second.first?.id)
    }

    func testGlider4BuiltInHighScoresSeedWhenBoardIsEmpty() throws {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let theHouse = try XCTUnwrap(AssetStore.bundledGlider4Houses.first(where: {
            $0.name == "The House"
        }))
        let key = "TestSeeded-\(theHouse.name)"

        HighScoreStore.seedGlider4ScoresIfNeeded(from: theHouse.url, for: key, defaults: defaults)
        let entries = HighScoreStore.entries(for: key, defaults: defaults)
        XCTAssertFalse(entries.isEmpty)
        XCTAssertEqual(entries.first?.score, 370_152)
        XCTAssertEqual(entries.first?.completedHouse, true)

        // Existing boards must never be overwritten by seeding.
        let customKey = "TestCustom-\(theHouse.name)"
        _ = HighScoreStore.record(
            score: 100, roomsReached: 1, roomName: "Start",
            completedHouse: false, for: customKey, defaults: defaults)
        HighScoreStore.seedGlider4ScoresIfNeeded(from: theHouse.url, for: customKey, defaults: defaults)
        XCTAssertEqual(HighScoreStore.entries(for: customKey, defaults: defaults).count, 1)
    }

    func testUnavailableClassicScoreSourceCanBeRetried() throws {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House" })
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        HighScoreStore.seedGlider4ScoresIfNeeded(from: missing, for: source.name, defaults: defaults)
        XCTAssertTrue(HighScoreStore.entries(for: source.name, defaults: defaults).isEmpty)
        HighScoreStore.seedGlider4ScoresIfNeeded(from: source.url, for: source.name, defaults: defaults)
        XCTAssertEqual(HighScoreStore.entries(for: source.name, defaults: defaults).first?.score, 370_152)
    }
}
