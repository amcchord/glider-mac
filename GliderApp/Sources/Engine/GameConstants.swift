import Foundation

/// Constants from GliderDefines.h, kept with original names (sans `k` prefix
/// where it reads better in Swift).
enum GC {
    // Screen / room geometry
    static let numTiles = 8
    static let tileWide = 64
    static let tileHigh = 322
    static let roomWide = 512  // numTiles * tileWide
    static let scoreboardTall = 20
    static let floorSupportTall = 44
    static let vertLocalOffset = 322

    static let ceilingLimit = 8
    static let floorLimit = 312
    static let roofLimit = 122
    static let leftWallLimit = 12
    static let noLeftWallLimit = -24
    static let rightWallLimit = 500
    static let noRightWallLimit = 536
    static let noCeilingLimit = -10
    static let noFloorLimit = 332

    // Glider
    static let gliderWide = 48
    static let gliderHigh = 20
    static let halfGliderWide = 24
    static let gliderBurningHigh = 26
    static let shadowHigh = 9
    static let shadowTop = 306
    static let gliderStartsDown = 32
    static let numGliderSrcRects = 31
    static let firstAboutFaceFrame = 18
    static let lastAboutFaceFrame = 20
    static let wasBurning = 2
    static let leftFadeOffset = 7
    static let lastFadeSequence = 16

    // Backgrounds
    static let simpleRoom = 2000
    static let paneledRoom = 2001
    static let basement = 2002
    static let childsRoom = 2003
    static let asianRoom = 2004
    static let unfinishedRoom = 2005
    static let swingersRoom = 2006
    static let bathroom = 2007
    static let library = 2008
    static let garden = 2009
    static let skywalk = 2010
    static let dirt = 2011
    static let meadow = 2012
    static let field = 2013
    static let roof = 2014
    static let sky = 2015
    static let stratosphere = 2016
    static let stars = 2017
    static let baseBackgroundID = 2000
    static let firstOutdoorBack = 2009
    static let userBackground = 3000
    static let userStructureRange = 3300

    // Limits
    static let maxRoomObs = 24
    static let maxScores = 10
    static let maxSparkles = 3
    static let numSparkleModes = 5
    static let maxFlyingPts = 3
    static let maxFlyingPointsLoop = 24
    static let maxCandles = 20
    static let maxTikis = 8
    static let maxCoals = 8
    static let maxPendulums = 8
    static let maxHotSpots = 56
    static let maxSavedMaps = 24
    static let maxRubberBands = 2
    static let maxGrease = 16
    static let maxStars = 4
    static let maxShredded = 4
    static let maxDynamicObs = 18
    static let maxMasterObjects = 216
    static let maxTriggers = 16
    static let numUndergroundFloors = 8

    static let roomIsEmpty = -1
    static let objectIsEmpty: Int16 = -1

    // Sprite frame counts
    static let numCandleFlames = 5
    static let numTikiFlames = 5
    static let numBBQCoals = 4
    static let numPendulums = 3
    static let numOutletPicts = 4
    static let numBreadPicts = 6
    static let numBalloonFrames = 8
    static let numCopterFrames = 10
    static let numDartFrames = 4
    static let numBallFrames = 2
    static let numDripFrames = 6
    static let numFishFrames = 8
    static let numFlowers = 6
    static let numTrackLights = 3
    static let numShadowSrcRects = 2
    static let numSrcRects = 0x90

    // Scoring
    static let roomVisitScore = 100
    static let redClockPoints = 100
    static let blueClockPoints = 300
    static let yellowClockPoints = 500
    static let cuckooClockPoints = 1000
    static let starPoints = 5000

    // Object action codes (hot spots)
    static let ignoreIt = 0
    static let liftIt = 1
    static let dropIt = 2
    static let pushItLeft = 3
    static let pushItRight = 4
    static let dissolveIt = 5
    static let rewardIt = 6
    static let moveItUp = 7
    static let moveItDown = 8
    static let switchIt = 9
    static let shredIt = 10
    static let strumIt = 11
    static let triggerIt = 12
    static let burnIt = 13
    static let slideIt = 14
    static let transportIt = 15
    static let ignoreLeftWall = 16
    static let ignoreRightWall = 17
    static let mailItLeft = 18
    static let mailItRight = 19
    static let ductItDown = 20
    static let ductItUp = 21
    static let microwaveIt = 22
    static let ignoreGround = 23
    static let bounceIt = 24
    static let chimeIt = 25
    static let webIt = 26
    static let soundIt = 27

    // Switch types
    static let toggle: Int16 = 0
    static let forceOn: Int16 = 1
    static let forceOff: Int16 = 2
    static let oneShot: Int16 = 3

    // Directions
    static let above = 1
    static let toRight = 2
    static let below = 3
    static let toLeft = 4

    // Local room indices (9-room neighborhood)
    static let centralRoom = 0
    static let northRoom = 1
    static let northEastRoom = 2
    static let eastRoom = 3
    static let southEastRoom = 4
    static let southRoom = 5
    static let southWestRoom = 6
    static let westRoom = 7
    static let northWestRoom = 8

    // Glider modes
    static let gliderNormal = 0
    static let gliderFadingIn = 1
    static let gliderFadingOut = 2
    static let gliderGoingUp = 3
    static let gliderComingUp = 4
    static let gliderGoingDown = 5
    static let gliderComingDown = 6
    static let gliderFaceLeft = 7
    static let gliderFaceRight = 8
    static let gliderBurning = 9
    static let gliderTransporting = 10
    static let gliderDuctingDown = 11
    static let gliderDuctingUp = 12
    static let gliderDuctingIn = 13
    static let gliderMailInLeft = 14
    static let gliderMailOutLeft = 15
    static let gliderMailInRight = 16
    static let gliderMailOutRight = 17
    static let gliderGoingFoil = 18
    static let gliderLosingFoil = 19
    static let gliderShredding = 20
    static let gliderInLimbo = 21
    static let gliderIdle = 22
    static let gliderTransportingIn = 23
    // Glider 4 stair trips: the glider drifts up-left / down-right in the
    // arrival room (G-PlayActive's ascending / descending modes).
    static let gliderG4Ascending = 24
    static let gliderG4Descending = 25

    // Link kinds
    static let linkedToOther = 0
    static let linkedToLeftMailbox = 1
    static let linkedToRightMailbox = 2
    static let linkedToCeilingDuct = 3
    static let linkedToFloorDuct = 4

    // Pict resource IDs
    static let splash8BitPICT = 1000
    static let scoreboardPictID = 1997
    static let badgePictID = 1996
    static let starPictID = 1995
    static let angelPictID = 1019
    static let supportPictID = 1999
    static let shadowPictID = 3998
    static let blowerPictID = 4000
    static let furniturePictID = 4001
    static let bonusPictID = 4002
    static let switchPictID = 4003
    static let lightPictID = 4004
    static let appliancePictID = 4005
    static let pointsPictID = 4006
    static let rubberBandsPictID = 4007
    static let transportPictID = 4008
    static let toastPictID = 4009
    static let shreddedPictID = 4010
    static let balloonPictID = 4011
    static let copterPictID = 4012
    static let dartPictID = 4013
    static let ballPictID = 4014
    static let dripPictID = 4015
    static let enemyPictID = 4016
    static let fishPictID = 4017
    static let clutterPictID = 4018
    static let gliderFoil2PictID = 3963
    static let glider2PictID = 3974
    static let gliderFoilPictID = 3976
    static let gliderPictID = 3999
    static let manholeThruFloorPictID = 3957
    static let escPausePictID = 1015
    static let tabPausePictID = 1016

    // Named picts for objects drawn from whole PICT resources
    static let cobwebPictID = 3958
    static let flowerBoxPictID = 3959
    static let cinderPictID = 3960
    static let chimesPictID = 3961
    static let rugPictID = 3962
    static let booksPictID = 3964
    static let cloudPictID = 3965
    static let bulletinPictID = 3966
    static let manholePictID = 3967
    static let vase2PictID = 3968
    static let vase1PictID = 3969
    static let calendarPictID = 3970
    static let microwavePictID = 3971
    static let bearPictID = 3972
    static let fireplacePictID = 3973
    static let ozmaPictID = 3975
    static let windowExRightPictID = 3977
    static let windowExLeftPictID = 3978
    static let windowInRightPictID = 3979
    static let windowInLeftPictID = 3980
    static let doorExLeftPictID = 3981
    static let doorExRightPictID = 3982
    static let doorInRightPictID = 3983
    static let doorInLeftPictID = 3984
    static let mailboxRightPictID = 3985
    static let mailboxLeftPictID = 3986
    static let trunkPictID = 3987
    static let bbqPictID = 3988
    static let stereoPictID = 3989
    static let vcrPictID = 3990
    static let guitarPictID = 3991
    static let tvPictID = 3992
    static let decoLampPictID = 3993
    static let hipLampPictID = 3994
    static let filingCabinetPictID = 3995
    static let downStairsPictID = 3996
    static let upStairsPictID = 3997

    /// PICT ID -> mask PICT ID for objects with separate mask resources.
    static let maskIDs: [Int: Int] = [
        bbqPictID: 3900, upStairsPictID: 3901, trunkPictID: 3902,
        mailboxRightPictID: 3903, mailboxLeftPictID: 3904,
        doorInLeftPictID: 3905, doorInRightPictID: 3906,
        windowInLeftPictID: 3907, windowInRightPictID: 3908,
        hipLampPictID: 3909, decoLampPictID: 3910, guitarPictID: 3911,
        tvPictID: 3912, vcrPictID: 3913, stereoPictID: 3914,
        microwavePictID: 3915, fireplacePictID: 3916, bearPictID: 3917,
        vase1PictID: 3918, vase2PictID: 3919, manholePictID: 3920,
        cloudPictID: 3921, booksPictID: 3922, rugPictID: 3923,
        chimesPictID: 3924, cinderPictID: 3925, flowerBoxPictID: 3926,
        cobwebPictID: 3927,
    ]

    // Physical dimensions
    static let tableThick = 8
    static let shelfThick = 6

    // Timing (original: 2 ticks per frame at 60Hz -> ~30fps)
    static let framesPerSecond = 30.0

    static let fadeInSequence: [Int] = [4, 5, 6, 7, 5, 6, 7, 8, 6, 7, 8, 9, 7, 8, 9, 10]

    static let initialGliders = 2
    static let glider4InitialGliders = 4
    static let houseVersion: Int16 = 0x0200
}

/// Sound indices from GliderDefines.h; the extracted WAVs are named
/// (1000 + index).wav.
enum Snd {
    static let hitWall = 0
    static let fadeIn = 1
    static let fadeOut = 2
    static let beeps = 3
    static let buzzer = 4
    static let ding = 5
    static let energize = 6
    static let follow = 7
    static let microwaved = 8
    static let switchSnd = 9
    static let bird = 10
    static let cuckoo = 11
    static let tik = 12
    static let tok = 13
    static let blowerOn = 14
    static let blowerOff = 15
    static let caughtFire = 16
    static let scoreTik = 17
    static let thrust = 18
    static let fizzle = 19
    static let fireBand = 20
    static let bandRebound = 21
    static let greaseSpill = 22
    static let chord = 23
    static let vcr = 24
    static let foilHit = 25
    static let shred = 26
    static let toastLaunch = 27
    static let toastLand = 28
    static let macOn = 29
    static let macBeep = 30
    static let macOff = 31
    static let tvOn = 32
    static let tvOff = 33
    static let coffee = 34
    static let mystic = 35
    static let zap = 36
    static let pop = 37
    static let enemyIn = 38
    static let enemyOut = 39
    static let paperCrunch = 40
    static let bounce = 41
    static let drip = 42
    static let drop = 43
    static let fishOut = 44
    static let fishIn = 45
    static let dontExit = 46
    static let sizzle = 47
    static let paper1 = 48
    static let typing = 52
    static let carriage = 53
    static let chord2 = 54
    static let phoneRing = 55
    static let chime1 = 56
    static let chime2 = 57
    static let webTwang = 58
    static let transOut = 59
    static let transIn = 60
    static let bonus = 61
    static let hiss = 62
    static let trigger = 63
}
