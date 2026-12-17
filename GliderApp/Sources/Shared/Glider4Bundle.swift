import Foundation
#if !os(WASI)

/// Separate conversions may be in use by different windows at the same time.
final class TemporaryHouseDirectory: Hashable {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Glider-" + UUID().uuidString, isDirectory: true)
            .appendingPathExtension("glider-house")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    static func == (lhs: TemporaryHouseDirectory, rhs: TemporaryHouseDirectory) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    deinit { try? FileManager.default.removeItem(at: url) }
}

/// Builds a playable .glider-house bundle from an original Glider 4.0 house
/// file, carrying the Glider 4-era artwork and sounds along as per-house
/// overrides so the game looks and sounds like 1991.
/// Object geometry adjustments for imported Glider 4 houses: era art keeps
/// its native size (clock 32x28, grease 32x29, candle 32x21, outlet 32x25
/// and tea kettle 41x30 in added sheet columns, switches 18x26 in an added
/// switch-sheet column).
func applyGlider4Overrides(_ rt: HouseRuntime, bundle: HouseBundle? = nil) {
    rt.isGlider4Era = true
    if let bundle {
        let sidecarURL = bundle.url.appendingPathComponent("glider4.json")
        if FileManager.default.fileExists(atPath: sidecarURL.path) {
            do {
                let data = try Data(contentsOf: sidecarURL)
                let decoder = JSONDecoder()
                if let versioned = try? decoder.decode(Glider4Importer.HouseMetadata.self, from: data) {
                    rt.glider4Rooms = versioned.rooms
                } else {
                    rt.glider4Rooms = try decoder.decode([Glider4Importer.RoomMetadata].self, from: data)
                }
            } catch {
                fputs("Glider: failed to decode glider4.json at \(sidecarURL.path): \(error)\n", stderr)
            }
        }
    }
    applyGlider4Art(rt)
}
#endif

func applyGlider4Art(_ rt: HouseRuntime) {
    // Native unscaled Glider 4 art slots placed in Glider4/pro/ sheets.
    rt.objectRectOverrides[ObjectWhat.floorVent] = QDRect(x: 48, y: 0, width: 48, height: 13)
    rt.objectRectOverrides[ObjectWhat.ceilingVent] = QDRect(x: 48, y: 13, width: 48, height: 12)
    rt.objectRectOverrides[ObjectWhat.ceilingBlower] = QDRect(x: 48, y: 25, width: 48, height: 13)
    rt.objectRectOverrides[ObjectWhat.leftFan] = QDRect(x: 48, y: 38, width: 35, height: 55)
    rt.objectRectOverrides[ObjectWhat.rightFan] = QDRect(x: 48, y: 93, width: 35, height: 54)
    rt.objectRectOverrides[ObjectWhat.candle] = QDRect(x: 0, y: 179, width: 32, height: 21)
    rt.objectRectOverrides[ObjectWhat.yellowClock] = QDRect(x: 88, y: 87, width: 32, height: 29)
    rt.objectRectOverrides[ObjectWhat.battery] = QDRect(x: 88, y: 116, width: 16, height: 26)
    rt.objectRectOverrides[ObjectWhat.bands] = QDRect(x: 88, y: 142, width: 32, height: 23)
    rt.objectRectOverrides[ObjectWhat.greaseRt] = QDRect(x: 88, y: 0, width: 32, height: 29)
    rt.objectRectOverrides[ObjectWhat.shredder] = QDRect(x: 80, y: 210, width: 64, height: 24)
    rt.objectRectOverrides[ObjectWhat.toaster] = QDRect(x: 80, y: 234, width: 38, height: 27)
    rt.objectRectOverrides[ObjectWhat.outlet] = QDRect(x: 80, y: 22, width: 32, height: 25)
    rt.objectRectOverrides[ObjectWhat.coffee] = QDRect(x: 80, y: 122, width: 41, height: 30)
    rt.objectRectOverrides[ObjectWhat.macPlus] = QDRect(x: 80, y: 152, width: 45, height: 58)
    rt.objectRectOverrides[ObjectWhat.guitar] = QDRect(x: 0, y: 0, width: 64, height: 170)
    rt.objectRectOverrides[ObjectWhat.fish] = QDRect(x: 0, y: 0, width: 32, height: 29)
    rt.objectRectOverrides[ObjectWhat.lightSwitch] = QDRect(x: 32, y: 0, width: 18, height: 26)
    rt.objectRectOverrides[ObjectWhat.thermostat] = QDRect(x: 32, y: 26, width: 18, height: 27)
    rt.objectRectOverrides[ObjectWhat.powerSwitch] = QDRect(x: 32, y: 53, width: 18, height: 26)
    rt.objectRectOverrides[ObjectWhat.ceilingTrans] = QDRect(x: 0, y: 16, width: 48, height: 13)
    rt.outletFrames = (0..<4).map { QDRect(x: 80, y: 22 + $0 * 25, width: 32, height: 25) }
}

enum Glider4Bundle {
    /// Glider 4 snd resource ID -> PRO sound indices it should replace.
    /// (Engine sound files are named 1000 + index.)
    static let soundMap: [Int: [Int]] = [
        1001: [Snd.fadeOut],                    // Awww
        1002: [Snd.fadeIn, Snd.transIn],        // Beam In
        1003: [Snd.blowerOn, Snd.blowerOff],    // Blower On
        1004: [Snd.bounce, Snd.bandRebound],    // Bounce
        1005: [Snd.beeps, Snd.buzzer, Snd.ding],  // Alarm Clock (all clocks)
        1006: [Snd.hitWall, Snd.paperCrunch],   // Glider Crunch
        1007: [Snd.drip, Snd.drop, Snd.fishOut, Snd.fishIn],  // Drip / Fish splash
        1008: [Snd.caughtFire],                 // Yeow!
        1009: [Snd.energize],                   // Energize
        1010: [Snd.paper1],                     // Extra glider (paper)
        1011: [Snd.fireBand],                   // Fire Band
        1012: [Snd.typing],                     // Got rubber bands
        1013: [Snd.bird],                       // Whistle
        1014: [Snd.greaseSpill],                // Grease Spill
        1015: [Snd.chord, Snd.chord2],          // Guitar Strum
        1016: [Snd.dontExit],                   // Hey!
        1017: [Snd.mystic],                     // Thunder (window storms)
        1018: [Snd.switchSnd],                  // Click
        1019: [Snd.pop],                        // Pop!
        1020: [Snd.shred],                      // Shred
        1021: [Snd.scoreTik],                   // Score Tick
        1022: [Snd.toastLand],                  // Toast Land
        1023: [Snd.toastLaunch],                // Toast Launch
        1024: [Snd.zap],                        // Zap
        1025: [Snd.coffee, Snd.hiss],           // Teapot Whistle
        1026: [Snd.tik, Snd.tok, Snd.thrust],   // Little Tick (Energize thrust)
        1028: [Snd.transOut],                   // Carriage Return (whoosh)
    ]

    #if !os(WASI)
    /// Loads the selected file plus each classic `nextFile` sibling and
    /// converts the complete chain into one playable modern house.
    static func makeBundle(from sourceURL: URL, name: String) throws -> HouseBundle {
        let files = try sourceFiles(startingAt: sourceURL)
        var bundle = try makeBundle(fromFiles: files.map(\.data), name: name)
        bundle.originalSourceURL = files.first?.url
        return bundle
    }

    static func sourceFiles(startingAt sourceURL: URL, requireContinuations: Bool = false) throws -> [(url: URL, data: Data)] {
        let initialKind = try sourceURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard initialKind.isRegularFile == true, initialKind.isSymbolicLink != true else {
            throw CocoaError(.fileReadUnknown)
        }
        let initialData = try Data(contentsOf: sourceURL)
        guard Glider4Importer.looksLikeGlider4House(initialData) else {
            throw HouseFileError.badVersion(0)
        }

        // G-IdleInput.p:40-63: opening Part 2+ redirects to firstFile when present
        // beside sourceURL so the full multi-file chain is imported from Part 1.
        var currentURL = sourceURL
        let initialFirst = try Glider4Importer.fileInfo(initialData).firstFile
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !initialFirst.isEmpty, initialFirst.caseInsensitiveCompare("nil") != .orderedSame,
           sourceURL.lastPathComponent.caseInsensitiveCompare(initialFirst) != .orderedSame,
           sourceURL.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(initialFirst) != .orderedSame {
            var firstURL = continuationURL(named: initialFirst, beside: sourceURL)
            // Some original sets (Glass House) omit " 1" on disk. Verify
            // below that the candidate really links back to the selection.
            if firstURL == nil, requireContinuations, initialFirst.hasSuffix(" 1") {
                firstURL = continuationURL(named: String(initialFirst.dropLast(2)), beside: sourceURL)
            }
            if let firstURL {
                currentURL = firstURL
            } else if requireContinuations {
                throw HouseImportIssue.missingContinuation(initialFirst)
            }
        }

        var files: [(url: URL, data: Data)] = []
        var visited = Set<String>()
        var totalRooms = 0

        while true {
            let standardized = currentURL.standardizedFileURL.path
            guard visited.insert(standardized).inserted else {
                if requireContinuations { throw HouseImportIssue.invalidChain }
                break
            }

            let kind = try currentURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard kind.isRegularFile == true, kind.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
            let data = try Data(contentsOf: currentURL)
            guard Glider4Importer.looksLikeGlider4House(data) else {
                throw HouseFileError.badVersion(0)
            }
            let info = try Glider4Importer.fileInfo(data)
            totalRooms += info.numberOfRooms
            guard totalRooms <= Glider4Importer.maximumLinkedRooms else { throw HouseImportIssue.tooManyRooms }
            files.append((currentURL, data))
            let link = info.nextFile.trimmingCharacters(in: .whitespacesAndNewlines)
            if link.isEmpty || link.caseInsensitiveCompare("nil") == .orderedSame {
                break
            }
            guard let continuation = continuationURL(named: link, beside: currentURL) else {
                if requireContinuations { throw HouseImportIssue.missingContinuation(link) }
                break
            }
            currentURL = continuation
        }

        if requireContinuations, !files.contains(where: { part in
            part.url.lastPathComponent.caseInsensitiveCompare(sourceURL.lastPathComponent) == .orderedSame
                && part.data == initialData
        }) {
            throw HouseImportIssue.invalidChain
        }
        return files
    }

    /// Converts one standalone file. Kept for tests and callers that only
    /// possess the bytes; URL-based callers should use the chain-aware API.
    static func makeBundle(from data: Data, name: String) throws -> HouseBundle {
        try makeBundle(fromFiles: [data], name: name)
    }

    private static func makeBundle(fromFiles files: [Data], name: String) throws -> HouseBundle {
        let imported = try Glider4Importer.importHouseWithMetadata(files, name: name)
        let house = imported.house

        let owner = try TemporaryHouseDirectory()
        let bundleDir = owner.url
        try HouseFile.write(house).write(to: bundleDir.appendingPathComponent("house.dat"))
        let firstPictFile: String
        if let firstData = files.first, let info = try? Glider4Importer.fileInfo(firstData) {
            firstPictFile = info.pictFile
        } else {
            firstPictFile = ""
        }
        let sidecar = Glider4Importer.HouseMetadata(
            schemaVersion: Glider4Importer.metadataSchemaVersion,
            pictFile: firstPictFile,
            rooms: imported.metadata)
        try JSONEncoder().encode(sidecar)
            .write(to: bundleDir.appendingPathComponent("glider4.json"))

        guard let assets = Bundle.main.resourceURL?.appendingPathComponent("GameAssets") else {
            throw CocoaError(.fileNoSuchFile)
        }

        // Era artwork: the PRO-layout sheets recomposed from Glider 4 art.
        let proArt = assets.appendingPathComponent("Glider4").appendingPathComponent("pro")
        if FileManager.default.fileExists(atPath: proArt.path) {
            let imagesDir = bundleDir.appendingPathComponent("images")
            try FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
            for file in try FileManager.default.contentsOfDirectory(at: proArt, includingPropertiesForKeys: nil) {
                try FileManager.default.copyItem(
                    at: file, to: imagesDir.appendingPathComponent(file.lastPathComponent))
            }
        }

        // The Glider 4 music (snd 1029) and bass line (snd 1030): the theme
        // plays on each room entry, the bass pulses in between.
        let g4SoundsDir = assets.appendingPathComponent("Glider4").appendingPathComponent("sounds")
        for (sndID, name) in [(1029, "g4music.wav"), (1030, "g4bass.wav")] {
            let src = g4SoundsDir.appendingPathComponent("\(sndID).wav")
            if FileManager.default.fileExists(atPath: src.path) {
                try FileManager.default.copyItem(at: src, to: bundleDir.appendingPathComponent(name))
            }
        }

        // Era sounds mapped onto the effect slots the engine plays.
        let g4Sounds = assets.appendingPathComponent("Glider4").appendingPathComponent("sounds")
        if FileManager.default.fileExists(atPath: g4Sounds.path) {
            let soundsDir = bundleDir.appendingPathComponent("sounds")
            try FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)
            for (g4ID, proIndices) in soundMap {
                let src = g4Sounds.appendingPathComponent("\(g4ID).wav")
                guard FileManager.default.fileExists(atPath: src.path) else { continue }
                for proIndex in proIndices {
                    let dst = soundsDir.appendingPathComponent("\(1000 + proIndex).wav")
                    try FileManager.default.copyItem(at: src, to: dst)
                }
            }
        }

        return HouseBundle(name: name, url: bundleDir, temporaryOwner: owner)
    }

    private static func isValidGlider4Candidate(_ url: URL) -> Bool {
        guard !url.hasDirectoryPath else { return false }
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              values.fileSize == Glider4Importer.fileSize else {
            return false
        }
        guard let data = try? Data(contentsOf: url) else { return false }
        return Glider4Importer.looksLikeGlider4House(data)
    }

    private static func continuationURL(named name: String, beside sourceURL: URL) -> URL? {
        guard name == (name as NSString).lastPathComponent, name != ".", name != ".." else { return nil }
        let directory = sourceURL.deletingLastPathComponent()
        let exact = directory.appendingPathComponent(name)
        if isValidGlider4Candidate(exact) {
            return exact
        }
        let withExtension = directory.appendingPathComponent(name).appendingPathExtension("glider4")
        if isValidGlider4Candidate(withExtension) {
            return withExtension
        }

        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])) ?? []
        return contents.first { url in
            url.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
                && isValidGlider4Candidate(url)
        }
    }
    #endif
}
