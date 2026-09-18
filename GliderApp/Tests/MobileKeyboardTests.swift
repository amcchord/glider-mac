import XCTest
@testable import Glider

final class MobileKeyboardTests: XCTestCase {
    func testDefaultsPreserveAliasesAndDirectionalEnergy() {
        let bindings = MobileKeyboardBindings()
        XCTAssertEqual(bindings.action(for: 80), .moveLeft)
        XCTAssertEqual(bindings.action(for: 4), .moveLeft)
        XCTAssertEqual(bindings.action(for: 82), .fire)
        let controls = ControlZoneSnapshot(activeZones: Set([79, 20].compactMap { bindings.action(for: $0)?.zone }))
        XCTAssertTrue(controls.moveRightHeld)
        XCTAssertFalse(controls.moveLeftHeld)
        XCTAssertTrue(controls.energizeHeld)
    }

    func testAssignmentReplacesAliasesAndSwapsConflictWithoutLosingAnAction() {
        var bindings = MobileKeyboardBindings()
        XCTAssertTrue(bindings.assign(.init(code: 13, label: "J"), to: .moveLeft))
        XCTAssertNil(bindings.action(for: 80))
        XCTAssertNil(bindings.action(for: 4))
        XCTAssertEqual(bindings.action(for: 13), .moveLeft)
        XCTAssertTrue(bindings.assign(.init(code: 13, label: "J"), to: .fire))
        XCTAssertEqual(bindings.action(for: 13), .fire)
        XCTAssertEqual(bindings.action(for: 44), .moveLeft)
        XCTAssertNil(bindings.action(for: 82))
        XCTAssertEqual(Set(MobileKeyboardAction.allCases.flatMap { bindings.keys(for: $0).map(\.code) }).count,
                       MobileKeyboardAction.allCases.flatMap { bindings.keys(for: $0) }.count)
    }

    func testAssigningAnAliasAlsoResolvesTheConflict() {
        var bindings = MobileKeyboardBindings()
        bindings.assign(.init(code: 4, label: "A"), to: .fire)
        XCTAssertEqual(bindings.action(for: 4), .fire)
        XCTAssertEqual(bindings.action(for: 44), .moveLeft)
        XCTAssertNil(bindings.action(for: 80))
    }

    func testReservedKeysCannotBeReassignedButPauseCan() {
        var bindings = MobileKeyboardBindings()
        for code in [40, 41, 43, 227] {
            XCTAssertFalse(bindings.assign(.init(code: code, label: "Reserved"), to: .fire))
        }
        bindings.assign(.init(code: 14, label: "K"), to: .pause)
        XCTAssertEqual(bindings.action(for: 14), .pause)
        XCTAssertEqual(bindings.action(for: 41), .pause)
        XCTAssertEqual(bindings.action(for: 43), .pause)
        XCTAssertNil(bindings.action(for: 19))
    }

    func testMappingsPersistAndResetWithoutChangingMacControls() throws {
        let name = "MobileKeyboardTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(17, forKey: "keyLeft")
        let settings = MobileKeyboardSettings(defaults: defaults)
        settings.assign(.init(code: 13, label: "J"), to: .moveLeft)
        let restored = MobileKeyboardSettings(defaults: defaults)
        XCTAssertEqual(restored.bindings.action(for: 13), .moveLeft)
        restored.reset()
        XCTAssertEqual(MobileKeyboardSettings(defaults: defaults).bindings, MobileKeyboardBindings())
        XCTAssertEqual(defaults.integer(forKey: "keyLeft"), 17)
    }
}
