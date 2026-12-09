import Foundation

// Object category constants (the `what` field), from GliderDefines.h.
enum ObjectWhat {
    static let empty: Int16 = -1
    // Blowers
    static let floorVent: Int16 = 0x01
    static let ceilingVent: Int16 = 0x02
    static let floorBlower: Int16 = 0x03
    static let ceilingBlower: Int16 = 0x04
    static let sewerGrate: Int16 = 0x05
    static let leftFan: Int16 = 0x06
    static let rightFan: Int16 = 0x07
    static let taper: Int16 = 0x08
    static let candle: Int16 = 0x09
    static let stubby: Int16 = 0x0A
    static let tiki: Int16 = 0x0B
    static let bbq: Int16 = 0x0C
    static let invisBlower: Int16 = 0x0D
    static let grecoVent: Int16 = 0x0E
    static let sewerBlower: Int16 = 0x0F
    static let liftArea: Int16 = 0x10
    // Furniture
    static let table: Int16 = 0x11
    static let shelf: Int16 = 0x12
    static let cabinet: Int16 = 0x13
    static let filingCabinet: Int16 = 0x14
    static let wasteBasket: Int16 = 0x15
    static let milkCrate: Int16 = 0x16
    static let counter: Int16 = 0x17
    static let dresser: Int16 = 0x18
    static let deckTable: Int16 = 0x19
    static let stool: Int16 = 0x1A
    static let trunk: Int16 = 0x1B
    static let invisObstacle: Int16 = 0x1C
    static let manhole: Int16 = 0x1D
    static let books: Int16 = 0x1E
    static let invisBounce: Int16 = 0x1F
    // Bonuses / prizes
    static let redClock: Int16 = 0x21
    static let blueClock: Int16 = 0x22
    static let yellowClock: Int16 = 0x23
    static let cuckoo: Int16 = 0x24
    static let paper: Int16 = 0x25
    static let battery: Int16 = 0x26
    static let bands: Int16 = 0x27
    static let greaseRt: Int16 = 0x28
    static let greaseLf: Int16 = 0x29
    static let foil: Int16 = 0x2A
    static let invisBonus: Int16 = 0x2B
    static let star: Int16 = 0x2C
    static let sparkle: Int16 = 0x2D
    static let helium: Int16 = 0x2E
    static let slider: Int16 = 0x2F
    // Transport
    static let upStairs: Int16 = 0x31
    static let downStairs: Int16 = 0x32
    static let mailboxLf: Int16 = 0x33
    static let mailboxRt: Int16 = 0x34
    static let floorTrans: Int16 = 0x35
    static let ceilingTrans: Int16 = 0x36
    static let doorInLf: Int16 = 0x37
    static let doorInRt: Int16 = 0x38
    static let doorExRt: Int16 = 0x39
    static let doorExLf: Int16 = 0x3A
    static let windowInLf: Int16 = 0x3B
    static let windowInRt: Int16 = 0x3C
    static let windowExRt: Int16 = 0x3D
    static let windowExLf: Int16 = 0x3E
    static let invisTrans: Int16 = 0x3F
    static let deluxeTrans: Int16 = 0x40
    // Switches
    static let lightSwitch: Int16 = 0x41
    static let machineSwitch: Int16 = 0x42
    static let thermostat: Int16 = 0x43
    static let powerSwitch: Int16 = 0x44
    static let knifeSwitch: Int16 = 0x45
    static let invisSwitch: Int16 = 0x46
    static let trigger: Int16 = 0x47
    static let lgTrigger: Int16 = 0x48
    static let soundTrigger: Int16 = 0x49
    // Lights
    static let ceilingLight: Int16 = 0x51
    static let lightBulb: Int16 = 0x52
    static let tableLamp: Int16 = 0x53
    static let hipLamp: Int16 = 0x54
    static let decoLamp: Int16 = 0x55
    static let flourescent: Int16 = 0x56
    static let trackLight: Int16 = 0x57
    static let invisLight: Int16 = 0x58
    // Appliances
    static let shredder: Int16 = 0x61
    static let toaster: Int16 = 0x62
    static let macPlus: Int16 = 0x63
    static let guitar: Int16 = 0x64
    static let tv: Int16 = 0x65
    static let coffee: Int16 = 0x66
    static let outlet: Int16 = 0x67
    static let vcr: Int16 = 0x68
    static let stereo: Int16 = 0x69
    static let microwave: Int16 = 0x6A
    static let cinderBlock: Int16 = 0x6B
    static let flowerBox: Int16 = 0x6C
    static let cds: Int16 = 0x6D
    static let customPict: Int16 = 0x6E
    // Enemies
    static let balloon: Int16 = 0x71
    static let copterLf: Int16 = 0x72
    static let copterRt: Int16 = 0x73
    static let dartLf: Int16 = 0x74
    static let dartRt: Int16 = 0x75
    static let ball: Int16 = 0x76
    static let drip: Int16 = 0x77
    static let fish: Int16 = 0x78
    static let cobweb: Int16 = 0x79
    // Clutter
    static let ozma: Int16 = 0x81
    static let mirror: Int16 = 0x82
    static let mousehole: Int16 = 0x83
    static let fireplace: Int16 = 0x84
    static let flower: Int16 = 0x85
    static let wallWindow: Int16 = 0x86
    static let bear: Int16 = 0x87
    static let calendar: Int16 = 0x88
    static let vase1: Int16 = 0x89
    static let vase2: Int16 = 0x8A
    static let bulletin: Int16 = 0x8B
    static let cloud: Int16 = 0x8C
    static let faucet: Int16 = 0x8D
    static let rug: Int16 = 0x8E
    static let chimes: Int16 = 0x8F
}

/// Which of the 9 union layouts an object's `what` value uses.
enum ObjectCategory: Int, Codable {
    case blower
    case furniture
    case bonus
    case transport
    case switchObj
    case light
    case appliance
    case enemy
    case clutter

    init?(what: Int16) {
        switch what {
        case 0x01...0x10: self = .blower
        case 0x11...0x1F: self = .furniture
        case 0x21...0x2F: self = .bonus
        case 0x31...0x40: self = .transport
        case 0x41...0x49: self = .switchObj
        case 0x51...0x58: self = .light
        case 0x61...0x6E: self = .appliance
        case 0x71...0x79: self = .enemy
        case 0x81...0x8F: self = .clutter
        default: return nil
        }
    }
}

/// The 10-byte payload union, decoded per category.
/// Boolean fields are stored as raw bytes (classic files contain garbage
/// nonzero values) so that saves are byte-exact; use `!= 0` to test them.
enum ObjectData: Equatable, Codable {
    case blower(topLeft: QDPoint, distance: Int16, initial: UInt8, state: UInt8, vector: UInt8, tall: UInt8)
    case furniture(bounds: QDRect, pict: Int16)
    case bonus(topLeft: QDPoint, length: Int16, points: Int16, state: UInt8, initial: UInt8)
    case transport(topLeft: QDPoint, tall: Int16, where_: Int16, who: UInt8, wide: UInt8)
    case switchObj(topLeft: QDPoint, delay: Int16, where_: Int16, who: UInt8, type: UInt8)
    case light(topLeft: QDPoint, length: Int16, byte0: UInt8, byte1: UInt8, initial: UInt8, state: UInt8)
    case appliance(topLeft: QDPoint, height: Int16, byte0: UInt8, delay: UInt8, initial: UInt8, state: UInt8)
    case enemy(topLeft: QDPoint, length: Int16, delay: UInt8, byte0: UInt8, initial: UInt8, state: UInt8)
    case clutter(bounds: QDRect, pict: Int16)
}

/// One object slot in a room (12 bytes on disk).
struct HouseObject: Equatable, Codable {
    var what: Int16
    var data: ObjectData

    var category: ObjectCategory? { ObjectCategory(what: what) }
}

struct Room: Equatable, Codable {
    static let numTiles = 8
    static let maxObjects = 24
    static let diskSize = 348

    var name: PascalString  // Str27, 28 bytes
    var bounds: Int16
    var leftStart: UInt8
    var rightStart: UInt8
    var unusedByte: UInt8
    var visited: UInt8
    var background: Int16
    var tiles: [Int16]  // 8
    var floor: Int16
    var suite: Int16
    var openings: Int16
    var numObjects: Int16
    var objects: [HouseObject?]  // exactly 24 slots; nil = empty slot
    var rawObjectSlots: [[UInt8]]  // raw 12-byte backing for byte-exact save

    /// Recompute numObjects after editing and clear stale raw backing.
    mutating func objectsDidChange() {
        var count = 0
        for obj in objects {
            if obj != nil { count += 1 }
        }
        numObjects = Int16(count)
        rawObjectSlots = []
    }
}

struct HighScores: Equatable, Codable {
    static let maxScores = 10

    var banner: PascalString  // Str31, 32 bytes
    var names: [PascalString]  // 10 x Str15 (16 bytes)
    var scores: [Int32]
    var timeStamps: [UInt32]
    var levels: [Int16]

    static func empty() -> HighScores {
        HighScores(
            banner: PascalString(capacity: 32),
            names: (0..<maxScores).map { _ in PascalString(capacity: 16) },
            scores: [Int32](repeating: 0, count: maxScores),
            timeStamps: [UInt32](repeating: 0, count: maxScores),
            levels: [Int16](repeating: 0, count: maxScores)
        )
    }
}

/// Legacy in-file saved game record (40 bytes). Preserved for round trips.
struct SavedGame: Equatable, Codable {
    var version: Int16
    var wasStarsLeft: Int16
    var timeStamp: Int32
    var where_: QDPoint
    var score: Int32
    var unusedLong: Int32
    var unusedLong2: Int32
    var energy: Int16
    var bands: Int16
    var roomNumber: Int16
    var gliderState: Int16
    var numGliders: Int16
    var foil: Int16
    var unusedShort: Int16
    var facing: UInt8
    var showFoil: UInt8

    static func empty() -> SavedGame {
        SavedGame(
            version: 0, wasStarsLeft: 0, timeStamp: 0, where_: .zero, score: 0,
            unusedLong: 0, unusedLong2: 0, energy: 0, bands: 0, roomNumber: 0,
            gliderState: 0, numGliders: 0, foil: 0, unusedShort: 0, facing: 0, showFoil: 0
        )
    }
}

struct House: Equatable, Codable {
    static let currentVersion: Int16 = 0x0200

    var version: Int16
    var unusedShort: Int16
    var timeStamp: Int32
    var flags: Int32  // bit 0 = wardBit
    var initial: QDPoint
    var banner: PascalString  // Str255, 256 bytes
    var trailer: PascalString  // Str255, 256 bytes
    var highScores: HighScores
    var savedGame: SavedGame
    var hasGame: UInt8
    var unusedBoolean: UInt8
    var firstRoom: Int16
    var rooms: [Room]
    /// Extra bytes after the last room in the original file, preserved verbatim.
    var trailingBytes: [UInt8] = []

    static func empty(name: String = "My House") -> House {
        House(
            version: currentVersion,
            unusedShort: 0,
            timeStamp: 0,
            flags: 0,
            initial: QDPoint(v: 0, h: 0),
            banner: PascalString("Welcome to \(name)!", capacity: 256),
            trailer: PascalString("You made it!", capacity: 256),
            highScores: .empty(),
            savedGame: .empty(),
            hasGame: 0,
            unusedBoolean: 0,
            firstRoom: 0,
            rooms: []
        )
    }
}
