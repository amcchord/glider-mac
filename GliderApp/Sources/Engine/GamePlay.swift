import CoreGraphics
import Foundation

/// The result of a finished game.
enum GameOutcome {
    case died
    case wonHouse
    case quit
}

/// The live Glider PRO game simulation: a direct port of the play loop from
/// Play.c / Player.c / Interactions.c / Dynamics*.c, running one room at a
/// time (classic 512 x 342 single-room view) at 30 fps.
final class GamePlay {
    let rt: HouseRuntime
    let sprites: SpriteStore
    var playSound: (_ soundIndex: Int, _ priority: Int) -> Void = { _, _ in }
    var onGameOver: (_ outcome: GameOutcome, _ score: Int) -> Void = { _, _ in }
    var onScoreChanged: () -> Void = {}
    /// Room transition hook for the music sequencer: `kick` for stairs,
    /// ducts, mailboxes and transports; otherwise a gentle "prod"
    /// (SetMusicalMode in the original).
    var onRoomTransition: (_ kick: Bool) -> Void = { _ in }
    /// A stereo object was switched, toggling the game music.
    var onStereoToggled: (_ isOn: Bool) -> Void = { _ in }

    // Offscreen maps (backSrcMap / workSrcMap in the original)
    let backMap = PixelMap(width: GC.roomWide, height: GC.tileHigh)
    let workMap = PixelMap(width: GC.roomWide, height: GC.tileHigh)
    let finalMap = PixelMap(width: GC.roomWide, height: GC.tileHigh + GC.scoreboardTall)

    // Game state
    var gameFrame = 0
    var evenFrame = false
    var playing = false
    var gameOver = false
    var countDown = 0
    var outcome = GameOutcome.died

    var theGlider = Glider()
    var theScore = 0
    var displayedScore = 0
    var doRollScore = true
    var mortals = 0
    var batteryTotal = 0
    var bandsTotal = 0
    var foilTotal = 0
    var showFoil = false
    var numStarsRemaining = 0
    var batteryWasEngaged = false
    var batteryFrame = 0

    // Current room
    var thisRoomNumber = 0
    var localNumbers = [Int](repeating: GC.roomIsEmpty, count: 9)
    var thisBackground = 0
    var thisTiles = [Int](repeating: 0, count: GC.numTiles)
    var numLights = 0
    var leftThresh = GC.leftWallLimit
    var rightThresh = GC.rightWallLimit
    var leftOpen = false
    var rightOpen = false
    var topOpen = false
    var bottomOpen = false
    var shadowVisible = true
    var takingTheStairs = false

    var thisRoom: Room {
        get { rt.house.rooms[thisRoomNumber] }
        set { rt.house.rooms[thisRoomNumber] = newValue }
    }

    // Locale object state
    var masterObjects: [MasterObject] = []
    var numLocalMasterObjects = 0
    var hotSpots: [HotSpot] = []
    var dinahs: [Dinah] = []
    var savedMaps: [SavedMap] = []
    var flames: [FlameState] = []
    var tikiFlames: [FlameState] = []
    var bbqCoals: [FlameState] = []
    var pendulums: [PendulumState] = []
    var theStars: [StarState] = []
    var grease: [GreaseState] = []
    var bands: [BandState] = []
    var sparkles = [SparkleState](repeating: SparkleState(), count: GC.maxSparkles)
    var flyingPoints = [FlyingPoint](repeating: FlyingPoint(), count: GC.maxFlyingPts)
    var shreds: [ShredState] = []
    var triggers = [TriggerState](repeating: TriggerState(), count: GC.maxTriggers)
    var clockFrame = 0
    var numChimes = 0
    var bandHitLast = -1

    // Transit state
    var transRoom = 0
    var transRect = QDRect.zero
    var linkedToWhat = GC.linkedToOther
    var rightClip = GC.roomWide
    var leftClip = 0

    // Restore-from-background rects processed after each present
    var back2WorkRects: [QDRect] = []

    // Mirror glass rects in the current room (Render.c mirrorRgn): the
    // glider's reflection is drawn clipped to these each frame.
    var mirrorRects: [QDRect] = []

    // Glider 4: an open wall window in the room buffets the glider with
    // random turbulence every frame (G-PlayActive's MoveGlider).
    var g4WindowOpen = false

    // Telephone / chimes ambience
    private var phoneNextRing = 0
    private var phoneRings = 0
    private var phoneDelay = 0
    private var chimesNextRing = 0

    var input = GameInput()

    var newState = false  // set by setObjectState

    /// Imported Glider 4 house: era art is in use, so skip the PRO clock
    /// hand/digit overlays.
    var isGlider4Era = false

    // Glider 4 scoring (G-PlaySetUp SetRoomState / CheckForTimeBonus):
    // frames spent in the current room, which side of it was the entrance,
    // and the frozen "Time Bonus = N" box shown when a room is first
    // completed. Sides: 0 = whoCares, 1 top, 2 bottom, 3 left, 4 right.
    var g4LoopsThruRoom = 0
    var g4EntranceSide = 0
    /// Glider 4's `enteredLeft`: which corner OffAMortal drops a fresh
    /// glider into. Only the side-to-side room moves write it.
    var g4EnteredLeft = true
    var g4BonusPauseFrames = 0
    var g4BonusText = ""

    // Pending Glider 4 stair trip: 0 none, 1 ascending, 2 descending. Set
    // when a stair transport fires, consumed on arrival in the next room.
    var g4StairArrival = 0

    // ExtractEventRects resets the air and per-object timers on room entry.
    var g4AirOut = false
    var g4FanShift = 0
    var g4TurnStartFrame = 0
    var g4PickupCaption: (amount: Int, origin: QDPoint, startFrame: Int)?
    var g4NextInteractionFrame: [Int: Int] = [:]

    // Glider 4 lightning storm state, one entry per wall window in the
    // current room (G-PlayActive MonitorStorm).
    struct G4Storm {
        var paneBounds = QDRect.zero
        var panes: [QDRect] = []
        var bolts: [[(Int, Int)]] = []
        var whichBolt = 0
        var phase = 0
        var nextTime = 0
    }
    var g4Storms: [G4Storm] = []

    /// Draw the air columns of blowers and fans (the classic Show Air option).
    var showAirflow = false {
        didSet {
            if playing, oldValue != showAirflow {
                redrawRoomAppearance()
                renderFrame()
            }
        }
    }

    init(rt: HouseRuntime, sprites: SpriteStore) {
        self.rt = rt
        self.sprites = sprites
    }

    func randomInt(_ range: Int) -> Int {
        if range <= 0 {
            return 0
        }
        return Int.random(in: 0..<range)
    }

    // MARK: - Game setup (NewGame)

    func newGame() {
        gameOver = false
        rt.setObjectsToDefaults(isPlayMusicGame: false)
        let firstRoom = rt.firstRoomNumber()
        guard firstRoom >= 0 else { return }
        forceThisRoom(firstRoom)
        determineRoomOpenings()
        nilSavedMaps()

        gameFrame = 0
        bands.removeAll()
        g4LoopsThruRoom = 0
        g4EntranceSide = 0
        g4EnteredLeft = true
        g4BonusPauseFrames = 0

        initGlider()
        drawLocale()
        initGarbageRects()
        startGliderFadingIn(theGlider)
        initTelephone()
        playing = true
        renderFrame()
    }

    private func initGlider() {
        // WhereDoesGliderBegin
        var begin = QDRect(x: 0, y: 0, width: GC.gliderWide, height: GC.gliderHigh)
        begin.offset(dh: Int(rt.house.initial.h), dv: Int(rt.house.initial.v))
        theGlider.dest = begin

        numStarsRemaining = rt.countStars()
        theScore = 0
        displayedScore = 0
        // Glider 4 starts with mortals := 5 and ends the game at mortals < 1,
        // i.e. five gliders; PRO's counter is "spares left", so 4.
        if isGlider4Era {
            mortals = GC.glider4InitialGliders
        } else {
            mortals = GC.initialGliders
        }
        batteryTotal = 0
        bandsTotal = 0
        foilTotal = 0
        theGlider.mode = GC.gliderNormal
        theGlider.facingRight = true
        theGlider.src = SrcRects.gliderSrc[0]
        theGlider.mask = SrcRects.gliderSrc[0]
        showFoil = false

        theGlider.destShadow = QDRect(x: Int(theGlider.dest.left), y: GC.shadowTop, width: GC.gliderWide, height: GC.shadowHigh)
        theGlider.wholeShadow = theGlider.destShadow
        theGlider.hVel = 0
        theGlider.vVel = 0
        theGlider.hDesiredVel = 0
        theGlider.vDesiredVel = 0
        theGlider.tipped = false
        theGlider.sliding = false
        theGlider.dontDraw = false
        theGlider.enteredRect = theGlider.dest
    }

    private func initTelephone() {
        phoneNextRing = randomInt(25000) + 5000
        phoneRings = randomInt(3) + 3
        phoneDelay = 90
        chimesNextRing = randomInt(180) + 1
    }

    func initGarbageRects() {
        g4PickupCaption = nil
        back2WorkRects.removeAll()
        for i in sparkles.indices {
            sparkles[i].mode = -1
        }
        for i in flyingPoints.indices {
            flyingPoints[i].mode = -1
        }
    }

    func nilSavedMaps() {
        savedMaps.removeAll()
    }

    // MARK: - Frame loop (PlayGame body)

    /// Advance the simulation one frame and redraw. Returns false once the
    /// game has fully ended.
    @discardableResult
    func stepFrame() -> Bool {
        guard playing else { return false }
        // The Glider 4 time-bonus box freezes the game for half a second.
        if g4BonusPauseFrames > 0 {
            g4BonusPauseFrames -= 1
            return true
        }
        gameFrame += 1
        evenFrame.toggle()
        if isGlider4Era {
            g4LoopsThruRoom += 1
            handleGlider4Storms()
        }

        handleTelephone()
        handleDynamics()
        if !gameOver {
            getInput()
            handleInteraction()
        }
        handleTriggers()
        handleBands()
        if !gameOver {
            handleGlider(theGlider)
        }
        if playing {
            handleGrease()
            renderFrame()
            handleDynamicScoreboard()
        }
        if gameOver {
            countDown -= 1
            if countDown <= 0 {
                playing = false
                onGameOver(outcome, theScore)
                return false
            }
        }
        return true
    }

    func flagGameOver(_ result: GameOutcome) {
        gameOver = true
        outcome = result
        countDown = 16
    }

    /// Grants a fresh set of gliders and reforms in the current room after
    /// a completed death sequence. This is a modern practice mode; score
    /// eligibility is enforced by GameSession rather than the engine.
    func continueFromCurrentRoom() {
        guard gameOver else { return }
        switch outcome {
        case .died:
            break
        case .wonHouse, .quit:
            return
        }

        gameOver = false
        countDown = 0
        playing = true
        if isGlider4Era {
            mortals = GC.glider4InitialGliders
        } else {
            mortals = GC.initialGliders
        }
        shreds.removeAll()

        flagGliderNormal(theGlider)
        if isGlider4Era {
            var startX = 0
            if !g4EnteredLeft {
                startX = GC.roomWide - GC.gliderWide
            }
            theGlider.dest = QDRect(
                x: startX,
                y: 40, width: GC.gliderWide, height: GC.gliderHigh)
        } else {
            theGlider.dest = theGlider.enteredRect
        }
        theGlider.whole = theGlider.dest
        theGlider.destShadow = QDRect(
            x: Int(theGlider.dest.left), y: GC.shadowTop,
            width: GC.gliderWide, height: GC.shadowHigh)
        theGlider.wholeShadow = theGlider.destShadow
        theGlider.enteredRect = theGlider.dest
        startGliderFadingIn(theGlider)
        renderFrame()
        onScoreChanged()
    }

    private func handleTelephone() {
        if phoneNextRing == 0 {
            if phoneDelay == 0 {
                phoneDelay = 90
                playSound(Snd.phoneRing, 500)
                phoneRings -= 1
                if phoneRings == 0 {
                    phoneNextRing = randomInt(25000) + 5000
                    phoneRings = randomInt(3) + 3
                }
            } else {
                phoneDelay -= 1
            }
        } else {
            phoneNextRing -= 1
        }

        if numChimes > 0 {
            if chimesNextRing == 0 {
                if randomInt(2) == 0 {
                    playSound(Snd.chime1, 203)
                } else {
                    playSound(Snd.chime2, 204)
                }
                var delayTime = 180 / numChimes
                if delayTime < 2 {
                    delayTime = 2
                }
                chimesNextRing = randomInt(delayTime) + 1
            } else {
                chimesNextRing -= 1
            }
        }
    }

    func strikeChime() {
        chimesNextRing = 0
    }

    private func handleDynamicScoreboard() {
        if theScore > displayedScore {
            if doRollScore {
                displayedScore += 13
                if displayedScore > theScore {
                    displayedScore = theScore
                }
            } else {
                displayedScore = theScore
            }
            playSound(Snd.scoreTik, 101)
            onScoreChanged()
        }
    }

    // MARK: - Rooms (Room.c / Transit.c)

    func forceThisRoom(_ roomNumber: Int) {
        guard roomNumber >= 0, roomNumber < rt.numberOfRooms else { return }
        thisRoomNumber = roomNumber
    }

    func determineRoomOpenings() {
        let o = rt.openings(for: thisRoom)
        leftThresh = o.leftThresh
        rightThresh = o.rightThresh
        leftOpen = o.leftOpen
        rightOpen = o.rightOpen
        topOpen = o.topOpen
        bottomOpen = o.bottomOpen
    }

    func readyLevel() {
        nilSavedMaps()
        determineRoomOpenings()
        drawLocale()
        initGarbageRects()
    }

    func handleRoomVisitation() {
        if thisRoom.visited == 0 {
            rt.house.rooms[thisRoomNumber].visited = 1
            theScore += GC.roomVisitScore
        }
    }

    /// Glider 4 SetRoomState / CheckForTimeBonus: leaving a room through a
    /// side other than the one entered marks it visited and pays the room
    /// score plus a time bonus for crossing it in under 256 frames. The
    /// "Time Bonus = N" box then freezes the game for half a second.
    func glider4RoomExit(side exitSide: Int) {
        guard isGlider4Era else { return }
        let didntExitEntrance = exitSide == 0 || g4EntranceSide != exitSide
        let loops = g4LoopsThruRoom
        g4LoopsThruRoom = 0
        guard didntExitEntrance, thisRoom.visited == 0 else { return }
        rt.house.rooms[thisRoomNumber].visited = 1

        // CalcRoomScore: 500 points per room, +500 every ten rooms in.
        let roomNumber = Int(thisRoom.suite) + 1
        theScore += 500 * (roomNumber / 10 + 1)

        var timeBonus = 0
        if loops < 256 {
            timeBonus = (256 - loops) * (roomNumber / 5 + 1)
        }
        theScore += timeBonus
        g4BonusText = "Time Bonus = \(timeBonus)"
        g4BonusPauseFrames = 16
    }

    /// MoveRoomToRoom.
    func moveRoomToRoom(_ glider: Glider, where direction: Int) {
        if isGlider4Era {
            switch direction {
            case GC.toRight:
                glider4RoomExit(side: 4)
                g4EntranceSide = 3
                g4EnteredLeft = true
            case GC.toLeft:
                glider4RoomExit(side: 3)
                g4EntranceSide = 4
                g4EnteredLeft = false
            case GC.above:
                glider4RoomExit(side: 1)
                g4EntranceSide = 2
            case GC.below:
                glider4RoomExit(side: 2)
                g4EntranceSide = 1
            default:
                glider4RoomExit(side: 0)
                g4EntranceSide = 0
            }
        } else {
            handleRoomVisitation()
        }
        switch direction {
        case GC.toRight, GC.toLeft:
            onRoomTransition(false)  // kProdGameScoreMode
        default:
            onRoomTransition(true)  // kKickGameScoreMode
        }
        switch direction {
        case GC.toRight:
            if !isGlider4Era { insureGliderFacingRight(glider) }
            forceThisRoom(localNumbers[GC.eastRoom])
            offsetGlider(glider, where: GC.toLeft)
            var enterRect = QDRect(x: 0, y: 0, width: 48, height: 20)
            enterRect.offset(dh: 0, dv: GC.gliderStartsDown + Int(thisRoom.leftStart) - 2)
            glider.enteredRect = enterRect
        case GC.toLeft:
            if !isGlider4Era { insureGliderFacingLeft(glider) }
            forceThisRoom(localNumbers[GC.westRoom])
            offsetGlider(glider, where: GC.toRight)
            var enterRect = QDRect(x: 0, y: 0, width: 48, height: 20)
            enterRect.offset(dh: GC.roomWide - 48, dv: GC.gliderStartsDown + Int(thisRoom.rightStart) - 2)
            glider.enteredRect = enterRect
        case GC.above:
            forceThisRoom(localNumbers[GC.northRoom])
            if !takingTheStairs {
                offsetGlider(glider, where: GC.below)
                glider.enteredRect = glider.dest
            } else {
                readyGliderForTripUpStairs(glider)
            }
        case GC.below:
            forceThisRoom(localNumbers[GC.southRoom])
            if !takingTheStairs {
                offsetGlider(glider, where: GC.above)
                glider.enteredRect = glider.dest
            } else {
                readyGliderForTripDownStairs(glider)
            }
        default:
            break
        }
        readyLevel()
        renderFrame()
    }

    func transportRoomToRoom(_ glider: Glider) {
        if isGlider4Era {
            // Glider 4 JumpAcross: any duct / stair / exit-rect trip to a
            // different room counts as completing the room.
            if transRoom != thisRoomNumber {
                glider4RoomExit(side: 0)
                g4EntranceSide = 0
            }
        } else {
            handleRoomVisitation()
        }
        onRoomTransition(true)  // kKickGameScoreMode
        let sameRoom = transRoom == thisRoomNumber
        if !sameRoom {
            forceThisRoom(transRoom)
        }
        readyGliderFromTransit(glider, toWhat: linkedToWhat)
        if !sameRoom {
            readyLevel()
        }
        renderFrame()
    }

    func moveDuctToDuct(_ glider: Glider) {
        transportRoomToRoom(glider)
    }

    func moveMailToMail(_ glider: Glider) {
        transportRoomToRoom(glider)
    }

    func offsetGlider(_ glider: Glider, where direction: Int) {
        if isGlider4Era, direction == GC.toRight || direction == GC.toLeft {
            var left = 0
            if direction == GC.toRight { left = 464 }
            glider.dest.left = Int16(left)
            glider.dest.right = Int16(left + GC.gliderWide)
            glider.destShadow.left = glider.dest.left
            glider.destShadow.right = glider.dest.right
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
            return
        }
        switch direction {
        case GC.toRight:
            glider.dest.offset(dh: GC.roomWide, dv: 0)
            glider.destShadow.offset(dh: GC.roomWide, dv: 0)
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
        case GC.toLeft:
            glider.dest.offset(dh: -GC.roomWide, dv: 0)
            glider.destShadow.offset(dh: -GC.roomWide, dv: 0)
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
        case GC.above:
            glider.dest.offset(dh: 0, dv: -GC.tileHigh)
            glider.whole = glider.dest
        case GC.below:
            glider.dest.offset(dh: 0, dv: GC.tileHigh)
            glider.whole = glider.dest
        default:
            break
        }
    }

    /// ReadyGliderFromTransit.
    func readyGliderFromTransit(_ glider: Glider, toWhat: Int) {
        flagGliderNormal(glider)
        if isGlider4Era {
            readyGliderFromTransitGlider4(glider)
            return
        }
        switch toWhat {
        case GC.linkedToOther:
            startGliderTransportingIn(glider)
            var tempRect = glider.dest
            centerRectInRect(&tempRect, transRect)
            glider.dest = tempRect
            glider.destShadow.left = tempRect.left
            glider.destShadow.right = tempRect.right
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
            glider.enteredRect = glider.dest
        case GC.linkedToLeftMailbox:
            startGliderMailingOut(glider)
            glider.clip = transRect
            glider.clip.right -= 64
            glider.clip.bottom -= 25
            let tall = glider.dest.height
            glider.dest.left = glider.clip.right
            glider.dest.right = glider.dest.left
            glider.dest.bottom = glider.clip.bottom - 4
            glider.dest.top = Int16(Int(glider.dest.bottom) - tall)
            glider.destShadow.left = glider.dest.left
            glider.destShadow.right = glider.dest.right
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
        case GC.linkedToRightMailbox:
            startGliderMailingOut(glider)
            glider.clip = transRect
            glider.clip.left += 79
            glider.clip.bottom -= 25
            let tall = glider.dest.height
            glider.dest.right = glider.clip.left
            glider.dest.left = glider.dest.right
            glider.dest.bottom = glider.clip.bottom - 4
            glider.dest.top = Int16(Int(glider.dest.bottom) - tall)
            glider.destShadow.left = glider.dest.left
            glider.destShadow.right = glider.dest.right
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
        case GC.linkedToCeilingDuct:
            startGliderDuctingIn(glider)
            var tempRect = glider.dest
            centerRectInRect(&tempRect, transRect)
            let tall = tempRect.height
            glider.dest.left = tempRect.left
            glider.dest.right = tempRect.right
            glider.dest.top = tempRect.top
            glider.dest.bottom = glider.dest.top
            glider.dest.offset(dh: 0, dv: -tall)
            glider.destShadow.left = tempRect.left
            glider.destShadow.right = tempRect.right
            glider.whole = glider.dest
            glider.wholeShadow = glider.destShadow
        default:
            break
        }
    }

    /// Glider 4 arrivals: no fade-in animation. Transports (G-PlaySetUp's
    /// Transport) drop the glider at the arrival duct/pad corner already in
    /// normal mode. Stair trips spawn at the base of the destination
    /// staircase (ScrollUp/ScrollDown): coming up, at the floor beside the
    /// down stairs, drifting up-left; coming down, just below the ceiling
    /// beside the up stairs, drifting down-right.
    func readyGliderFromTransitGlider4(_ glider: Glider) {
        let stairDirection = g4StairArrival
        g4StairArrival = 0
        switch stairDirection {
        case 1:
            // ScrollUp: leftCorner = down stairs left + 64 (else 232);
            // top = kFloorVert - 20.
            let corner = glider4StairCorner(pictID: 3103)
            glider.dest.left = Int16(corner)
            glider.dest.right = Int16(corner + GC.gliderWide)
            glider.dest.bottom = Int16(325 + Glider4Importer.vShift)
            glider.dest.top = Int16(Int(glider.dest.bottom) - GC.gliderHigh)
            glider.mode = GC.gliderG4Ascending
        case 2:
            // ScrollDown: leftCorner = up stairs left + 64 (else 232);
            // top = kCeilingVert + 20.
            let corner = glider4StairCorner(pictID: 3102)
            glider.dest.left = Int16(corner)
            glider.dest.right = Int16(corner + GC.gliderWide)
            glider.dest.top = Int16(24 + 20 + Glider4Importer.vShift)
            glider.dest.bottom = Int16(Int(glider.dest.top) + GC.gliderHigh)
            glider.mode = GC.gliderG4Descending
        default:
            glider.dest.left = transRect.left
            glider.dest.right = Int16(Int(transRect.left) + GC.gliderWide)
            glider.dest.top = transRect.top
            glider.dest.bottom = Int16(Int(transRect.top) + GC.gliderHigh)
        }
        glider.destShadow.left = glider.dest.left
        glider.destShadow.right = glider.dest.right
        glider.whole = glider.dest
        glider.wholeShadow = glider.destShadow
        glider.enteredRect = glider.dest
    }

    /// The x corner Glider 4 spawns stair arrivals at: 64 px into the
    /// matching staircase art in the current room, or 232 without one.
    private func glider4StairCorner(pictID: Int16) -> Int {
        for objOpt in thisRoom.objects {
            guard let obj = objOpt, obj.what == ObjectWhat.customPict,
                  case let .appliance(topLeft, height, _, _, _, _) = obj.data,
                  height == pictID else { continue }
            return Int(topLeft.h) + 64
        }
        return 232
    }

    /// Is the object in `slot` a stair transport in an imported Glider 4
    /// house? Stairs import as [custom pict 3102/3103, invisible transport]
    /// in consecutive slots. Returns 0 no, 1 up stairs, 2 down stairs.
    func glider4StairDirection(room: Int, slot: Int) -> Int {
        guard isGlider4Era, room >= 0, room < rt.house.rooms.count, slot >= 1 else { return 0 }
        guard let pict = rt.house.rooms[room].objects[slot - 1],
              pict.what == ObjectWhat.customPict,
              case let .appliance(_, pictID, _, _, _, _) = pict.data else { return 0 }
        if pictID == 3102 {
            return 1
        }
        if pictID == 3103 {
            return 2
        }
        return 0
    }

    func centerRectInRect(_ rect: inout QDRect, _ outer: QDRect) {
        let w = rect.width
        let h = rect.height
        let left = Int(outer.left) + (outer.width - w) / 2
        let top = Int(outer.top) + (outer.height - h) / 2
        rect = QDRect(x: left, y: top, width: w, height: h)
    }

    /// GetUpStairsRightEdge.
    func upStairsRightEdge() -> Int {
        for objOpt in thisRoom.objects {
            if let obj = objOpt, obj.what == ObjectWhat.downStairs,
               case let .transport(topLeft, _, _, _, _) = obj.data {
                return Int(topLeft.h) + (SrcRects.object[ObjectWhat.downStairs]?.width ?? 160) - 1
            }
        }
        return GC.roomWide
    }

    func downStairsLeftEdge() -> Int {
        for objOpt in thisRoom.objects {
            if let obj = objOpt, obj.what == ObjectWhat.upStairs,
               case let .transport(topLeft, _, _, _, _) = obj.data {
                return Int(topLeft.h) + 1
            }
        }
        return 0
    }
}
