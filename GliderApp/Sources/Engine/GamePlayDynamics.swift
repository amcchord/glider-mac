import Foundation

/// Dynamic objects (dinahs), rubber bands, grease, triggers, and the
/// saved-map machinery - ported from Dynamics*.c, RubberBands.c, Grease.c,
/// Triggers.c and DynamicMaps.c.
extension GamePlay {
    private static let kShoveVelocity = 8
    private static let kBalloonStop = 8
    private static let kBalloonStart = 310
    private static let kCopterStart = 8
    private static let kCopterStop = 310
    private static let kDartVelocity = 6
    private static let kDartStop = 310
    private static let kEnemyDropSpeed = 8
    private static let kStartSparkle = 4
    private static let kLengthOfZap = 30
    private static let kTicksPerFrame = 2

    // Glider 4's three room hazards move at their own speeds (ResetAnimate
    // in G-PlayUtils: dart horiOff -8 / vertOff 1, copter horiOff -4,
    // balloon vertOff -3) - noticeably brisker than the PRO equivalents.
    private static let kG4BalloonRise = -3
    private static let kG4CopterDrift = 4
    private static let kG4DartSpeed = 8
    private static let kG4DartSink = 1

    var copterDrift: Int {
        isGlider4Era ? Self.kG4CopterDrift : 1
    }

    var dartSpeed: Int {
        isGlider4Era ? Self.kG4DartSpeed : Self.kDartVelocity
    }

    var dartSink: Int {
        isGlider4Era ? Self.kG4DartSink : 2
    }

    // MARK: - Saved maps (DynamicMaps.c)

    @discardableResult
    func backUpToSavedMap(_ theRect: QDRect, where_: Int, who: Int) -> Int {
        guard savedMaps.count < GC.maxSavedMaps else { return -1 }
        let saved = SavedMap()
        saved.dest = theRect
        saved.where_ = where_
        saved.who = who
        let mapRect = zeroCorner(theRect)
        let map = PixelMap(mapRect)
        map.copyBits(from: backMap, srcRect: theRect, destRect: mapRect)
        saved.map = map
        savedMaps.append(saved)
        return savedMaps.count - 1
    }

    func restoreFromSavedMap(where_: Int, who: Int, doSparkle: Bool) {
        for saved in savedMaps {
            if saved.where_ == where_, saved.who == who, let map = saved.map {
                let mapRect = zeroCorner(saved.dest)
                backMap.copyBits(from: map, srcRect: mapRect, destRect: saved.dest)
                workMap.copyBits(from: map, srcRect: mapRect, destRect: saved.dest)
                if doSparkle {
                    addSparkle(saved.dest)
                    playSound(Snd.fadeOut, 901)
                }
                break
            }
        }
    }

    func addSparkle(_ rect: QDRect) {
        var centered = SrcRects.sparkleSrc[0]
        centered = zeroCorner(centered)
        var target = centered
        centerRectInRect(&target, rect)
        for i in sparkles.indices where sparkles[i].mode == -1 {
            sparkles[i].bounds = target
            sparkles[i].mode = 0
            break
        }
    }

    func addFlyingPoint(_ rect: QDRect, points: Int, hVel: Int, vVel: Int) {
        if isGlider4Era {
            // FloatTheScore displays the literal house amount, including
            // battery charge and band counts that have no PRO score sprite.
            g4PickupCaption = (points, QDPoint(v: theGlider.dest.bottom, h: theGlider.dest.left), gameFrame)
            return
        }
        var centered = zeroCorner(SrcRects.pointsSrc[0])
        centerRectInRect(&centered, rect)
        for i in flyingPoints.indices where flyingPoints[i].mode == -1 {
            flyingPoints[i].dest = centered
            flyingPoints[i].whole = centered
            flyingPoints[i].loops = 0
            flyingPoints[i].hVel = hVel
            flyingPoints[i].vVel = vVel
            switch points {
            case 100:
                flyingPoints[i].start = 12
                flyingPoints[i].stop = 14
            case 250:
                flyingPoints[i].start = 9
                flyingPoints[i].stop = 11
            case 300:
                flyingPoints[i].start = 6
                flyingPoints[i].stop = 8
            case 500:
                flyingPoints[i].start = 3
                flyingPoints[i].stop = 5
            default:
                flyingPoints[i].start = 0
                flyingPoints[i].stop = 2
            }
            flyingPoints[i].mode = flyingPoints[i].start
            break
        }
    }

    /// BackUpFlames and friends: bake animation frames composited over the
    /// captured background into the saved map (stacked vertically).
    private func bakeFrames(savedIndex: Int, sheetID: Int, frames: [QDRect], frameSize: (w: Int, h: Int), src: QDRect) {
        guard let saved = savedMaps[safe: savedIndex], let map = saved.map,
              let sheet = sprites.maskedSheet(sheetID) else { return }
        var dest = QDRect(x: 0, y: 0, width: frameSize.w, height: frameSize.h)
        for frame in frames {
            map.copyBits(from: backMap, srcRect: src, destRect: dest)
            map.copyBits(from: sheet, srcRect: frame, destRect: dest)
            dest.offset(dh: 0, dv: frameSize.h)
        }
    }

    func addCandleFlame(where_: Int, who: Int, h: Int, v: Int) {
        guard flames.count < GC.maxCandles else { return }
        let useG4Flame = isGlider4Era && ((sprites.image(GC.blowerPictID)?.width ?? 0) >= 64)
        let flameHeight: Int
        let frames: [QDRect]
        if useG4Flame {
            flameHeight = 12
            frames = SrcRects.g4Flame
        } else {
            flameHeight = 15
            frames = SrcRects.flame
        }
        if !isGlider4Era {
            guard h >= 16, v >= 15 else { return }
        }
        let src = QDRect(x: h - 8, y: v - flameHeight, width: 16, height: flameHeight)
        let bounds = QDRect(x: 0, y: 0, width: 16, height: flameHeight * frames.count)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        if savedNum != -1 {
            bakeFrames(savedIndex: savedNum, sheetID: GC.blowerPictID, frames: frames, frameSize: (16, flameHeight), src: src)
            var flame = FlameState()
            flame.dest = src
            flame.frameHeight = flameHeight
            flame.numFrames = frames.count
            flame.mode = randomInt(frames.count)
            flame.src = QDRect(x: 0, y: flame.mode * flameHeight, width: 16, height: flameHeight)
            flame.who = savedNum
            flames.append(flame)
        }
    }

    func addTikiFlame(where_: Int, who: Int, h: Int, v: Int) {
        guard tikiFlames.count < GC.maxTikis, h >= 8, v >= 10 else { return }
        let src = QDRect(x: h, y: v, width: 8, height: 10)
        let bounds = QDRect(x: 0, y: 0, width: 8, height: 10 * GC.numTikiFlames)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        if savedNum != -1 {
            bakeFrames(savedIndex: savedNum, sheetID: GC.blowerPictID, frames: SrcRects.tikiFlame, frameSize: (8, 10), src: src)
            var flame = FlameState()
            flame.dest = src
            flame.mode = randomInt(GC.numTikiFlames)
            flame.src = QDRect(x: 0, y: flame.mode * 10, width: 8, height: 10)
            flame.who = savedNum
            tikiFlames.append(flame)
        }
    }

    func addBBQCoals(where_: Int, who: Int, h: Int, v: Int) {
        guard bbqCoals.count < GC.maxCoals, h >= 32, v >= 9 else { return }
        let src = QDRect(x: h, y: v, width: 32, height: 9)
        let bounds = QDRect(x: 0, y: 0, width: 32, height: 9 * GC.numBBQCoals)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        if savedNum != -1 {
            bakeFrames(savedIndex: savedNum, sheetID: GC.blowerPictID, frames: SrcRects.coals, frameSize: (32, 9), src: src)
            var coal = FlameState()
            coal.dest = src
            coal.mode = randomInt(GC.numBBQCoals)
            coal.src = QDRect(x: 0, y: coal.mode * 9, width: 32, height: 9)
            coal.who = savedNum
            bbqCoals.append(coal)
        }
    }

    func addPendulum(where_: Int, who: Int, h: Int, v: Int) {
        guard pendulums.count < GC.maxPendulums, h >= 32, v >= 28 else { return }
        clockFrame = 10
        let bounds = QDRect(x: 0, y: 0, width: 32, height: 28 * GC.numPendulums)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        if savedNum != -1 {
            let src = QDRect(x: h, y: v, width: 32, height: 28)
            bakeFrames(savedIndex: savedNum, sheetID: GC.bonusPictID, frames: SrcRects.pendulumSrc, frameSize: (32, 28), src: src)
            var p = PendulumState()
            p.dest = src
            p.mode = 1
            p.toOrFro = randomInt(2) == 0
            p.active = true
            p.src = QDRect(x: 0, y: 28, width: 32, height: 28)
            p.who = savedNum
            p.where_ = where_
            p.link = who
            pendulums.append(p)
        }
    }

    func addStar(where_: Int, who: Int, h: Int, v: Int) {
        guard theStars.count < GC.maxStars else { return }
        let src = QDRect(x: h, y: v, width: 32, height: 31)
        let bounds = QDRect(x: 0, y: 0, width: 32, height: 31 * 6)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        if savedNum != -1 {
            bakeFrames(savedIndex: savedNum, sheetID: GC.bonusPictID, frames: SrcRects.starSrc, frameSize: (32, 31), src: src)
            var star = StarState()
            star.dest = src
            star.mode = randomInt(6)
            star.src = QDRect(x: 0, y: star.mode * 31, width: 32, height: 31)
            star.who = savedNum
            star.link = who
            star.where_ = where_
            theStars.append(star)
        }
    }

    func stopPendulum(where_: Int, who: Int) {
        for i in pendulums.indices {
            if pendulums[i].link == who, pendulums[i].where_ == where_ {
                pendulums[i].active = false
            }
        }
    }

    func stopStar(where_: Int, who: Int) {
        for i in theStars.indices {
            if theStars[i].link == who, theStars[i].where_ == where_ {
                theStars[i].mode = -1
            }
        }
    }

    func addAShreddedGlider(_ bounds: QDRect) {
        guard shreds.count < GC.maxShredded else { return }
        var shred = ShredState()
        shred.bounds.left = bounds.left + 4
        shred.bounds.right = Int16(Int(shred.bounds.left) + 40)
        shred.bounds.top = bounds.top + 14
        shred.bounds.bottom = shred.bounds.top
        shred.frame = 0
        shreds.append(shred)
    }

    func zeroFlamesAndTheLike() {
        flames.removeAll()
        tikiFlames.removeAll()
        bbqCoals.removeAll()
        pendulums.removeAll()
        grease.removeAll()
        theStars.removeAll()
        shreds.removeAll()
        numChimes = 0
    }

    // MARK: - Dinahs (Dynamics3.c AddDynamicObject)

    func zeroDinahs() {
        dinahs.removeAll()
    }

    @discardableResult
    func addDynamicObject(what: Int16, where rect: QDRect, who obj: HouseObject, room: Int, index: Int, isOn: Bool) -> Int {
        guard dinahs.count < GC.maxDynamicObs else { return -1 }
        var d = Dinah()
        d.type = what
        d.room = room
        d.byte0 = index
        d.moving = false
        d.active = isOn

        func delayValue() -> Int {
            switch obj.data {
            case let .enemy(_, _, delay, _, _, _):
                return Int(delay)
            case let .appliance(_, _, _, delay, _, _):
                return Int(delay)
            default:
                return 0
            }
        }

        switch what {
        case ObjectWhat.sparkle:
            d.dest = zeroCorner(SrcRects.sparkleSrc[0])
            d.dest.offset(dh: Int(rect.left), dv: Int(rect.top))
            d.whole = d.dest
            d.timer = randomInt(60) + 15
        case ObjectWhat.toaster:
            d.dest = zeroCorner(SrcRects.breadSrc[0])
            centerRectInRect(&d.dest, rect)
            d.dest.offset(dh: 0, dv: Int(rect.top) - Int(d.dest.top))
            d.whole = d.dest
            d.hVel = Int(rect.top) + 2  // clip
            var position = 0
            if case let .appliance(_, height, _, _, _, _) = obj.data {
                position = Int(height)
            }
            var velocity = 0
            repeat {
                velocity += 1
                position -= velocity
            } while position > 0
            d.vVel = -velocity
            d.count = velocity
            d.frame = delayValue() * 3
            d.timer = d.frame
            d.position = 0
        case ObjectWhat.macPlus:
            d.dest = zeroCorner(SrcRects.plusScreen1)
            d.dest.offset(dh: Int(rect.left) + 10, dv: Int(rect.top) + 7)
            d.whole = d.dest
        case ObjectWhat.tv:
            d.dest = zeroCorner(SrcRects.tvScreen1)
            d.dest.offset(dh: Int(rect.left) + 17, dv: Int(rect.top) + 10)
            d.whole = d.dest
        case ObjectWhat.coffee:
            if isGlider4Era {
                // Glider 4 tea kettle (ReadyTea): the steam pushes the
                // glider inside a 128x128 zone up and left of the spout.
                var zone = QDRect(
                    top: Int16(clamping: Int(rect.top) - 128),
                    left: Int16(clamping: Int(rect.left) - 128),
                    bottom: rect.top, right: rect.left)
                if zone.top < 11 {  // kCeilingVert shifted into PRO space
                    zone.top = 11
                }
                if zone.left < 0 {
                    zone.left = 0
                }
                d.dest = zone
                d.whole = d.dest
                let delayTicks: Int
                if rt.glider4Rooms.indices.contains(room),
                   let original = rt.glider4Rooms[room].objects[index] {
                    delayTicks = max(1, original.amount)
                } else {
                    delayTicks = max(1, delayValue() * 6)
                }
                d.count = max(1, delayTicks / Self.kTicksPerFrame)
                d.timer = d.count + randomInt(60)
                d.position = 0
            } else {
                d.dest = zeroCorner(SrcRects.coffeeLight1)
                d.dest.offset(dh: Int(rect.left) + 32, dv: Int(rect.top) + 57)
                d.whole = d.dest
                d.timer = 0
                if isOn {
                    d.timer = 200
                }
            }
        case ObjectWhat.outlet:
            d.dest = zeroCorner((rt.outletFrames ?? SrcRects.outletSrc)[0])
            d.dest.offset(dh: Int(rect.left), dv: Int(rect.top))
            d.whole = d.dest
            d.hVel = numLights
            d.count = (delayValue() * 6) / Self.kTicksPerFrame
            d.timer = d.count
            if isGlider4Era {
                // Glider 4 outlets zap the moment the room is entered
                // (FrameOutlet sets position to the current TickCount).
                d.timer = 1
            }
        case ObjectWhat.vcr:
            d.dest = zeroCorner(SrcRects.vcrTime1)
            d.dest.offset(dh: Int(rect.left) + 64, dv: Int(rect.top) + 6)
            d.whole = d.dest
            d.timer = isOn ? 115 : 0
        case ObjectWhat.stereo:
            d.dest = zeroCorner(SrcRects.stereoLight1)
            d.dest.offset(dh: Int(rect.left) + 56, dv: Int(rect.top) + 20)
            d.whole = d.dest
        case ObjectWhat.microwave:
            d.dest = zeroCorner(SrcRects.microOn)
            d.dest.offset(dh: Int(rect.left) + 14, dv: Int(rect.top) + 13)
            d.dest.right = Int16(Int(d.dest.left) + 48)
            d.whole = d.dest
        case ObjectWhat.balloon:
            d.dest = zeroCorner(SrcRects.balloonSrc[0])
            d.dest.offset(dh: isGlider4Era ? randomInt(400) + 50 : Int(rect.left), dv: 0)
            d.dest.bottom = Int16(Self.kBalloonStart)
            d.dest.top = Int16(Self.kBalloonStart - SrcRects.balloonSrc[0].height)
            d.whole = d.dest
            d.vVel = isGlider4Era ? Self.kG4BalloonRise : -2
            d.count = (delayValue() * 6) / Self.kTicksPerFrame
            d.timer = d.count
        case ObjectWhat.copterLf, ObjectWhat.copterRt:
            d.dest = zeroCorner(SrcRects.copterSrc[0])
            d.dest.offset(dh: isGlider4Era ? randomInt(256) + 256 : Int(rect.left), dv: 0)
            d.dest.top = Int16(Self.kCopterStart)
            d.dest.bottom = Int16(Self.kCopterStart + SrcRects.copterSrc[0].height)
            d.whole = d.dest
            d.hVel = what == ObjectWhat.copterLf ? -copterDrift : copterDrift
            d.vVel = 2
            d.count = (delayValue() * 6) / Self.kTicksPerFrame
            d.timer = d.count
            d.position = Int(d.dest.left)
        case ObjectWhat.dartLf, ObjectWhat.dartRt:
            d.dest = zeroCorner(SrcRects.dartSrc[0])
            if what == ObjectWhat.dartLf {
                let dartTop = isGlider4Era ? randomInt(150) : Int(rect.top)
                d.dest.offset(dh: GC.roomWide - SrcRects.dartSrc[0].width, dv: dartTop)
                d.hVel = -dartSpeed
                d.frame = 0
            } else {
                d.dest.offset(dh: 0, dv: Int(rect.top))
                d.hVel = dartSpeed
                d.frame = 2
            }
            d.whole = d.dest
            d.vVel = dartSink
            d.count = (delayValue() * 6) / Self.kTicksPerFrame
            d.timer = d.count
            d.position = Int(d.dest.top)
        case ObjectWhat.ball:
            d.dest = zeroCorner(SrcRects.ballSrc[0])
            d.dest.offset(dh: Int(rect.left), dv: Int(rect.top))
            d.whole = d.dest
            var position = 0
            if case let .enemy(_, length, _, _, _, _) = obj.data {
                position = Int(length)
            }
            var velocity = 0
            evenFrame = true
            var lilFrame = true
            repeat {
                if lilFrame {
                    velocity += 1
                }
                lilFrame = !lilFrame
                position -= velocity
            } while position > 0
            d.vVel = -velocity
            d.count = -velocity
            d.position = Int(d.dest.bottom)
        case ObjectWhat.drip:
            d.dest = zeroCorner(SrcRects.dripSrc[0])
            centerRectInRect(&d.dest, rect)
            d.dest.offset(dh: 0, dv: Int(rect.top) - Int(d.dest.top))
            d.whole = d.dest
            d.hVel = Int(d.dest.top)  // remember start
            d.count = (delayValue() * 6) / Self.kTicksPerFrame
            d.frame = 3
            d.timer = d.count
            var length = 0
            if case let .enemy(_, len, _, _, _, _) = obj.data {
                length = Int(len)
            }
            d.position = Int(d.dest.top) + length
        case ObjectWhat.fish:
            d.dest = SrcRects.fishSrc[0]
            d.dest = zeroCorner(d.dest)
            d.dest.offset(dh: Int(rect.left) + 10, dv: Int(rect.top) + 8)
            d.whole = d.dest
            d.hVel = (delayValue() * 6) / Self.kTicksPerFrame
            var position = 0
            if case let .enemy(_, length, _, _, _, _) = obj.data {
                position = Int(length)
            }
            var velocity = 0
            evenFrame = true
            var lilFrame = true
            repeat {
                if lilFrame {
                    velocity += 1
                }
                lilFrame = !lilFrame
                position -= velocity
            } while position > 0
            d.vVel = -velocity
            d.count = -velocity
            d.timer = d.hVel
            d.position = Int(d.dest.bottom)
        default:
            return -1
        }

        if isGlider4RoomEnemy(what) {
            resetGlider4Enemy(&d, firstAppearance: true)
        } else if isGlider4Era {
            configureGlider4Dynamic(&d, what: what, rect: rect, room: room, index: index)
        }
        dinahs.append(d)
        return dinahs.count - 1
    }

    // MARK: - Dinah toggles / triggers

    func toggleDinahActive(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
    }

    func toggleToaster(_ who: Int) {
        toggleDinahActive(who)
    }

    func toggleMacPlus(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
        if dinahs[who].active {
            dinahs[who].timer = 40
        } else {
            dinahs[who].timer = 10
        }
    }

    func toggleTV(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
        dinahs[who].timer = 4
    }

    func toggleCoffee(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
        dinahs[who].timer = 4
    }

    func toggleOutlet(_ who: Int) {
        toggleDinahActive(who)
    }

    func toggleVCR(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
        dinahs[who].timer = 4
    }

    func toggleStereos(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if dinahs[who].timer == 0 {
            dinahs[who].active = isMusicPlaying
            dinahs[who].timer = 4
        }
    }

    func toggleMicrowave(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        dinahs[who].active.toggle()
        dinahs[who].timer = 4
    }

    func triggerSwitch(_ who: Int) {
        guard hotSpots.indices.contains(who) else { return }
        hotSpots[who].stillOver = false
        handleSwitches(who)
    }

    func triggerToast(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if !dinahs[who].moving {
            if dinahs[who].active {
                dinahs[who].vVel = -dinahs[who].count
                dinahs[who].frame = 0
                dinahs[who].moving = true
                playSound(Snd.toastLaunch, 304)
            } else {
                dinahs[who].frame = dinahs[who].timer
            }
        }
    }

    func triggerOutlet(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if dinahs[who].position == 0 {
            if dinahs[who].active {
                dinahs[who].position = 1
                dinahs[who].timer = Self.kLengthOfZap
                playSound(Snd.zap, 406)
            } else {
                dinahs[who].timer = dinahs[who].count
            }
        }
    }

    func triggerDrip(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if !dinahs[who].moving, dinahs[who].timer > 7 {
            dinahs[who].timer = 7
        }
    }

    func triggerFish(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if dinahs[who].active, !dinahs[who].moving {
            dinahs[who].whole = dinahs[who].dest
            dinahs[who].moving = true
            dinahs[who].frame = 4
            playSound(Snd.fishOut, 411)
        }
    }

    func triggerDinah(_ who: Int) {
        guard who >= 0, who < dinahs.count else { return }
        if !dinahs[who].moving {
            dinahs[who].timer = Self.kStartSparkle + 1
        }
    }

    // MARK: - Dynamics per-frame handlers

    func checkDynamicCollision(_ who: Int, _ glider: Glider) {
        let dinahRect = dinahs[who].dest
        if sectGlider(glider, dinahRect, true) {
            if glider.mode == GC.gliderNormal || glider.mode == GC.gliderFaceLeft
                || glider.mode == GC.gliderFaceRight || glider.mode == GC.gliderBurning
                || glider.mode == GC.gliderGoingFoil || glider.mode == GC.gliderLosingFoil {
                if foilTotal > 0 || glider.mode == GC.gliderLosingFoil {
                    // RectUtils.c IsRectLeftOfRect
                    let offset = dinahRect.width - glider.dest.width / 2
                    if Int(dinahRect.left) < Int(glider.dest.left) + offset {
                        glider.hDesiredVel = Self.kShoveVelocity
                    } else {
                        glider.hDesiredVel = -Self.kShoveVelocity
                    }
                    if dinahs[who].vVel < 0 {
                        glider.vDesiredVel = dinahs[who].vVel
                    }
                    playSound(Snd.foilHit, 400)
                    if evenFrame, foilTotal > 0 {
                        foilTotal -= 1
                        if foilTotal <= 0 {
                            startGliderFoilLosing(glider)
                        }
                        onScoreChanged()
                    }
                } else {
                    startGliderFadingOut(glider)
                    if isGlider4Era && dinahs[who].type == ObjectWhat.outlet {
                        playSound(Snd.zap, 901)
                    } else {
                        playSound(Snd.fadeOut, 901)
                    }
                }
            }
        }
    }

    func didBandHitDynamic(_ who: Int) -> Bool {
        let dinahRect = dinahs[who].dest
        for i in bands.indices {
            let band = bands[i]
            if band.dest.bottom < dinahRect.top { continue }
            if band.dest.top > dinahRect.bottom { continue }
            if band.dest.right < dinahRect.left { continue }
            if band.dest.left > dinahRect.right { continue }
            return true
        }
        return false
    }

    func handleDynamics() {
        for i in dinahs.indices {
            if isGlider4RoomEnemy(dinahs[i].type) {
                handleGlider4Enemy(i)
                continue
            }
            if dinahs[i].isG4Native {
                handleGlider4Dynamic(i)
                continue
            }
            switch dinahs[i].type {
            case ObjectWhat.sparkle: handleSparkleObject(i)
            case ObjectWhat.toaster: handleToast(i)
            case ObjectWhat.macPlus: handleMacPlus(i)
            case ObjectWhat.tv: handleTV(i)
            case ObjectWhat.coffee: handleCoffee(i)
            case ObjectWhat.outlet: handleOutlet(i)
            case ObjectWhat.vcr: handleVCR(i)
            case ObjectWhat.stereo: handleStereo(i)
            case ObjectWhat.microwave: handleMicrowave(i)
            case ObjectWhat.balloon: handleBalloon(i)
            case ObjectWhat.copterLf, ObjectWhat.copterRt: handleCopter(i)
            case ObjectWhat.dartLf, ObjectWhat.dartRt: handleDart(i)
            case ObjectWhat.ball: handleBall(i)
            case ObjectWhat.drip: handleDrip(i)
            case ObjectWhat.fish: handleFish(i)
            default: break
            }
        }
    }

    private func handleSparkleObject(_ who: Int) {
        guard dinahs[who].active else { return }
        if dinahs[who].frame <= 0 {
            dinahs[who].timer -= 1
            if dinahs[who].timer <= 0 {
                dinahs[who].timer = randomInt(240) + 60
                dinahs[who].frame = GC.numSparkleModes
                addSparkle(dinahs[who].dest)
                playSound(Snd.mystic, 202)
            }
        } else {
            dinahs[who].frame -= 1
        }
    }

    private func handleToast(_ who: Int) {
        if dinahs[who].moving {
            if evenFrame {
                dinahs[who].frame += 1
                if dinahs[who].frame >= GC.numBreadPicts {
                    dinahs[who].frame = 0
                }
            }
            checkDynamicCollision(who, theGlider)
            dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
            dinahs[who].whole = dinahs[who].dest
            if dinahs[who].vVel > 0 {
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
            } else {
                dinahs[who].whole.bottom = Int16(Int(dinahs[who].whole.bottom) - dinahs[who].vVel)
            }
            dinahs[who].vVel += 1
            if dinahs[who].vVel > dinahs[who].count {
                addWorkRect(dinahs[who].whole)
                dinahs[who].moving = false
                dinahs[who].frame = dinahs[who].timer
                playSound(Snd.toastLand, 305)
            }
        } else {
            if dinahs[who].active {
                dinahs[who].frame -= 1
            }
            if dinahs[who].frame <= 0 {
                if dinahs[who].active {
                    dinahs[who].vVel = -dinahs[who].count
                    dinahs[who].frame = 0
                    dinahs[who].moving = true
                    playSound(Snd.toastLaunch, 304)
                } else {
                    dinahs[who].frame = dinahs[who].timer
                }
            }
        }
    }

    private func handleMacPlus(_ who: Int) {
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].active {
            if dinahs[who].timer == 1 {
                playSound(Snd.macBeep, 403)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.plusScreen2, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            } else if dinahs[who].timer == 30 {
                playSound(Snd.macOn, 401)
            }
        } else {
            if dinahs[who].timer == 1 {
                playSound(Snd.macOff, 402)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.plusScreen1, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            }
        }
    }

    private func handleTV(_ who: Int) {
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].timer == 1 {
            if dinahs[who].active {
                playSound(Snd.tvOn, 404)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.tvScreen2, destRect: dinahs[who].dest)
                }
            } else {
                playSound(Snd.tvOff, 405)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.tvScreen1, destRect: dinahs[who].dest)
                }
            }
            addBackRect(dinahs[who].dest)
        }
    }

    /// Glider 4 tea kettle: periodic exact 10-frame bursts of steam (with a
    /// hiss) matching G-PlayActive.p:2654-2667. Steam physics (-7, -7) are
    /// applied in handleInteraction() so Energize composes additively and
    /// non-flight modes are never pushed.
    private func handleGlider4Kettle(_ who: Int) {
        if dinahs[who].position > 0 {
            dinahs[who].position -= 1
            if dinahs[who].position <= 0 {
                dinahs[who].timer = max(1, dinahs[who].count)
            }
        } else {
            dinahs[who].timer -= 1
            if dinahs[who].timer <= 0 {
                dinahs[who].position = 10
                playSound(Snd.hiss, 306)
            }
        }
    }

    private func handleCoffee(_ who: Int) {
        if isGlider4Era {
            handleGlider4Kettle(who)
            return
        }
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].active {
            if dinahs[who].timer == 0 {
                dinahs[who].timer = 200 + randomInt(200)
            } else if dinahs[who].timer == 1 {
                playSound(Snd.macOn, 401)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.coffeeLight2, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            } else if dinahs[who].timer == 100 {
                playSound(Snd.coffee, 306)
                dinahs[who].timer = 200 + randomInt(200)
            }
        } else {
            if dinahs[who].timer == 1 {
                playSound(Snd.macOff, 402)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.coffeeLight1, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            }
        }
    }

    private func handleOutlet(_ who: Int) {
        if dinahs[who].position != 0 {
            dinahs[who].timer -= 1
            checkDynamicCollision(who, theGlider)
            if dinahs[who].timer <= 0 {
                dinahs[who].frame = 0
                dinahs[who].position = 0
                dinahs[who].timer = dinahs[who].count
            } else {
                if dinahs[who].timer % 5 == 0 {
                    playSound(Snd.zap, 406)
                }
                dinahs[who].frame += 1
                if dinahs[who].frame >= GC.numOutletPicts {
                    dinahs[who].frame = 1
                }
            }
            if dinahs[who].position != 0 || dinahs[who].hVel > 0 {
                // Glider 4 drew its spark frames with CopyMask (the frames
                // are non-rectangular); PRO copies its frames opaquely.
                var sheet = sprites.image(GC.appliancePictID)
                if rt.outletFrames != nil {
                    sheet = sprites.maskedSheet(GC.appliancePictID)
                }
                if let sheet {
                    workMap.copyBits(from: sheet, srcRect: (rt.outletFrames ?? SrcRects.outletSrc)[dinahs[who].frame], destRect: dinahs[who].dest)
                }
            } else {
                workMap.paintRect(dinahs[who].dest)
            }
            // Restore the background beneath the sparks next frame so the
            // last spark frame doesn't linger once the zap ends.
            addBackRect(dinahs[who].dest)
        } else {
            if dinahs[who].active {
                dinahs[who].timer -= 1
            }
            if dinahs[who].timer <= 0 {
                if dinahs[who].active {
                    dinahs[who].position = 1
                    dinahs[who].timer = Self.kLengthOfZap
                    playSound(Snd.zap, 406)
                } else {
                    dinahs[who].timer = dinahs[who].count
                }
            }
        }
    }

    private func handleVCR(_ who: Int) {
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].active {
            if dinahs[who].timer == 0 {
                dinahs[who].timer = 115
            } else if dinahs[who].timer == 5 {
                playSound(Snd.macOn, 401)
            } else if dinahs[who].timer == 1 {
                playSound(Snd.vcr, 303)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.vcrTime2, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            } else if dinahs[who].timer == 100 {
                dinahs[who].timer = 115
                dinahs[who].frame = 1 - dinahs[who].frame
            } else if dinahs[who].timer == 101 {
                let src: QDRect
                if dinahs[who].frame == 0 {
                    src = SrcRects.vcrTime2
                } else {
                    src = SrcRects.vcrTime1
                }
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: src, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            }
        } else {
            if dinahs[who].timer == 1 {
                playSound(Snd.macOff, 402)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.vcrTime1, destRect: dinahs[who].dest)
                }
                addBackRect(dinahs[who].dest)
            }
        }
    }

    private func handleStereo(_ who: Int) {
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].timer == 0 {
            onStereoToggled(dinahs[who].active)
        }
        if dinahs[who].timer == 1 {
            if dinahs[who].active {
                playSound(Snd.macOn, 401)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.stereoLight2, destRect: dinahs[who].dest)
                }
            } else {
                playSound(Snd.macOff, 402)
                if let sheet = sprites.image(GC.appliancePictID) {
                    backMap.copyBits(from: sheet, srcRect: SrcRects.stereoLight1, destRect: dinahs[who].dest)
                }
            }
            addBackRect(dinahs[who].dest)
        }
    }

    private func handleMicrowave(_ who: Int) {
        guard dinahs[who].timer > 0 else { return }
        dinahs[who].timer -= 1
        if dinahs[who].timer == 1 {
            let src: QDRect
            let snd: Int
            if dinahs[who].active {
                src = SrcRects.microOn
                snd = Snd.macOn
            } else {
                src = SrcRects.microOff
                snd = Snd.macOff
            }
            playSound(snd, 401)
            if let sheet = sprites.image(GC.appliancePictID) {
                var dest = dinahs[who].dest
                dest.right = Int16(clamping: Int(dest.left) + 16)
                for _ in 0..<3 {
                    backMap.copyBits(from: sheet, srcRect: src, destRect: dest)
                    dest.offset(dh: 16, dv: 0)
                }
            }
            addBackRect(dinahs[who].dest)
        }
    }

    private func handleBalloon(_ who: Int) {
        if dinahs[who].moving {
            if dinahs[who].vVel < 0 {
                if evenFrame {
                    dinahs[who].frame += 1
                    if dinahs[who].frame >= 6 {
                        dinahs[who].frame = 0
                    }
                }
                checkDynamicCollision(who, theGlider)
                if !bands.isEmpty, didBandHitDynamic(who) {
                    dinahs[who].frame = 6
                    dinahs[who].vVel = Self.kEnemyDropSpeed
                    playSound(Snd.pop, 407)
                    if isGlider4Era {
                        // Shot hazards pay 100 x (3 - kind): balloons 100.
                        theScore += 100
                        onScoreChanged()
                    }
                } else {
                    dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
                    dinahs[who].whole = dinahs[who].dest
                    dinahs[who].whole.bottom = Int16(Int(dinahs[who].whole.bottom) - dinahs[who].vVel)
                }
            } else {
                if evenFrame {
                    dinahs[who].frame += 1
                    if dinahs[who].frame >= 8 {
                        dinahs[who].frame = 6
                    }
                }
                dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
            }

            if Int(dinahs[who].dest.top) <= Self.kBalloonStop || Int(dinahs[who].dest.bottom) >= Self.kBalloonStart {
                addWorkRect(dinahs[who].whole)
                if !isGlider4Era {  // G4 hazards appear/vanish silently
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyOut, 409)
                }
                dinahs[who].moving = false
                dinahs[who].vVel = isGlider4Era ? Self.kG4BalloonRise : -2
                dinahs[who].timer = dinahs[who].count
                if isGlider4Era {
                    // ResetAnimate: left := Randomize(400) + 50
                    let width = dinahs[who].dest.width
                    dinahs[who].dest.left = Int16(randomInt(400) + 50)
                    dinahs[who].dest.right = Int16(Int(dinahs[who].dest.left) + width)
                }
                dinahs[who].dest.bottom = Int16(Self.kBalloonStart)
                dinahs[who].dest.top = Int16(Self.kBalloonStart - SrcRects.balloonSrc[0].height)
                dinahs[who].whole = dinahs[who].dest
            }
        } else {
            if dinahs[who].active {
                dinahs[who].timer -= 1
                if dinahs[who].timer <= 0 {
                    dinahs[who].moving = true
                    if dinahs[who].count < Self.kStartSparkle, !isGlider4Era {
                        addSparkle(dinahs[who].dest)
                        playSound(Snd.enemyIn, 408)
                    }
                } else if dinahs[who].timer == Self.kStartSparkle, !isGlider4Era {
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyIn, 408)
                }
            }
        }
    }

    private func handleCopter(_ who: Int) {
        if dinahs[who].moving {
            if dinahs[who].hVel != 0 {
                dinahs[who].frame += 1
                if dinahs[who].frame >= 8 {
                    dinahs[who].frame = 0
                }
                checkDynamicCollision(who, theGlider)
                if !bands.isEmpty, didBandHitDynamic(who) {
                    dinahs[who].frame = 8
                    dinahs[who].hVel = 0
                    dinahs[who].vVel = Self.kEnemyDropSpeed
                    playSound(Snd.paperCrunch, 410)
                    if isGlider4Era {
                        // Shot hazards pay 100 x (3 - kind): copters 200.
                        theScore += 200
                        onScoreChanged()
                    }
                } else {
                    dinahs[who].dest.offset(dh: dinahs[who].hVel, dv: dinahs[who].vVel)
                    dinahs[who].whole = dinahs[who].dest
                    dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                    if dinahs[who].hVel < 0 {
                        dinahs[who].whole.right = Int16(Int(dinahs[who].whole.right) - dinahs[who].hVel)
                    } else {
                        dinahs[who].whole.left = Int16(Int(dinahs[who].whole.left) - dinahs[who].hVel)
                    }
                }
            } else {
                dinahs[who].frame += 1
                if dinahs[who].frame >= 10 {
                    dinahs[who].frame = 8
                }
                dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
            }

            if Int(dinahs[who].dest.top) <= Self.kCopterStart || Int(dinahs[who].dest.bottom) >= Self.kCopterStop {
                addWorkRect(dinahs[who].whole)
                if !isGlider4Era {  // G4 hazards appear/vanish silently
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyOut, 409)
                }
                dinahs[who].moving = false
                dinahs[who].vVel = 2
                dinahs[who].hVel = dinahs[who].type == ObjectWhat.copterLf ? -copterDrift : copterDrift
                dinahs[who].timer = dinahs[who].count
                if isGlider4Era {
                    // ResetAnimate: left := Randomize(256) + 256
                    dinahs[who].position = randomInt(256) + 256
                }
                dinahs[who].dest.top = Int16(Self.kCopterStart)
                dinahs[who].dest.bottom = Int16(Self.kCopterStart + SrcRects.copterSrc[0].height)
                dinahs[who].dest.left = Int16(dinahs[who].position)
                dinahs[who].dest.right = Int16(dinahs[who].position + 32)
                dinahs[who].whole = dinahs[who].dest
            }
        } else {
            if dinahs[who].active {
                dinahs[who].timer -= 1
                if dinahs[who].timer <= 0 {
                    dinahs[who].moving = true
                    if dinahs[who].count < Self.kStartSparkle, !isGlider4Era {
                        addSparkle(dinahs[who].dest)
                        playSound(Snd.enemyIn, 408)
                    }
                } else if dinahs[who].timer == Self.kStartSparkle, !isGlider4Era {
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyIn, 408)
                }
            }
        }
    }

    private func handleDart(_ who: Int) {
        if dinahs[who].moving {
            if dinahs[who].hVel != 0 {
                checkDynamicCollision(who, theGlider)
                if !bands.isEmpty, didBandHitDynamic(who) {
                    dinahs[who].frame = dinahs[who].type == ObjectWhat.dartLf ? 1 : 3
                    dinahs[who].hVel = 0
                    dinahs[who].vVel = Self.kEnemyDropSpeed
                    playSound(Snd.paperCrunch, 410)
                    if isGlider4Era {
                        // Shot hazards pay 100 x (3 - kind): darts 300.
                        theScore += 300
                        onScoreChanged()
                    }
                } else {
                    dinahs[who].dest.offset(dh: dinahs[who].hVel, dv: dinahs[who].vVel)
                    dinahs[who].whole = dinahs[who].dest
                    dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                    if dinahs[who].hVel < 0 {
                        dinahs[who].whole.right = Int16(Int(dinahs[who].whole.right) - dinahs[who].hVel)
                    } else {
                        dinahs[who].whole.left = Int16(Int(dinahs[who].whole.left) - dinahs[who].hVel)
                    }
                }
            } else {
                dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
            }

            if Int(dinahs[who].dest.left) <= 0 || Int(dinahs[who].dest.right) >= GC.roomWide
                || Int(dinahs[who].dest.bottom) >= Self.kDartStop {
                addWorkRect(dinahs[who].whole)
                if !isGlider4Era {  // G4 hazards appear/vanish silently
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyOut, 409)
                }
                dinahs[who].moving = false
                dinahs[who].vVel = dartSink
                if dinahs[who].type == ObjectWhat.dartLf {
                    dinahs[who].frame = 0
                    dinahs[who].hVel = -dartSpeed
                    dinahs[who].dest.right = Int16(GC.roomWide)
                    dinahs[who].dest.left = Int16(GC.roomWide - SrcRects.dartSrc[0].width)
                } else {
                    dinahs[who].frame = 2
                    dinahs[who].hVel = dartSpeed
                    dinahs[who].dest.left = 0
                    dinahs[who].dest.right = Int16(SrcRects.dartSrc[0].width)
                }
                dinahs[who].timer = dinahs[who].count
                if isGlider4Era {
                    // ResetAnimate: top := Randomize(150)
                    dinahs[who].position = randomInt(150)
                }
                dinahs[who].dest.top = Int16(dinahs[who].position)
                dinahs[who].dest.bottom = Int16(dinahs[who].position + SrcRects.dartSrc[0].height)
                dinahs[who].whole = dinahs[who].dest
            }
        } else {
            if dinahs[who].active {
                dinahs[who].timer -= 1
                if dinahs[who].timer <= 0 {
                    dinahs[who].moving = true
                    if dinahs[who].count < Self.kStartSparkle, !isGlider4Era {
                        addSparkle(dinahs[who].dest)
                        playSound(Snd.enemyIn, 408)
                    }
                } else if dinahs[who].timer == Self.kStartSparkle, !isGlider4Era {
                    addSparkle(dinahs[who].dest)
                    playSound(Snd.enemyIn, 408)
                }
            }
        }
    }

    private func handleBall(_ who: Int) {
        checkDynamicCollision(who, theGlider)
        if dinahs[who].moving {
            dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
            if Int(dinahs[who].dest.bottom) >= dinahs[who].position {
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                dinahs[who].whole.bottom = Int16(dinahs[who].position)
                dinahs[who].dest.bottom = Int16(dinahs[who].position)
                dinahs[who].dest.top = Int16(dinahs[who].position - 32)
                if dinahs[who].active {
                    dinahs[who].vVel = dinahs[who].count
                } else {
                    dinahs[who].vVel = -((dinahs[who].vVel * 3) / 4)
                    if dinahs[who].vVel == 0 {
                        dinahs[who].moving = false
                    }
                }
                if Int(dinahs[who].whole.bottom) < Int(dinahs[who].dest.bottom) {
                    dinahs[who].whole.bottom = dinahs[who].dest.bottom
                }
                playSound(Snd.bounce, 307)
                if dinahs[who].moving {
                    dinahs[who].frame = 1
                }
            } else {
                dinahs[who].whole = dinahs[who].dest
                if dinahs[who].vVel > 0 {
                    dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                } else {
                    dinahs[who].whole.bottom = Int16(Int(dinahs[who].whole.bottom) - dinahs[who].vVel)
                }
                if evenFrame {
                    dinahs[who].vVel += 1
                }
                dinahs[who].frame = 0
            }
        } else {
            if dinahs[who].active {
                dinahs[who].vVel = dinahs[who].count
                dinahs[who].moving = true
                evenFrame = true
            }
        }
    }

    private func handleDrip(_ who: Int) {
        if dinahs[who].moving {
            if evenFrame {
                dinahs[who].frame = 9 - dinahs[who].frame
            }
            checkDynamicCollision(who, theGlider)
            dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
            if Int(dinahs[who].dest.bottom) >= dinahs[who].position {
                addWorkRect(dinahs[who].whole)
                dinahs[who].dest.top = Int16(dinahs[who].hVel)
                dinahs[who].dest.bottom = Int16(dinahs[who].hVel + 12)
                playSound(Snd.drop, 309)
                dinahs[who].vVel = 0
                dinahs[who].timer = dinahs[who].count
                dinahs[who].frame = 3
                dinahs[who].moving = false
            } else {
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                if evenFrame {
                    dinahs[who].vVel += 1
                }
            }
        } else {
            if dinahs[who].active {
                dinahs[who].timer -= 1
                if dinahs[who].timer == 6 {
                    dinahs[who].frame = 0
                } else if dinahs[who].timer == 4 {
                    dinahs[who].frame = 1
                } else if dinahs[who].timer == 2 {
                    dinahs[who].frame = 2
                } else if dinahs[who].timer <= 0 {
                    dinahs[who].dest.offset(dh: 0, dv: 3)
                    dinahs[who].whole = dinahs[who].dest
                    dinahs[who].moving = true
                    dinahs[who].frame = 4
                    playSound(Snd.drip, 308)
                }
            }
        }
    }

    private func handleFish(_ who: Int) {
        if dinahs[who].moving {
            if dinahs[who].vVel >= 0, dinahs[who].frame < 7 {
                dinahs[who].frame += 1
            }
            checkDynamicCollision(who, theGlider)
            dinahs[who].dest.offset(dh: 0, dv: dinahs[who].vVel)
            if Int(dinahs[who].dest.bottom) >= dinahs[who].position {
                addWorkRect(dinahs[who].whole)
                dinahs[who].dest.bottom = Int16(dinahs[who].position)
                dinahs[who].dest.top = Int16(dinahs[who].position - 16)
                dinahs[who].whole = dinahs[who].dest
                dinahs[who].whole.top -= 2
                playSound(Snd.drop, 309)
                dinahs[who].vVel = dinahs[who].count
                dinahs[who].timer = dinahs[who].hVel
                dinahs[who].frame = 0
                dinahs[who].moving = false
                playSound(Snd.fishIn, 412)
            } else {
                dinahs[who].whole = dinahs[who].dest
                if dinahs[who].vVel > 0 {
                    dinahs[who].whole.top = Int16(Int(dinahs[who].whole.top) - dinahs[who].vVel)
                } else {
                    dinahs[who].whole.bottom = Int16(Int(dinahs[who].whole.bottom) - dinahs[who].vVel)
                }
                if evenFrame {
                    dinahs[who].vVel += 1
                }
            }
        } else {
            dinahs[who].whole = dinahs[who].dest
            if (dinahs[who].timer & 0x0003) == 0x0003 {
                dinahs[who].frame += 1
                if dinahs[who].frame > 3 {
                    dinahs[who].frame = 0
                }
                if dinahs[who].frame == 1 || dinahs[who].frame == 2 {
                    dinahs[who].dest.offset(dh: 0, dv: 1)
                    dinahs[who].whole.bottom += 1
                } else {
                    dinahs[who].dest.offset(dh: 0, dv: -1)
                    dinahs[who].whole.top -= 1
                }
            }
            if dinahs[who].active {
                dinahs[who].timer -= 1
                if dinahs[who].timer <= 0 {
                    dinahs[who].whole = dinahs[who].dest
                    dinahs[who].moving = true
                    dinahs[who].frame = 4
                    playSound(Snd.fishOut, 411)
                }
            }
        }
    }

    // MARK: - Rubber bands (RubberBands.c)

    private static let kRubberBandVelocity = 20
    private static let kGlider4BandVelocity = 16
    private static let kBandFallCount = 4
    private static let kKillBandMode = -1

    func addBand(_ glider: Glider, h: Int, v: Int, facingRight: Bool) -> Bool {
        if isGlider4Era {
            return addGlider4Band(glider, facingRight: facingRight)
        }
        guard bands.count < GC.maxRubberBands else { return false }
        var band = BandState()
        band.mode = 0
        band.count = 0
        band.vVel = glider.tipped ? -2 : 0
        band.dest = QDRect(top: Int16(v - 3), left: Int16(h - 8), bottom: Int16(v + 3), right: Int16(h + 8))
        if !facingRight {
            band.dest.offset(dh: -32, dv: 0)
            band.hVel = -Self.kRubberBandVelocity
        } else {
            band.dest.offset(dh: 32, dv: 0)
            band.hVel = Self.kRubberBandVelocity
        }
        glider.hVel -= band.hVel / 2
        bands.append(band)
        playSound(Snd.fireBand, 301)
        return true
    }

    /// Glider 4's FireBand: one band in the air at a time, launched from the
    /// nose at a flat 16 px per frame with no drop, no recoil and no bounce.
    private func addGlider4Band(_ glider: Glider, facingRight: Bool) -> Bool {
        guard bands.isEmpty else { return false }
        var band = BandState()
        band.mode = 0
        band.count = 0
        band.vVel = 0
        let top = Int(glider.dest.top) + 6
        var left = Int(glider.dest.left) - 16
        band.hVel = -Self.kGlider4BandVelocity
        if facingRight {
            left = Int(glider.dest.right)
            band.hVel = Self.kGlider4BandVelocity
        }
        band.dest = QDRect(top: Int16(top), left: Int16(left),
                           bottom: Int16(top + 6), right: Int16(left + 16))
        bands.append(band)
        playSound(Snd.fireBand, 301)
        return true
    }

    func killAllBands() {
        bands.removeAll()
    }

    func handleBands() {
        guard !bands.isEmpty else { return }
        for i in bands.indices {
            bands[i].mode += 1
            if bands[i].mode > 2 {
                bands[i].mode = 0
            }
            if !isGlider4Era {
                bands[i].count += 1
                if bands[i].count >= Self.kBandFallCount {
                    bands[i].vVel += 1
                    bands[i].count = 0
                }
            }
            addWorkRect(bands[i].dest)
            bands[i].dest.offset(dh: bands[i].hVel, dv: bands[i].vVel)
            if isGlider4Era {
                checkGlider4BandCollision(i)
            } else {
                checkBandCollision(i)
            }
        }
        bands.removeAll { $0.mode == Self.kKillBandMode }
    }

    /// Glider 4's HandleBand only ever tests the band against the room's
    /// animated hazards; it
    /// flies straight through furniture, walls and the glider itself and is
    /// retired once it leaves the screen.
    private func checkGlider4BandCollision(_ who: Int) {
        hitGlider4Enemies(with: bands[who].dest)
        if Int(bands[who].dest.left) > GC.roomWide || Int(bands[who].dest.left) < -16 {
            bands[who].mode = Self.kKillBandMode
        }
    }

    private func checkBandCollision(_ who: Int) {
        var nothingCollided = true

        if leftThresh == GC.leftWallLimit, Int(bands[who].dest.left) < GC.leftWallLimit {
            if bands[who].hVel < 0 {
                bands[who].hVel = -bands[who].hVel
            }
            bands[who].dest.left = Int16(GC.leftWallLimit)
            bands[who].dest.right = Int16(GC.leftWallLimit + 16)
            playSound(Snd.bandRebound, 102)
        } else if rightThresh == GC.rightWallLimit, Int(bands[who].dest.right) > GC.rightWallLimit {
            if bands[who].hVel > 0 {
                bands[who].hVel = -bands[who].hVel
            }
            bands[who].dest.right = Int16(GC.rightWallLimit)
            bands[who].dest.left = Int16(GC.rightWallLimit - 16)
            playSound(Snd.bandRebound, 102)
        }

        for i in hotSpots.indices where hotSpots[i].isOn {
            let action = hotSpots[i].action
            guard action == GC.dissolveIt || action == GC.rewardIt || action == GC.switchIt
                    || action == GC.triggerIt || action == GC.bounceIt else { continue }

            var collided = true
            if bands[who].dest.bottom < hotSpots[i].bounds.top {
                collided = false
            } else if bands[who].dest.top > hotSpots[i].bounds.bottom {
                collided = false
            } else if bands[who].dest.right < hotSpots[i].bounds.left {
                collided = false
            } else if bands[who].dest.left > hotSpots[i].bounds.right {
                collided = false
            }

            if collided {
                nothingCollided = false
                if bandHitLast != i {
                    bandHitLast = i
                    if action == GC.dissolveIt || action == GC.bounceIt {
                        if bands[who].hVel > 0 {
                            if Int(bands[who].dest.right) - bands[who].hVel < Int(hotSpots[i].bounds.left) {
                                bands[who].hVel = -bands[who].hVel
                                bands[who].dest.right = hotSpots[i].bounds.left
                                bands[who].dest.left = Int16(Int(bands[who].dest.right) - 16)
                            } else {
                                bands[who].mode = Self.kKillBandMode
                            }
                        } else {
                            if Int(bands[who].dest.left) - bands[who].hVel > Int(hotSpots[i].bounds.right) {
                                bands[who].hVel = -bands[who].hVel
                                bands[who].dest.left = hotSpots[i].bounds.right
                                bands[who].dest.right = Int16(Int(bands[who].dest.left) + 16)
                            } else {
                                bands[who].mode = Self.kKillBandMode
                            }
                        }
                        playSound(Snd.bandRebound, 102)
                        break
                    } else if action == GC.rewardIt {
                        let whoLinked = hotSpots[i].who
                        if let obj = masterObjects[whoLinked].theObject,
                           obj.what == ObjectWhat.greaseRt || obj.what == ObjectWhat.greaseLf {
                            if setObjectState(room: thisRoomNumber, object: masterObjects[whoLinked].objectNum, action: 0, local: whoLinked) {
                                spillGrease(who: masterObjects[whoLinked].dynaNum, index: masterObjects[whoLinked].hotNum)
                            }
                            hotSpots[i].isOn = false
                        }
                    } else if action == GC.switchIt {
                        handleSwitches(i)
                    } else if action == GC.triggerIt {
                        armTrigger(i)
                    }
                }
            }
        }

        if nothingCollided {
            bandHitLast = -1
        }

        if bands[who].hVel != 0 {
            var collided = true
            if bands[who].dest.bottom < theGlider.dest.top {
                collided = false
            } else if bands[who].dest.top > theGlider.dest.bottom {
                collided = false
            } else if bands[who].dest.right < theGlider.dest.left {
                collided = false
            } else if bands[who].dest.left > theGlider.dest.right {
                collided = false
            }
            if collided {
                theGlider.hVel += bands[who].hVel / 2
                bands[who].hVel = 0
                playSound(Snd.hitWall, 100)
            }
        }

        if Int(bands[who].dest.left) < GC.leftWallLimit || Int(bands[who].dest.right) > GC.rightWallLimit {
            bands[who].mode = Self.kKillBandMode
        } else if Int(bands[who].dest.bottom) > GC.floorLimit {
            bands[who].mode = Self.kKillBandMode
        }
    }

    // MARK: - Grease (Grease.c)

    @discardableResult
    func addGrease(where_: Int, who: Int, h: Int, v: Int, distance: Int, isRight: Bool) -> Int {
        guard grease.count < GC.maxGrease else { return -1 }
        var frameHeight = 27
        if isGlider4Era {
            frameHeight = 29
        }
        var src = QDRect(x: h, y: v, width: 32, height: frameHeight)
        let bounds = QDRect(x: 0, y: 0, width: 32, height: frameHeight * 4)
        let savedNum = backUpToSavedMap(bounds, where_: where_, who: who)
        guard savedNum != -1 else { return -1 }
        backupGrease(&src, index: savedNum, isRight: isRight, frameHeight: frameHeight)
        if !isGlider4Era {
            if isRight {
                src.offset(dh: -8, dv: 0)
            } else {
                src.offset(dh: 8, dv: 0)
            }
        }
        var g = GreaseState()
        g.who = who
        g.where_ = where_
        g.dest = src
        g.mapNum = savedNum
        g.mode = 0  // idle
        g.frame = -1
        g.isRight = isRight
        if isRight {
            if isGlider4Era {
                g.start = Int(src.right)
            } else {
                g.start = Int(src.right) + 4
            }
            g.stop = Int(src.right) + distance
        } else {
            if isGlider4Era {
                g.start = Int(src.left)
            } else {
                g.start = Int(src.left) - 4
            }
            g.stop = Int(src.left) - distance
        }
        grease.append(g)
        return grease.count - 1
    }

    func backupGrease(_ src: inout QDRect, index: Int, isRight: Bool, frameHeight: Int) {
        guard let map = savedMaps[safe: index]?.map,
              let bonusSheet = sprites.maskedSheet(GC.bonusPictID) else { return }
        var dest = QDRect(x: 0, y: 0, width: 32, height: frameHeight)
        for i in 0..<4 {
            map.copyBits(from: backMap, srcRect: src, destRect: dest)
            var frameSrc: QDRect
            if isGlider4Era {
                frameSrc = SrcRects.glider4GreaseSrc[i]
            } else if isRight {
                frameSrc = SrcRects.greaseSrcRt[i]
            } else {
                frameSrc = SrcRects.greaseSrcLf[i]
            }
            map.copyBits(from: bonusSheet, srcRect: frameSrc, destRect: dest)
            if !isGlider4Era {
                if isRight {
                    src.offset(dh: 2, dv: 0)
                } else {
                    src.offset(dh: -2, dv: 0)
                }
            }
            dest.offset(dh: 0, dv: frameHeight)
        }
    }

    func spillGrease(who: Int, index: Int) {
        guard who >= 0, who < grease.count else { return }
        if grease[who].mode == 0 {
            grease[who].mode = 1  // falling
            grease[who].hotNum = index
            playSound(Snd.greaseSpill, 806)
        }
    }

    func redrawGlider4GreaseCan(_ can: GreaseState, visible: Bool) {
        var rect = can.dest
        backupGrease(&rect, index: can.mapNum, isRight: can.isRight, frameHeight: 29)
        guard visible, let map = savedMaps[safe: can.mapNum]?.map else { return }
        let src = QDRect(x: 0, y: max(0, can.frame) * 29, width: 32, height: 29)
        backMap.copyBits(from: map, srcRect: src, destRect: can.dest)
    }

    func handleGrease() {
        guard !grease.isEmpty else { return }
        let visible = !isGlider4Era || numLights > 0
        for i in grease.indices {
            if grease[i].mode == 1 {  // falling
                grease[i].frame += 1
                if isGlider4Era, grease[i].frame == 0,
                   grease[i].hotNum >= 0, grease[i].hotNum < hotSpots.count {
                    hotSpots[grease[i].hotNum].action = GC.slideIt
                    hotSpots[grease[i].hotNum].isOn = true
                    let dest = grease[i].dest
                    hotSpots[grease[i].hotNum].bounds = QDRect(
                        top: Int16(Int(dest.bottom) - 5), left: dest.right,
                        bottom: dest.bottom, right: dest.right)
                }
                if grease[i].frame >= 3 {
                    grease[i].frame = 3
                    grease[i].mode = 2  // spreading
                    if grease[i].hotNum >= 0, grease[i].hotNum < hotSpots.count {
                        hotSpots[grease[i].hotNum].action = GC.slideIt
                        hotSpots[grease[i].hotNum].isOn = true
                        if !isGlider4Era {
                            var src: QDRect
                            if grease[i].isRight {
                                src = QDRect(top: -2, left: 0, bottom: 0, right: 2)
                            } else {
                                src = QDRect(top: -2, left: -2, bottom: 0, right: 0)
                            }
                            src.offset(dh: grease[i].start, dv: Int(grease[i].dest.bottom))
                            hotSpots[grease[i].hotNum].bounds = src
                        }
                    }
                }
                if visible, let map = savedMaps[safe: grease[i].mapNum]?.map {
                    var frameHeight = 27
                    if isGlider4Era {
                        frameHeight = 29
                    }
                    let src = QDRect(x: 0, y: grease[i].frame * frameHeight, width: 32, height: frameHeight)
                    workMap.copyBits(from: map, srcRect: src, destRect: grease[i].dest)
                    backMap.copyBits(from: map, srcRect: src, destRect: grease[i].dest)
                }
                if !isGlider4Era {
                    if grease[i].isRight {
                        grease[i].dest.offset(dh: 2, dv: 0)
                    } else {
                        grease[i].dest.offset(dh: -2, dv: 0)
                    }
                }
            } else if grease[i].mode == 2 {  // spreading
                var spreadStep = 2
                if isGlider4Era {
                    spreadStep = 1
                }
                var src: QDRect
                if grease[i].isRight {
                    src = QDRect(top: -2, left: 0, bottom: 0, right: Int16(spreadStep))
                    src.offset(dh: grease[i].start, dv: Int(grease[i].dest.bottom))
                    grease[i].start += spreadStep
                    if grease[i].hotNum >= 0, grease[i].hotNum < hotSpots.count {
                        hotSpots[grease[i].hotNum].bounds.right += Int16(spreadStep)
                    }
                } else {
                    src = QDRect(top: -2, left: Int16(-spreadStep), bottom: 0, right: 0)
                    src.offset(dh: grease[i].start, dv: Int(grease[i].dest.bottom))
                    grease[i].start -= spreadStep
                    if grease[i].hotNum >= 0, grease[i].hotNum < hotSpots.count {
                        hotSpots[grease[i].hotNum].bounds.left -= Int16(spreadStep)
                    }
                }
                if visible {
                    backMap.paintRect(src)
                    workMap.paintRect(src)
                }

                if grease[i].isRight {
                    if grease[i].start >= grease[i].stop {
                        grease[i].mode = 3
                    }
                } else {
                    if grease[i].start <= grease[i].stop {
                        grease[i].mode = 3
                    }
                }
            }
        }
    }

    func redrawAllGrease() {
        guard !grease.isEmpty, !isGlider4Era || numLights > 0 else { return }
        for g in grease {
            guard g.hotNum >= 0, g.hotNum < hotSpots.count else { continue }
            var src = hotSpots[g.hotNum].bounds
            if isGlider4Era {
                src.top = Int16(Int(src.bottom) - 2)
            }
            let expectedHeight = 2
            if g.where_ == thisRoomNumber, src.height == expectedHeight, g.mode != 0 {
                backMap.paintRect(src)
                workMap.paintRect(src)
            }
        }
    }

    // MARK: - Triggers (Triggers.c)

    func armTrigger(_ hotIndex: Int) {
        if hotSpots[hotIndex].stillOver {
            return
        }
        if let slot = triggers.firstIndex(where: { !$0.armed }) {
            let whoLinked = hotSpots[hotIndex].who
            triggers[slot].room = masterObjects[whoLinked].roomLink
            triggers[slot].object = masterObjects[whoLinked].objectLink
            triggers[slot].index = whoLinked
            var delay = 0
            if let obj = masterObjects[whoLinked].theObject,
               case let .switchObj(_, d, _, _, _) = obj.data {
                delay = Int(d)
            }
            triggers[slot].timer = delay * 3
            triggers[slot].armed = true
        }
        hotSpots[hotIndex].stillOver = true
    }

    func zeroTriggers() {
        for i in triggers.indices {
            triggers[i].armed = false
        }
    }

    func handleTriggers() {
        for i in triggers.indices where triggers[i].armed {
            triggers[i].timer -= 1
            if triggers[i].timer <= 0 {
                triggers[i].timer = 0
                triggers[i].armed = false
                fireTrigger(i)
            }
        }
    }

    private func fireTrigger(_ index: Int) {
        let triggerIs = triggers[index].index
        guard triggerIs >= 0, triggerIs < masterObjects.count else { return }
        let triggeredIs = masterObjects[triggerIs].localLink
        if triggeredIs == -1 {
            // Remote-room trigger (Triggers.c:174-193): safely handle remote
            // grease without indexing masterObjects[-1] or calling spillGrease.
            let targetRoom = triggers[index].room
            let targetObject = triggers[index].object
            guard targetRoom >= 0, targetRoom < rt.numberOfRooms,
                  targetObject >= 0, targetObject < GC.maxRoomObs,
                  let remoteObj = rt.house.rooms[targetRoom].objects[targetObject] else { return }
            if remoteObj.what == ObjectWhat.greaseRt || remoteObj.what == ObjectWhat.greaseLf {
                setObjectState(room: targetRoom, object: targetObject, action: GC.forceOn, local: -1)
            }
            return
        }
        guard triggeredIs >= 0, triggeredIs < masterObjects.count,
              let obj = masterObjects[triggeredIs].theObject else { return }

        switch obj.what {
        case ObjectWhat.greaseRt, ObjectWhat.greaseLf:
            if setObjectState(room: triggers[index].room, object: triggers[index].object, action: GC.forceOn, local: triggeredIs) {
                spillGrease(who: masterObjects[triggeredIs].dynaNum, index: masterObjects[triggeredIs].hotNum)
            }
        case ObjectWhat.lightSwitch, ObjectWhat.machineSwitch, ObjectWhat.thermostat,
             ObjectWhat.powerSwitch, ObjectWhat.knifeSwitch, ObjectWhat.invisSwitch:
            triggerSwitch(masterObjects[triggeredIs].dynaNum)
        case ObjectWhat.soundTrigger:
            if playCustomSound != nil {
                triggerSoundObject(obj)
            } else {
                playSound(Snd.chord, 302)
            }
        case ObjectWhat.toaster:
            triggerToast(masterObjects[triggeredIs].dynaNum)
        case ObjectWhat.guitar:
            playSound(Snd.chord, 302)
        case ObjectWhat.coffee:
            playSound(Snd.coffee, 306)
        case ObjectWhat.outlet:
            triggerOutlet(masterObjects[triggeredIs].dynaNum)
        case ObjectWhat.drip:
            triggerDrip(masterObjects[triggeredIs].dynaNum)
        case ObjectWhat.fish:
            triggerFish(masterObjects[triggeredIs].dynaNum)
        case ObjectWhat.balloon, ObjectWhat.copterLf, ObjectWhat.copterRt,
             ObjectWhat.dartLf, ObjectWhat.dartRt:
            triggerDinah(masterObjects[triggeredIs].dynaNum)
        default:
            break
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
