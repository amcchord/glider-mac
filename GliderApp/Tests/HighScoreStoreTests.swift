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

    func testLegacyBestScoreAppearsOnNewBoard() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let house = "Legacy House"
        defaults.set(7654, forKey: "highScores-\(house)")

        let entries = HighScoreStore.entries(for: house, defaults: defaults)

        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].score, 7654)
        XCTAssertEqual(entries[0].roomName, "Earlier Run")
    }
}
