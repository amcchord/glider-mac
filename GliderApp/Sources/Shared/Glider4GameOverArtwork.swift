import CoreGraphics
import Foundation
import ImageIO

/// Loads classic Glider 4 results artwork and sounds from the bundled assets:
/// the seven Game Over glyphs cropped from sheet 128 (`G-PlaySetUp.p`),
/// the 512×342 victory illustration (`130.png`), and the typewriter click (`1027.wav`).
enum Glider4GameOverArtwork {
    static let wordSequence = [0, 1, 2, 3, 4, 5, 3, 6]

    static let letters: [CGImage] = {
        guard let resources = Bundle.main.resourceURL else { return [] }
        let url = resources
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Glider4")
            .appendingPathComponent("images")
            .appendingPathComponent("128.png")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return []
        }
        return letters(from: sheet)
    }()

    static let winImage: CGImage? = {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let url = resources
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Glider4")
            .appendingPathComponent("images")
            .appendingPathComponent("130.png")
        guard FileManager.default.fileExists(atPath: url.path),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()

    static let typewriterSoundURL: URL? = {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let url = resources
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Glider4")
            .appendingPathComponent("sounds")
            .appendingPathComponent("1027.wav")
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }()

    static func letters(from sheet: CGImage) -> [CGImage] {
        let tops = [33, 77, 121, 165, 209, 253, 297]
        return tops.compactMap { top in
            // CGImage cropping addresses image pixels from the top edge;
            // only a default CGContext drawing coordinate system is flipped.
            sheet.cropping(to: CGRect(x: 375, y: top, width: 34, height: 45))
        }
    }
}
