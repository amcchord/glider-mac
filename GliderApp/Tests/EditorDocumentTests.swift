import XCTest
@testable import Glider

final class EditorDocumentTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: scratch)
    }

    func testUndoRedoTracksSavePointAcrossBranchesAndNoOpEdits() throws {
        let editor = EditorModel.newHouse()
        editor.setRoomName("First")
        XCTAssertTrue(editor.save(to: scratch.appendingPathComponent("Test.gliderhouse")))
        editor.undo()
        XCTAssertTrue(editor.isDirty)
        editor.redo()
        XCTAssertFalse(editor.isDirty)
        editor.setRoomName("Second")
        editor.undo()
        XCTAssertFalse(editor.isDirty)
        editor.moveObject(0, dh: 0, dv: 0)
        XCTAssertFalse(editor.isDirty)
        XCTAssertTrue(editor.canRedo)
        editor.setRoomName("Third")
        XCTAssertTrue(editor.isDirty)
        XCTAssertFalse(editor.canRedo)
        editor.undo()
        XCTAssertFalse(editor.isDirty)
    }

    func testImportedOriginalIsNotAnInPlaceEditingTarget() throws {
        let library = ImportedHouseLibrary(directory: scratch.appendingPathComponent("library"))
        let bundled = try XCTUnwrap(AssetStore.bundledHouses.first { $0.name == "Fun House" })
        let imported = try library.importHouse(at: bundled.url)
        let editor = try XCTUnwrap(EditorModel(bundle: imported))
        XCTAssertNil(editor.saveURL)
        editor.setRoomName("Exported")
        let copy = scratch.appendingPathComponent("Copy.glider-house", isDirectory: true)
        XCTAssertTrue(editor.save(to: copy))
        XCTAssertEqual(editor.saveURL, copy)
        XCTAssertEqual(try Data(contentsOf: imported.houseDataURL), try Data(contentsOf: bundled.houseDataURL))
    }

    func testPackageRetainsCompanionsAndClassicMetadataOnRepeatedSave() throws {
        let raw = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House" })
        let source = raw.resolvingGlider4()
        let editor = try XCTUnwrap(EditorModel(bundle: source))
        let copy = scratch.appendingPathComponent("Edited.glider-house", isDirectory: true)
        XCTAssertTrue(editor.save(to: copy))
        let extra = copy.appendingPathComponent("Author Notes.txt")
        let notes = Data("My house".utf8)
        try notes.write(to: extra)
        editor.setRoomName("Edited")
        XCTAssertTrue(editor.saveInPlaceOrAs())
        XCTAssertEqual(try Data(contentsOf: extra), notes)
        let metadata = try JSONDecoder().decode(Glider4Importer.HouseMetadata.self,
            from: Data(contentsOf: copy.appendingPathComponent("glider4.json")))
        XCTAssertEqual(metadata.rooms.count, editor.rt.glider4Rooms.count)
        XCTAssertEqual(metadata.pictFile, try Glider4Importer.fileInfo(Data(contentsOf: raw.url)).pictFile)
        let reopened = try XCTUnwrap(EditorModel(bundle: HouseBundle(name: "Edited", url: copy)))
        XCTAssertEqual(reopened.currentRoom?.name.string, "Edited")
        XCTAssertTrue(reopened.rt.isGlider4Era)
        try FileManager.default.moveItem(at: copy, to: scratch.appendingPathComponent("Moved.glider-house"))
        try notes.write(to: copy)
        editor.setRoomName("Another change")
        XCTAssertFalse(editor.saveInPlaceOrAs())
        XCTAssertTrue(editor.isDirty)
        XCTAssertEqual(try Data(contentsOf: copy), notes)
    }

    func testFailedResumeDoesNotReplaceCurrentEditorWithNewGame() throws {
        let model = AppModel()
        let editor = EditorModel.newHouse()
        model.editorModel = editor
        var house = try XCTUnwrap(AssetStore.bundledHouses.first { $0.name == "Fun House" })
        house.persistenceID = UUID().uuidString
        XCTAssertFalse(model.openHouse(house, resumeSaved: true))
        XCTAssertTrue(model.editorModel === editor)
        XCTAssertNil(model.session)
    }

    func testClassicHazardCopyAndMoveKeepOriginalTravelAndUndo() throws {
        let raw = try XCTUnwrap(AssetStore.bundledGlider4Houses.first { $0.name == "The House" })
        let editor = try XCTUnwrap(EditorModel(bundle: raw.resolvingGlider4()))
        for (index, room) in editor.rt.glider4Rooms.enumerated() {
            guard let (slot, object) = room.objects.sorted(by: { $0.key < $1.key }).first(where: {
                (32...35).contains($0.value.objectIs) && $0.value.bounds.top < 300 && $0.value.bounds.left < 490
            }) else { continue }
            editor.jumpToObject(room: index, slot: slot)
            editor.copySelectedObject()
            editor.pasteObject()
            let copiedSlot = try XCTUnwrap(editor.selectedObject)
            XCTAssertNotEqual(copiedSlot, slot)
            let copy = try XCTUnwrap(editor.rt.glider4Rooms[index].objects[copiedSlot])
            XCTAssertEqual(copy.bounds, object.bounds.offsetBy(dh: 12, dv: 12))
            XCTAssertEqual(copy.amount, object.amount + 12)
            editor.moveObject(copiedSlot, dh: -4, dv: -5)
            XCTAssertEqual(editor.rt.glider4Rooms[index].objects[copiedSlot]?.amount, object.amount + 7)
            let url = scratch.appendingPathComponent("Hazard.glider-house")
            XCTAssertTrue(editor.save(to: url))
            let reopened = try XCTUnwrap(EditorModel(bundle: HouseBundle(name: "Hazard", url: url)))
            let saved = try XCTUnwrap(reopened.rt.glider4Rooms[index].objects[copiedSlot])
            XCTAssertEqual(saved.bounds, copy.bounds.offsetBy(dh: -4, dv: -5))
            XCTAssertEqual(saved.amount, object.amount + 7)
            editor.undo()
            XCTAssertEqual(editor.rt.glider4Rooms[index].objects[copiedSlot]?.amount, copy.amount)
            editor.undo()
            XCTAssertNil(editor.rt.glider4Rooms[index].objects[copiedSlot])
            XCTAssertEqual(editor.rt.glider4Rooms[index].objects[slot]?.bounds, object.bounds)
            return
        }
        XCTFail("Expected an animated hazard in The House")
    }
}
