#if os(tvOS)
import CoreGraphics
import Foundation

struct TVPreview {
    let image: CGImage
    let rooms: Int
    let roomName: String
    let score: Int?
}

/// Off the main actor: no timers, audio, score seeding, or save migrations
/// while scanning the library. Only cache static opening rooms, never saves.
actor TVPreviewRenderer {
    static let shared = TVPreviewRenderer()
    private var openings: [URL: TVPreview] = [:]

    func preview(_ source: HouseBundle, resume: Bool) -> TVPreview? {
        if !resume, let cached = openings[source.url] { return cached }
        guard !Task.isCancelled, let assets = Bundle.main.resourceURL?.appendingPathComponent("GameAssets") else { return nil }
        let saved = checkpoint(source, resume: resume)
        let classic = source.url.pathExtension == "glider4"
        let house: House
        let overrides: URL?
        var metadata = [Glider4Importer.RoomMetadata]()
        do {
            if classic {
                let parts = try Glider4Bundle.sourceFiles(startingAt: source.url)
                let imported = try Glider4Importer.importHouseWithMetadata(parts.map(\.data), name: source.name)
                house = imported.house
                metadata = imported.metadata
                overrides = assets.appendingPathComponent("Glider4/pro")
            } else {
                house = try HouseFile.read(Data(contentsOf: source.houseDataURL))
                overrides = source.imagesURL
            }
        } catch { return nil }
        guard !Task.isCancelled else { return nil }
        let sprites = SpriteStore { id in
            if id == Glider4FlightArt.sheetID || id == Glider4FlightArt.maskID {
                return assets.appendingPathComponent("Glider4/images/\(-id).png")
            }
            if let url = overrides?.appendingPathComponent("\(id).png"),
               FileManager.default.fileExists(atPath: url.path) { return url }
            let url = assets.appendingPathComponent("Images/\(id).png")
            if FileManager.default.fileExists(atPath: url.path) { return url }
            return nil
        }
        let rt = HouseRuntime(house: house, boundsResource: source.loadBoundsResource(), pictExists: sprites.pictExists)
        if classic {
            rt.isGlider4Era = true
            rt.glider4Rooms = metadata
            applyGlider4Art(rt)
        }
        let play = GamePlay(rt: rt, sprites: sprites)
        play.skipScoreboardRender = true
        play.isGlider4Era = classic
        play.newGame()
        if let saved, saved.house.rooms.count == house.rooms.count {
            play.resumeSavedGame(house: SavedGameStore.upgradeHouseState(saved.house, using: house),
                                 roomNumber: saved.roomNumber, gliderDest: saved.gliderDest,
                                 facingLeft: saved.facingLeft, mortals: saved.mortals, score: saved.score,
                                 bands: saved.bands, battery: saved.battery, foil: saved.foil)
        }
        let roomRect = CGRect(x: 0, y: GC.scoreboardTall, width: GC.roomWide, height: GC.tileHigh)
        guard let image = play.currentFrameImage()?.cropping(to: roomRect) else { return nil }
        let rooms = house.rooms.filter { Int($0.suite) != GC.roomIsEmpty }.count
        let result = TVPreview(image: image, rooms: rooms, roomName: play.displayedRoomName, score: saved?.score)
        if !resume { openings[source.url] = result }
        return result
    }

    private func checkpoint(_ house: HouseBundle, resume: Bool) -> SavedGameState? {
        guard resume else { return nil }
        return SavedGameStore.standard.load(houseName: house.storageKey)
    }
}
#endif
