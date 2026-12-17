import Foundation

protocol ObservableObject {}
@propertyWrapper struct Published<T> {
    var wrappedValue: T
}

// Each brush operation runs on a canvas owned by this WASM instance.
@_extern(wasm, module: "glider", name: "draw")
func draw(_ op: Int32, _ target: Int32, _ id: Int32, _ x: Int32, _ y: Int32,
          _ w: Int32, _ h: Int32, _ a: Int32, _ b: Int32, _ c: Int32, _ d: Int32) -> Int32

@discardableResult
func brush(_ op: Int, _ target: Int = 0, _ id: Int = 0, _ x: Int = 0, _ y: Int = 0,
           _ w: Int = 0, _ h: Int = 0, _ a: Int = 0, _ b: Int = 0, _ c: Int = 0, _ d: Int = 0) -> Int {
    Int(draw(Int32(op), Int32(target), Int32(id), Int32(x), Int32(y), Int32(w),
             Int32(h), Int32(a), Int32(b), Int32(c), Int32(d)))
}

struct CGImage {
    let handle: Int
    var width: Int { brush(1, handle) }
    var height: Int { brush(2, handle) }
}

final class SpriteStore {
    func image(_ id: Int) -> CGImage? {
        guard pictExists(id) else { return nil }
        return CGImage(handle: id)
    }
    func pictExists(_ id: Int) -> Bool { brush(1, id) > 0 }
    func maskedSheet(_ id: Int, maskID: Int? = nil) -> CGImage? {
        guard pictExists(id) else { return nil }
        return CGImage(handle: brush(3, id, maskID ?? (id + 1000)))
    }
    func sansWhiteImage(_ id: Int) -> CGImage? {
        guard pictExists(id) else { return nil }
        return CGImage(handle: brush(4, id))
    }
    func glider4Frame(_ frame: Glider4FlightArt.Frame) -> CGImage? {
        let r = frame.art
        let m = frame.mask
        guard pictExists(-128), pictExists(-129) else { return nil }
        return CGImage(handle: brush(5, -128, -129, Int(r.left), Int(r.top), r.width, r.height,
                                     Int(m.left), Int(m.top)))
    }
}

final class PixelMap {
    let width: Int
    let height: Int
    let handle: Int
    init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        handle = brush(0, 0, 0, self.width, self.height)
    }
    convenience init(_ r: QDRect) { self.init(width: r.width, height: r.height) }
    deinit { brush(6, handle) }
    func makeImage() -> CGImage? { CGImage(handle: handle) }

    func copyBits(from map: PixelMap, srcRect: QDRect, destRect: QDRect) {
        copyBits(from: CGImage(handle: map.handle), srcRect: srcRect, destRect: destRect)
    }
    func copyBits(from image: CGImage, srcRect: QDRect, destRect: QDRect) {
        brush(7, handle, image.handle, Int(destRect.left), Int(destRect.top), destRect.width, destRect.height,
              Int(srcRect.left), Int(srcRect.top), srcRect.width, srcRect.height)
    }
    private func shape(_ op: Int, _ r: QDRect, _ ink: Int) {
        brush(op, handle, ink, Int(r.left), Int(r.top), r.width, r.height)
    }
    func paintRect(_ r: QDRect) { colorRect(r, 255) }
    func frameRect(_ r: QDRect) { colorFrameRect(r, 255) }
    func fillWhite(_ r: QDRect) { colorRect(r, 0) }
    func colorRect(_ r: QDRect, _ ink: Int) { shape(8, r, ink) }
    func colorFrameRect(_ r: QDRect, _ ink: Int) { shape(9, r, ink) }
    func colorOval(_ r: QDRect, _ ink: Int) { shape(10, r, ink) }
    func colorFrameOval(_ r: QDRect, _ ink: Int) { shape(11, r, ink) }
    func ditherOval(_ r: QDRect) { shape(12, r, 0) }
    func drawTiled(_ image: CGImage, in r: QDRect) { shape(13, r, image.handle) }
    func colorLine(_ x: Int, _ y: Int, _ x1: Int, _ y1: Int, _ ink: Int) {
        brush(14, handle, ink, x, y, x1, y1)
    }
    func withClip(_ rects: [QDRect], _ body: () -> Void) {
        brush(15, handle)
        for rect in rects { shape(16, rect, 0) }
        brush(17, handle)
        body()
        brush(18, handle)
    }
    func ditherPoly(_ points: [(Int, Int)]) {
        brush(15, handle)
        for point in points { brush(19, handle, 0, point.0, point.1) }
        brush(20, handle)
        brush(18, handle)
    }
}

extension GamePlay {
    func drawText(_ map: PixelMap, _ text: String, x: Int, y: Int, colorIndex: Int,
                  size: Double, bold: Bool, centered: Bool) {
        var flags = 0
        if bold { flags += 1 }
        if centered { flags += 2 }
        _ = Array(text.utf8).withUnsafeBytes { bytes in
            brush(21, map.handle, colorIndex, x, y, Int(size), flags, Int(bitPattern: bytes.baseAddress), bytes.count)
        }
    }
}
