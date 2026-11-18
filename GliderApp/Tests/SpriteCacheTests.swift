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
}
