import AppKit
import XCTest
@testable import Glider

final class MacKeyboardTests: XCTestCase {
    func testRemappingSwapsOccupiedKeyAndPreservesOtherBindings() {
        var keys = KeyBindings()
        XCTAssertTrue(keys.assign(keys.band, to: .right))
        XCTAssertEqual(keys.band, 124)
        XCTAssertEqual(keys.right, 49)
        XCTAssertTrue(keys.assign(38, to: .right))
        XCTAssertEqual(keys.right, 38)
        XCTAssertEqual(keys.left, 123)
        XCTAssertEqual(keys.battery, 125)
    }

    func testReservedKeysLeaveBindingsIntact() {
        var keys = KeyBindings()
        for key: UInt16 in [36, 48, 53, 55, 56, 58, 76] {
            XCTAssertFalse(keys.assign(key, to: .band))
        }
        XCTAssertEqual(keys, KeyBindings())
    }
}
