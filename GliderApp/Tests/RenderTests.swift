import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

@testable import Glider

/// Renders rooms from the classic houses to PNG files for visual inspection.
final class RenderTests: XCTestCase {
    private func makePlay(_ houseName: String) throws -> GamePlay {
        guard let bundle = AssetStore.bundledHouses.first(where: { $0.name == houseName }) else {
            throw XCTSkip("\(houseName) missing")
        }
        guard let session = GameSession(bundle: bundle) else {
            XCTFail("Could not load \(houseName)")
            throw XCTSkip("load failure")
        }
        return session.play
    }

    private func writePNG(_ image: CGImage, _ path: String) {
        let url = URL(fileURLWithPath: path)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return
        }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }

    func testRenderSlumberlandRooms() throws {
        let play = try makePlay("Slumberland")
        play.newGame()
        for frame in 0..<40 {
            play.stepFrame()
            if frame % 10 == 0, let img = play.currentFrameImage() {
                writePNG(img, "/tmp/glider-slumberland-frame\(frame).png")
            }
        }
        if let img = play.currentFrameImage() {
            writePNG(img, "/tmp/glider-slumberland-final.png")
        }
        XCTAssertNotNil(play.currentFrameImage())
    }

    func testRenderVariousRooms() throws {
        let play = try makePlay("The Asylum Pro")
        play.newGame()
        play.stepFrame()
        for roomNum in stride(from: 0, to: min(play.rt.numberOfRooms, 12), by: 3) {
            guard Int(play.rt.house.rooms[roomNum].suite) != GC.roomIsEmpty else { continue }
            play.forceThisRoom(roomNum)
            play.determineRoomOpenings()
            play.drawLocale()
            play.renderFrame()
            if let img = play.currentFrameImage() {
                writePNG(img, "/tmp/glider-asylum-room\(roomNum).png")
            }
        }
    }

    private func argbPixel(_ map: PixelMap, x: Int, y: Int) throws -> (a: UInt8, r: UInt8, g: UInt8, b: UInt8) {
        let ptr = try XCTUnwrap(map.context.data).assumingMemoryBound(to: UInt8.self)
        let offset = y * map.context.bytesPerRow + x * 4
        return (ptr[offset], ptr[offset + 1], ptr[offset + 2], ptr[offset + 3])
    }

    func testPROGreaseReBackUpAfterLightingToggleDoesNotStampBlackBox() throws {
        var room = Room(
            name: PascalString("DarkGrease", capacity: 28),
            bounds: 0,
            leftStart: 0,
            rightStart: 0,
            unusedByte: 0,
            visited: 0,
            background: Int16(GC.simpleRoom),
            tiles: [0, 1, 2, 3, 4, 5, 6, 7],
            floor: 0,
            suite: 0,
            openings: 0,
            numObjects: 0,
            objects: [HouseObject?](repeating: nil, count: Room.maxObjects),
            rawObjectSlots: []
        )
        // Slot 0: light that starts OFF so room enters dark.
        room.objects[0] = HouseObject(
            what: ObjectWhat.invisLight,
            data: .light(topLeft: QDPoint(v: 0, h: 0), length: 0, byte0: 0, byte1: 0, initial: 0, state: 0)
        )
        // Slot 1: standing PRO grease jar on the wall/floor.
        room.objects[1] = HouseObject(
            what: ObjectWhat.greaseRt,
            data: .bonus(topLeft: QDPoint(v: 200, h: 120), length: 80, points: 0, state: 1, initial: 1)
        )
        room.objectsDidChange()

        var house = House.empty(name: "GreaseLight")
        house.rooms = [room]
        let rt = HouseRuntime(house: house)
        let sprites = SpriteStore(resolve: { id in
            Bundle.main.resourceURL?.appendingPathComponent("GameAssets/Images/\(id).png")
        })
        let play = GamePlay(rt: rt, sprites: sprites)
        play.newGame()
        XCTAssertEqual(play.numLights, 0, "Room should start dark")

        // Turn the light on and refresh lighting (triggers reBackUpGrease).
        XCTAssertTrue(play.setObjectState(room: 0, object: 0, action: GC.forceOn, local: 0))
        play.redrawRoomLighting()
        XCTAssertGreaterThan(play.numLights, 0, "Room should now be lit")

        let greaseIndex = try XCTUnwrap(play.grease.indices.first)
        let greaseRect = play.grease[greaseIndex].dest
        let hotNum = play.grease[greaseIndex].hotNum
        play.spillGrease(who: greaseIndex, index: hotNum)
        // Advance through the falling frames into the spill phase.
        for _ in 0..<20 where play.grease[greaseIndex].mode < 2 {
            play.handleGrease()
        }
        XCTAssertGreaterThanOrEqual(play.grease[greaseIndex].mode, 2)

        // The upper corner of the grease rect sits above the knocked-over jar
        // and must show lit background, not a solid black rectangle baked while dark.
        var nonBlackPixels = 0
        for y in Int(greaseRect.top)..<min(Int(greaseRect.top) + 8, Int(greaseRect.bottom)) {
            for x in Int(greaseRect.left)..<Int(greaseRect.right) {
                let p = try argbPixel(play.backMap, x: x, y: y)
                if p.r > 0 || p.g > 0 || p.b > 0 {
                    nonBlackPixels += 1
                }
            }
        }
        XCTAssertGreaterThan(nonBlackPixels, 0, "Falling PRO grease stamped a black box from stale dark backup")
    }

    func testPixelMapPartialCropClipsWithoutStretching() throws {
        let src = PixelMap(width: 32, height: 32)
        src.colorRect(QDRect(x: 0, y: 0, width: 16, height: 32), 215) // red-ish palette index
        src.colorRect(QDRect(x: 16, y: 0, width: 16, height: 32), 35) // blue-ish palette index
        let img = try XCTUnwrap(src.makeImage())
        let expectedBlue = try argbPixel(src, x: 24, y: 16)

        let dst = PixelMap(width: 32, height: 32)
        dst.fillWhite(QDRect(x: 0, y: 0, width: 32, height: 32))
        dst.copyBits(
            from: img,
            srcRect: QDRect(x: 16, y: 0, width: 32, height: 32),
            destRect: QDRect(x: 0, y: 0, width: 32, height: 32)
        )

        let leftHalf = try argbPixel(dst, x: 8, y: 16)
        let rightHalf = try argbPixel(dst, x: 24, y: 16)
        XCTAssertEqual(leftHalf.r, expectedBlue.r)
        XCTAssertEqual(leftHalf.g, expectedBlue.g)
        XCTAssertEqual(leftHalf.b, expectedBlue.b)
        XCTAssertEqual(rightHalf.r, 255, "Out-of-bounds crop must clip instead of stretching")
        XCTAssertEqual(rightHalf.g, 255)
        XCTAssertEqual(rightHalf.b, 255)
    }

    func testPixelMapFastBlitAndSameMapOverlapPreservePixels() throws {
        let src = PixelMap(width: 20, height: 20)
        src.fillWhite(QDRect(x: 0, y: 0, width: 20, height: 20))
        src.colorRect(QDRect(x: 2, y: 3, width: 6, height: 4), 255)

        let dst = PixelMap(width: 20, height: 20)
        dst.fillWhite(QDRect(x: 0, y: 0, width: 20, height: 20))
        dst.copyBits(
            from: src,
            srcRect: QDRect(x: 2, y: 3, width: 6, height: 4),
            destRect: QDRect(x: 5, y: 6, width: 6, height: 4)
        )
        let inside = try argbPixel(dst, x: 7, y: 7)
        let outside = try argbPixel(dst, x: 4, y: 7)
        XCTAssertEqual(inside.r, 0)
        XCTAssertEqual(outside.r, 255)

        // Overlapping self-blit downward and rightward (exercises memmove reverse row loop).
        dst.copyBits(
            from: dst,
            srcRect: QDRect(x: 5, y: 6, width: 6, height: 4),
            destRect: QDRect(x: 7, y: 8, width: 6, height: 4)
        )
        let shifted = try argbPixel(dst, x: 12, y: 11)
        XCTAssertEqual(shifted.r, 0)
    }

    func testPixelMapCheckerboardParity() throws {
        let map = PixelMap(width: 16, height: 16)
        map.fillWhite(QDRect(x: 0, y: 0, width: 16, height: 16))
        map.ditherPoly([(2, 3), (10, 3), (10, 11), (2, 11)])
        for y in 3..<11 {
            for x in 2..<10 {
                let p = try argbPixel(map, x: x, y: y)
                if (x + y) % 2 == 0 {
                    XCTAssertEqual(p.r, 0, "Expected black pixel at (\(x), \(y))")
                } else {
                    XCTAssertEqual(p.r, 255, "Expected white pixel at (\(x), \(y))")
                }
            }
        }
    }

    func testSkipScoreboardRenderLeavesTopStripUntouched() throws {
        let play = try makePlay("Slumberland")
        play.newGame()
        play.skipScoreboardRender = true
        play.finalMap.colorRect(QDRect(x: 0, y: 0, width: GC.roomWide, height: GC.scoreboardTall), 215)
        let sentinel = try argbPixel(play.finalMap, x: 40, y: 10)
        play.renderFrame()
        let after = try argbPixel(play.finalMap, x: 40, y: 10)
        XCTAssertEqual(after.r, sentinel.r)
        XCTAssertEqual(after.g, sentinel.g)
        XCTAssertEqual(after.b, sentinel.b)
    }
}
