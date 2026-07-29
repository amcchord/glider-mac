import CoreGraphics
import Foundation
import ImageIO

/// Crops the seven Game Over glyphs from the original Glider 4 object
/// sheet using the exact rectangles in G-PlaySetUp.p.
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
        let tops = [33, 77, 121, 165, 209, 253, 297]
        return tops.compactMap { top in
            // Pascal/QuickDraw measures from the top edge. CGImage's crop
            // rectangle measures from the bottom edge of the decoded image.
            let cropY = sheet.height - top - 45
            return sheet.cropping(to: CGRect(x: 375, y: cropY, width: 34, height: 45))
        }
    }()
}
