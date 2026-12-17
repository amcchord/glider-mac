#if canImport(CoreGraphics)
import CoreGraphics
import CoreText
#endif
import Foundation

/// Room drawing and per-frame rendering - ported from RoomGraphics.c,
/// ObjectDrawAll.c, ObjectDraw.c, ObjectDraw2.c, Render.c and Scoreboard.c.
extension GamePlay {
    var workRect: QDRect {
        QDRect(x: 0, y: 0, width: GC.roomWide, height: GC.tileHigh)
    }

    func addWorkRect(_ rect: QDRect) {
        // Whole frame is presented every tick; nothing to track.
    }

    func addBackRect(_ rect: QDRect) {
        var r = rect
        if r.left < 0 { r.left = 0 }
        if r.top < 0 { r.top = 0 }
        if Int(r.right) > GC.roomWide { r.right = Int16(GC.roomWide) }
        if Int(r.bottom) > GC.tileHigh { r.bottom = Int16(GC.tileHigh) }
        if r.width > 0, r.height > 0 {
            back2WorkRects.append(r)
        }
    }

    func copyRectBackToWork(_ rect: inout QDRect) {
        workMap.copyBits(from: backMap, srcRect: rect, destRect: rect)
    }

    // MARK: - DrawLocale (single-room view)

    func drawLocale() {
        scoreboardSignature = nil
        zeroFlamesAndTheLike()
        zeroDinahs()
        killAllBands()
        zeroTriggers()
        g4Storms.removeAll()
        resetGlider4RoomInteractions()

        for i in 0..<9 {
            localNumbers[i] = rt.neighborRoomNumber(of: thisRoomNumber, which: i)
        }
        thisBackground = Int(thisRoom.background)
        for i in 0..<GC.numTiles {
            thisTiles[i] = Int(thisRoom.tiles[i])
        }
        listAllLocalObjects()

        backMap.paintRect(workRect)
        numLights = rt.numberOfLights(localNumbers[GC.centralRoom])
        drawRoomBackground(localNumbers[GC.centralRoom])
        mirrorRects.removeAll()
        g4WindowOpen = false
        drawARoomsObjects(redraw: false)
        completeGlider4RoomEnemies()
        drawAirflowIfVisible()
        restoreWorkMap()
        shadowVisible = rt.shadowVisible(thisRoom)
        takingTheStairs = false
    }

    /// The classic Show Air option, using Glider 4's blue wavy 'ppat'
    /// patterns: 9128 for vertical air (vents/ducts), 9129 for fans.
    func drawAirColumns() {
        let verticalPattern = sprites.sansWhiteImage(9128)
        let horizontalPattern = sprites.sansWhiteImage(9129)
        for spot in hotSpots where spot.isOn {
            let pattern: CGImage?
            switch spot.action {
            case GC.liftIt, GC.dropIt:
                pattern = verticalPattern
            case GC.pushItLeft, GC.pushItRight:
                pattern = horizontalPattern
            default:
                continue
            }
            guard let pattern else { continue }
            var r = spot.bounds
            if r.left < 0 { r.left = 0 }
            if r.top < 0 { r.top = 0 }
            if Int(r.right) > GC.roomWide { r.right = Int16(GC.roomWide) }
            if Int(r.bottom) > GC.tileHigh { r.bottom = Int16(GC.tileHigh) }
            guard r.width > 0, r.height > 0 else { continue }
            backMap.drawTiled(pattern, in: r)
        }
    }

    /// Air is part of the rebuilt room background. In Glider 4 it is not
    /// visible until a dark room has been lit.
    func drawAirflowIfVisible() {
        let hideAir = isGlider4Era && numLights == 0
        if showAirflow && !hideAir {
            drawAirColumns()
        }
    }

    func restoreWorkMap() {
        workMap.copyBits(from: backMap, srcRect: workRect, destRect: workRect)
    }

    /// Visual options must not restart enemy timers, refill dynamic maps,
    /// or remove an airborne rubber band.
    func redrawRoomAppearance() {
        drawRoomBackground(localNumbers[GC.centralRoom])
        mirrorRects.removeAll()
        drawARoomsObjects(redraw: true)
        drawAirflowIfVisible()
        redrawAllGrease()
        restoreWorkMap()
    }

    func backgroundImage(_ pictID: Int) -> CGImage? {
        if let img = sprites.image(pictID) {
            return img
        }
        return sprites.image(GC.simpleRoom)
    }

    func drawRoomBackground(_ who: Int) {
        guard who != GC.roomIsEmpty else {
            backMap.paintRect(workRect)
            return
        }
        if numLights == 0 {
            backMap.paintRect(workRect)
            return
        }
        let room = rt.house.rooms[who]
        guard let bg = backgroundImage(Int(room.background)) else {
            backMap.paintRect(workRect)
            return
        }
        for i in 0..<GC.numTiles {
            let rawTile: Int
            if i < room.tiles.count {
                rawTile = Int(room.tiles[i])
            } else {
                rawTile = i
            }
            let tile = max(0, min(GC.numTiles - 1, rawTile))
            let src = QDRect(x: tile * GC.tileWide, y: 0, width: GC.tileWide, height: GC.tileHigh)
            let dest = QDRect(x: i * GC.tileWide, y: 0, width: GC.tileWide, height: GC.tileHigh)
            backMap.copyBits(from: bg, srcRect: src, destRect: dest)
        }
    }

    /// RedrawRoomLighting - lights were switched on or off.
    func redrawRoomLighting() {
        let wasLit = numLights > 0
        numLights = rt.numberOfLights(localNumbers[GC.centralRoom])
        let isLit = numLights > 0
        if wasLit != isLit {
            redrawRoomAppearance()
            // Trip.c UpdateOutletsLighting: at the end of each zap the
            // outlet restores either its lit face or the dark wall.
            for i in dinahs.indices where dinahs[i].type == ObjectWhat.outlet && dinahs[i].room == thisRoomNumber {
                dinahs[i].hVel = numLights
            }
            shadowVisible = rt.shadowVisible(thisRoom)
        }
    }

    // MARK: - DrawARoomsObjects (central room)

    func drawARoomsObjects(redraw: Bool) {
        let roomNum = localNumbers[GC.centralRoom]
        guard roomNum != GC.roomIsEmpty else { return }
        let isLit = numLights > 0
        // Glider 4 dark rooms show only the light switches; clocks, prizes
        // and other switches stay pitch black (though still interactive).
        let g4Dark = isGlider4Era && !isLit

        for i in 0..<GC.maxRoomObs {
            var dynamicNum = -1
            let masterIndex = i  // central room objects fill the head of the list

            if rt.isValid(room: roomNum, index: i), let obj = rt.house.rooms[roomNum].objects[i] {
                let itsRect = rt.objectRect(obj, customPictSize: customPictRect)
                let what = obj.what

                switch what {
                case ObjectWhat.floorVent, ObjectWhat.ceilingVent, ObjectWhat.floorBlower,
                     ObjectWhat.ceilingBlower, ObjectWhat.sewerGrate, ObjectWhat.leftFan,
                     ObjectWhat.rightFan, ObjectWhat.grecoVent, ObjectWhat.sewerBlower:
                    if isLit {
                        drawSimpleBlowers(what, itsRect)
                    }
                case ObjectWhat.taper:
                    if isLit {
                        drawSimpleBlowers(what, itsRect)
                    }
                    if redraw {
                        reBackUpFlames(where_: roomNum, who: i)
                    } else {
                        addCandleFlame(where_: roomNum, who: i, h: Int(itsRect.left) + 10, v: Int(itsRect.top) + 7)
                    }
                case ObjectWhat.candle:
                    if isLit {
                        drawSimpleBlowers(what, itsRect)
                    }
                    // Glider 4's FrameCandle places the 16x12 flame at (left + 5, top - 12).
                    let flameH: Int
                    let flameV: Int
                    if isGlider4Era {
                        flameH = Int(itsRect.left) + 13
                        flameV = Int(itsRect.top)
                    } else {
                        flameH = Int(itsRect.left) + 14
                        flameV = Int(itsRect.top) + 7
                    }
                    if redraw {
                        reBackUpFlames(where_: roomNum, who: i)
                    } else {
                        addCandleFlame(where_: roomNum, who: i, h: flameH, v: flameV)
                    }
                case ObjectWhat.stubby:
                    if isLit {
                        drawSimpleBlowers(what, itsRect)
                    }
                    if redraw {
                        reBackUpFlames(where_: roomNum, who: i)
                    } else {
                        addCandleFlame(where_: roomNum, who: i, h: Int(itsRect.left) + 9, v: Int(itsRect.top) + 7)
                    }
                case ObjectWhat.tiki:
                    if isLit {
                        drawTiki(itsRect, down: 0)
                    }
                    if redraw {
                        reBackUpTikiFlames(where_: roomNum, who: i)
                    } else {
                        addTikiFlame(where_: roomNum, who: i, h: Int(itsRect.left) + 10, v: Int(itsRect.top) - 9)
                    }
                case ObjectWhat.bbq:
                    if isLit {
                        drawPictSansWhiteObject(what, itsRect)
                    }
                    if redraw {
                        reBackUpBBQCoals(where_: roomNum, who: i)
                    } else {
                        addBBQCoals(where_: roomNum, who: i, h: Int(itsRect.left) + 16, v: Int(itsRect.top) + 9)
                    }
                case ObjectWhat.invisBlower, ObjectWhat.liftArea:
                    break
                case ObjectWhat.table:
                    if isLit {
                        drawTable(itsRect, down: 0)
                    }
                case ObjectWhat.shelf:
                    if isLit {
                        drawShelf(itsRect)
                    }
                case ObjectWhat.cabinet:
                    if isLit {
                        drawCabinet(itsRect)
                    }
                case ObjectWhat.filingCabinet, ObjectWhat.ozma:
                    if isLit {
                        drawPictObject(what, itsRect)
                    }
                case ObjectWhat.wasteBasket, ObjectWhat.milkCrate:
                    if isLit {
                        drawSimpleFurniture(what, itsRect)
                    }
                case ObjectWhat.counter:
                    if isLit {
                        drawCounter(itsRect)
                    }
                case ObjectWhat.dresser:
                    if isLit {
                        drawDresser(itsRect)
                    }
                case ObjectWhat.deckTable:
                    if isLit {
                        drawDeckTable(itsRect, down: 0)
                    }
                case ObjectWhat.stool:
                    if isLit {
                        drawStool(itsRect, down: 0)
                    }
                case ObjectWhat.invisObstacle, ObjectWhat.invisBounce:
                    break
                case ObjectWhat.manhole:
                    if isLit {
                        drawPictSansWhiteObject(what, itsRect)
                    }
                case ObjectWhat.redClock:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1, !g4Dark {
                        drawRedClock(itsRect)
                    }
                case ObjectWhat.blueClock:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1, !g4Dark {
                        drawBlueClock(itsRect)
                    }
                case ObjectWhat.yellowClock:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1, !g4Dark {
                        drawYellowClock(itsRect)
                    }
                case ObjectWhat.cuckoo:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1 {
                        if !g4Dark {
                            drawCuckoo(itsRect)
                        }
                        if redraw {
                            reBackUpPendulum(where_: roomNum, who: i)
                        } else {
                            addPendulum(where_: roomNum, who: i, h: Int(itsRect.left) + 4, v: Int(itsRect.top) + 46)
                        }
                    }
                case ObjectWhat.paper, ObjectWhat.battery, ObjectWhat.bands, ObjectWhat.helium:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1, !g4Dark {
                        drawSimplePrizes(what, itsRect)
                    }
                case ObjectWhat.greaseRt:
                    if case let .bonus(_, length, _, state, _) = obj.data {
                        if isGlider4Era, redraw, let current = grease.first(where: {
                            $0.where_ == roomNum && $0.who == i
                        }) {
                            // Rebuild the animation against the new background. The
                            // current spill is painted from its live collision bounds.
                            redrawGlider4GreaseCan(current, visible: !g4Dark)
                        } else if state != 0 {
                            if redraw {
                                dynamicNum = reBackUpGrease(where_: roomNum, who: i)
                            } else {
                                dynamicNum = addGrease(where_: roomNum, who: i, h: Int(itsRect.left), v: Int(itsRect.top), distance: Int(length), isRight: true)
                            }
                            if dynamicNum != -1, !g4Dark {
                                drawGreaseRt(itsRect, distance: Int(length), state: true)
                            }
                        } else if !g4Dark {
                            drawGreaseRt(itsRect, distance: Int(length), state: false)
                        }
                    }
                case ObjectWhat.greaseLf:
                    if case let .bonus(_, length, _, state, _) = obj.data {
                        if state != 0 {
                            if redraw {
                                dynamicNum = reBackUpGrease(where_: roomNum, who: i)
                            } else {
                                dynamicNum = addGrease(where_: roomNum, who: i, h: Int(itsRect.left), v: Int(itsRect.top), distance: Int(length), isRight: false)
                            }
                            if dynamicNum != -1 {
                                drawGreaseLf(itsRect, distance: Int(length), state: true)
                            }
                        } else {
                            drawGreaseLf(itsRect, distance: Int(length), state: false)
                        }
                    }
                case ObjectWhat.foil:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1 {
                        drawFoil(itsRect)
                    }
                case ObjectWhat.invisBonus, ObjectWhat.slider:
                    break
                case ObjectWhat.star:
                    if backUpOrRestore(itsRect, roomNum, i, redraw) != -1 {
                        if redraw {
                            reBackUpStar(where_: roomNum, who: i)
                        } else {
                            addStar(where_: roomNum, who: i, h: Int(itsRect.left), v: Int(itsRect.top))
                        }
                        drawSimplePrizes(what, itsRect)
                    }
                case ObjectWhat.sparkle:
                    if !redraw {
                        var state = false
                        if case let .bonus(_, _, _, s, _) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: ObjectWhat.sparkle, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.upStairs, ObjectWhat.doorInLf, ObjectWhat.doorInRt,
                     ObjectWhat.windowInLf, ObjectWhat.windowInRt:
                    drawPictSansWhiteObject(what, itsRect)
                case ObjectWhat.downStairs, ObjectWhat.doorExRt, ObjectWhat.doorExLf,
                     ObjectWhat.windowExRt, ObjectWhat.windowExLf:
                    drawPictObject(what, itsRect)
                case ObjectWhat.mailboxLf:
                    drawMailboxLeft(itsRect, down: 0)
                case ObjectWhat.mailboxRt:
                    drawMailboxRight(itsRect, down: 0)
                case ObjectWhat.floorTrans, ObjectWhat.ceilingTrans:
                    if !g4Dark {
                        drawSimpleTransport(what, itsRect)
                    }
                case ObjectWhat.invisTrans, ObjectWhat.deluxeTrans:
                    break
                case ObjectWhat.lightSwitch, ObjectWhat.machineSwitch, ObjectWhat.thermostat,
                     ObjectWhat.powerSwitch, ObjectWhat.knifeSwitch:
                    if masterIndex < masterObjects.count {
                        dynamicNum = masterObjects[masterIndex].hotNum
                    }
                    var linkedState = true
                    if case let .switchObj(_, _, where_, whoByte, _) = obj.data, where_ != -1 {
                        let (floor, suite) = rt.extractFloorSuite(Int(where_))
                        let room = rt.roomNumber(floor: floor, suite: suite)
                        if room != GC.roomIsEmpty {
                            linkedState = getObjectState(room: room, object: Int(whoByte))
                        }
                    }
                    switch what {
                    case ObjectWhat.lightSwitch: drawLightSwitch(itsRect, state: linkedState)
                    case ObjectWhat.machineSwitch where !g4Dark: drawMachineSwitch(itsRect, state: linkedState)
                    case ObjectWhat.thermostat where !g4Dark: drawThermostat(itsRect, state: linkedState)
                    case ObjectWhat.powerSwitch where !g4Dark: drawPowerSwitch(itsRect, state: linkedState)
                    case ObjectWhat.knifeSwitch where !g4Dark: drawKnifeSwitch(itsRect, state: linkedState)
                    default: break
                    }
                case ObjectWhat.invisSwitch:
                    if masterIndex < masterObjects.count {
                        dynamicNum = masterObjects[masterIndex].hotNum
                    }
                case ObjectWhat.trigger, ObjectWhat.lgTrigger, ObjectWhat.soundTrigger:
                    break
                case ObjectWhat.ceilingLight, ObjectWhat.lightBulb, ObjectWhat.tableLamp:
                    if isLit {
                        drawSimpleLight(what, itsRect)
                    }
                case ObjectWhat.trunk, ObjectWhat.books, ObjectWhat.hipLamp, ObjectWhat.decoLamp,
                     ObjectWhat.guitar, ObjectWhat.cinderBlock, ObjectWhat.flowerBox,
                     ObjectWhat.fireplace, ObjectWhat.bear, ObjectWhat.vase1, ObjectWhat.vase2,
                     ObjectWhat.rug, ObjectWhat.chimes:
                    if isLit {
                        drawPictSansWhiteObject(what, itsRect)
                    }
                case ObjectWhat.customPict:
                    if isLit, case let .appliance(_, height, _, _, _, _) = obj.data {
                        drawCustPictSansWhite(Int(height), itsRect)
                    }
                case ObjectWhat.flourescent:
                    if isLit {
                        drawFlourescent(itsRect)
                    }
                case ObjectWhat.trackLight:
                    if isLit {
                        drawTrackLight(itsRect)
                    }
                case ObjectWhat.invisLight:
                    break
                case ObjectWhat.shredder, ObjectWhat.cds:
                    if isLit {
                        drawSimpleAppliance(what, itsRect)
                    }
                case ObjectWhat.toaster:
                    // PRO intentionally draws toasters in dark rooms; Glider 4 hides them.
                    if !g4Dark {
                        drawSimpleAppliance(what, itsRect)
                    }
                    if !redraw {
                        var state = false
                        if case let .appliance(_, _, _, _, _, s) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: ObjectWhat.toaster, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.macPlus:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawMacPlus(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.macPlus, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.tv:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawTV(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.tv, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.coffee:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawCoffee(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.coffee, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.outlet:
                    if isLit {
                        drawOutlet(itsRect)
                    }
                    if !redraw {
                        var state = false
                        if case let .appliance(_, _, _, _, _, s) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: ObjectWhat.outlet, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.vcr:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawVCR(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.vcr, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.stereo:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawStereo(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.stereo, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.microwave:
                    var state = false
                    if case let .appliance(_, _, _, _, _, s) = obj.data {
                        state = s != 0
                    }
                    drawMicrowave(itsRect, isOn: state, isLit: isLit)
                    if !redraw {
                        dynamicNum = addDynamicObject(what: ObjectWhat.microwave, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.balloon, ObjectWhat.copterLf, ObjectWhat.copterRt,
                     ObjectWhat.dartLf, ObjectWhat.dartRt, ObjectWhat.ball:
                    if !redraw {
                        var state = false
                        if case let .enemy(_, _, _, _, _, s) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: what, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.drip:
                    // PRO intentionally draws drips in dark rooms; Glider 4 hides them.
                    if !g4Dark {
                        drawDrip(itsRect)
                    }
                    if !redraw {
                        var state = false
                        if case let .enemy(_, _, _, _, _, s) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: ObjectWhat.drip, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.fish:
                    // PRO intentionally draws fish bowls in dark rooms; Glider 4 hides them.
                    if !g4Dark {
                        drawFish(what, itsRect)
                    }
                    if !redraw {
                        var state = false
                        if case let .enemy(_, _, _, _, _, s) = obj.data {
                            state = s != 0
                        }
                        dynamicNum = addDynamicObject(what: ObjectWhat.fish, where: itsRect, who: obj, room: roomNum, index: i, isOn: state)
                    }
                case ObjectWhat.cobweb, ObjectWhat.cloud:
                    if isLit {
                        drawPictWithMaskObject(what, itsRect)
                    }
                case ObjectWhat.mirror:
                    if isLit {
                        drawMirror(itsRect)
                    }
                    let mirrorInset: Int
                    if isGlider4Era {
                        mirrorInset = 5
                    } else {
                        mirrorInset = 4
                    }
                    mirrorRects.append(itsRect.insetBy(dh: mirrorInset, dv: mirrorInset))
                case ObjectWhat.mousehole, ObjectWhat.faucet:
                    if isLit {
                        drawSimpleClutter(what, itsRect)
                    }
                case ObjectWhat.flower:
                    if isLit, case let .clutter(_, pict) = obj.data {
                        drawFlower(itsRect, which: Int(pict))
                    }
                case ObjectWhat.wallWindow:
                    if isGlider4Era {
                        var open = false
                        if case let .clutter(_, pict) = obj.data, pict != 0 {
                            open = true
                        }
                        if open {
                            g4WindowOpen = true
                        }
                        if isLit {
                            drawGlider4Window(itsRect, open: open)
                        }
                        if !redraw {
                            addGlider4Storm(itsRect, open: open)
                        }
                    } else {
                        drawWallWindow(itsRect)
                    }
                case ObjectWhat.calendar:
                    if isLit {
                        drawCalendar(itsRect)
                    }
                case ObjectWhat.bulletin:
                    if isLit {
                        drawBulletin(itsRect)
                    }
                default:
                    break
                }
                _ = itsRect
            }

            if !redraw, masterIndex < masterObjects.count {
                masterObjects[masterIndex].dynaNum = dynamicNum
                // Also correlate for links from other master objects.
                for n in masterObjects.indices {
                    if masterObjects[n].objectNum == i && masterObjects[n].roomNum == roomNum {
                        masterObjects[n].dynaNum = dynamicNum
                    }
                }
            }
        }
    }

    private func backUpOrRestore(_ rect: QDRect, _ roomNum: Int, _ i: Int, _ redraw: Bool) -> Int {
        if redraw {
            return reBackUpSavedMap(rect, where_: roomNum, who: i)
        }
        return backUpToSavedMap(rect, where_: roomNum, who: i)
    }

    func reBackUpSavedMap(_ rect: QDRect, where_: Int, who: Int) -> Int {
        for (i, saved) in savedMaps.enumerated() {
            if saved.where_ == where_, saved.who == who, let map = saved.map {
                let mapRect = zeroCorner(rect)
                map.copyBits(from: backMap, srcRect: rect, destRect: mapRect)
                return i
            }
        }
        return -1
    }

    func reBackUpFlames(where_: Int, who: Int) {
        for (i, saved) in savedMaps.enumerated() where saved.where_ == where_ && saved.who == who {
            for flame in flames where flame.who == i {
                var src = flame.dest
                let frames: [QDRect]
                if flame.frameHeight == 12 {
                    frames = SrcRects.g4Flame
                } else {
                    frames = SrcRects.flame
                }
                bakeFlameFrames(savedIndex: i, sheetID: GC.blowerPictID, frames: frames, frameSize: (16, flame.frameHeight), src: &src)
                return
            }
        }
    }

    func reBackUpTikiFlames(where_: Int, who: Int) {
        for (i, saved) in savedMaps.enumerated() where saved.where_ == where_ && saved.who == who {
            for flame in tikiFlames where flame.who == i {
                var src = flame.dest
                bakeFlameFrames(savedIndex: i, sheetID: GC.blowerPictID, frames: SrcRects.tikiFlame, frameSize: (8, 10), src: &src)
                return
            }
        }
    }

    func reBackUpBBQCoals(where_: Int, who: Int) {
        for (i, saved) in savedMaps.enumerated() where saved.where_ == where_ && saved.who == who {
            for coal in bbqCoals where coal.who == i {
                var src = coal.dest
                bakeFlameFrames(savedIndex: i, sheetID: GC.blowerPictID, frames: SrcRects.coals, frameSize: (32, 9), src: &src)
                return
            }
        }
    }

    func reBackUpPendulum(where_: Int, who: Int) {
        for (i, saved) in savedMaps.enumerated() where saved.where_ == where_ && saved.who == who {
            for p in pendulums where p.who == i {
                var src = p.dest
                bakeFlameFrames(savedIndex: i, sheetID: GC.bonusPictID, frames: SrcRects.pendulumSrc, frameSize: (32, 28), src: &src)
                return
            }
        }
    }

    func reBackUpStar(where_: Int, who: Int) {
        for (i, saved) in savedMaps.enumerated() where saved.where_ == where_ && saved.who == who {
            for star in theStars where star.who == i {
                var src = star.dest
                bakeFlameFrames(savedIndex: i, sheetID: GC.bonusPictID, frames: SrcRects.starSrc, frameSize: (32, 31), src: &src)
                return
            }
        }
    }

    func reBackUpGrease(where_: Int, who: Int) -> Int {
        for (i, g) in grease.enumerated() where g.where_ == where_ && g.who == who {
            if g.mode == 0 || g.mode == 1 {
                var src = g.dest
                backupGrease(&src, index: g.mapNum, isRight: g.isRight, frameHeight: 27)
            }
            return i
        }
        return -1
    }

    private func bakeFlameFrames(savedIndex: Int, sheetID: Int, frames: [QDRect], frameSize: (w: Int, h: Int), src: inout QDRect) {
        guard let map = savedMaps[safe: savedIndex]?.map,
              let sheet = sprites.maskedSheet(sheetID) else { return }
        var dest = QDRect(x: 0, y: 0, width: frameSize.w, height: frameSize.h)
        for frame in frames {
            map.copyBits(from: backMap, srcRect: src, destRect: dest)
            map.copyBits(from: sheet, srcRect: frame, destRect: dest)
            dest.offset(dh: 0, dv: frameSize.h)
        }
    }

    // MARK: - Static object drawing (ObjectDraw.c)

    private func drawMasked(_ sheetID: Int, _ src: QDRect, _ dest: QDRect) {
        guard let sheet = sprites.maskedSheet(sheetID) else { return }
        backMap.copyBits(from: sheet, srcRect: src, destRect: dest)
    }

    private func drawOpaque(_ sheetID: Int, _ src: QDRect, _ dest: QDRect, to map: PixelMap? = nil) {
        guard let sheet = sprites.image(sheetID) else { return }
        (map ?? backMap).copyBits(from: sheet, srcRect: src, destRect: dest)
    }

    func drawSimpleBlowers(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.blowerPictID, srcRect(what), rect)
    }

    func drawTiki(_ rect: QDRect, down: Int) {
        let kTikiPoleBase = 300
        let darkGray = 254
        let lightWood = 53
        let darkWood = 95
        if Int(rect.bottom) < kTikiPoleBase + down {
            let l = Int(rect.left)
            let b = Int(rect.bottom)
            backMap.colorLine(l + 11, b - 1, l + 11, kTikiPoleBase + down - 1, darkGray)
            backMap.colorLine(l + 12, b - 1, l + 12, kTikiPoleBase + down, lightWood)
            backMap.colorLine(l + 13, b - 1, l + 13, kTikiPoleBase + down, darkWood)
            backMap.colorLine(l + 14, b - 1, l + 14, kTikiPoleBase + down, darkWood)
            backMap.colorLine(l + 15, b - 1, l + 15, kTikiPoleBase + down - 1, darkGray)
        }
        drawMasked(GC.blowerPictID, srcRect(ObjectWhat.tiki), rect)
    }

    func drawTable(_ tableTop: QDRect, down: Int) {
        let kTableBaseTop = 296
        let kTableShadowTop = 312
        let kTableShadowOffset = 12
        let brownC = 137
        let tanC = 94
        let dkRedC = 223
        let blackC = 255

        var shadow = QDRect(
            top: 0, left: tableTop.left, bottom: Int16(tableTop.width / 10), right: tableTop.right)
        shadow.offset(dh: 0, dv: -(shadow.height / 2) + kTableShadowTop + down)
        shadow.offset(dh: kTableShadowOffset, dv: -kTableShadowOffset)
        backMap.ditherOval(shadow)

        var top = tableTop
        top.top += 1
        top.bottom -= 1
        backMap.colorRect(top, brownC)

        let l = Int(tableTop.left)
        let t = Int(tableTop.top)
        let r = Int(tableTop.right)
        let b = Int(tableTop.bottom)
        backMap.colorLine(l, t + 1, l, t + 1, 0)
        backMap.colorLine(l + 1, t, r - 2, t, 0)
        backMap.colorLine(r - 1, t + 1, r - 1, t + 1, 0)
        backMap.colorLine(l + 1, t + 1, r - 2, t + 1, tanC)
        backMap.colorLine(l, t + 2, l, b - 2, tanC)
        backMap.colorLine(l + 1, b - 1, r - 2, b - 1, blackC)
        backMap.colorLine(r - 1, t + 2, r - 1, b - 2, blackC)
        backMap.colorLine(l + 1, b - 2, r - 2, b - 2, dkRedC)

        if b < kTableBaseTop + down {
            let hCenter = (l + r) / 2
            backMap.colorLine(hCenter - 3, b, hCenter - 3, kTableBaseTop + down, blackC)
            backMap.colorLine(hCenter - 2, b, hCenter - 2, kTableBaseTop + down, 249)
            backMap.colorLine(hCenter - 1, b, hCenter - 1, kTableBaseTop + down, 250)
            backMap.colorLine(hCenter, b, hCenter, kTableBaseTop + down, 252)
            backMap.colorLine(hCenter + 1, b, hCenter + 1, kTableBaseTop + down, blackC)
            let vShadow = b + tableTop.width / 4 - 2
            if vShadow > kTableBaseTop + down {
                backMap.colorLine(hCenter - 2, b, hCenter - 2, kTableBaseTop + down, 252)
                backMap.colorLine(hCenter - 1, b, hCenter - 1, kTableBaseTop + down, 252)
                backMap.colorLine(hCenter, b, hCenter, kTableBaseTop + down, blackC)
            } else {
                backMap.colorLine(hCenter - 2, b, hCenter - 2, vShadow, 252)
                backMap.colorLine(hCenter - 1, b, hCenter - 1, vShadow + 1, 252)
                backMap.colorLine(hCenter, b, hCenter, vShadow + 2, blackC)
            }
        }

        var base = zeroCorner(SrcRects.tableSrc)
        base.offset(
            dh: -SrcRects.tableSrc.width / 2 + l + tableTop.width / 2,
            dv: kTableBaseTop + down)
        drawMasked(GC.furniturePictID, SrcRects.tableSrc, base)
    }

    func drawShelf(_ shelfTop: QDRect) {
        let kBracketInset = 18
        let kShelfDeep = 4
        let kBracketThick = 5
        let kShelfShadowOff = 12
        let brownC = 137
        let ltTanC = 52
        let tanC = 94
        let dkRedC = 223
        let blackC = 255

        let l = Int(shelfTop.left)
        let t = Int(shelfTop.top)
        let r = Int(shelfTop.right)
        let b = Int(shelfTop.bottom)

        backMap.ditherPoly([
            (l, b),
            (l + kShelfShadowOff, b + kShelfShadowOff),
            (l + kShelfShadowOff + shelfTop.width - kShelfDeep, b + kShelfShadowOff),
            (l + kShelfShadowOff + shelfTop.width - kShelfDeep, b + kShelfShadowOff - GC.shelfThick + 1),
            (l + shelfTop.width - kShelfDeep, b - GC.shelfThick + 1),
        ])

        var body = shelfTop
        body.top += 1
        body.bottom -= 1
        backMap.colorRect(body, brownC)

        backMap.colorLine(l + 1, t, l + 1 + kShelfDeep, t, ltTanC)
        backMap.colorLine(l, t + 1, l + kShelfDeep, t + 1, tanC)
        backMap.colorLine(l, t + 2, l + kShelfDeep, t + 2, tanC)
        backMap.colorLine(l, t + 3, l + kShelfDeep, t + 3, tanC)
        backMap.colorLine(l + 1, b - 1, l + 1 + kShelfDeep, b - 1, dkRedC)
        backMap.colorLine(l + 2 + kShelfDeep, b - 1, r - 2, b - 1, blackC)
        backMap.colorLine(l + 2 + kShelfDeep, t, r - 2, t, tanC)
        backMap.colorLine(r - 1, t + 1, r - 1, b - 2, blackC)

        var bracket = zeroCorner(SrcRects.shelfSrc)
        bracket.offset(dh: l + kBracketInset, dv: b)
        drawMasked(GC.furniturePictID, SrcRects.shelfSrc, bracket)

        bracket = zeroCorner(SrcRects.shelfSrc)
        bracket.offset(dh: r - kBracketInset - kShelfDeep - kBracketThick, dv: b)
        drawMasked(GC.furniturePictID, SrcRects.shelfSrc, bracket)
    }

    private func hiliteRect(_ map: PixelMap, _ rect: QDRect, _ color1: Int, _ color2: Int) {
        let l = Int(rect.left)
        let t = Int(rect.top)
        let r = Int(rect.right)
        let b = Int(rect.bottom)
        map.colorLine(l, t, r - 2, t, color1)
        map.colorLine(l, t, l, b - 2, color1)
        map.colorLine(r - 1, t, r - 1, b - 1, color2)
        map.colorLine(l, b - 1, r - 1, b - 1, color2)
    }

    func drawCabinet(_ cabinet: QDRect) {
        let kCabinetDeep = 4
        let kCabinetShadowOff = 6
        let brownC = 137
        let dkGrayC = 254
        let ltTanC = 52
        let tanC = 94
        let dkRedC = 223

        let l = Int(cabinet.left)
        let t = Int(cabinet.top)
        let r = Int(cabinet.right)
        let b = Int(cabinet.bottom)

        backMap.ditherPoly([
            (l, b),
            (l + kCabinetShadowOff, b + kCabinetShadowOff),
            (l + kCabinetShadowOff + cabinet.width, b + kCabinetShadowOff),
            (l + kCabinetShadowOff + cabinet.width, b + kCabinetShadowOff - cabinet.height + kCabinetDeep),
            (l + cabinet.width, b - cabinet.height + kCabinetDeep),
        ])

        var body = cabinet
        body.left += 1
        body.top += 1
        body.right -= 1
        body.bottom -= 1
        backMap.colorRect(body, brownC)

        var side = cabinet
        side.right = Int16(Int(side.left) + kCabinetDeep)
        backMap.colorRect(side, tanC)

        backMap.colorLine(l + 1, t + 1, l + kCabinetDeep, t + 1, ltTanC)
        backMap.colorLine(l + kCabinetDeep, t + 1, r - 3, t + 1, tanC)
        backMap.colorLine(l + kCabinetDeep + 3, t + 5, l + kCabinetDeep + 3, b - 6, tanC)
        backMap.colorLine(l + kCabinetDeep + 4, t + 5, l + kCabinetDeep + 4, b - 6, tanC)
        backMap.colorLine(l + kCabinetDeep + 9, t + 10, l + kCabinetDeep + 9, b - 11, dkGrayC)
        backMap.colorLine(r - 4, t + 6, r - 4, b - 5, dkRedC)
        backMap.colorLine(r - 5, t + 5, r - 5, b - 6, dkGrayC)
        backMap.colorLine(r - 10, t + 10, r - 10, b - 11, tanC)
        backMap.colorLine(l + kCabinetDeep + 4, t + 4, l + kCabinetDeep + 4, t + 4, ltTanC)
        backMap.colorLine(l + kCabinetDeep + 5, t + 4, r - 6, t + 4, tanC)
        backMap.colorLine(l + kCabinetDeep + 10, t + 9, r - 11, t + 9, dkGrayC)
        backMap.colorLine(r - 5, b - 5, r - 5, b - 5, dkRedC)
        backMap.colorLine(l + kCabinetDeep + 6, b - 4, r - 5, b - 4, dkRedC)
        backMap.colorLine(l + kCabinetDeep + 5, b - 5, r - 6, b - 5, dkGrayC)
        backMap.colorLine(l + kCabinetDeep + 10, b - 10, r - 11, b - 10, tanC)

        var hinge = zeroCorner(SrcRects.hingeSrc)
        hinge.offset(dh: l + kCabinetDeep + 2, dv: t + 10)
        drawMasked(GC.furniturePictID, SrcRects.hingeSrc, hinge)
        hinge = zeroCorner(SrcRects.hingeSrc)
        hinge.offset(dh: l + kCabinetDeep + 2, dv: b - 26)
        drawMasked(GC.furniturePictID, SrcRects.hingeSrc, hinge)

        var handle = zeroCorner(SrcRects.handleSrc)
        handle.offset(dh: r - 8, dv: t + cabinet.height / 2 - SrcRects.handleSrc.height / 2)
        drawMasked(GC.furniturePictID, SrcRects.handleSrc, handle)

        backMap.frameRect(cabinet)
    }

    func drawSimpleFurniture(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.furniturePictID, srcRect(what), rect)
    }

    func drawCounter(_ counter: QDRect) {
        let kCounterFooterHigh = 12
        let kCounterStripWide = 6
        let kCounterStripTall = 29
        let kCounterPanelDrop = 12
        let brownC = 137
        let dkGrayC = 254
        let tanC = 94
        let blackC = 255
        let dkstRedC = 223

        let l = Int(counter.left)
        let t = Int(counter.top)
        let r = Int(counter.right)
        let b = Int(counter.bottom)

        backMap.ditherPoly([
            (r - 2, b),
            (r + 8, b - 10),
            (r + 8, b - 10 - counter.height + 29),
            (r + 10, b - 10 - counter.height + 29),
            (r + 10, b - 17 - counter.height + 29),
            (r - 2, b - 29 - counter.height + 29),
        ])

        var body = counter
        body.left += 2
        body.top += 2
        body.right -= 2
        body.bottom -= 2
        backMap.colorRect(body, brownC)

        var footer = counter
        footer.top = Int16(b - kCounterFooterHigh)
        footer.left += 2
        footer.right -= 2
        backMap.colorRect(footer, dkGrayC)
        backMap.colorLine(l + 2, b - kCounterFooterHigh, r - 3, b - kCounterFooterHigh, blackC)
        backMap.colorLine(l + 2, b - kCounterFooterHigh + 1, r - 3, b - kCounterFooterHigh + 1, blackC)
        backMap.colorLine(r - 3, b - kCounterFooterHigh, r - 3, b - 1, blackC)
        backMap.colorLine(l + 2, b - kCounterFooterHigh, l + 2, b - 1, 252)
        backMap.colorLine(r - 2, t, r - 2, b - kCounterFooterHigh - 1, dkstRedC)
        backMap.colorLine(l + 1, t + 8, l + 1, b - kCounterFooterHigh - 1, tanC)

        backMap.colorLine(l - 1, t, r, t, 245)
        backMap.colorLine(l - 1, t + 1, r, t + 1, 246)
        backMap.colorLine(l - 1, t + 2, r, t + 2, 43)
        backMap.colorLine(l - 1, t + 3, r, t + 3, 247)
        backMap.colorLine(l - 1, t + 4, r, t + 4, 248)
        backMap.colorLine(l - 1, t + 5, r, t + 5, 248)
        backMap.colorLine(l - 1, t + 6, r, t + 6, 248)
        backMap.colorLine(l - 1, t, l - 1, t + 6, 245)
        backMap.colorLine(r, t, r, t + 6, 249)
        backMap.colorLine(l + 1, t + 7, r - 2, t + 7, dkstRedC)
        backMap.colorLine(l + 1, t + 8, r - 2, t + 8, dkstRedC)

        var nRects = counter.width / 40
        if nRects == 0 {
            nRects = 1
        }
        let width = ((counter.width - kCounterStripWide) / nRects) - kCounterStripWide
        var panel = QDRect(x: l + kCounterStripWide, y: t + kCounterPanelDrop, width: width, height: counter.height - kCounterStripTall)
        for _ in 0..<nRects {
            hiliteRect(backMap, panel, tanC, dkstRedC)
            var inner = panel
            inner.left += 4
            inner.top += 4
            inner.right -= 4
            inner.bottom -= 4
            hiliteRect(backMap, inner, dkstRedC, tanC)
            panel.offset(dh: kCounterStripWide + width, dv: 0)
        }
    }

    func drawDresser(_ dresser: QDRect) {
        let kDresserTopThick = 4
        let kDresserCrease = 9
        let kDresserSideSpare = 14
        let yellowC = 95
        let brownC = 137
        let ltTanC = 52
        let dkstRedC = 223

        let l = Int(dresser.left)
        let t = Int(dresser.top)
        let r = Int(dresser.right)
        let b = Int(dresser.bottom)

        backMap.ditherPoly([
            (l + 10, b + 9),
            (l + 10 + dresser.width - 11, b + 9),
            (l + 19 + dresser.width - 11, b),
            (l + 19 + dresser.width - 11, b - dresser.height + 12),
            (l + 10 + dresser.width - 11, b - 9 - dresser.height + 12),
            (l + 10, b - 9 - dresser.height + 12),
        ])

        var body = dresser
        body.left += 2
        body.top += 2
        body.right -= 2
        body.bottom -= 2
        backMap.colorRect(body, 101)
        hiliteRect(backMap, body, 59, dkstRedC)

        var top = dresser
        top.bottom = Int16(t + kDresserTopThick)
        backMap.colorRect(top, 95)
        hiliteRect(backMap, top, ltTanC, dkstRedC)
        backMap.colorLine(l + 2, t + kDresserTopThick, r - 3, t + kDresserTopThick, 143)
        backMap.colorLine(l + kDresserCrease, t + kDresserTopThick + 1, l + kDresserCrease, b - 4, 143)
        backMap.colorLine(r - kDresserCrease, t + kDresserTopThick + 1, r - kDresserCrease, b - 4, 59)

        var nRects = dresser.height / 30
        if nRects == 0 {
            nRects = 1
        }
        let height = (dresser.height - 14) / nRects - 4
        var drawer = QDRect(x: l + 7, y: t + 10, width: dresser.width - kDresserSideSpare, height: height)
        guard let furniture = sprites.image(GC.furniturePictID) else { return }
        for _ in 0..<nRects {
            backMap.colorLine(Int(drawer.left) + 1, Int(drawer.bottom), Int(drawer.right), Int(drawer.bottom), dkstRedC)
            backMap.colorLine(Int(drawer.right), Int(drawer.top) + 1, Int(drawer.right), Int(drawer.bottom), dkstRedC)
            backMap.colorRect(drawer, yellowC)
            hiliteRect(backMap, drawer, ltTanC, brownC)
            var inner = drawer
            inner.left += 1
            inner.top += 1
            inner.right -= 1
            inner.bottom -= 1
            hiliteRect(backMap, inner, ltTanC, brownC)

            var knob = QDRect(top: -4, left: -4, bottom: 4, right: 4)
            knob.offset(dh: drawer.height / 2, dv: drawer.height / 2)
            knob.offset(dh: Int(drawer.left), dv: Int(drawer.top))
            backMap.copyBits(from: furniture, srcRect: SrcRects.knobSrc, destRect: knob)

            knob = QDRect(top: -4, left: -4, bottom: 4, right: 4)
            knob.offset(dh: -(drawer.height / 2), dv: drawer.height / 2)
            knob.offset(dh: Int(drawer.right), dv: Int(drawer.top))
            backMap.copyBits(from: furniture, srcRect: SrcRects.knobSrc, destRect: knob)

            drawer.offset(dh: 0, dv: kDresserTopThick + height)
        }

        var foot = zeroCorner(SrcRects.leftFootSrc)
        foot.offset(dh: l + 6, dv: b - 2)
        drawMasked(GC.furniturePictID, SrcRects.leftFootSrc, foot)
        foot = zeroCorner(SrcRects.rightFootSrc)
        foot.offset(dh: r - 19, dv: b - 2)
        drawMasked(GC.furniturePictID, SrcRects.rightFootSrc, foot)
    }

    func drawDeckTable(_ tableTop: QDRect, down: Int) {
        let kTableBaseTop = 296
        let kTableShadowTop = 312
        let kTableShadowOffset = 12
        let bambooC = 53
        let brownC = 137
        let dkGrayC = 254

        var shadow = QDRect(top: 0, left: tableTop.left, bottom: Int16(tableTop.width / 10), right: tableTop.right)
        shadow.offset(dh: 0, dv: -(shadow.height / 2) + kTableShadowTop + down)
        shadow.offset(dh: kTableShadowOffset, dv: -kTableShadowOffset)
        backMap.ditherOval(shadow)

        var top = tableTop
        top.top += 1
        top.bottom -= 1
        backMap.colorRect(top, 11)

        let l = Int(tableTop.left)
        let t = Int(tableTop.top)
        let r = Int(tableTop.right)
        let b = Int(tableTop.bottom)
        backMap.colorLine(l, t + 1, l, t + 1, 0)
        backMap.colorLine(l + 1, t, r - 2, t, 0)
        backMap.colorLine(r - 1, t + 1, r - 1, t + 1, 0)
        backMap.colorLine(l + 1, t + 1, r - 2, t + 1, 5)
        backMap.colorLine(l, t + 2, l, b - 2, 5)
        backMap.colorLine(l + 1, b - 1, r - 2, b - 1, brownC)
        backMap.colorLine(r - 1, t + 2, r - 1, b - 2, brownC)
        backMap.colorLine(l + 1, b - 2, r - 2, b - 2, bambooC)

        if b < kTableBaseTop + down {
            let hCenter = (l + r) / 2
            backMap.colorLine(hCenter - 3, b, hCenter - 3, kTableBaseTop + down, dkGrayC)
            backMap.colorLine(hCenter - 2, b, hCenter - 2, kTableBaseTop + down, 0)
            backMap.colorLine(hCenter - 1, b, hCenter - 1, kTableBaseTop + down, 0)
            backMap.colorLine(hCenter, b, hCenter, kTableBaseTop + down, 249)
            backMap.colorLine(hCenter + 1, b, hCenter + 1, kTableBaseTop + down, dkGrayC)
            let vShadow = b + tableTop.width / 4 - 2
            if vShadow > kTableBaseTop + down {
                backMap.colorLine(hCenter - 2, b, hCenter - 2, kTableBaseTop + down, 249)
                backMap.colorLine(hCenter - 1, b, hCenter - 1, kTableBaseTop + down, 249)
                backMap.colorLine(hCenter, b, hCenter, kTableBaseTop + down, dkGrayC)
            } else {
                backMap.colorLine(hCenter - 2, b, hCenter - 2, vShadow, 249)
                backMap.colorLine(hCenter - 1, b, hCenter - 1, vShadow + 1, 249)
                backMap.colorLine(hCenter, b, hCenter, vShadow + 2, dkGrayC)
            }
        }

        var base = zeroCorner(SrcRects.deckSrc)
        base.offset(dh: -SrcRects.deckSrc.width / 2 + l + tableTop.width / 2, dv: kTableBaseTop + down)
        drawMasked(GC.furniturePictID, SrcRects.deckSrc, base)
    }

    func drawStool(_ rect: QDRect, down: Int) {
        let kStoolBase = 304
        if Int(rect.bottom) < kStoolBase + down {
            let l = Int(rect.left)
            let b = Int(rect.bottom)
            backMap.colorLine(l + 21, b - 1, l + 21, kStoolBase + down - 1, 252)
            backMap.colorLine(l + 22, b - 1, l + 22, kStoolBase + down, 251)
            backMap.colorLine(l + 23, b - 1, l + 23, kStoolBase + down, 252)
            backMap.colorLine(l + 24, b - 1, l + 24, kStoolBase + down, 172)
            backMap.colorLine(l + 25, b - 1, l + 25, kStoolBase + down, 253)
            backMap.colorLine(l + 26, b - 1, l + 26, kStoolBase + down - 1, 254)
        }
        drawMasked(GC.furniturePictID, srcRect(ObjectWhat.stool), rect)
    }

    // Clocks

    private func currentTime() -> (hour: Int, minute: Int) {
        #if os(WASI)
        return (brush(24), brush(25))
        #else
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (comps.hour ?? 10, comps.minute ?? 10)
        #endif
    }

    func drawClockDigit(_ number: Int, _ dest: QDRect) {
        drawOpaque(GC.bonusPictID, SrcRects.digits[max(0, min(10, number))], dest)
    }

    func drawRedClock(_ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(ObjectWhat.redClock), rect)
        guard !isGlider4Era else { return }
        let (hourRaw, minutes) = currentTime()
        var hour = hourRaw % 12
        if hour == 0 {
            hour = 12
        }
        var dest = QDRect(x: Int(rect.left) + 5, y: Int(rect.top) + 7, width: 4, height: 6)
        if hour > 9 {
            drawClockDigit(hour / 10, dest)
        }
        dest.offset(dh: 4, dv: 0)
        drawClockDigit(hour % 10, dest)
        dest.offset(dh: 6, dv: 0)
        drawClockDigit(minutes / 10, dest)
        dest.offset(dh: 4, dv: 0)
        drawClockDigit(minutes % 10, dest)
    }

    private static let handVectors: [(Int, Int)] = [
        (0, -6), (3, -5), (5, -3), (6, 0), (5, 3), (3, 5),
        (0, 6), (-3, 5), (-5, 3), (-6, 0), (-5, -3), (-3, -5),
    ]

    /// Exact large big-hand vectors from ObjectDraw.c DrawLargeClockHands.
    private static let largeHandVectors: [(Int, Int)] = [
        (0, -10), (5, -9), (9, -5), (10, 0), (9, 5), (5, 9),
        (0, 10), (-5, 9), (-9, 5), (-10, 0), (-9, -5), (-5, -9),
    ]

    private func drawClockHands(_ h: Int, _ v: Int, big: Int, little: Int, scaleBig: Double, scaleLittle: Double, colorIndex: Int) {
        let bigVec = Self.handVectors[big % 12]
        let littleVec = Self.handVectors[little % 12]
        backMap.colorLine(h, v, h + Int(Double(bigVec.0) * scaleBig), v + Int(Double(bigVec.1) * scaleBig), colorIndex)
        backMap.colorLine(h, v, h + Int(Double(littleVec.0) * scaleLittle), v + Int(Double(littleVec.1) * scaleLittle), colorIndex)
    }

    func drawBlueClock(_ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(ObjectWhat.blueClock), rect)
        guard !isGlider4Era else { return }
        let (hour, minute) = currentTime()
        drawClockHands(Int(rect.left) + 13, Int(rect.top) + 13, big: ((minute + 2) / 5) % 12, little: hour % 12, scaleBig: 1, scaleLittle: 4.0 / 6.0, colorIndex: 255)
    }

    func drawYellowClock(_ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(ObjectWhat.yellowClock), rect)
        guard !isGlider4Era else { return }
        let (hour, minute) = currentTime()
        drawClockHands(Int(rect.left) + 13, Int(rect.top) + 15, big: ((minute + 2) / 5) % 12, little: hour % 12, scaleBig: 1, scaleLittle: 4.0 / 6.0, colorIndex: 255)
    }

    func drawCuckoo(_ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(ObjectWhat.cuckoo), rect)
        guard !isGlider4Era else { return }
        let (hour, minute) = currentTime()
        let h = Int(rect.left) + 19
        let v = Int(rect.top) + 31
        let bigVec = Self.largeHandVectors[((minute + 2) / 5) % 12]
        let littleVec = Self.handVectors[hour % 12]
        backMap.colorLine(h, v, h + bigVec.0, v + bigVec.1, 0)
        backMap.colorLine(h, v, h + littleVec.0, v + littleVec.1, 0)
    }

    func drawSimplePrizes(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(what), rect)
    }

    func drawGreaseRt(_ rect: QDRect, distance: Int, state: Bool) {
        var dest = rect
        if isGlider4Era {
            if state {
                drawMasked(GC.bonusPictID, SrcRects.glider4GreaseSrc[0], dest)
            } else {
                drawMasked(GC.bonusPictID, SrcRects.glider4GreaseSrc[3], dest)
                let spill = QDRect(
                    top: Int16(clamping: Int(dest.bottom) - 2), left: dest.right,
                    bottom: dest.bottom, right: Int16(clamping: Int(dest.right) + distance))
                backMap.paintRect(spill)
            }
            return
        }
        if state {
            drawMasked(GC.bonusPictID, SrcRects.greaseSrcRt[0], dest)
        } else {
            dest.offset(dh: 6, dv: 0)
            drawMasked(GC.bonusPictID, SrcRects.greaseSrcRt[3], dest)
            var spill = QDRect(top: -2, left: 0, bottom: 0, right: Int16(clamping: distance - 5))
            spill.offset(dh: Int(dest.right) - 1, dv: Int(dest.bottom))
            backMap.paintRect(spill)
        }
    }

    func drawGreaseLf(_ rect: QDRect, distance: Int, state: Bool) {
        var dest = rect
        if state {
            drawMasked(GC.bonusPictID, SrcRects.greaseSrcLf[0], dest)
        } else {
            dest.offset(dh: -6, dv: 0)
            drawMasked(GC.bonusPictID, SrcRects.greaseSrcLf[3], dest)
            var spill = QDRect(top: -2, left: Int16(clamping: -distance + 5), bottom: 0, right: 0)
            spill.offset(dh: Int(dest.left) + 1, dv: Int(dest.bottom))
            backMap.paintRect(spill)
        }
    }

    func drawFoil(_ rect: QDRect) {
        drawMasked(GC.bonusPictID, srcRect(ObjectWhat.foil), rect)
    }

    // MARK: - ObjectDraw2.c

    private func namedPictID(_ what: Int16) -> Int? {
        switch what {
        case ObjectWhat.filingCabinet: return GC.filingCabinetPictID
        case ObjectWhat.downStairs: return GC.downStairsPictID
        case ObjectWhat.doorExRt: return GC.doorExRightPictID
        case ObjectWhat.doorExLf: return GC.doorExLeftPictID
        case ObjectWhat.windowExRt: return GC.windowExRightPictID
        case ObjectWhat.windowExLf: return GC.windowExLeftPictID
        case ObjectWhat.ozma: return GC.ozmaPictID
        case ObjectWhat.bbq: return GC.bbqPictID
        case ObjectWhat.trunk: return GC.trunkPictID
        case ObjectWhat.manhole: return GC.manholePictID
        case ObjectWhat.books: return GC.booksPictID
        case ObjectWhat.upStairs: return GC.upStairsPictID
        case ObjectWhat.doorInLf: return GC.doorInLeftPictID
        case ObjectWhat.doorInRt: return GC.doorInRightPictID
        case ObjectWhat.windowInLf: return GC.windowInLeftPictID
        case ObjectWhat.windowInRt: return GC.windowInRightPictID
        case ObjectWhat.hipLamp: return GC.hipLampPictID
        case ObjectWhat.decoLamp: return GC.decoLampPictID
        case ObjectWhat.guitar: return GC.guitarPictID
        case ObjectWhat.cinderBlock: return GC.cinderPictID
        case ObjectWhat.flowerBox: return GC.flowerBoxPictID
        case ObjectWhat.fireplace: return GC.fireplacePictID
        case ObjectWhat.bear: return GC.bearPictID
        case ObjectWhat.vase1: return GC.vase1PictID
        case ObjectWhat.vase2: return GC.vase2PictID
        case ObjectWhat.rug: return GC.rugPictID
        case ObjectWhat.chimes: return GC.chimesPictID
        case ObjectWhat.cobweb: return GC.cobwebPictID
        case ObjectWhat.cloud: return GC.cloudPictID
        default: return nil
        }
    }

    func drawPictObject(_ what: Int16, _ rect: QDRect) {
        guard let pictID = namedPictID(what), let img = sprites.image(pictID) else { return }
        var bounds = srcRect(what)
        bounds.offset(dh: Int(rect.left), dv: Int(rect.top))
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: bounds)
    }

    func drawPictSansWhiteObject(_ what: Int16, _ rect: QDRect) {
        guard let pictID = namedPictID(what) else { return }
        // Prefer real masks when available.
        if let maskID = GC.maskIDs[pictID], sprites.image(maskID) != nil,
           let img = sprites.maskedSheet(pictID, maskID: maskID) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
            return
        }
        guard let img = sprites.sansWhiteImage(pictID) else { return }
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
    }

    func drawPictWithMaskObject(_ what: Int16, _ rect: QDRect) {
        guard let pictID = namedPictID(what),
              let maskID = GC.maskIDs[pictID],
              let img = sprites.maskedSheet(pictID, maskID: maskID) else {
            drawPictSansWhiteObject(what, rect)
            return
        }
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
    }

    func drawCustPictSansWhite(_ pictID: Int, _ rect: QDRect) {
        // Glider 4 drew its custom art (paintings, stairs) fully opaque;
        // PRO custom picts treat white as transparent.
        let img = isGlider4Era ? sprites.image(pictID) : sprites.sansWhiteImage(pictID)
        guard let img else { return }
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
    }

    func drawMailboxLeft(_ rect: QDRect, down: Int) {
        let kMailboxBase = 296
        let darkGray = 253
        let lightWood = 95
        let darkWood = 137
        if Int(rect.bottom) < down + kMailboxBase {
            let l = Int(rect.left)
            let b = Int(rect.bottom)
            backMap.colorLine(l + 49, b, l + 49, down + kMailboxBase, darkGray)
            backMap.colorLine(l + 50, b, l + 50, down + kMailboxBase + 1, lightWood)
            backMap.colorLine(l + 51, b, l + 51, down + kMailboxBase + 2, lightWood)
            backMap.colorLine(l + 52, b, l + 52, down + kMailboxBase + 3, lightWood)
            for i in 53...61 {
                backMap.colorLine(l + i, b, l + i, down + kMailboxBase + 3, darkWood)
            }
            backMap.colorLine(l + 62, b, l + 62, down + kMailboxBase + 3, darkGray)
        }
        if let img = sprites.maskedSheet(GC.mailboxLeftPictID, maskID: GC.maskIDs[GC.mailboxLeftPictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
    }

    func drawMailboxRight(_ rect: QDRect, down: Int) {
        let kMailboxBase = 296
        let darkGray = 253
        let lightWood = 95
        let darkWood = 137
        if Int(rect.bottom) < down + kMailboxBase {
            let l = Int(rect.left)
            let b = Int(rect.bottom)
            backMap.colorLine(l + 34, b, l + 34, down + kMailboxBase, darkGray)
            backMap.colorLine(l + 35, b, l + 35, down + kMailboxBase + 1, lightWood)
            backMap.colorLine(l + 36, b, l + 36, down + kMailboxBase + 2, lightWood)
            backMap.colorLine(l + 37, b, l + 37, down + kMailboxBase + 3, lightWood)
            for i in 38...46 {
                backMap.colorLine(l + i, b, l + i, down + kMailboxBase + 3, darkWood)
            }
            backMap.colorLine(l + 47, b, l + 47, down + kMailboxBase + 3, darkGray)
        }
        if let img = sprites.maskedSheet(GC.mailboxRightPictID, maskID: GC.maskIDs[GC.mailboxRightPictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
    }

    func drawSimpleTransport(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.transportPictID, srcRect(what), rect)
    }

    func drawLightSwitch(_ rect: QDRect, state: Bool) {
        // Glider 4 era art has a single (stateless) switch graphic.
        if let src = rt.objectRectOverrides[ObjectWhat.lightSwitch] {
            drawOpaque(GC.switchPictID, src, rect)
            return
        }
        drawOpaque(GC.switchPictID, state ? SrcRects.lightSwitchSrc[0] : SrcRects.lightSwitchSrc[1], rect)
    }

    func drawMachineSwitch(_ rect: QDRect, state: Bool) {
        drawOpaque(GC.switchPictID, state ? SrcRects.machineSwitchSrc[0] : SrcRects.machineSwitchSrc[1], rect)
    }

    func drawThermostat(_ rect: QDRect, state: Bool) {
        if let src = rt.objectRectOverrides[ObjectWhat.thermostat] {
            drawOpaque(GC.switchPictID, src, rect)
            return
        }
        drawOpaque(GC.switchPictID, state ? SrcRects.thermostatSrc[0] : SrcRects.thermostatSrc[1], rect)
    }

    func drawPowerSwitch(_ rect: QDRect, state: Bool) {
        if let src = rt.objectRectOverrides[ObjectWhat.powerSwitch] {
            drawOpaque(GC.switchPictID, src, rect)
            return
        }
        drawOpaque(GC.switchPictID, state ? SrcRects.powerSrc[0] : SrcRects.powerSrc[1], rect)
    }

    func drawKnifeSwitch(_ rect: QDRect, state: Bool) {
        drawOpaque(GC.switchPictID, state ? SrcRects.knifeSwitchSrc[0] : SrcRects.knifeSwitchSrc[1], rect)
    }

    func drawSimpleLight(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.lightPictID, srcRect(what), rect)
    }

    func drawFlourescent(_ rect: QDRect) {
        let l = Int(rect.left)
        let t = Int(rect.top)
        let r = Int(rect.right)
        let grayC = 249
        let gray2C = 248
        let gray3C = 247
        let gray4C = 245
        let violetC = 42
        backMap.colorLine(l + 16, t, r - 17, t, grayC)
        backMap.colorLine(l + 16, t + 1, r - 17, t + 1, gray2C)
        backMap.colorLine(l + 16, t + 2, r - 17, t + 2, gray2C)
        backMap.colorLine(l + 16, t + 3, r - 17, t + 3, gray3C)
        backMap.colorLine(l + 16, t + 4, r - 17, t + 4, gray4C)
        backMap.colorLine(l + 16, t + 5, r - 17, t + 5, violetC)
        for i in 6...10 {
            backMap.colorLine(l + 16, t + i, r - 17, t + i, 0)
        }
        backMap.colorLine(l + 16, t + 11, r - 17, t + 11, violetC)

        var part = zeroCorner(SrcRects.flourescentSrc1)
        part.offset(dh: l, dv: t)
        drawMasked(GC.lightPictID, SrcRects.flourescentSrc1, part)

        part = zeroCorner(SrcRects.flourescentSrc2)
        part.offset(dh: -part.width, dv: 0)
        part.offset(dh: r, dv: t)
        drawMasked(GC.lightPictID, SrcRects.flourescentSrc2, part)
    }

    func drawTrackLight(_ rect: QDRect) {
        let kTrackLightSpacing = 64
        let l = Int(rect.left)
        let t = Int(rect.top)
        let r = Int(rect.right)
        backMap.colorLine(l, t - 3, r - 1, t - 3, 251)
        backMap.colorLine(l, t - 2, r - 1, t - 2, 249)
        backMap.colorLine(l, t - 1, r - 1, t - 1, 249)
        backMap.colorLine(l, t, r - 1, t, 247)
        backMap.colorLine(l, t + 1, r - 1, t + 1, 252)
        backMap.colorLine(l, t + 2, r - 1, t + 2, 247)

        var part = zeroCorner(SrcRects.trackLightSrc[0])
        part.offset(dh: l, dv: t)
        drawMasked(GC.lightPictID, SrcRects.trackLightSrc[0], part)

        part = zeroCorner(SrcRects.trackLightSrc[0])
        part.offset(dh: -part.width, dv: 0)
        part.offset(dh: r, dv: t)
        drawMasked(GC.lightPictID, SrcRects.trackLightSrc[2], part)

        let howMany = ((rect.width - SrcRects.trackLightSrc[0].width) / kTrackLightSpacing) - 1
        if howMany > 0 {
            var which = 0
            let spread = (rect.width - SrcRects.trackLightSrc[0].width) / (howMany + 1)
            for i in 0..<howMany {
                part = zeroCorner(SrcRects.trackLightSrc[0])
                part.offset(dh: l, dv: t)
                part.offset(dh: spread * (i + 1), dv: 0)
                which += 1
                if which >= GC.numTrackLights {
                    which = 0
                }
                drawMasked(GC.lightPictID, SrcRects.trackLightSrc[which], part)
            }
        }
    }

    func drawSimpleAppliance(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.appliancePictID, srcRect(what), rect)
    }

    func drawMacPlus(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit {
            drawMasked(GC.appliancePictID, srcRect(ObjectWhat.macPlus), rect)
        }
        // The Glider 4 Mac (rect override) is static art with its own screen.
        guard rt.objectRectOverrides[ObjectWhat.macPlus] == nil else { return }
        var screen = zeroCorner(SrcRects.plusScreen1)
        screen.offset(dh: Int(rect.left) + 10, dv: Int(rect.top) + 7)
        drawOpaque(GC.appliancePictID, isOn ? SrcRects.plusScreen2 : SrcRects.plusScreen1, screen)
    }

    func drawTV(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit, let img = sprites.maskedSheet(GC.tvPictID, maskID: GC.maskIDs[GC.tvPictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
        var screen = zeroCorner(SrcRects.tvScreen1)
        screen.offset(dh: Int(rect.left) + 17, dv: Int(rect.top) + 10)
        drawOpaque(GC.appliancePictID, isOn ? SrcRects.tvScreen2 : SrcRects.tvScreen1, screen)
    }

    func drawCoffee(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit {
            drawMasked(GC.appliancePictID, srcRect(ObjectWhat.coffee), rect)
        }
        // The Glider 4 tea kettle (rect override) has no indicator light.
        guard rt.objectRectOverrides[ObjectWhat.coffee] == nil else { return }
        var light = zeroCorner(SrcRects.coffeeLight1)
        light.offset(dh: Int(rect.left) + 32, dv: Int(rect.top) + 57)
        drawOpaque(GC.appliancePictID, isOn ? SrcRects.coffeeLight2 : SrcRects.coffeeLight1, light)
    }

    func drawOutlet(_ rect: QDRect) {
        drawMasked(GC.appliancePictID, srcRect(ObjectWhat.outlet), rect)
    }

    func drawVCR(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit, let img = sprites.maskedSheet(GC.vcrPictID, maskID: GC.maskIDs[GC.vcrPictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
        var time = zeroCorner(SrcRects.vcrTime1)
        time.offset(dh: Int(rect.left) + 64, dv: Int(rect.top) + 6)
        drawOpaque(GC.appliancePictID, isOn ? SrcRects.vcrTime2 : SrcRects.vcrTime1, time)
    }

    func drawStereo(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit, let img = sprites.maskedSheet(GC.stereoPictID, maskID: GC.maskIDs[GC.stereoPictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
        var light = zeroCorner(SrcRects.stereoLight1)
        light.offset(dh: Int(rect.left) + 56, dv: Int(rect.top) + 20)
        drawOpaque(GC.appliancePictID, isOn ? SrcRects.stereoLight2 : SrcRects.stereoLight1, light)
    }

    func drawMicrowave(_ rect: QDRect, isOn: Bool, isLit: Bool) {
        if isLit, let img = sprites.maskedSheet(GC.microwavePictID, maskID: GC.maskIDs[GC.microwavePictID]) {
            backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: rect)
        }
        var bounds = zeroCorner(SrcRects.microOn)
        bounds.offset(dh: Int(rect.left) + 14, dv: Int(rect.top) + 13)
        if isOn {
            for _ in 0..<3 {
                drawOpaque(GC.appliancePictID, SrcRects.microOn, bounds)
                bounds.offset(dh: 16, dv: 0)
            }
        } else if isLit {
            for _ in 0..<3 {
                drawOpaque(GC.appliancePictID, SrcRects.microOff, bounds)
                bounds.offset(dh: 16, dv: 0)
            }
        }
    }

    func drawDrip(_ rect: QDRect) {
        if isGlider4Era, let sheet = sprites.maskedSheet(GC.dripPictID), sheet.height >= 70 {
            backMap.copyBits(from: sheet, srcRect: SrcRects.g4DripSrc[3], destRect: rect)
            return
        }
        drawMasked(GC.dripPictID, SrcRects.dripSrc[3], rect)
    }

    func drawFish(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.enemyPictID, srcRect(what), rect)
    }

    func drawMirror(_ mirror: QDRect) {
        var tempRect = mirror
        backMap.colorRect(tempRect, 0)
        backMap.colorFrameRect(tempRect, 253)
        tempRect.left += 1
        tempRect.top += 1
        tempRect.right -= 1
        tempRect.bottom -= 1
        backMap.colorFrameRect(tempRect, 170)
        tempRect.left += 1
        tempRect.top += 1
        tempRect.right -= 1
        tempRect.bottom -= 1
        backMap.colorFrameRect(tempRect, 170)
        tempRect.left += 1
        tempRect.top += 1
        tempRect.right -= 1
        tempRect.bottom -= 1
        backMap.colorFrameRect(tempRect, 253)
    }

    func drawSimpleClutter(_ what: Int16, _ rect: QDRect) {
        drawMasked(GC.clutterPictID, srcRect(what), rect)
    }

    func drawFlower(_ rect: QDRect, which: Int) {
        let idx = max(0, min(GC.numFlowers - 1, which))
        drawMasked(GC.clutterPictID, SrcRects.flowerSrc[idx], rect)
    }

    func drawWallWindow(_ window: QDRect) {
        let kWindowSillThick = 7
        let brownC = 137
        let tanC = 94
        let dkstRedC = 223

        var tempRect = window
        tempRect.left += 3
        tempRect.right -= 3
        backMap.colorRect(tempRect, brownC)
        hiliteRect(backMap, tempRect, tanC, dkstRedC)

        tempRect = window  // top sill
        tempRect.bottom = Int16(Int(tempRect.top) + kWindowSillThick)
        tempRect.left += 1
        tempRect.right -= 1
        backMap.colorRect(tempRect, brownC)
        hiliteRect(backMap, tempRect, tanC, dkstRedC)
        tempRect.left -= 1
        tempRect.right += 1
        tempRect.top += 2
        tempRect.bottom -= 2
        backMap.colorRect(tempRect, brownC)
        hiliteRect(backMap, tempRect, tanC, dkstRedC)

        tempRect = window  // bottom sill
        tempRect.top = Int16(Int(tempRect.bottom) - kWindowSillThick)
        tempRect.offset(dh: 0, dv: -4)
        tempRect.left += 1
        tempRect.right -= 1
        backMap.colorRect(tempRect, brownC)
        hiliteRect(backMap, tempRect, tanC, dkstRedC)
        tempRect.left -= 1
        tempRect.right += 1
        tempRect.top += 2
        tempRect.bottom -= 2
        backMap.colorRect(tempRect, brownC)
        hiliteRect(backMap, tempRect, tanC, dkstRedC)

        tempRect = window  // inside frame
        tempRect.left += 8
        tempRect.right -= 8
        tempRect.top += 11
        tempRect.bottom -= 15
        hiliteRect(backMap, tempRect, dkstRedC, tanC)

        let halfWay = (Int(tempRect.top) + Int(tempRect.bottom)) / 2

        var pane = tempRect  // top pane
        pane.bottom = Int16(halfWay + 2)
        pane.left += 5
        pane.top += 5
        pane.right -= 5
        pane.bottom -= 5
        hiliteRect(backMap, pane, dkstRedC, tanC)
        pane.left += 1
        pane.top += 1
        pane.right -= 1
        pane.bottom -= 1
        backMap.colorRect(pane, 150)

        pane = tempRect  // bottom pane
        pane.top = Int16(halfWay - 3)
        pane.left += 5
        pane.top += 5
        pane.right -= 5
        pane.bottom -= 5
        hiliteRect(backMap, pane, dkstRedC, tanC)
        pane.left += 1
        pane.top += 1
        pane.right -= 1
        pane.bottom -= 1
        backMap.colorRect(pane, 150)

        backMap.colorLine(Int(pane.left) - 5, Int(pane.top) - 7, Int(pane.right) + 5, Int(pane.top) - 7, tanC)
    }

    /// The Glider 4 wall window (DrawWindow in G-PlayUtils), drawn
    /// procedurally: dithered drop shadow down-left, brown frame and sills,
    /// and two black panes. When the window is open the bottom pane slides
    /// up over the top one.
    func drawGlider4Window(_ window: QDRect, open: Bool) {
        let brown = 137
        let ltBrown = 94
        let dkGray = 252

        let left = Int(window.left)
        let top = Int(window.top)
        let right = Int(window.right)
        let bottom = Int(window.bottom)

        func fillNFrame(_ r: QDRect, _ color: Int) {
            backMap.colorRect(r, color)
            backMap.colorFrameRect(r, 255)
        }
        // HiLiteARect: light along the inner top and right edges.
        func hiLite(_ r: QDRect) {
            backMap.colorLine(Int(r.left) + 1, Int(r.top) + 1, Int(r.right) - 2, Int(r.top) + 1, ltBrown)
            backMap.colorLine(Int(r.right) - 2, Int(r.top) + 1, Int(r.right) - 2, Int(r.bottom) - 2, ltBrown)
        }
        // LoLiteARect: light outside the left/bottom, dark outside top/right.
        func loLite(_ r: QDRect) {
            backMap.colorLine(Int(r.left) - 1, Int(r.top), Int(r.left) - 1, Int(r.bottom), ltBrown)
            backMap.colorLine(Int(r.left) - 1, Int(r.bottom), Int(r.right) - 1, Int(r.bottom), ltBrown)
            backMap.colorLine(Int(r.left), Int(r.top) - 1, Int(r.right), Int(r.top) - 1, dkGray)
            backMap.colorLine(Int(r.right), Int(r.top) - 1, Int(r.right), Int(r.bottom), dkGray)
        }

        // Drop shadow region traced by the original's OpenRgn path.
        backMap.ditherPoly([
            (left, top),
            (left - 10, top + 10),
            (left - 10, top + 15),
            (left - 5, top + 20),
            (left - 5, bottom - 10),
            (left - 10, bottom - 5),
            (left - 10, bottom),
            (left - 5, bottom + 5),
            (right - 5, bottom + 5),
            (right, bottom),
            (left, bottom),
        ])

        // Frame and sills.
        fillNFrame(window, brown)
        hiLite(window)
        var tempRect = QDRect(top: window.top, left: window.left - 4, bottom: window.top + 6, right: window.right + 4)
        fillNFrame(tempRect, brown)
        hiLite(tempRect)
        tempRect = QDRect(top: window.top + 6, left: window.left - 2, bottom: window.top + 10, right: window.right + 2)
        fillNFrame(tempRect, brown)
        tempRect = QDRect(top: window.bottom - 6, left: window.left - 4, bottom: window.bottom, right: window.right + 4)
        fillNFrame(tempRect, brown)
        hiLite(tempRect)
        tempRect = QDRect(top: window.bottom - 10, left: window.left - 2, bottom: window.bottom - 5, right: window.right + 2)
        fillNFrame(tempRect, brown)
        hiLite(tempRect)
        tempRect = window.insetBy(dh: 8, dv: 16)
        fillNFrame(tempRect, brown)
        loLite(tempRect)

        let halfWay = (top + bottom) / 2

        // Top pane.
        tempRect = window.insetBy(dh: 8, dv: 16)
        tempRect.bottom = Int16(halfWay + 2)
        fillNFrame(tempRect, brown)
        tempRect.inset(dh: 6, dv: 6)
        loLite(tempRect)
        tempRect.inset(dh: 2, dv: 2)
        loLite(tempRect)
        tempRect.inset(dh: 2, dv: 2)
        fillNFrame(tempRect, 255)
        loLite(tempRect)

        // Fill the bottom half black behind the bottom pane.
        tempRect = window.insetBy(dh: 8, dv: 16)
        tempRect.top = Int16(halfWay + 2)
        backMap.colorRect(tempRect, 255)

        // Bottom pane (slides up when the window is open).
        tempRect = window.insetBy(dh: 8, dv: 16)
        tempRect.top = Int16(halfWay - 2)
        if open {
            tempRect.offset(dh: 0, dv: 26 - (bottom - top) / 2)
        }
        fillNFrame(tempRect, brown)
        tempRect.inset(dh: 6, dv: 6)
        loLite(tempRect)
        tempRect.inset(dh: 2, dv: 2)
        loLite(tempRect)
        tempRect.inset(dh: 2, dv: 2)
        fillNFrame(tempRect, 255)
        loLite(tempRect)
    }

    /// Register a lightning storm behind a Glider 4 wall window
    /// (FrameWindow in G-PlayUtils): three pre-rolled bolts confined to
    /// the pane area, flashed at random by handleGlider4Storms.
    func addGlider4Storm(_ window: QDRect, open: Bool) {
        var topRect = window.insetBy(dh: 8, dv: 16)
        var bottomRect = window.insetBy(dh: 8, dv: 16)
        let mid = (Int(window.top) + Int(window.bottom)) / 2
        if open {
            topRect.top = Int16(mid - 2)
            topRect.offset(dh: 0, dv: 26 - (Int(window.bottom) - Int(window.top)) / 2)
            topRect.inset(dh: 10, dv: 10)
            bottomRect.top = Int16(mid + 10)
        } else {
            topRect.bottom = Int16(mid + 2)
            topRect.inset(dh: 10, dv: 10)
            bottomRect.top = Int16(mid - 2)
            bottomRect.inset(dh: 10, dv: 10)
        }
        var area = topRect
        area.top = min(topRect.top, bottomRect.top)
        area.bottom = max(topRect.bottom, bottomRect.bottom)
        area.left = min(topRect.left, bottomRect.left)
        area.right = max(topRect.right, bottomRect.right)
        guard area.width > 4, area.height > 7 else { return }

        let seg = max(1, area.height / 7)
        var bolts: [[(Int, Int)]] = []
        for _ in 0..<3 {
            var bolt: [(Int, Int)] = []
            bolt.append((Int(area.left) + randomInt(area.width), Int(area.top)))
            for joint in 1...7 {
                var x = bolt[joint - 1].0
                var attempts = 0
                repeat {
                    x = bolt[joint - 1].0 + randomInt(seg * 4) - seg * 2
                    attempts += 1
                } while (x <= Int(area.left) || x >= Int(area.right)) && attempts < 20
                x = min(max(x, Int(area.left) + 1), Int(area.right) - 1)
                bolt.append((x, seg * joint + Int(area.top)))
            }
            bolts.append(bolt)
        }

        var storm = G4Storm()
        storm.paneBounds = area
        storm.panes = [topRect, bottomRect]
        storm.bolts = bolts
        storm.whichBolt = randomInt(3)
        storm.nextTime = gameFrame + 60 + randomInt(60)
        g4Storms.append(storm)
    }

    /// MonitorStorm: bolts flash for three frames, then thunder rolls and
    /// the next flash is scheduled.
    func handleGlider4Storms() {
        guard !g4Storms.isEmpty else { return }
        for i in g4Storms.indices {
            if g4Storms[i].phase == 0 {
                if gameFrame > g4Storms[i].nextTime {
                    g4Storms[i].phase = 1
                }
            } else if g4Storms[i].phase > 3 {
                g4Storms[i].phase = 0
                g4Storms[i].whichBolt = randomInt(3)
                g4Storms[i].nextTime = gameFrame + randomInt(150)
                playSound(Snd.mystic, 502)  // thunder (mapped to the G4 snd)
            } else {
                g4Storms[i].phase += 1
            }
            if g4Storms[i].phase != 0 {
                drawLightningBolt(g4Storms[i])
            }
        }
    }

    private func drawLightningBolt(_ storm: G4Storm) {
        guard storm.whichBolt >= 0, storm.whichBolt < storm.bolts.count else { return }
        let bolt = storm.bolts[storm.whichBolt]
        // The original draws with a 2x2 XOR pen clipped to the panes,
        // nudging down 2 px after each segment; white lines over the black
        // panes read the same.
        workMap.withClip(storm.panes) {
            var drop = 0
            for j in 1..<bolt.count {
                let x0 = bolt[j - 1].0
                let y0 = bolt[j - 1].1 + drop
                let x1 = bolt[j].0
                let y1 = bolt[j].1 + drop
                workMap.colorLine(x0, y0, x1, y1, 0)
                workMap.colorLine(x0 + 1, y0, x1 + 1, y1, 0)
                workMap.colorLine(x0, y0 + 1, x1, y1 + 1, 0)
                drop += 2
            }
        }
        var dirty = storm.paneBounds
        dirty.bottom += 16
        dirty.right += 2
        addBackRect(dirty)
    }

    func drawCalendar(_ rect: QDRect) {
        guard let img = sprites.image(GC.calendarPictID) else { return }
        let bounds = QDRect(x: Int(rect.left), y: Int(rect.top), width: img.width, height: img.height)
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: bounds)
        _ = bounds
        #if os(WASI)
        let monthName = ["January", "February", "March", "April", "May", "June",
                         "July", "August", "September", "October", "November", "December"][brush(26)]
        #else
        let month = Calendar.current.component(.month, from: Date())
        let monthName = Calendar.current.monthSymbols[max(0, min(11, month - 1))]
        #endif
        drawText(backMap, monthName, x: Int(rect.left) + 32, y: Int(rect.top) + 55, colorIndex: 58, size: 9, bold: true, centered: true)
    }

    func drawBulletin(_ rect: QDRect) {
        guard let img = sprites.image(GC.bulletinPictID) else { return }
        let bounds = QDRect(x: Int(rect.left), y: Int(rect.top), width: img.width, height: img.height)
        backMap.copyBits(from: img, srcRect: QDRect(x: 0, y: 0, width: img.width, height: img.height), destRect: bounds)
    }

    // MARK: - Frame rendering (Render.c)

    func renderFlames() {
        guard !flames.isEmpty || !tikiFlames.isEmpty || !bbqCoals.isEmpty else { return }
        for i in flames.indices {
            let h = flames[i].frameHeight
            flames[i].mode += 1
            flames[i].src.offset(dh: 0, dv: h)
            if flames[i].mode >= flames[i].numFrames {
                flames[i].mode = 0
                flames[i].src.top = 0
                flames[i].src.bottom = Int16(h)
            }
            if let map = savedMaps[safe: flames[i].who]?.map {
                workMap.copyBits(from: map, srcRect: flames[i].src, destRect: flames[i].dest)
            }
        }
        for i in tikiFlames.indices {
            tikiFlames[i].mode += 1
            tikiFlames[i].src.offset(dh: 0, dv: 10)
            if tikiFlames[i].mode >= GC.numTikiFlames {
                tikiFlames[i].mode = 0
                tikiFlames[i].src.top = 0
                tikiFlames[i].src.bottom = 10
            }
            if let map = savedMaps[safe: tikiFlames[i].who]?.map {
                workMap.copyBits(from: map, srcRect: tikiFlames[i].src, destRect: tikiFlames[i].dest)
            }
        }
        for i in bbqCoals.indices {
            bbqCoals[i].mode += 1
            bbqCoals[i].src.offset(dh: 0, dv: 9)
            if bbqCoals[i].mode >= GC.numBBQCoals {
                bbqCoals[i].mode = 0
                bbqCoals[i].src.top = 0
                bbqCoals[i].src.bottom = 9
            }
            if let map = savedMaps[safe: bbqCoals[i].who]?.map {
                workMap.copyBits(from: map, srcRect: bbqCoals[i].src, destRect: bbqCoals[i].dest)
            }
        }
    }

    func renderPendulums() {
        guard !pendulums.isEmpty else { return }
        var playedTikTok = false
        clockFrame += 1
        if clockFrame == 10 || clockFrame == 15 {
            if clockFrame >= 15 {
                clockFrame = 0
            }
            for i in pendulums.indices where pendulums[i].active {
                if pendulums[i].toOrFro {
                    pendulums[i].mode += 1
                    pendulums[i].src.offset(dh: 0, dv: 28)
                    if pendulums[i].mode >= 2 {
                        pendulums[i].toOrFro.toggle()
                        if !playedTikTok {
                            playSound(Snd.tik, 200)
                            playedTikTok = true
                        }
                    }
                } else {
                    pendulums[i].mode -= 1
                    pendulums[i].src.offset(dh: 0, dv: -28)
                    if pendulums[i].mode <= 0 {
                        pendulums[i].toOrFro.toggle()
                        if !playedTikTok {
                            playSound(Snd.tok, 201)
                            playedTikTok = true
                        }
                    }
                }
                if let map = savedMaps[safe: pendulums[i].who]?.map {
                    workMap.copyBits(from: map, srcRect: pendulums[i].src, destRect: pendulums[i].dest)
                }
            }
        }
    }

    func renderFlyingPoints() {
        if isGlider4Era {
            guard let caption = g4PickupCaption else { return }
            let age = gameFrame - caption.startFrame
            guard age <= 60 else { return }
            let x = Int(caption.origin.h) + age * 2
            let y = Int(caption.origin.v) - age
            var color = 5  // yellow on collection, then alternating red and blue
            if age > 0 {
                color = 35
                if evenFrame { color = 210 }
            }
            drawText(workMap, String(caption.amount), x: x, y: y + 10, colorIndex: color,
                     size: 12, bold: false, centered: false)
            addBackRect(QDRect(x: x, y: y - 2, width: 48, height: 16))
            return
        }
        guard let sheet = sprites.maskedSheet(GC.pointsPictID) else { return }
        for i in flyingPoints.indices where flyingPoints[i].mode != -1 {
            if flyingPoints[i].mode > flyingPoints[i].stop {
                flyingPoints[i].mode = flyingPoints[i].start
                flyingPoints[i].loops += 1
            }
            if flyingPoints[i].loops >= GC.maxFlyingPointsLoop {
                flyingPoints[i].mode = -1
            } else {
                flyingPoints[i].dest.offset(dh: flyingPoints[i].hVel, dv: flyingPoints[i].vVel)
                workMap.copyBits(from: sheet, srcRect: SrcRects.pointsSrc[flyingPoints[i].mode], destRect: flyingPoints[i].dest)
                addBackRect(flyingPoints[i].dest)
                flyingPoints[i].whole = flyingPoints[i].dest
                flyingPoints[i].mode += 1
            }
        }
    }

    func renderSparkles() {
        guard let sheet = sprites.maskedSheet(GC.bonusPictID) else { return }
        for i in sparkles.indices where sparkles[i].mode != -1 {
            if sparkles[i].mode >= GC.numSparkleModes {
                sparkles[i].mode = -1
            } else {
                workMap.copyBits(from: sheet, srcRect: SrcRects.sparkleSrc[sparkles[i].mode], destRect: sparkles[i].bounds)
                addBackRect(sparkles[i].bounds)
                sparkles[i].mode += 1
            }
        }
    }

    func renderStars() {
        for i in theStars.indices where theStars[i].mode != -1 {
            theStars[i].mode += 1
            theStars[i].src.offset(dh: 0, dv: 31)
            if theStars[i].mode >= 6 {
                theStars[i].mode = 0
                theStars[i].src.top = 0
                theStars[i].src.bottom = 31
            }
            if let map = savedMaps[safe: theStars[i].who]?.map {
                workMap.copyBits(from: map, srcRect: theStars[i].src, destRect: theStars[i].dest)
            }
        }
    }

    /// DrawReflection: the glider's image in wall mirrors, clipped to the
    /// mirror glass. Glider 4 color path offsets the reflection up-left by
    /// (32, 32) (G-PlayActive UpdateScreen); PRO by (20, 16).
    func drawReflection(_ glider: Glider) {
        guard !glider.dontDraw else { return }
        if isGlider4Era, let image = sprites.glider4Frame(Glider4FlightArt.player(glider)) {
            let dest = glider.dest.offsetBy(dh: -32, dv: -32)
            workMap.withClip(mirrorRects) {
                workMap.copyBits(from: image, srcRect: QDRect(x: 0, y: 0, width: image.width, height: image.height),
                                 destRect: dest)
            }
            addBackRect(dest)
            return
        }
        let sheetID: Int
        if showFoil {
            sheetID = GC.gliderFoilPictID
        } else {
            sheetID = GC.gliderPictID
        }
        guard let sheet = sprites.maskedSheet(sheetID, maskID: GC.gliderPictID + 1000) else { return }
        var dest = glider.dest
        if isGlider4Era {
            dest.offset(dh: -32, dv: -32)
        } else {
            dest.offset(dh: -20, dv: -16)
        }
        workMap.withClip(mirrorRects) {
            workMap.copyBits(from: sheet, srcRect: glider.src, destRect: dest)
        }
        addBackRect(dest)
    }

    func renderGlider(_ glider: Glider) {
        guard !glider.dontDraw else { return }
        if isGlider4Era, let image = sprites.glider4Frame(Glider4FlightArt.player(glider)) {
            if shadowVisible, let shadow = sprites.glider4Frame(Glider4FlightArt.shadow(glider.facingRight)) {
                let dest = QDRect(x: Int(glider.dest.left), y: 325 + Glider4Importer.vShift, width: 48, height: 11)
                workMap.copyBits(from: shadow, srcRect: QDRect(x: 0, y: 0, width: 48, height: 11), destRect: dest)
                addBackRect(dest)
            }
            workMap.copyBits(from: image, srcRect: QDRect(x: 0, y: 0, width: image.width, height: image.height),
                             destRect: glider.dest)
            addBackRect(glider.dest)
            return
        }
        let which = glider.facingRight ? 0 : 1

        if shadowVisible, let shadowSheet = sprites.maskedSheet(GC.shadowPictID) {
            var src = SrcRects.shadowSrc[which]
            let dest = glider.destShadow
            if glider.mode == GC.gliderComingUp || glider.mode == GC.gliderGoingDown {
                src.right = Int16(Int(src.left) + dest.width)
            } else if glider.mode == GC.gliderComingDown {
                src.left = Int16(Int(src.right) - dest.width)
            }
            workMap.copyBits(from: shadowSheet, srcRect: src, destRect: dest)
            addBackRect(dest)
        }

        let sheetID = showFoil ? GC.gliderFoilPictID : GC.gliderPictID
        guard let sheet = sprites.maskedSheet(sheetID, maskID: GC.gliderPictID + 1000) else { return }
        workMap.copyBits(from: sheet, srcRect: glider.src, destRect: glider.dest)
        addBackRect(glider.dest)
    }

    func renderBands() {
        guard !bands.isEmpty, let sheet = sprites.maskedSheet(GC.rubberBandsPictID) else { return }
        let useG4 = isGlider4Era && sheet.height >= 21
        for band in bands {
            let idx = max(0, min(2, band.mode))
            let src: QDRect
            if useG4 {
                src = SrcRects.g4BandRects[idx]
            } else {
                src = SrcRects.bandRects[idx]
            }
            workMap.copyBits(from: sheet, srcRect: src, destRect: band.dest)
            addBackRect(band.dest)
        }
    }

    func renderShreds() {
        guard !shreds.isEmpty, let sheet = sprites.maskedSheet(GC.shreddedPictID) else { return }
        for i in shreds.indices {
            if shreds[i].frame == 0 {
                shreds[i].bounds.bottom += 1
                let high = shreds[i].bounds.height
                if high >= 35 {
                    shreds[i].frame = 1
                }
                var src = SrcRects.shredSrcRect
                src.top = Int16(Int(src.bottom) - high)
                workMap.copyBits(from: sheet, srcRect: src, destRect: shreds[i].bounds)
                addBackRect(shreds[i].bounds)
                playSound(Snd.shred, 903)
            } else if shreds[i].frame < 20 {
                shreds[i].bounds.offset(dh: 0, dv: 4)
                shreds[i].frame += 1
                if shreds[i].frame < 20 {
                    workMap.copyBits(from: sheet, srcRect: SrcRects.shredSrcRect, destRect: shreds[i].bounds)
                } else {
                    addSparkle(shreds[i].bounds)
                    playSound(Snd.fadeOut, 901)
                }
                addBackRect(shreds[i].bounds)
            }
        }
    }

    func renderDynamics() {
        for i in dinahs.indices {
            switch dinahs[i].type {
            case ObjectWhat.toaster:
                if dinahs[i].moving, let sheet = sprites.maskedSheet(GC.toastPictID) {
                    let frames: [QDRect]
                    if isGlider4Era && sheet.height >= 186 {
                        frames = SrcRects.g4BreadSrc
                    } else {
                        frames = SrcRects.breadSrc
                    }
                    var src = frames[max(0, min(frames.count - 1, dinahs[i].frame))]
                    var dest = dinahs[i].dest
                    let vClip = Int(dinahs[i].dest.bottom) - dinahs[i].hVel
                    if vClip > 0 {
                        src.bottom = Int16(clamping: Int(src.bottom) - vClip)
                        dest.bottom = Int16(clamping: Int(dest.bottom) - vClip)
                    }
                    if src.height > 0 && dest.height > 0 {
                        workMap.copyBits(from: sheet, srcRect: src, destRect: dest)
                        addBackRect(dest)
                    }
                }
            case ObjectWhat.balloon:
                if dinahs[i].moving, let sheet = sprites.maskedSheet(GC.balloonPictID) {
                    let frames: [QDRect]
                    if isGlider4Era && sheet.width == 32 && sheet.height >= 288 {
                        frames = SrcRects.g4BalloonSrc
                    } else {
                        frames = SrcRects.balloonSrc
                    }
                    let frameIdx = max(0, min(frames.count - 1, dinahs[i].frame))
                    workMap.copyBits(from: sheet, srcRect: frames[frameIdx], destRect: dinahs[i].dest)
                    addBackRect(dinahs[i].dest)
                }
            case ObjectWhat.copterLf, ObjectWhat.copterRt:
                if dinahs[i].moving, let sheet = sprites.maskedSheet(GC.copterPictID) {
                    let frames: [QDRect]
                    if isGlider4Era && sheet.height >= 288 {
                        frames = SrcRects.g4CopterSrc
                    } else {
                        frames = SrcRects.copterSrc
                    }
                    let frameIdx = max(0, min(frames.count - 1, dinahs[i].frame))
                    workMap.copyBits(from: sheet, srcRect: frames[frameIdx], destRect: dinahs[i].dest)
                    addBackRect(dinahs[i].dest)
                }
            case ObjectWhat.dartLf, ObjectWhat.dartRt:
                if dinahs[i].moving, let sheet = sprites.maskedSheet(GC.dartPictID) {
                    let frames: [QDRect]
                    if isGlider4Era && sheet.height >= 44 {
                        frames = SrcRects.g4DartSrc
                    } else {
                        frames = SrcRects.dartSrc
                    }
                    let frameIdx = max(0, min(frames.count - 1, dinahs[i].frame))
                    workMap.copyBits(from: sheet, srcRect: frames[frameIdx], destRect: dinahs[i].dest)
                    addBackRect(dinahs[i].dest)
                }
            case ObjectWhat.ball:
                if let sheet = sprites.maskedSheet(GC.ballPictID) {
                    let frameIdx = max(0, min(SrcRects.ballSrc.count - 1, dinahs[i].frame))
                    workMap.copyBits(from: sheet, srcRect: SrcRects.ballSrc[frameIdx], destRect: dinahs[i].dest)
                    addBackRect(dinahs[i].dest)
                }
            case ObjectWhat.drip:
                if isGlider4Era && numLights == 0 && !dinahs[i].moving {
                    break
                }
                if let sheet = sprites.maskedSheet(GC.dripPictID) {
                    let frames: [QDRect]
                    if isGlider4Era && sheet.height >= 70 {
                        frames = SrcRects.g4DripSrc
                    } else {
                        frames = SrcRects.dripSrc
                    }
                    let frameIdx = max(0, min(frames.count - 1, dinahs[i].frame))
                    workMap.copyBits(from: sheet, srcRect: frames[frameIdx], destRect: dinahs[i].dest)
                    addBackRect(dinahs[i].dest)
                }
            case ObjectWhat.fish:
                if isGlider4Era {
                    if numLights == 0 && !dinahs[i].moving {
                        break
                    }
                    if let sheet = sprites.maskedSheet(GC.fishPictID) {
                        let frameIdx = max(0, min(GC.numFishFrames - 1, dinahs[i].frame))
                        workMap.copyBits(from: sheet, srcRect: SrcRects.fishSrc[frameIdx], destRect: dinahs[i].dest)
                        addBackRect(dinahs[i].dest)
                    }
                } else {
                    // Dynamics.c:278-280 draws idle fish (frames 0..3) opaque,
                    // leaping fish (frames 4..7) masked.
                    let sheet: CGImage?
                    if dinahs[i].moving {
                        sheet = sprites.maskedSheet(GC.fishPictID)
                    } else {
                        sheet = sprites.image(GC.fishPictID)
                    }
                    if let sheet {
                        let frameIdx = max(0, min(GC.numFishFrames - 1, dinahs[i].frame))
                        workMap.copyBits(from: sheet, srcRect: SrcRects.fishSrc[frameIdx], destRect: dinahs[i].dest)
                        addBackRect(dinahs[i].dest)
                    }
                }
            default:
                break
            }
        }
    }

    /// RenderFrame: draw all dynamic layers into the work map, compose the
    /// final frame, then restore the background behind the sprites.
    func renderFrame() {
        // CheckForTimeBonus pauses *before* ReadyRoom. The next room's
        // work map may already be prepared, but finalMap must stay frozen.
        if isGlider4Era, g4BonusPauseFrames > 0 { return }
        if !mirrorRects.isEmpty {
            drawReflection(theGlider)
        }
        renderPendulums()
        if evenFrame {
            renderFlames()
        } else {
            renderStars()
        }
        renderDynamics()
        renderFlyingPoints()
        renderSparkles()
        renderGlider(theGlider)
        renderShreds()
        renderBands()

        composeFinalFrame()

        for rect in back2WorkRects {
            workMap.copyBits(from: backMap, srcRect: rect, destRect: rect)
        }
        back2WorkRects.removeAll()
    }

    private func composeFinalFrame() {
        drawScoreboard()
        let roomsDest = QDRect(x: 0, y: GC.scoreboardTall, width: GC.roomWide, height: GC.tileHigh)
        finalMap.copyBits(from: workMap, srcRect: workRect, destRect: roomsDest)
    }

    /// The Glider 4 "Time Bonus = N" box (CheckForTimeBonus): a black box
    /// with an inset white frame and yellow text, shown frozen for half a
    /// second when a room is first completed.
    func drawGlider4TimeBonus() {
        drawScoreboard()
        // (190,100)-(312,117) in Glider 4 screen coordinates; imported
        // rooms are cropped 13 px off the top (Glider4Importer.vShift).
        var box = QDRect(top: 100, left: 190, bottom: 117, right: 312)
        box.offset(dh: 0, dv: GC.scoreboardTall + Glider4Importer.vShift)
        finalMap.paintRect(box)
        finalMap.colorFrameRect(box.insetBy(dh: 1, dv: 1), 0)
        let yellow = 5
        drawText(finalMap, g4BonusText, x: Int(box.left) + 4, y: Int(box.bottom) - 4,
                 colorIndex: yellow, size: 12, bold: false, centered: false)
    }

    /// The most recent fully rendered frame.
    func currentFrameImage() -> CGImage? {
        finalMap.makeImage()
    }

    // MARK: - Scoreboard

    #if canImport(CoreText)
    private enum CachedFonts {
        static let helveticaBold12 = CTFontCreateWithName("Helvetica-Bold" as CFString, 12, nil)
        static let helvetica12 = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        static let helveticaBold9 = CTFontCreateWithName("Helvetica-Bold" as CFString, 9, nil)

        static func font(size: CGFloat, bold: Bool) -> CTFont {
            if size == 12 {
                if bold {
                    return helveticaBold12
                }
                return helvetica12
            }
            if size == 9 && bold {
                return helveticaBold9
            }
            let fontName: CFString
            if bold {
                fontName = "Helvetica-Bold" as CFString
            } else {
                fontName = "Helvetica" as CFString
            }
            return CTFontCreateWithName(fontName, size, nil)
        }
    }

    #endif

    private func drawScoreboard() {
        if skipScoreboardRender {
            return
        }
        let roomName = displayedRoomName
        let batteryMode: Int
        if batteryTotal < 0 {
            batteryMode = -1
        } else if batteryTotal > 0 {
            batteryMode = 1
        } else {
            batteryMode = 0
        }
        let signature = ScoreboardSignature(
            roomName: roomName,
            mortals: max(0, mortals),
            displayedScore: displayedScore,
            foilActive: foilTotal > 0,
            bandsActive: bandsTotal > 0,
            batteryMode: batteryMode
        )
        if scoreboardSignature == signature {
            return
        }
        scoreboardSignature = signature

        let board = QDRect(x: 0, y: 0, width: GC.roomWide, height: GC.scoreboardTall)
        if let pict = sprites.image(GC.scoreboardPictID) {
            // The original draws the wide scoreboard art offset by -576 on a
            // 512-wide screen; replicate by slicing from x = 576.
            let srcX: Int
            if pict.width >= 640 {
                srcX = 576
            } else {
                srcX = 0
            }
            finalMap.copyBits(
                from: pict,
                srcRect: QDRect(x: srcX, y: 0, width: GC.roomWide, height: GC.scoreboardTall),
                destRect: board)
        } else {
            finalMap.colorRect(board, 251)
        }

        let hOffset = -128  // (512 - 640) / 2 clamped as in the original
        // Gray text plates (boardT/boardG/boardP maps in the original).
        let namePlate = QDRect(x: 137 + hOffset, y: 5, width: 256, height: 12)
        let mortalsPlate = QDRect(x: 526 + hOffset, y: 5, width: 20, height: 10)
        let scorePlate = QDRect(x: 570 + hOffset, y: 5, width: 64, height: 10)
        finalMap.colorRect(namePlate, 251)
        finalMap.colorRect(mortalsPlate, 251)
        finalMap.colorRect(scorePlate, 251)
        drawShadowedText(roomName, x: 137 + hOffset, y: 14, clipRect: namePlate)
        drawShadowedText("\(max(0, mortals))", x: 526 + hOffset, y: 14, clipRect: mortalsPlate)
        drawShadowedText("\(displayedScore)", x: 570 + hOffset, y: 14, clipRect: scorePlate)

        // Badges (foil, bands, battery/helium)
        if let badges = sprites.image(GC.badgePictID) {
            let blankX = 0
            let badgeX = 16
            func blit(_ srcY: Int, _ h: Int, _ destX: Int, _ destY: Int, active: Bool) {
                let srcX: Int
                if active {
                    srcX = badgeX
                } else {
                    srcX = blankX
                }
                let srcRect = QDRect(x: srcX, y: srcY, width: 16, height: h)
                let dest = QDRect(x: destX, y: destY, width: 16, height: h)
                finalMap.copyBits(from: badges, srcRect: srcRect, destRect: dest)
            }
            blit(0, 16, 432 + hOffset, 2, active: foilTotal > 0)
            blit(16, 16, 449 + hOffset, 2, active: bandsTotal > 0)
            if batteryTotal < 0 {
                blit(49, 17, 467 + hOffset, 1, active: true)  // helium badge
            } else {
                blit(32, 17, 467 + hOffset, 1, active: batteryTotal > 0)
            }
        }
    }

    private func drawShadowedText(_ text: String, x: Int, y: Int, clipRect: QDRect) {
        finalMap.withClip([clipRect]) {
            drawText(finalMap, text, x: x + 1, y: y + 1, colorIndex: 255, size: 12, bold: true, centered: false)
            drawText(finalMap, text, x: x, y: y, colorIndex: 0, size: 12, bold: true, centered: false)
        }
    }

    #if canImport(CoreText)
    func drawText(_ map: PixelMap, _ text: String, x: Int, y: Int, colorIndex: Int, size: CGFloat, bold: Bool, centered: Bool) {
        let ctx = map.context
        ctx.saveGState()
        let font = CachedFonts.font(size: size, bold: bold)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): MacPalette.cgColor(colorIndex),
        ]
        let attrString = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrString)
        var startX = CGFloat(x)
        if centered {
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            startX = CGFloat(x) - width / 2
        }
        // Text draws in the flipped (QuickDraw) coordinate space; temporarily
        // un-flip so glyphs render upright with baseline at y.
        ctx.translateBy(x: 0, y: CGFloat(map.height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = CGPoint(x: startX, y: CGFloat(map.height - y))
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
    #endif
}
