import CoreGraphics
import Foundation
import ImageIO

/// Loads game artwork by classic resource ID and prepares composited
/// sprite sheets (color art + 1-bit mask -> CGImage with alpha).
final class SpriteStore {
    /// Resolves a resource ID to a PNG file URL (house art overrides main art).
    var resolve: (Int) -> URL? { didSet { invalidate() } }

    private struct MaskedKey: Hashable { let sheet: Int; let mask: Int }
    private var plain: [Int: CGImage] = [:]
    private var missing = Set<Int>()
    private var masked: [MaskedKey: CGImage] = [:]
    private var sansWhite: [Int: CGImage] = [:]
    private var g4Frames: [Glider4FlightArt.Frame: CGImage] = [:]

    init(resolve: @escaping (Int) -> URL?) {
        self.resolve = resolve
    }

    func invalidate() {
        plain.removeAll()
        missing.removeAll()
        masked.removeAll()
        sansWhite.removeAll()
        g4Frames.removeAll()
    }

    /// Fade masks are stored separately from the four flight poses.
    func glider4Frame(_ frame: Glider4FlightArt.Frame) -> CGImage? {
        if let cached = g4Frames[frame] { return cached }
        func crop(_ id: Int, _ rect: QDRect) -> CGImage? {
            guard rect.width > 0, rect.height > 0 else { return nil }
            return image(id)?.cropping(to: CGRect(x: Int(rect.left), y: Int(rect.top),
                                                  width: rect.width, height: rect.height))
        }
        guard let art = crop(Glider4FlightArt.sheetID, frame.art),
              let mask = crop(Glider4FlightArt.maskID, frame.mask),
              let result = Self.applyMask(art, mask: mask) else { return nil }
        g4Frames[frame] = result
        return result
    }

    /// The raw image for a resource ID.
    func image(_ id: Int) -> CGImage? {
        if let img = plain[id] {
            return img
        }
        guard !missing.contains(id) else { return nil }
        guard let url = resolve(id) else {
            missing.insert(id)
            return nil
        }
        if url.isFileURL && !FileManager.default.fileExists(atPath: url.path) {
            missing.insert(id)
            return nil
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            missing.insert(id)
            return nil
        }
        plain[id] = img
        return img
    }

    func pictExists(_ id: Int) -> Bool {
        image(id) != nil
    }

    /// Sprite sheet composited with its mask at (id + 1000); black mask
    /// pixels are opaque (QuickDraw CopyMask semantics).
    func maskedSheet(_ id: Int, maskID: Int? = nil) -> CGImage? {
        let key = MaskedKey(sheet: id, mask: maskID ?? (id + 1000))
        if let img = masked[key] {
            return img
        }
        guard let sheet = image(id) else { return nil }
        let mask = image(key.mask)
        let result: CGImage?
        if let mask {
            result = Self.applyMask(sheet, mask: mask)
        } else {
            result = sheet
        }
        if let result {
            masked[key] = result
        }
        return result
    }

    /// Image with white pixels made transparent (QuickDraw `transparent` mode).
    func sansWhiteImage(_ id: Int) -> CGImage? {
        if let img = sansWhite[id] {
            return img
        }
        guard let src = image(id) else { return nil }
        guard let result = Self.whiteToAlpha(src) else { return src }
        sansWhite[id] = result
        return result
    }

    // MARK: - Pixel operations

    private static func rgbaBuffer(_ image: CGImage) -> (data: [UInt8], w: Int, h: Int)? {
        let w = image.width
        let h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = data.withUnsafeMutableBytes({ ptr -> CGContext? in
            CGContext(
                data: ptr.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (data, w, h)
    }

    private static func makeImage(from data: [UInt8], w: Int, h: Int) -> CGImage? {
        var bytes = data
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = bytes.withUnsafeMutableBytes({ ptr -> CGContext? in
            CGContext(
                data: ptr.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }) else { return nil }
        return ctx.makeImage()
    }

    /// Apply a black-on-white mask: dark opaque mask pixel = keep, light,
    /// transparent, or out-of-mask pixel = transparent.
    static func applyMask(_ image: CGImage, mask: CGImage) -> CGImage? {
        guard var img = rgbaBuffer(image), let msk = rgbaBuffer(mask) else {
            return nil
        }
        for y in 0..<img.h {
            for x in 0..<img.w {
                let transparent: Bool
                if x < msk.w && y < msk.h {
                    let mi = (y * msk.w + x) * 4
                    let alpha = msk.data[mi + 3]
                    let lum = Int(msk.data[mi]) + Int(msk.data[mi + 1]) + Int(msk.data[mi + 2])
                    transparent = alpha < 128 || lum > 384
                } else {
                    transparent = true
                }
                if transparent {
                    let ii = (y * img.w + x) * 4
                    img.data[ii] = 0
                    img.data[ii + 1] = 0
                    img.data[ii + 2] = 0
                    img.data[ii + 3] = 0
                }
            }
        }
        return makeImage(from: img.data, w: img.w, h: img.h)
    }

    /// Make pure-white pixels transparent.
    static func whiteToAlpha(_ image: CGImage) -> CGImage? {
        guard var img = rgbaBuffer(image) else { return nil }
        for i in stride(from: 0, to: img.data.count, by: 4) {
            if img.data[i] == 255, img.data[i + 1] == 255, img.data[i + 2] == 255 {
                img.data[i] = 0
                img.data[i + 1] = 0
                img.data[i + 2] = 0
                img.data[i + 3] = 0
            }
        }
        return makeImage(from: img.data, w: img.w, h: img.h)
    }
}
