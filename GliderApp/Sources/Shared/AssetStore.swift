import Foundation

/// A house bundled with the app or opened from disk: the binary house data
/// plus optional custom images/sounds that override the main game assets.
struct HouseBundle: Identifiable, Hashable {
    let name: String
    let url: URL  // .glider-house directory (bundled) or a raw house file
    var persistenceID: String? = nil
    var temporaryOwner: TemporaryHouseDirectory? = nil
    /// Original raw source file URL before Glider 4 conversion, used to seed
    /// built-in classic score books.
    var originalSourceURL: URL? = nil

    var id: URL { url }
    var storageKey: String { persistenceID ?? name }

    func matchesHouseSearch(_ text: String) -> Bool {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || name.localizedStandardContains(query)
    }

    var houseDataURL: URL {
        if url.hasDirectoryPath || url.pathExtension == "glider-house" {
            return url.appendingPathComponent("house.dat")
        }
        return url
    }

    var imagesURL: URL? {
        let dir = url.appendingPathComponent("images")
        if FileManager.default.fileExists(atPath: dir.path) {
            return dir
        }
        return nil
    }

    var soundsURL: URL? {
        let dir = url.appendingPathComponent("sounds")
        if FileManager.default.fileExists(atPath: dir.path) {
            return dir
        }
        return nil
    }

    var boundsURL: URL? {
        let file = url.appendingPathComponent("bounds.json")
        if FileManager.default.fileExists(atPath: file.path) {
            return file
        }
        return nil
    }

    /// Resolve an original Glider 4 file to the same temporary playable
    /// bundle used by the game. Callers can then treat both house eras alike.
    func resolvingGlider4() -> HouseBundle {
        guard url.pathExtension == "glider4" || !url.hasDirectoryPath,
              let data = try? Data(contentsOf: url),
              Glider4Importer.looksLikeGlider4House(data),
              var converted = try? Glider4Bundle.makeBundle(from: url, name: name) else {
            return self
        }
        converted.persistenceID = persistenceID
        converted.originalSourceURL = url
        return converted
    }

    func loadBoundsResource() -> [Int: [Int]] {
        guard let boundsURL,
              let data = try? Data(contentsOf: boundsURL),
              let values = try? JSONSerialization.jsonObject(with: data) as? [String: [Int]] else {
            return [:]
        }
        var result: [Int: [Int]] = [:]
        for (key, value) in values {
            if let id = Int(key) {
                result[id] = value
            }
        }
        return result
    }
}

/// Discovers bundled Glider PRO and Glider 4.0 houses inside the app bundle.
enum AssetStore {
    static var bundledHouses: [HouseBundle] {
        guard let resources = Bundle.main.resourceURL else { return [] }
        let housesURL = resources
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Houses")
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: housesURL, includingPropertiesForKeys: nil)) ?? []
        return contents
            .filter { $0.pathExtension == "glider-house" }
            .map { HouseBundle(name: $0.deletingPathExtension().lastPathComponent, url: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The original Glider 4.0 houses (converted on demand when opened).
    static var bundledGlider4Houses: [HouseBundle] {
        guard let resources = Bundle.main.resourceURL else { return [] }
        let housesURL = resources
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Glider4")
            .appendingPathComponent("houses")
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: housesURL, includingPropertiesForKeys: nil)) ?? []
        return contents
            .filter { $0.pathExtension == "glider4" }
            .map { HouseBundle(name: $0.deletingPathExtension().lastPathComponent, url: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Continuation files are already included when opening their first
    /// file. Present each complete house once, while keeping all files
    /// available for existing saves and development tools.
    static func startingGlider4Houses(from houses: [HouseBundle]) -> [HouseBundle] {
        var continuations = Set<String>()
        for house in houses {
            guard let data = try? Data(contentsOf: house.url),
                  let info = try? Glider4Importer.fileInfo(data) else { continue }
            let link = info.nextFile.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !link.isEmpty, link != "nil" {
                continuations.insert(link)
                if link.hasSuffix(".glider4") { continuations.insert(String(link.dropLast(8))) }
            }
        }
        return houses.filter { !continuations.contains($0.name.lowercased()) }
    }
}
