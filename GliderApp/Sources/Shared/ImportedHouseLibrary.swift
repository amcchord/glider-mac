import CryptoKit
import Foundation

enum HouseImportIssue: LocalizedError {
    case missingContinuation(String)
    case invalidChain
    case tooManyRooms
    case multipleHouses
    case emptyName
    case notImported

    var errorDescription: String? {
        switch self {
        case .missingContinuation(let name):
            return "This house also needs “\(name)”. Put the linked files in one folder, then choose that folder."
        case .invalidChain:
            return "The linked house files don’t match. Choose a folder with all the original parts of one house."
        case .tooManyRooms:
            return "This Glider 4 house is too large. Linked houses can have up to \(Glider4Importer.maximumLinkedRooms) rooms."
        case .multipleHouses:
            return "This folder contains several houses. Choose a folder containing one house and its linked files."
        case .emptyName:
            return "Enter a name for the house."
        case .notImported:
            return "Only imported houses can be renamed or deleted."
        }
    }
}

/// Stores original house files, not converted output, so a later version of
/// the importer can still correct an existing house. Publishing the entire
/// entry in one rename keeps failed imports out of the picker.
struct ImportedHouseLibrary {
    static let standard: ImportedHouseLibrary = {
        let dir = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glider/ImportedHouses", isDirectory: true)
        let library = ImportedHouseLibrary(directory: dir)
        library.sweepOrphanedStagingDirectories()
        return library
    }()
    let directory: URL
    private let fm = FileManager.default

    private struct Record: Codable {
        let title: String
        let file: String
    }

    var houses: [HouseBundle] {
        let entries = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                    options: .skipsHiddenFiles)) ?? []
        return entries.compactMap(bundle(at:)).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Removes stale hidden `.UUID` staging directories left behind by crashed
    /// or interrupted imports.
    func sweepOrphanedStagingDirectories() {
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return
        }
        for entry in entries {
            let name = entry.lastPathComponent
            guard name.hasPrefix(".") else { continue }
            let candidate = String(name.dropFirst())
            guard UUID(uuidString: candidate) != nil else { continue }
            try? fm.removeItem(at: entry)
        }
    }

    /// Deletes an imported house along with its saved flight, score board, and
    /// migration/checkpoint flags.
    func deleteHouse(
        _ house: HouseBundle,
        savedGames: SavedGameStore = .standard,
        defaults: UserDefaults = .standard
    ) throws {
        guard let entry = entryDirectory(for: house) else {
            throw HouseImportIssue.notImported
        }
        if fm.fileExists(atPath: entry.path) {
            try fm.removeItem(at: entry)
        }
        let key = house.storageKey
        savedGames.removeSave(for: key)
        HighScoreStore.removeBoard(for: key, defaults: defaults)
        defaults.removeObject(forKey: "finishedCheckpoint-" + key)
        defaults.removeObject(forKey: "migratedSave-" + key)
        if defaults.string(forKey: "lastPlayedHouse") == key {
            defaults.removeObject(forKey: "lastPlayedHouse")
        }
    }

    /// Renames an imported house while preserving its `persistenceID`, saved
    /// flight, and high-score board.
    func renameHouse(_ house: HouseBundle, to newTitle: String) throws -> HouseBundle {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw HouseImportIssue.emptyName }
        guard let entry = entryDirectory(for: house) else {
            throw HouseImportIssue.notImported
        }
        let recordURL = entry.appendingPathComponent("record.json")
        let data = try Data(contentsOf: recordURL)
        let existing = try JSONDecoder().decode(Record.self, from: data)
        let title = deduplicatedTitle(trimmed, excludingStorageKey: house.storageKey)
        let updated = Record(title: title, file: existing.file)
        try JSONEncoder().encode(updated).write(to: recordURL, options: .atomic)
        let source = entry.appendingPathComponent("source").appendingPathComponent(existing.file)
        return HouseBundle(
            name: title,
            url: source,
            persistenceID: house.persistenceID)
    }

    private func entryDirectory(for house: HouseBundle) -> URL? {
        guard let persistenceID = house.persistenceID,
              persistenceID.hasPrefix("import-") else {
            return nil
        }
        let key = String(persistenceID.dropFirst("import-".count))
        guard !key.isEmpty, key == (key as NSString).lastPathComponent, key != ".", key != ".." else {
            return nil
        }
        return directory.appendingPathComponent(key, isDirectory: true)
    }

    private func deduplicatedTitle(_ base: String, excludingStorageKey excludedKey: String? = nil) -> String {
        var existingTitles = Set<String>()
        for bundled in AssetStore.bundledHouses + AssetStore.bundledGlider4Houses {
            existingTitles.insert(bundled.name.lowercased())
        }
        for imported in houses {
            if let excludedKey, imported.storageKey == excludedKey {
                continue
            }
            existingTitles.insert(imported.name.lowercased())
        }
        var title = base
        var ordinal = 2
        while existingTitles.contains(title.lowercased()) {
            title = "\(base) (\(ordinal))"
            ordinal += 1
        }
        return title
    }

    /// Finder, Files and document providers may grant access only for this
    /// request. Coordinate the read and finish copying before releasing it.
    func importDocument(at url: URL) throws -> HouseBundle {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<HouseBundle, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { resolved in
            result = Result { try importHouse(at: resolved) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    /// Never replace unsaved edits or a live run just because another app
    /// opened a file. The imported house remains available in both pickers.
    func receiveDocument(at url: URL, busy: Bool, open: (HouseBundle) -> Bool) -> String? {
        do {
            let house = try importDocument(at: url)
            if busy { return "Imported “\(house.name)”. Open it from Houses when you’re ready." }
            if open(house) { return nil }
            return "Couldn’t open “\(house.name)”."
        } catch let issue as HouseImportIssue {
            return issue.localizedDescription
        } catch {
            return Self.userMessage(for: error)
        }
    }

    static func userMessage(for error: Error) -> String {
        if let issue = error as? HouseImportIssue {
            return issue.localizedDescription
        }
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain {
            switch nsError.code {
            case CocoaError.fileReadNoPermission.rawValue,
                 CocoaError.fileWriteNoPermission.rawValue:
                return "Couldn’t open house because access to the file was denied."
            case CocoaError.fileWriteOutOfSpace.rawValue:
                return "Couldn’t import house because there isn’t enough storage space available."
            case CocoaError.fileReadNoSuchFile.rawValue,
                 CocoaError.fileNoSuchFile.rawValue:
                return "The selected house file couldn’t be found. If it’s in iCloud Drive, download it to this device first."
            case CocoaError.ubiquitousFileUnavailable.rawValue,
                 CocoaError.ubiquitousFileNotUploadedDueToQuota.rawValue:
                return "This house is in iCloud Drive and isn’t downloaded yet. Download it to this device, then try again."
            default:
                break
            }
        }
        return "Couldn’t open house. Choose a Glider PRO house or an original Glider 4 file."
    }

    private func bundle(at entry: URL) -> HouseBundle? {
        guard let data = try? Data(contentsOf: entry.appendingPathComponent("record.json")),
              let record = try? JSONDecoder().decode(Record.self, from: data),
              record.file == (record.file as NSString).lastPathComponent else { return nil }
        let source = entry.appendingPathComponent("source").appendingPathComponent(record.file)
        guard fm.fileExists(atPath: source.path) else { return nil }
        return HouseBundle(name: record.title, url: source,
                           persistenceID: "import-" + entry.lastPathComponent)
    }

    func importHouse(at url: URL) throws -> HouseBundle {
        let name = url.deletingPathExtension().lastPathComponent
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        if values.isDirectory == true, !fm.fileExists(atPath: url.appendingPathComponent("house.dat").path) {
            // A Files grant for a single classic file need not grant access
            // to its siblings. Selecting the containing folder grants the chain.
            let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]
            let entries = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys),
                                                    options: .skipsHiddenFiles)
            let candidates: [HouseBundle] = entries.compactMap { entry in
                guard let info = try? entry.resourceValues(forKeys: keys), info.isRegularFile == true,
                      info.isSymbolicLink != true, info.fileSize == Glider4Importer.fileSize,
                      let data = try? Data(contentsOf: entry), Glider4Importer.looksLikeGlider4House(data) else { return nil }
                return HouseBundle(name: entry.deletingPathExtension().lastPathComponent, url: entry)
            }
            let roots = AssetStore.startingGlider4Houses(from: candidates)
            if roots.count > 1 { throw HouseImportIssue.multipleHouses }
            guard let first = roots.first else { throw CocoaError(.fileReadCorruptFile) }
            return try importHouse(at: first.url)
        }
        let stage = directory.appendingPathComponent("." + UUID().uuidString, isDirectory: true)
        let source = stage.appendingPathComponent("source", isDirectory: true)
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        var digests: [(path: String, digest: SHA256.Digest)] = []
        func store(_ data: Data, as path: String) throws {
            let target = source.appendingPathComponent(path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target)
            digests.append((path, SHA256.hash(data: data)))
        }
        func readFile(_ file: URL) throws -> Data {
            let flags = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard flags.isRegularFile == true, flags.isSymbolicLink != true else {
                throw CocoaError(.fileReadUnknown)
            }
            return try Data(contentsOf: file, options: .mappedIfSafe)
        }
        func validate(_ data: Data) throws {
            let house = try HouseFile.read(data)
            guard house.rooms.contains(where: { Int($0.suite) != GC.roomIsEmpty }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }

        var file = url.lastPathComponent
        var continuationNames: [String] = []
        var titleBase = name
        if values.isDirectory == true {
            // Do not copy unrelated contents of a folder selected in Files.
            let data = try readFile(url.appendingPathComponent("house.dat"))
            try validate(data)
            try store(data, as: file + "/house.dat")
            for sidecar in ["bounds.json", "glider4.json", "g4music.wav", "g4bass.wav"] {
                let item = url.appendingPathComponent(sidecar)
                if fm.fileExists(atPath: item.path) {
                    let flags = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    if flags?.isRegularFile == true, flags?.isSymbolicLink != true {
                        try store(readFile(item), as: file + "/" + sidecar)
                    }
                }
            }
            for (folder, ext) in [("images", "png"), ("sounds", "wav")] {
                let folderURL = url.appendingPathComponent(folder)
                guard fm.fileExists(atPath: folderURL.path) else { continue }
                let type = try folderURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard type.isDirectory == true, type.isSymbolicLink != true else { continue }
                for item in try fm.contentsOfDirectory(
                    at: folderURL,
                    includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                    options: .skipsHiddenFiles
                ) where item.pathExtension.lowercased() == ext {
                    // Skip stray symlinks or subdirectories instead of failing the import.
                    let itemFlags = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard itemFlags?.isRegularFile == true, itemFlags?.isSymbolicLink != true else { continue }
                    try store(readFile(item), as: file + "/" + folder + "/" + item.lastPathComponent)
                }
            }
        } else {
            let data = try readFile(url)
            if Glider4Importer.looksLikeGlider4House(data) {
                let chain = try Glider4Bundle.sourceFiles(startingAt: url, requireContinuations: true)
                guard let root = chain.first else { throw HouseImportIssue.invalidChain }
                file = root.url.lastPathComponent
                titleBase = root.url.deletingPathExtension().lastPathComponent
                continuationNames = chain.dropFirst().map { $0.url.lastPathComponent }
                // Validate all rooms before installing a catalog entry.
                let imported = try Glider4Importer.importHouseWithMetadata(chain.map(\.data), name: titleBase)
                guard !imported.house.rooms.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                for part in chain { try store(part.data, as: part.url.lastPathComponent) }
            } else {
                try validate(data)
                try store(data, as: file)
            }
        }

        let sortedParts = digests.sorted(by: { $0.path < $1.path })
        func keyForEntry(named filename: String) -> String {
            var hash = SHA256()
            hash.update(data: Data(filename.utf8))
            hash.update(data: Data([0]))
            for part in sortedParts {
                hash.update(data: Data(part.path.utf8))
                hash.update(data: Data([0]))
                hash.update(data: Data(part.digest))
            }
            return hash.finalize().map { String(format: "%02x", $0) }.joined()
        }
        let key = keyForEntry(named: file)
        let destination = directory.appendingPathComponent(key, isDirectory: true)
        if let installed = bundle(at: destination) { return installed }
        // Version 1.6 keyed a complete chain by the part the player picked.
        // Keep the old entry and its saves, score book and user-edited title.
        for part in continuationNames {
            let oldEntry = directory.appendingPathComponent(keyForEntry(named: part), isDirectory: true)
            if let installed = bundle(at: oldEntry) { return installed }
        }
        let title = deduplicatedTitle(titleBase)
        try JSONEncoder().encode(Record(title: title, file: file))
            .write(to: stage.appendingPathComponent("record.json"))
        do {
            try fm.moveItem(at: stage, to: destination)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // Concurrent identical import won the rename race; return it cleanly.
            if let installed = bundle(at: destination) {
                return installed
            }
            throw error
        }
        return HouseBundle(name: title, url: destination.appendingPathComponent("source").appendingPathComponent(file),
                           persistenceID: "import-" + key)
    }
}
