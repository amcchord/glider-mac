import Foundation

/// gliderType from GliderStructs.h. A reference type because the original
/// code freely aliases the glider through pointers during room transitions.
final class Glider {
    var src = QDRect.zero
    var mask = QDRect.zero
    var dest = QDRect.zero
    var whole = QDRect.zero
    var destShadow = QDRect.zero
    var wholeShadow = QDRect.zero
    var clip = QDRect.zero
    var enteredRect = QDRect.zero
    var hVel = 0
    var vVel = 0
    var wasHVel = 0
    var wasVVel = 0
    var vDesiredVel = 0
    var hDesiredVel = 0
    var mode = GC.gliderNormal
    var frame = 0
    var wasMode = 0
    var facingRight = true
    var tipped = false
    var sliding = false
    var ignoreLeft = false
    var ignoreRight = false
    var fireHeld = false
    var heldLeft = false
    var heldRight = false
    var dontDraw = false
    var ignoreGround = false
}

/// hotObject.
struct HotSpot {
    var bounds = QDRect.zero
    var action = GC.ignoreIt
    var who = 0
    var isOn = false
    var stillOver = false
    var doScrutinize = false
    /// Glider 4 candle burn threshold (shifted boundRect.bottom - 48).
    var g4BurnThreshold: Int? = nil
}

/// objDataType: one entry in the master object list for the current locale.
struct MasterObject {
    var roomNum = 0
    var objectNum = 0
    var roomLink = -1
    var objectLink = -1
    var localLink = -1
    var hotNum = -1
    var dynaNum = -1
    var theObject: HouseObject?
}

/// dynaType: a "dinah" (dynamic object) in the current room.
struct Dinah {
    var type: Int16 = GC.objectIsEmpty
    var dest = QDRect.zero
    var whole = QDRect.zero
    var hVel = 0
    var vVel = 0
    var count = 0
    var frame = 0
    var timer = 0
    var position = 0
    var room = 0
    var byte0 = 0
    var moving = false
    var active = false
    // Glider 4 1/32-px fixed-point cycle state (G-PlayUtils / G-PlayActive).
    var isG4Native = false
    var g4Position = 0
    var g4Velocity = 0
    var g4Reset = 0
    var g4DelayFrames = 0
    var g4Phase = 0
    var g4HoldRect = QDRect.zero
}

/// savedType: a captured swatch of background behind a removable object.
final class SavedMap {
    var map: PixelMap?
    var dest = QDRect.zero
    var where_ = -1
    var who = -1
}

struct FlameState {
    var dest = QDRect.zero
    var src = QDRect.zero
    var mode = 0
    var who = 0  // saved-map index
    var frameHeight = 15
    var numFrames = GC.numCandleFlames
}

struct PendulumState {
    var dest = QDRect.zero
    var src = QDRect.zero
    var mode = 0
    var where_ = 0
    var who = 0
    var link = 0
    var toOrFro = false
    var active = false
}

struct StarState {
    var dest = QDRect.zero
    var src = QDRect.zero
    var mode = 0
    var who = 0
    var link = 0
    var where_ = 0
}

struct GreaseState {
    var dest = QDRect.zero
    var mapNum = 0
    var mode = 0  // 0 idle, 1 falling, 2 spreading, 3 spilt-idle
    var who = 0
    var where_ = 0
    var start = 0
    var stop = 0
    var frame = 0
    var hotNum = 0
    var isRight = true
}

struct BandState {
    var dest = QDRect.zero
    // G4 retires the band using the previous frame's swept rectangle.
    var g4WholeLeft: Int16 = 0
    var mode = 0
    var count = 0
    var hVel = 0
    var vVel = 0
}

struct SparkleState {
    var bounds = QDRect.zero
    var mode = -1
}

struct FlyingPoint {
    var dest = QDRect.zero
    var whole = QDRect.zero
    var start = 0
    var stop = 0
    var mode = -1
    var loops = 0
    var hVel = 0
    var vVel = 0
}

struct ShredState {
    var bounds = QDRect.zero
    var frame = 0
}

struct TriggerState {
    var object = 0
    var room = 0
    var index = 0
    var timer = 0
    var armed = false
}

/// Input snapshot fed to the engine each frame by the platform layer.
struct GameInput {
    var leftHeld = false
    var rightHeld = false
    var batteryHeld = false
    var bandHeld = false
}
