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
}
