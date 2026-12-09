import XCTest
@testable import Glider

final class SpriteCacheTests: XCTestCase {
    func testMissingArtIsLookedUpOnceUntilInvalidation() {
        var lookups = 0
        let sprites = SpriteStore { _ in lookups += 1; return nil }
        for _ in 0..<30 { XCTAssertFalse(sprites.pictExists(3021)) }
        XCTAssertEqual(lookups, 1)
        sprites.invalidate()
        XCTAssertNil(sprites.image(3021))
        XCTAssertEqual(lookups, 2)
    }

    func testChangingResolverCanRecoverAPreviouslyMissingSheet() throws {
        let image = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent("GameAssets/Images/1000.png")
        let sprites = SpriteStore { _ in nil }
        XCTAssertNil(sprites.image(3021))
        sprites.resolve = { _ in image }
        XCTAssertNotNil(sprites.image(3021))
    }

    func testNonExistentFileURLReturnsNilCleanly() {
        let missing = URL(fileURLWithPath: "/tmp/glider-nonexistent-sprite-999999.png")
        let sprites = SpriteStore { _ in missing }
        XCTAssertNil(sprites.image(9999))
        XCTAssertFalse(sprites.pictExists(9999))
    }

    func testApplyMaskClearsOutOfBoundsAndTransparentPixels() throws {
        let colorMap = PixelMap(width: 8, height: 8)
        colorMap.colorRect(QDRect(x: 0, y: 0, width: 8, height: 8), 215)
        let img = try XCTUnwrap(colorMap.makeImage())

        // Smaller 4x4 mask: left 2 columns opaque black (keep), right 2 columns white (drop).
        let maskMap = PixelMap(width: 4, height: 4)
        maskMap.fillWhite(QDRect(x: 0, y: 0, width: 4, height: 4))
        maskMap.paintRect(QDRect(x: 0, y: 0, width: 2, height: 4))
        let maskImg = try XCTUnwrap(maskMap.makeImage())

        let masked = try XCTUnwrap(SpriteStore.applyMask(img, mask: maskImg))
        XCTAssertEqual(masked.width, 8)
        XCTAssertEqual(masked.height, 8)

        let out = PixelMap(width: 8, height: 8)
        out.context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
        out.copyBits(
            from: masked,
            srcRect: QDRect(x: 0, y: 0, width: 8, height: 8),
            destRect: QDRect(x: 0, y: 0, width: 8, height: 8)
        )
        let ptr = try XCTUnwrap(out.context.data).assumingMemoryBound(to: UInt8.self)
        func alphaAt(_ x: Int, _ y: Int) -> UInt8 {
            ptr[y * out.context.bytesPerRow + x * 4]
        }
        XCTAssertEqual(alphaAt(1, 2), 255, "Black pixel inside mask must stay opaque")
        XCTAssertEqual(alphaAt(3, 2), 0, "White pixel inside mask must become transparent")
        XCTAssertEqual(alphaAt(6, 2), 0, "Pixel beyond mask width must become transparent")
        XCTAssertEqual(alphaAt(1, 6), 0, "Pixel beyond mask height must become transparent")

        // Transparent (alpha == 0) mask pixel must also produce alpha 0.
        let clearMask = PixelMap(width: 8, height: 8)
        clearMask.context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
        let clearMasked = try XCTUnwrap(SpriteStore.applyMask(img, mask: try XCTUnwrap(clearMask.makeImage())))
        let clearOut = PixelMap(width: 8, height: 8)
        clearOut.context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
        clearOut.copyBits(
            from: clearMasked,
            srcRect: QDRect(x: 0, y: 0, width: 8, height: 8),
            destRect: QDRect(x: 0, y: 0, width: 8, height: 8)
        )
        let clearPtr = try XCTUnwrap(clearOut.context.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertEqual(clearPtr[0], 0, "Alpha-0 mask pixel must become transparent")
    }
}
