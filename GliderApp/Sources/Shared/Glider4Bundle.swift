import Foundation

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
    if let bundle,
       let data = try? Data(contentsOf: bundle.url.appendingPathComponent("glider4.json")),
       let rooms = try? JSONDecoder().decode([Glider4Importer.RoomMetadata].self, from: data) {
        rt.glider4Rooms = rooms
    }
    rt.objectRectOverrides[ObjectWhat.yellowClock] = QDRect(x: 0, y: 42, width: 32, height: 28)
    rt.objectRectOverrides[ObjectWhat.greaseRt] = QDRect(x: 88, y: 0, width: 32, height: 29)
    rt.objectRectOverrides[ObjectWhat.candle] = QDRect(x: 0, y: 179, width: 32, height: 21)
    rt.objectRectOverrides[ObjectWhat.outlet] = QDRect(x: 80, y: 22, width: 32, height: 25)
    rt.objectRectOverrides[ObjectWhat.coffee] = QDRect(x: 80, y: 122, width: 41, height: 30)
    rt.objectRectOverrides[ObjectWhat.macPlus] = QDRect(x: 80, y: 152, width: 45, height: 58)
    rt.objectRectOverrides[ObjectWhat.lightSwitch] = QDRect(x: 32, y: 0, width: 18, height: 26)
    rt.objectRectOverrides[ObjectWhat.thermostat] = QDRect(x: 32, y: 26, width: 18, height: 27)
    rt.objectRectOverrides[ObjectWhat.powerSwitch] = QDRect(x: 32, y: 53, width: 18, height: 26)
    rt.objectRectOverrides[ObjectWhat.ceilingTrans] = QDRect(x: 0, y: 16, width: 48, height: 13)
    rt.outletFrames = (0..<4).map { QDRect(x: 80, y: 22 + $0 * 25, width: 32, height: 25) }
}

enum Glider4Bundle {
    /// Glider 4 snd resource ID -> PRO sound indices it should replace.
    /// (Engine sound files are named 1000 + index.)
    private static let soundMap: [Int: [Int]] = [
        1001: [Snd.fadeOut],                    // Awww
        1002: [Snd.fadeIn, Snd.transIn],        // Beam In
        1003: [Snd.blowerOn, Snd.blowerOff],    // Blower On
        1004: [Snd.bounce, Snd.bandRebound],    // Bounce
        1005: [Snd.beeps, Snd.buzzer, Snd.ding],  // Alarm Clock (all clocks)
        1006: [Snd.hitWall, Snd.paperCrunch],   // Glider Crunch
        1007: [Snd.drip, Snd.drop],             // Drip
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
        1026: [Snd.tik, Snd.tok],               // Little Tick
        1028: [Snd.transOut],                   // Carriage Return (whoosh)
    ]

    /// Loads the selected file plus each classic `nextFile` sibling and
    /// converts the complete chain into one playable modern house.
    static func makeBundle(from sourceURL: URL, name: String) throws -> HouseBundle {
        try makeBundle(fromFiles: sourceFiles(startingAt: sourceURL).map(\.data), name: name)
    }

    static func sourceFiles(startingAt sourceURL: URL, requireContinuations: Bool = false) throws -> [(url: URL, data: Data)] {
        var files: [(url: URL, data: Data)] = []
        var currentURL = sourceURL
        var visited = Set<String>()

        while true {
            let standardized = currentURL.standardizedFileURL.path
            guard !visited.contains(standardized) else { break }
            visited.insert(standardized)

            let kind = try currentURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard kind.isRegularFile == true, kind.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
            let data = try Data(contentsOf: currentURL)
            guard Glider4Importer.looksLikeGlider4House(data) else {
                throw HouseFileError.badVersion(0)
            }
            files.append((currentURL, data))

            let link = try Glider4Importer.fileInfo(data).nextFile
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if link.isEmpty || link.caseInsensitiveCompare("nil") == .orderedSame {
                break
            }
            guard let continuation = continuationURL(named: link, beside: currentURL) else {
                if requireContinuations { throw HouseImportIssue.missingContinuation(link) }
                break
            }
            currentURL = continuation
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
        try JSONEncoder().encode(imported.metadata)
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

    private static func continuationURL(named name: String, beside sourceURL: URL) -> URL? {
        guard name == (name as NSString).lastPathComponent, name != ".", name != ".." else { return nil }
        let directory = sourceURL.deletingLastPathComponent()
        let exact = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: exact.path) {
            return exact
        }
        let withExtension = directory.appendingPathComponent(name).appendingPathExtension("glider4")
        if FileManager.default.fileExists(atPath: withExtension.path) {
            return withExtension
        }

        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)) ?? []
        return contents.first { url in
            url.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
        }
    }
}
