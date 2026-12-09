import Foundation

/// All the sprite-sheet source rectangles, ported from InitSrcRects()
/// (StructuresInit2.c) and the various Init* functions (StructuresInit.c).
enum SrcRects {
    static func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> QDRect {
        QDRect(x: x, y: y, width: w, height: h)
    }

    /// srcRects[what] - the source rect (within the object's sheet) for each
    /// object kind. Index by `what`.
    static let object: [Int16: QDRect] = {
        var r: [Int16: QDRect] = [:]
        // Blowers (sheet 4000)
        r[ObjectWhat.floorVent] = rect(0, 0, 48, 11)
        r[ObjectWhat.ceilingVent] = rect(0, 11, 48, 11)
        r[ObjectWhat.floorBlower] = rect(0, 22, 48, 15)
        r[ObjectWhat.ceilingBlower] = rect(0, 37, 48, 15)
        r[ObjectWhat.sewerGrate] = rect(0, 52, 48, 17)
        r[ObjectWhat.leftFan] = rect(0, 69, 40, 55)
        r[ObjectWhat.rightFan] = rect(0, 124, 40, 55)
        r[ObjectWhat.taper] = rect(0, 209, 20, 59)
        r[ObjectWhat.candle] = rect(0, 179, 32, 30)
        r[ObjectWhat.stubby] = rect(0, 268, 20, 36)
        r[ObjectWhat.tiki] = rect(21, 268, 27, 28)
        r[ObjectWhat.bbq] = rect(0, 0, 64, 33)
        r[ObjectWhat.invisBlower] = rect(0, 0, 24, 24)
        r[ObjectWhat.grecoVent] = rect(0, 340, 48, 18)
        r[ObjectWhat.sewerBlower] = rect(0, 390, 32, 12)
        r[ObjectWhat.liftArea] = rect(0, 0, 64, 32)
        // Furniture (sheet 4001)
        r[ObjectWhat.table] = rect(0, 0, 64, GC.tableThick)
        r[ObjectWhat.shelf] = rect(0, 0, 64, GC.shelfThick)
        r[ObjectWhat.cabinet] = rect(0, 0, 64, 64)
        r[ObjectWhat.filingCabinet] = rect(0, 0, 74, 107)
        r[ObjectWhat.wasteBasket] = rect(0, 43, 64, 61)
        r[ObjectWhat.milkCrate] = rect(0, 104, 64, 58)
        r[ObjectWhat.counter] = rect(0, 0, 128, 64)
        r[ObjectWhat.dresser] = rect(0, 0, 128, 64)
        r[ObjectWhat.deckTable] = rect(0, 0, 64, GC.tableThick)
        r[ObjectWhat.stool] = rect(0, 183, 48, 38)
        r[ObjectWhat.trunk] = rect(0, 0, 144, 80)
        r[ObjectWhat.invisObstacle] = rect(0, 0, 64, 64)
        r[ObjectWhat.manhole] = rect(0, 0, 123, 22)
        r[ObjectWhat.books] = rect(0, 0, 64, 51)
        r[ObjectWhat.invisBounce] = rect(0, 0, 64, 64)
        // Prizes (sheet 4002)
        r[ObjectWhat.redClock] = rect(0, 0, 28, 17)
        r[ObjectWhat.blueClock] = rect(0, 17, 28, 25)
        r[ObjectWhat.yellowClock] = rect(0, 42, 28, 28)
        r[ObjectWhat.cuckoo] = rect(0, 148, 40, 80)
        r[ObjectWhat.paper] = rect(0, 127, 48, 21)
        r[ObjectWhat.battery] = rect(32, 0, 16, 25)
        r[ObjectWhat.bands] = rect(20, 70, 28, 23)
        r[ObjectWhat.greaseRt] = rect(0, 243, 32, 27)
        r[ObjectWhat.greaseLf] = rect(0, 324, 32, 27)
        r[ObjectWhat.foil] = rect(0, 228, 55, 15)
        r[ObjectWhat.invisBonus] = rect(0, 0, 24, 24)
        r[ObjectWhat.star] = rect(48, 0, 32, 31)
        r[ObjectWhat.sparkle] = rect(0, 70, 20, 19)
        r[ObjectWhat.helium] = rect(32, 270, 56, 16)
        r[ObjectWhat.slider] = rect(0, 0, 64, 16)
        // Transport (sheet 4008 or whole PICTs)
        r[ObjectWhat.upStairs] = rect(0, 0, 160, 267)
        r[ObjectWhat.downStairs] = rect(0, 0, 160, 267)
        r[ObjectWhat.mailboxLf] = rect(0, 0, 94, 80)
        r[ObjectWhat.mailboxRt] = rect(0, 0, 94, 80)
        r[ObjectWhat.floorTrans] = rect(0, 1, 56, 15)
        r[ObjectWhat.ceilingTrans] = rect(0, 16, 56, 15)
        r[ObjectWhat.doorInLf] = rect(0, 0, 144, 322)
        r[ObjectWhat.doorInRt] = rect(0, 0, 144, 322)
        r[ObjectWhat.doorExRt] = rect(0, 0, 16, 322)
        r[ObjectWhat.doorExLf] = rect(0, 0, 16, 322)
        r[ObjectWhat.windowInLf] = rect(0, 0, 20, 170)
        r[ObjectWhat.windowInRt] = rect(0, 0, 20, 170)
        r[ObjectWhat.windowExRt] = rect(0, 0, 16, 170)
        r[ObjectWhat.windowExLf] = rect(0, 0, 16, 170)
        r[ObjectWhat.invisTrans] = rect(0, 0, 64, 32)
        r[ObjectWhat.deluxeTrans] = rect(0, 0, 64, 64)
        // Switches (sheet 4003)
        r[ObjectWhat.lightSwitch] = rect(0, 0, 15, 24)
        r[ObjectWhat.machineSwitch] = rect(0, 48, 16, 24)
        r[ObjectWhat.thermostat] = rect(0, 48, 15, 24)
        r[ObjectWhat.powerSwitch] = rect(0, 72, 8, 8)
        r[ObjectWhat.knifeSwitch] = rect(0, 80, 16, 24)
        r[ObjectWhat.invisSwitch] = rect(0, 0, 12, 12)
        r[ObjectWhat.trigger] = rect(0, 0, 12, 12)
        r[ObjectWhat.lgTrigger] = rect(0, 0, 48, 48)
        r[ObjectWhat.soundTrigger] = rect(0, 0, 32, 32)
        // Lights (sheet 4004)
        r[ObjectWhat.ceilingLight] = rect(0, 0, 64, 20)
        r[ObjectWhat.lightBulb] = rect(0, 20, 16, 28)
        r[ObjectWhat.tableLamp] = rect(16, 20, 48, 70)
        r[ObjectWhat.hipLamp] = rect(0, 0, 72, 276)
        r[ObjectWhat.decoLamp] = rect(0, 0, 64, 212)
        r[ObjectWhat.flourescent] = rect(0, 0, 64, 12)
        r[ObjectWhat.trackLight] = rect(0, 0, 64, 24)
        r[ObjectWhat.invisLight] = rect(0, 0, 16, 16)
        // Appliances (sheet 4005)
        r[ObjectWhat.shredder] = rect(0, 0, 73, 22)
        r[ObjectWhat.toaster] = rect(0, 22, 48, 27)
        r[ObjectWhat.macPlus] = rect(0, 49, 48, 58)
        r[ObjectWhat.guitar] = rect(0, 0, 64, 172)
        r[ObjectWhat.tv] = rect(0, 0, 92, 77)
        r[ObjectWhat.coffee] = rect(0, 107, 43, 64)
        r[ObjectWhat.outlet] = rect(64, 22, 16, 24)
        r[ObjectWhat.vcr] = rect(0, 0, 96, 22)
        r[ObjectWhat.stereo] = rect(0, 0, 128, 53)
        r[ObjectWhat.microwave] = rect(0, 0, 92, 59)
        r[ObjectWhat.cinderBlock] = rect(0, 0, 40, 62)
        r[ObjectWhat.flowerBox] = rect(0, 0, 80, 32)
        r[ObjectWhat.cds] = rect(48, 22, 16, 30)
        r[ObjectWhat.customPict] = rect(0, 0, 72, 34)
        // Enemies
        r[ObjectWhat.balloon] = rect(0, 0, 24, 30)
        r[ObjectWhat.copterLf] = rect(0, 0, 32, 30)
        r[ObjectWhat.copterRt] = rect(0, 0, 32, 30)
        r[ObjectWhat.dartLf] = rect(0, 0, 64, 19)
        r[ObjectWhat.dartRt] = rect(0, 0, 64, 19)
        r[ObjectWhat.ball] = rect(0, 0, 32, 32)
        r[ObjectWhat.drip] = rect(0, 0, 16, 12)
        r[ObjectWhat.fish] = rect(0, 0, 36, 33)
        r[ObjectWhat.cobweb] = rect(0, 0, 54, 45)
        // Clutter
        r[ObjectWhat.ozma] = rect(0, 0, 102, 92)
        r[ObjectWhat.mirror] = rect(0, 0, 64, 64)
        r[ObjectWhat.mousehole] = rect(0, 0, 10, 11)
        r[ObjectWhat.fireplace] = rect(0, 0, 180, 142)
        r[ObjectWhat.flower] = rect(0, 0, 10, 28)
        r[ObjectWhat.wallWindow] = rect(0, 0, 64, 80)
        r[ObjectWhat.bear] = rect(0, 0, 56, 58)
        r[ObjectWhat.calendar] = rect(0, 0, 63, 92)
        r[ObjectWhat.vase1] = rect(0, 0, 36, 45)
        r[ObjectWhat.vase2] = rect(0, 0, 35, 57)
        r[ObjectWhat.bulletin] = rect(0, 0, 80, 58)
        r[ObjectWhat.cloud] = rect(0, 0, 128, 30)
        r[ObjectWhat.faucet] = rect(0, 51, 56, 18)
        r[ObjectWhat.rug] = rect(0, 0, 144, 18)
        r[ObjectWhat.chimes] = rect(0, 0, 28, 74)
        return r
    }()

    // Glider sheet (4-bit tall strip, kGliderPictID)
    static let gliderSrc: [QDRect] = {
        var rects: [QDRect] = []
        for i in 0...20 {
            rects.append(rect(0, GC.gliderHigh * i, GC.gliderWide, GC.gliderHigh))
        }
        for i in 21...28 {
            rects.append(rect(0, 420 + GC.gliderBurningHigh * (i - 21), GC.gliderWide, GC.gliderBurningHigh))
        }
        rects.append(rect(0, 628, GC.gliderWide, GC.gliderHigh))
        rects.append(rect(0, 648, GC.gliderWide, GC.gliderHigh))
        return rects
    }()

    static let shadowSrc: [QDRect] = [
        rect(0, 0, GC.gliderWide, GC.shadowHigh),
        rect(0, GC.shadowHigh, GC.gliderWide, GC.shadowHigh),
    ]

    static let bandRects: [QDRect] = [
        rect(0, 0, 16, 6), rect(0, 6, 16, 6), rect(0, 12, 16, 6),
    ]
    static let g4BandRects: [QDRect] = [
        rect(0, 0, 16, 7), rect(0, 7, 16, 7), rect(0, 14, 16, 7),
    ]

    // Blower sheet extras
    static let flame: [QDRect] = (0..<GC.numCandleFlames).map { rect(32, 179 + $0 * 15, 16, 15) }
    static let g4Flame: [QDRect] = (0..<3).map { rect(48, 147 + $0 * 12, 16, 12) }
    static let tikiFlame: [QDRect] = (0..<GC.numTikiFlames).map { rect(40, 69 + $0 * 10, 8, 10) }
    static let coals: [QDRect] = (0..<GC.numBBQCoals).map { rect(0, 304 + $0 * 9, 32, 9) }
    static let leftStartGliderSrc = rect(0, 358, 48, 16)
    static let rightStartGliderSrc = rect(0, 374, 48, 16)

    // Furniture sheet extras
    static let tableSrc = rect(0, 0, 64, 22)
    static let shelfSrc = rect(0, 22, 16, 21)
    static let hingeSrc = rect(16, 22, 4, 16)
    static let handleSrc = rect(20, 22, 4, 21)
    static let knobSrc = rect(24, 22, 8, 8)
    static let leftFootSrc = rect(32, 22, 16, 16)
    static let rightFootSrc = rect(48, 22, 16, 16)
    static let deckSrc = rect(0, 162, 64, 21)

    // Bonus sheet extras
    static let digits: [QDRect] = (0..<11).map { rect(28, $0 * 6, 4, 6) }
    static let pendulumSrc: [QDRect] = (0..<3).map { rect(56, 186 + $0 * 28, 32, 28) }
    static let greaseSrcRt: [QDRect] = [
        rect(0, 243, 32, 27), rect(0, 270, 32, 27), rect(0, 297, 32, 27), rect(32, 297, 32, 27),
    ]
    static let greaseSrcLf: [QDRect] = [
        rect(0, 324, 32, 27), rect(32, 324, 32, 27), rect(0, 351, 32, 27), rect(32, 351, 32, 27),
    ]
    // Native Glider 4 grease frames live in an added bonus-sheet column.
    // The original cycle is standing, falling, fallen, fallen.
    static let glider4GreaseSrc: [QDRect] = [
        rect(88, 0, 32, 29), rect(88, 29, 32, 29), rect(88, 58, 32, 29), rect(88, 58, 32, 29),
    ]
    static let starSrc: [QDRect] = (0..<6).map { rect(48, $0 * 31, 32, 31) }
    static let sparkleSrc: [QDRect] = {
        var s = [QDRect](repeating: .zero, count: GC.numSparkleModes)
        for i in 0..<3 {
            s[i + 2] = rect(0, 70 + i * 19, 20, 19)
        }
        s[0] = s[4]
        s[1] = s[3]
        return s
    }()
    static let pointsSrc: [QDRect] = (0..<15).map { rect(0, $0 * 8, 24, 8) }

    // Switch sheet
    static let lightSwitchSrc: [QDRect] = [rect(0, 0, 15, 24), rect(16, 0, 15, 24)]
    static let machineSwitchSrc: [QDRect] = [rect(0, 24, 16, 24), rect(16, 24, 16, 24)]
    static let thermostatSrc: [QDRect] = [rect(0, 48, 15, 24), rect(16, 48, 15, 24)]
    static let powerSrc: [QDRect] = [rect(0, 72, 8, 8), rect(8, 72, 8, 8)]
    static let knifeSwitchSrc: [QDRect] = [rect(0, 80, 16, 24), rect(16, 80, 16, 24)]

    // Light sheet
    static let flourescentSrc1 = rect(0, 78, 16, 12)
    static let flourescentSrc2 = rect(0, 90, 16, 12)
    static let trackLightSrc: [QDRect] = (0..<GC.numTrackLights).map { rect(24 * $0, 102, 24, 24) }

    // Appliance sheet
    static let plusScreen1 = rect(48, 127, 32, 22)
    static let plusScreen2 = rect(48, 149, 32, 22)
    static let tvScreen1 = rect(0, 171, 64, 49)
    static let tvScreen2 = rect(0, 220, 64, 49)
    static let coffeeLight1 = rect(72, 171, 8, 4)
    static let coffeeLight2 = rect(72, 175, 8, 4)
    static let outletSrc: [QDRect] = (0..<GC.numOutletPicts).map { rect(64, 22 + $0 * 24, 16, 24) }
    static let breadSrc: [QDRect] = (0..<GC.numBreadPicts).map { rect(0, $0 * 29, 32, 29) }
    static let g4BreadSrc: [QDRect] = (0..<GC.numBreadPicts).map { rect(0, $0 * 31, 32, 31) }
    static let vcrTime1 = rect(64, 179, 16, 4)
    static let vcrTime2 = rect(64, 183, 16, 4)
    static let stereoLight1 = rect(68, 171, 4, 1)
    static let stereoLight2 = rect(68, 172, 4, 1)
    static let microOn = rect(64, 222, 16, 35)
    static let microOff = rect(64, 187, 16, 35)
    static let shredSrcRect = rect(0, 0, 40, 35)

    // Enemy sheets (frame strips)
    static let balloonSrc: [QDRect] = (0..<GC.numBalloonFrames).map { rect(0, 30 * $0, 24, 30) }
    static let g4BalloonSrc: [QDRect] = (0..<9).map { rect(0, 32 * $0, 32, 32) }
    static let copterSrc: [QDRect] = (0..<GC.numCopterFrames).map { rect(0, 30 * $0, 32, 30) }
    static let g4CopterSrc: [QDRect] = (0..<9).map { rect(0, 32 * $0, 32, 32) }
    static let dartSrc: [QDRect] = (0..<GC.numDartFrames).map { rect(0, 19 * $0, 64, 19) }
    static let g4DartSrc: [QDRect] = [rect(0, 0, 64, 22), rect(0, 22, 64, 22)]
    static let ballSrc: [QDRect] = (0..<GC.numBallFrames).map { rect(0, 32 * $0, 32, 32) }
    static let dripSrc: [QDRect] = (0..<GC.numDripFrames).map { rect(0, 12 * $0, 16, 12) }
    static let g4DripSrc: [QDRect] = [
        rect(0, 0, 16, 13), rect(0, 14, 16, 13), rect(0, 28, 16, 13),
        rect(0, 42, 16, 13), rect(0, 56, 16, 14), rect(0, 56, 16, 14),
    ]
    static let fishSrc: [QDRect] = (0..<GC.numFishFrames).map { rect(0, 16 * $0, 16, 16) }

    // Clutter sheet
    static let flowerSrc: [QDRect] = [
        rect(0, 23, 10, 28), rect(10, 16, 24, 35), rect(34, 16, 34, 35),
        rect(68, 14, 27, 23), rect(68, 37, 27, 14), rect(95, 0, 32, 51),
    ]
}
