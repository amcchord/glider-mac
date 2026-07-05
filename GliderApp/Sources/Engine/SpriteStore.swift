import CoreGraphics
import Foundation
import ImageIO

/// Loads game artwork by classic resource ID and prepares composited
/// sprite sheets (color art + 1-bit mask -> CGImage with alpha).
final class SpriteStore {
    /// Resolves a resource ID to a PNG file URL (house art overrides main art).
    var resolve: (Int) -> URL?

    private var plain: [Int: CGImage] = [:]
    private var masked: [Int: CGImage] = [:]
    private var sansWhite: [Int: CGImage] = [:]

    init(resolve: @escaping (Int) -> URL?) {
        self.resolve = resolve
    }

    func invalidate() {
        plain.removeAll()
        masked.removeAll()
        sansWhite.removeAll()
    }

    /// The raw image for a resource ID.
    func image(_ id: Int) -> CGImage? {
        if let img = plain[id] {
            return img
        }
        guard let url = resolve(id),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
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
        if let img = masked[id] {
            return img
        }
        guard let sheet = image(id) else { return nil }
        let mask = image(maskID ?? (id + 1000))
        let result: CGImage?
        if let mask {
            result = Self.applyMask(sheet, mask: mask)
        } else {
            result = sheet
        }
        if let result {
            masked[id] = result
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

    /// Apply a black-on-white mask: dark mask pixel = keep, light = transparent.
    static func applyMask(_ image: CGImage, mask: CGImage) -> CGImage? {
        guard var img = rgbaBuffer(image), let msk = rgbaBuffer(mask) else {
            return nil
        }
        let w = min(img.w, msk.w)
        let h = min(img.h, msk.h)
        for y in 0..<h {
            for x in 0..<w {
                let mi = (y * msk.w + x) * 4
                // luminance of mask pixel; black (0) = opaque
                let lum = Int(msk.data[mi]) + Int(msk.data[mi + 1]) + Int(msk.data[mi + 2])
                if lum > 384 {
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
