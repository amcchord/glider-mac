import XCTest

@testable import Glider

final class Glider4RouteTests: XCTestCase {
    /// Compare the original Pascal room records with actual arrivals, not
    /// just the importer and explorer agreeing with one another.
    func testEveryBundledGlider4RoomAndAuthoredTransport() throws {
        let files = AssetStore.bundledGlider4Houses
        let starting = AssetStore.startingGlider4Houses(from: files)
        XCTAssertFalse(starting.isEmpty)
        var checked = 0
        var finishes = 0
        var wallExits = 0
        for first in starting {
            var original: [[Glider4Importer.G4Room]] = []
            var seen = Set<String>()
            var current = first
            while seen.insert(current.name).inserted {
                let bytes = try Data(contentsOf: current.url)
                let file = try Glider4Importer.parseRooms(bytes)
                original.append(Array(file.rooms.prefix(file.count)))
                let next = try Glider4Importer.fileInfo(bytes).nextFile
                guard !next.isEmpty, next.lowercased() != "nil" else { break }
                current = try XCTUnwrap(files.first { $0.name.caseInsensitiveCompare(next) == .orderedSame }, next)
            }
            let bundle = try Glider4Bundle.makeBundle(from: first.url, name: first.name)
            let session = try XCTUnwrap(GameSession(bundle: bundle))
            let play = session.play
            play.onGameOver = { _, _ in }
            play.onRoomTransition = { _ in }
            play.playSound = { _, _ in }
            play.newGame()
            let rooms = original.flatMap { $0 }
            XCTAssertEqual(play.rt.numberOfRooms, rooms.count)
            guard play.rt.numberOfRooms == rooms.count else { continue }
            var index = 0
            for (part, segment) in original.enumerated() {
                let base = index
                for room in segment {
                    let context = "\(first.name), room \(index + 1) (\(room.name))"
                    func enter() {
                        play.forceThisRoom(index)
                        play.readyLevel()
                        play.flagGliderNormal(play.theGlider)
                        play.g4BonusPauseFrames = 0
                        play.gameOver = false
                    }
                    enter()
                    if !room.name.isEmpty { XCTAssertEqual(play.thisRoom.name.string, room.name, context) }
                    let routes = play.hotSpots.filter { $0.action == GC.ductItUp || $0.action == GC.transportIt }
                    let authored = room.objects.prefix(room.numberOfObjects).filter {
                        [5, 44, 45].contains($0.objectIs) || ($0.objectIs == 10 && !$0.isOn)
                    }
                    XCTAssertEqual(routes.count, authored.count, context)
                    for (spot, source) in zip(routes, authored) {
                        enter()
                        let glider = play.theGlider
                        glider.dest = QDRect(x: Int(spot.bounds.left) + spot.bounds.width / 2 - 24,
                                             y: Int(spot.bounds.top) + spot.bounds.height / 2 - 10,
                                             width: 48, height: 20)
                        glider.whole = glider.dest
                        let hot = try XCTUnwrap(play.hotSpots.firstIndex { $0.who == spot.who && $0.action == spot.action })
                        play.handleHotSpotCollision(glider, hot)
                        if !play.gameOver { play.stepFrame() }
                        var dest = source.amount
                        if source.objectIs == 10 { dest = source.extra }
                        var target: Int?
                        if (1...segment.count).contains(dest) {
                            target = base + dest - 1
                        } else if dest > segment.count, part + 1 < original.count {
                            var local = dest - segment.count
                            if source.objectIs == 44 || source.objectIs == 45 { local = dest - 40 }
                            if (1...original[part + 1].count).contains(local) {
                                target = base + segment.count + local - 1
                            }
                        }
                        if let target {
                            XCTAssertFalse(play.gameOver, context)
                            XCTAssertEqual(play.thisRoomNumber, target, context)
                            if !rooms[target].name.isEmpty {
                                XCTAssertEqual(play.thisRoom.name.string, rooms[target].name, context)
                            }
                        } else {
                            XCTAssertTrue(play.gameOver, context)
                            if case .wonHouse = play.outcome {} else { XCTFail(context) }
                            finishes += 1
                        }
                        checked += 1
                    }
                    if room.rightOpen || room.leftOpen {
                        for right in [true, false] {
                            if right && !room.rightOpen || !right && !room.leftOpen { continue }
                            enter()
                            var x = -37
                            var target = index - 1
                            if right { x = 501; target = index + 1 }
                            play.theGlider.dest = QDRect(x: x, y: 100, width: 48, height: 20)
                            play.stepFrame()
                            if rooms.indices.contains(target) {
                                XCTAssertEqual(play.thisRoomNumber, target, context)
                                XCTAssertFalse(play.gameOver, context)
                            } else {
                                XCTAssertTrue(play.gameOver, context)
                                if case .wonHouse = play.outcome {} else { XCTFail(context) }
                                finishes += 1
                            }
                            wallExits += 1
                        }
                    }
                    index += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 500)
        XCTAssertGreaterThan(wallExits, 500)
        XCTAssertGreaterThan(finishes, 0)
        print("Bundled Glider 4: \(starting.count) house entries, \(checked) authored transports, \(wallExits) open walls, \(finishes) house finishes.")
    }
}
