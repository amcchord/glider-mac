import Foundation

/// Big-endian binary reader for classic Mac data structures.
struct BinaryReader {
    let data: [UInt8]
    var pos: Int = 0

    init(_ data: Data) {
        self.data = [UInt8](data)
    }

    var remaining: Int { data.count - pos }

    mutating func u8() throws -> UInt8 {
        guard pos < data.count else { throw HouseFileError.truncated }
        defer { pos += 1 }
        return data[pos]
    }

    mutating func s16() throws -> Int16 {
        guard pos + 2 <= data.count else { throw HouseFileError.truncated }
        let v = Int16(bitPattern: UInt16(data[pos]) << 8 | UInt16(data[pos + 1]))
        pos += 2
        return v
    }

    mutating func u16() throws -> UInt16 {
        try UInt16(bitPattern: s16())
    }

    mutating func s32() throws -> Int32 {
        guard pos + 4 <= data.count else { throw HouseFileError.truncated }
        var v: UInt32 = 0
        for i in 0..<4 { v = v << 8 | UInt32(data[pos + i]) }
        pos += 4
        return Int32(bitPattern: v)
    }

    mutating func u32() throws -> UInt32 {
        try UInt32(bitPattern: s32())
    }

    mutating func bytes(_ n: Int) throws -> [UInt8] {
        guard pos + n <= data.count else { throw HouseFileError.truncated }
        defer { pos += n }
        return Array(data[pos..<pos + n])
    }
}

/// Big-endian binary writer.
struct BinaryWriter {
    private(set) var data = [UInt8]()

    mutating func u8(_ v: UInt8) { data.append(v) }

    mutating func s16(_ v: Int16) {
        let u = UInt16(bitPattern: v)
        data.append(UInt8(u >> 8))
        data.append(UInt8(u & 0xFF))
    }

    mutating func u16(_ v: UInt16) { s16(Int16(bitPattern: v)) }

    mutating func s32(_ v: Int32) {
        let u = UInt32(bitPattern: v)
        data.append(UInt8(u >> 24 & 0xFF))
        data.append(UInt8(u >> 16 & 0xFF))
        data.append(UInt8(u >> 8 & 0xFF))
        data.append(UInt8(u & 0xFF))
    }

    mutating func u32(_ v: UInt32) { s32(Int32(bitPattern: v)) }

    mutating func bytes(_ v: [UInt8]) { data.append(contentsOf: v) }
}

enum HouseFileError: Error, CustomStringConvertible {
    case truncated
    case badVersion(Int16)
    case badObjectKind(Int16)
    case corruptHeader(String)

    var description: String {
        switch self {
        case .truncated: return "House file is truncated"
        case .badVersion(let v): return "Unsupported house version \(String(v, radix: 16))"
        case .badObjectKind(let k): return "Unknown object kind \(String(k, radix: 16))"
        case .corruptHeader(let reason): return "Corrupt house header: \(reason)"
        }
    }
}
