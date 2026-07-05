import Foundation

/// Classic Mac QuickDraw Point (vertical first in memory).
struct QDPoint: Equatable, Hashable, Codable {
    var v: Int16
    var h: Int16

    static let zero = QDPoint(v: 0, h: 0)

    init(v: Int16, h: Int16) {
        self.v = v
        self.h = h
    }

    static func read(_ r: inout BinaryReader) throws -> QDPoint {
        let v = try r.s16()
        let h = try r.s16()
        return QDPoint(v: v, h: h)
    }

    func write(_ w: inout BinaryWriter) {
        w.s16(v)
        w.s16(h)
    }
}

/// Classic Mac QuickDraw Rect (top, left, bottom, right).
struct QDRect: Equatable, Hashable, Codable {
    var top: Int16
    var left: Int16
    var bottom: Int16
    var right: Int16

    static let zero = QDRect(top: 0, left: 0, bottom: 0, right: 0)

    var width: Int { Int(right) - Int(left) }
    var height: Int { Int(bottom) - Int(top) }

    init(top: Int16, left: Int16, bottom: Int16, right: Int16) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    init(x: Int, y: Int, width: Int, height: Int) {
        self.init(top: Int16(y), left: Int16(x), bottom: Int16(y + height), right: Int16(x + width))
    }

    static func read(_ r: inout BinaryReader) throws -> QDRect {
        let top = try r.s16()
        let left = try r.s16()
        let bottom = try r.s16()
        let right = try r.s16()
        return QDRect(top: top, left: left, bottom: bottom, right: right)
    }

    func write(_ w: inout BinaryWriter) {
        w.s16(top)
        w.s16(left)
        w.s16(bottom)
        w.s16(right)
    }

    mutating func offset(dh: Int, dv: Int) {
        top = Int16(Int(top) + dv)
        bottom = Int16(Int(bottom) + dv)
        left = Int16(Int(left) + dh)
        right = Int16(Int(right) + dh)
    }

    func offsetBy(dh: Int, dv: Int) -> QDRect {
        var r = self
        r.offset(dh: dh, dv: dv)
        return r
    }

    /// QuickDraw InsetRect.
    mutating func inset(dh: Int, dv: Int) {
        top = Int16(Int(top) + dv)
        bottom = Int16(Int(bottom) - dv)
        left = Int16(Int(left) + dh)
        right = Int16(Int(right) - dh)
    }

    func insetBy(dh: Int, dv: Int) -> QDRect {
        var r = self
        r.inset(dh: dh, dv: dv)
        return r
    }

    func intersects(_ other: QDRect) -> Bool {
        left < other.right && other.left < right && top < other.bottom && other.top < bottom
    }

    func contains(_ p: QDPoint) -> Bool {
        p.h >= left && p.h < right && p.v >= top && p.v < bottom
    }
}

/// Pascal string stored in a fixed-size buffer, preserving raw bytes for
/// byte-exact round trips of original files.
struct PascalString: Equatable, Hashable, Codable {
    var raw: [UInt8]  // full fixed-size buffer including length byte

    init(capacity: Int) {
        raw = [UInt8](repeating: 0, count: capacity)
    }

    init(raw: [UInt8]) {
        self.raw = raw
    }

    init(_ string: String, capacity: Int) {
        raw = [UInt8](repeating: 0, count: capacity)
        self.string = string
    }

    var string: String {
        get {
            let len = min(Int(raw.first ?? 0), raw.count - 1)
            guard len > 0 else { return "" }
            let bytes = raw[1...len]
            return String(bytes: bytes, encoding: .macOSRoman) ?? ""
        }
        set {
            let capacity = raw.count
            var bytes = [UInt8](newValue.data(using: .macOSRoman) ?? Data())
            if bytes.count > capacity - 1 {
                bytes = Array(bytes[0..<(capacity - 1)])
            }
            raw = [UInt8](repeating: 0, count: capacity)
            raw[0] = UInt8(bytes.count)
            for (i, b) in bytes.enumerated() {
                raw[1 + i] = b
            }
        }
    }

    static func read(_ r: inout BinaryReader, capacity: Int) throws -> PascalString {
        PascalString(raw: try r.bytes(capacity))
    }

    func write(_ w: inout BinaryWriter) {
        w.bytes(raw)
    }
}
