import CoreGraphics
import Foundation

/// The classic Macintosh 8-bit system palette (index -> RGB), used by the
/// procedural drawing code ported from ObjectDraw.c.
enum MacPalette {
    static let colors: [(UInt8, UInt8, UInt8)] = {
        var entries: [(UInt8, UInt8, UInt8)] = []
        let levels: [UInt8] = [0xFF, 0xCC, 0x99, 0x66, 0x33, 0x00]
        // 6x6x6 color cube fills 0...214 (the final all-black entry moves to 255)
        outer: for r in levels {
            for g in levels {
                for b in levels {
                    if entries.count == 215 { break outer }
                    entries.append((r, g, b))
                }
            }
        }
        let ramp: [UInt8] = [0xEE, 0xDD, 0xBB, 0xAA, 0x88, 0x77, 0x55, 0x44, 0x22, 0x11]
        for v in ramp { entries.append((v, 0, 0)) }
        for v in ramp { entries.append((0, v, 0)) }
        for v in ramp { entries.append((0, 0, v)) }
        for v in ramp { entries.append((v, v, v)) }
        entries.append((0, 0, 0))
        return entries
    }()

    static let cgColors: [CGColor] = colors.map { (r, g, b) in
        CGColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }

    static func cgColor(_ index: Int) -> CGColor {
        cgColors[max(0, min(255, index))]
    }
}

/// An offscreen pixel buffer with QuickDraw-style drawing operations,
/// standing in for the original's GWorlds. Top-left origin.
final class PixelMap {
    let width: Int
    let height: Int
    let context: CGContext
    private var clipDepth = 0

    /// Cached 64x64 50% black checkerboard pattern aligned so QuickDraw (x, y)
    /// pixels with (x + y) % 2 == 0 are black in the flipped context.
    private static let checkerboardTile: CGImage? = {
        let size = 64
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        for py in 0..<size {
            for px in 0..<size {
                // CGContext.draw maps image row (size - 1 - py) to user y,
                // so (px + py) % 2 == 1 puts black at user (x + y) % 2 == 0.
                if (px + py) % 2 == 1 {
                    let offset = (py * size + px) * 4
                    // premultipliedFirst = [A, R, G, B]
                    bytes[offset] = 255
                }
            }
        }
        return bytes.withUnsafeMutableBytes { ptr -> CGImage? in
            guard let ctx = CGContext(
                data: ptr.baseAddress, width: size, height: size,
                bitsPerComponent: 8, bytesPerRow: size * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else {
                return nil
            }
            return ctx.makeImage()
        }
    }()

    init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        context = CGContext(
            data: nil, width: self.width, height: self.height,
            bitsPerComponent: 8, bytesPerRow: self.width * 4, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        // Flip so that (0,0) is top-left and y grows downward, matching QuickDraw.
        context.translateBy(x: 0, y: CGFloat(self.height))
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.setAllowsAntialiasing(false)
        context.setShouldAntialias(false)
    }

    convenience init(_ rect: QDRect) {
        self.init(width: rect.width, height: rect.height)
    }

    func makeImage() -> CGImage? {
        context.makeImage()
    }

    private func cgRect(_ r: QDRect) -> CGRect {
        CGRect(x: Int(r.left), y: Int(r.top), width: r.width, height: r.height)
    }

    /// Draw an image (or sub-rect of it) into a destination rect (CopyBits srcCopy).
    /// Clips partially out-of-bounds source rects rather than stretching them.
    func copyBits(from image: CGImage, srcRect: QDRect, destRect: QDRect) {
        guard srcRect.width > 0, srcRect.height > 0,
              destRect.width > 0, destRect.height > 0 else { return }
        let imageBounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let crop = CGRect(
            x: Int(srcRect.left), y: Int(srcRect.top),
            width: srcRect.width, height: srcRect.height)
        let clipped = crop.intersection(imageBounds)
        guard !clipped.isNull, !clipped.isEmpty, clipped.width > 0, clipped.height > 0 else { return }

        let sub: CGImage
        if clipped == imageBounds {
            sub = image
        } else {
            guard let cropped = image.cropping(to: clipped) else { return }
            sub = cropped
        }

        let fullDest = cgRect(destRect)
        let dest: CGRect
        if clipped == crop {
            dest = fullDest
        } else {
            let scaleX = fullDest.width / crop.width
            let scaleY = fullDest.height / crop.height
            dest = CGRect(
                x: fullDest.origin.x + (clipped.origin.x - crop.origin.x) * scaleX,
                y: fullDest.origin.y + (clipped.origin.y - crop.origin.y) * scaleY,
                width: clipped.width * scaleX,
                height: clipped.height * scaleY
            )
        }
        guard dest.width > 0, dest.height > 0 else { return }

        context.saveGState()
        // Un-flip for image drawing (CGContext.draw draws bottom-up).
        context.translateBy(x: 0, y: dest.origin.y * 2 + dest.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(sub, in: dest)
        context.restoreGState()
    }

    func copyBits(from map: PixelMap, srcRect: QDRect, destRect: QDRect) {
        guard srcRect.width > 0, srcRect.height > 0,
              destRect.width > 0, destRect.height > 0 else { return }

        // Fast direct-buffer blit for unclipped 1:1 PixelMap -> PixelMap copies
        // (both contexts share 8-bit premultipliedFirst ARGB top-down backing memory).
        if clipDepth == 0,
           srcRect.width == destRect.width,
           srcRect.height == destRect.height,
           let srcRaw = map.context.data,
           let dstRaw = self.context.data {
            var sx = Int(srcRect.left)
            var sy = Int(srcRect.top)
            var dx = Int(destRect.left)
            var dy = Int(destRect.top)
            var copyW = srcRect.width
            var copyH = srcRect.height

            if sx < 0 {
                let shift = -sx
                sx += shift
                dx += shift
                copyW -= shift
            }
            if sy < 0 {
                let shift = -sy
                sy += shift
                dy += shift
                copyH -= shift
            }
            if dx < 0 {
                let shift = -dx
                sx += shift
                dx += shift
                copyW -= shift
            }
            if dy < 0 {
                let shift = -dy
                sy += shift
                dy += shift
                copyH -= shift
            }
            copyW = min(copyW, min(map.width - sx, self.width - dx))
            copyH = min(copyH, min(map.height - sy, self.height - dy))
            guard copyW > 0, copyH > 0 else { return }

            let srcStride = map.context.bytesPerRow
            let dstStride = self.context.bytesPerRow
            let rowBytes = copyW * 4
            let sameMap = map === self
            if sameMap && dy > sy {
                for row in stride(from: copyH - 1, through: 0, by: -1) {
                    let sPtr = srcRaw.advanced(by: (sy + row) * srcStride + sx * 4)
                    let dPtr = dstRaw.advanced(by: (dy + row) * dstStride + dx * 4)
                    memmove(dPtr, sPtr, rowBytes)
                }
            } else if sameMap {
                for row in 0..<copyH {
                    let sPtr = srcRaw.advanced(by: (sy + row) * srcStride + sx * 4)
                    let dPtr = dstRaw.advanced(by: (dy + row) * dstStride + dx * 4)
                    memmove(dPtr, sPtr, rowBytes)
                }
            } else {
                for row in 0..<copyH {
                    let sPtr = srcRaw.advanced(by: (sy + row) * srcStride + sx * 4)
                    let dPtr = dstRaw.advanced(by: (dy + row) * dstStride + dx * 4)
                    memcpy(dPtr, sPtr, rowBytes)
                }
            }
            return
        }

        guard let image = map.makeImage() else { return }
        copyBits(from: image, srcRect: srcRect, destRect: destRect)
    }

    /// Fill with black (QuickDraw PaintRect with default black pen).
    func paintRect(_ r: QDRect) {
        colorRect(r, 255)
    }

    func colorRect(_ r: QDRect, _ colorIndex: Int) {
        guard r.width > 0, r.height > 0 else { return }
        context.setFillColor(MacPalette.cgColor(colorIndex))
        context.fill(cgRect(r))
    }

    func colorFrameRect(_ r: QDRect, _ colorIndex: Int) {
        guard r.width > 0, r.height > 0 else { return }
        context.setFillColor(MacPalette.cgColor(colorIndex))
        context.fill(CGRect(x: Int(r.left), y: Int(r.top), width: r.width, height: 1))
        context.fill(CGRect(x: Int(r.left), y: Int(r.bottom) - 1, width: r.width, height: 1))
        context.fill(CGRect(x: Int(r.left), y: Int(r.top), width: 1, height: r.height))
        context.fill(CGRect(x: Int(r.right) - 1, y: Int(r.top), width: 1, height: r.height))
    }

    func frameRect(_ r: QDRect) {
        colorFrameRect(r, 255)
    }

    /// QuickDraw-style line: draws from (h0,v0) to (h1,v1) inclusive of both
    /// endpoints, with a 1px pen. Only used for horizontal/vertical lines.
    func colorLine(_ h0: Int, _ v0: Int, _ h1: Int, _ v1: Int, _ colorIndex: Int) {
        context.setFillColor(MacPalette.cgColor(colorIndex))
        if v0 == v1 {
            let x0 = min(h0, h1)
            let x1 = max(h0, h1)
            context.fill(CGRect(x: x0, y: v0, width: x1 - x0 + 1, height: 1))
        } else if h0 == h1 {
            let y0 = min(v0, v1)
            let y1 = max(v0, v1)
            context.fill(CGRect(x: h0, y: y0, width: 1, height: y1 - y0 + 1))
        } else {
            context.setStrokeColor(MacPalette.cgColor(colorIndex))
            context.setLineWidth(1)
            context.move(to: CGPoint(x: CGFloat(h0) + 0.5, y: CGFloat(v0) + 0.5))
            context.addLine(to: CGPoint(x: CGFloat(h1) + 0.5, y: CGFloat(v1) + 0.5))
            context.strokePath()
        }
    }

    func colorOval(_ r: QDRect, _ colorIndex: Int) {
        context.setFillColor(MacPalette.cgColor(colorIndex))
        context.fillEllipse(in: cgRect(r))
    }

    func colorFrameOval(_ r: QDRect, _ colorIndex: Int) {
        context.setStrokeColor(MacPalette.cgColor(colorIndex))
        context.setLineWidth(1)
        context.strokeEllipse(in: cgRect(r).insetBy(dx: 0.5, dy: 0.5))
    }

    /// 50% gray-pattern shadow fill (the original's PenPat(gray)/patOr look),
    /// implemented as a checkerboard dither of black pixels.
    func ditherFill(path: CGPath) {
        context.saveGState()
        clipDepth += 1
        context.addPath(path)
        context.clip()
        drawCheckerboard(bounds: path.boundingBox)
        clipDepth -= 1
        context.restoreGState()
    }

    func ditherOval(_ r: QDRect) {
        let path = CGMutablePath()
        path.addEllipse(in: cgRect(r))
        ditherFill(path: path)
    }

    private func drawCheckerboard(bounds: CGRect) {
        let minX = max(0, Int(bounds.minX.rounded(.down)))
        let maxX = min(width, Int(bounds.maxX.rounded(.up)))
        let minY = max(0, Int(bounds.minY.rounded(.down)))
        let maxY = min(height, Int(bounds.maxY.rounded(.up)))
        guard minX < maxX, minY < maxY else { return }
        if let tile = Self.checkerboardTile {
            context.draw(tile, in: CGRect(x: 0, y: 0, width: tile.width, height: tile.height), byTiling: true)
            return
        }
        context.setFillColor(MacPalette.cgColor(255))
        for y in minY..<maxY {
            var x = minX
            if (x + y) % 2 != 0 { x += 1 }
            while x < maxX {
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                x += 2
            }
        }
    }

    /// Draw a polygon (list of points, closed) with dither fill - used for
    /// the slanted furniture shadows.
    func ditherPoly(_ points: [(Int, Int)]) {
        guard points.count >= 3 else { return }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() {
            path.addLine(to: CGPoint(x: p.0, y: p.1))
        }
        path.closeSubpath()
        ditherFill(path: path)
    }

    /// Fill a rect with the tiled contents of an image region (used rarely).
    func fillWhite(_ r: QDRect) {
        colorRect(r, 0)
    }

    /// Run drawing clipped to a set of rects (QuickDraw SetClip with a
    /// multi-rect region).
    func withClip(_ rects: [QDRect], _ body: () -> Void) {
        context.saveGState()
        clipDepth += 1
        context.clip(to: rects.map { cgRect($0) })
        body()
        clipDepth -= 1
        context.restoreGState()
    }

    /// Tile a small pattern image over a rect (QuickDraw PenPixPat fills).
    /// Tiles anchor to the rect's own top-left corner so the pattern rows
    /// and columns start cleanly at the rect edges (air columns get whole
    /// wavy lines instead of slices of them).
    func drawTiled(_ pattern: CGImage, in r: QDRect) {
        let tileW = pattern.width
        let tileH = pattern.height
        guard tileW > 0, tileH > 0 else { return }
        context.saveGState()
        clipDepth += 1
        context.clip(to: [cgRectPublic(r)])
        var y = Int(r.top)
        while y < Int(r.bottom) {
            var x = Int(r.left)
            while x < Int(r.right) {
                copyBits(from: pattern,
                         srcRect: QDRect(x: 0, y: 0, width: tileW, height: tileH),
                         destRect: QDRect(x: x, y: y, width: tileW, height: tileH))
                x += tileW
            }
            y += tileH
        }
        clipDepth -= 1
        context.restoreGState()
    }

    private func cgRectPublic(_ r: QDRect) -> CGRect {
        CGRect(x: Int(r.left), y: Int(r.top), width: r.width, height: r.height)
    }
}
