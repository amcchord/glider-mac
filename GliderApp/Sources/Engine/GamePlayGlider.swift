import Foundation

/// Glider modes and physics - ported from Modes.c and Player.c.
extension GamePlay {
    // MARK: - Mode flagging (Modes.c)

    func gliderSrcRect(_ index: Int) -> QDRect {
        SrcRects.gliderSrc[max(0, min(SrcRects.gliderSrc.count - 1, index))]
    }

    func setGliderFrame(_ glider: Glider, _ index: Int) {
        glider.src = gliderSrcRect(index)
        glider.mask = glider.src
    }

    func startGliderFadingIn(_ glider: Glider) {
        if foilTotal <= 0 {
            showFoil = false
        }
        glider.mode = GC.gliderFadingIn
        glider.whole = glider.dest
        glider.frame = 0
        glider.dontDraw = false
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
    }

    func startGliderTransportingIn(_ glider: Glider) {
        if foilTotal <= 0 {
            showFoil = false
        }
        glider.mode = GC.gliderTransportingIn
        glider.whole = glider.dest
        glider.frame = 0
        glider.dontDraw = false
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
    }

    func startGliderFadingOut(_ glider: Glider) {
        if glider.mode == GC.gliderFadingOut {
            return
        }
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        if glider.dest.height > GC.gliderHigh {
            glider.dest.right = Int16(Int(glider.dest.left) + GC.gliderWide)
            glider.dest.top = Int16(Int(glider.dest.bottom) - GC.gliderHigh)
        }
        glider.mode = GC.gliderFadingOut
        glider.whole = glider.dest
        glider.frame = GC.lastFadeSequence - 1
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
    }

    func startGliderGoingUpStairs(_ glider: Glider) {
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        if glider.mode == GC.gliderBurning {
            glider.frame = GC.wasBurning
        } else {
            glider.frame = 0
        }
        glider.mode = GC.gliderGoingUp
    }

    func startGliderGoingDownStairs(_ glider: Glider) {
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        if glider.mode == GC.gliderBurning {
            glider.frame = GC.wasBurning
        } else {
            glider.frame = 0
        }
        glider.mode = GC.gliderGoingDown
        rightClip = upStairsRightEdge()
    }

    func startGliderMailingIn(_ glider: Glider, bounds: QDRect, who: HotSpot) {
        let whoLinked = who.who
        let targetRoom = masterObjects[whoLinked].roomLink
        let objLinked = masterObjects[whoLinked].objectLink
        guard isValidTransportTarget(room: targetRoom, object: objLinked),
              let obj = rt.house.rooms[targetRoom].objects[objLinked] else { return }
        playSound(Snd.transOut, 906)
        transRoom = targetRoom
        linkedToWhat = rt.whatAreWeLinkedTo(room: transRoom, object: objLinked)
        transRect = rt.objectRect(obj, customPictSize: customPictRect)
        glider.frame = 0
        glider.clip = bounds
        glider.clip.top = Int16(clamping: Int(bounds.bottom) - glider.dest.height)
    }

    func startGliderMailingOut(_ glider: Glider) {
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        if linkedToWhat == GC.linkedToLeftMailbox {
            glider.facingRight = false
            glider.mode = GC.gliderMailOutLeft
            setGliderFrame(glider, 2)
        } else {
            glider.facingRight = true
            glider.mode = GC.gliderMailOutRight
            setGliderFrame(glider, 0)
        }
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.tipped = false
        glider.dontDraw = false
    }

    func startGliderDuctingDown(_ glider: Glider, bounds: QDRect, who: HotSpot) {
        let whoLinked = who.who
        let targetRoom = masterObjects[whoLinked].roomLink
        let objLinked = masterObjects[whoLinked].objectLink
        guard isValidTransportTarget(room: targetRoom, object: objLinked),
              let obj = rt.house.rooms[targetRoom].objects[objLinked] else { return }
        playSound(Snd.transOut, 906)
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        transRoom = targetRoom
        linkedToWhat = rt.whatAreWeLinkedTo(room: transRoom, object: objLinked)
        transRect = rt.objectRect(obj, customPictSize: customPictRect)
        glider.frame = 0
        glider.clip = bounds
        glider.clip.left = Int16(clamping: Int(bounds.left) + (bounds.width - GC.gliderWide) / 2)
        glider.mode = GC.gliderDuctingDown
    }

    func startGliderDuctingUp(_ glider: Glider, bounds: QDRect, who: HotSpot) {
        let whoLinked = who.who
        let targetRoom = masterObjects[whoLinked].roomLink
        let objLinked = masterObjects[whoLinked].objectLink
        // Imported Glider 4 ducts with an out-of-range destination exit
        // (win) the house, like out-of-range exit rects and stairs.
        if objLinked == Int(Glider4Importer.exitHouseWho) {
            if isGlider4Era {
                playSound(Snd.dontExit, 906)
            } else {
                playSound(Snd.transOut, 906)
            }
            glider4RoomExit(side: 0)
            glider.dontDraw = true
            flagGameOver(.wonHouse)
            return
        }
        guard isValidTransportTarget(room: targetRoom, object: objLinked) else { return }
        if isGlider4Era {
            // Glider 4 moveIt plays the "Hey!" sound (DoTheSound(16)).
            playSound(Snd.dontExit, 906)
        } else {
            playSound(Snd.transOut, 906)
        }
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        transRoom = targetRoom
        linkedToWhat = rt.whatAreWeLinkedTo(room: transRoom, object: objLinked)
        if isGlider4Era && objLinked == Int(Glider4Importer.defaultArrivalWho) {
            transRect = QDRect(x: 232, y: 24 + Glider4Importer.vShift, width: GC.gliderWide, height: GC.gliderHigh)
        } else if let obj = rt.house.rooms[transRoom].objects[objLinked] {
            transRect = rt.objectRect(obj, customPictSize: customPictRect)
        }
        if isGlider4Era {
            // Glider 4's moveIt transports immediately: no suck-up animation
            // on the way in and no regenerate on the way out.
            g4StairArrival = 0
            glider.mode = GC.gliderTransporting
            glider.whole = glider.dest
            glider.frame = 0
            glider.dontDraw = true
            return
        }
        glider.frame = 0
        glider.clip = bounds
        glider.clip.left = Int16(clamping: Int(bounds.left) + (bounds.width - GC.gliderWide) / 2)
        glider.mode = GC.gliderDuctingUp
    }

    func startGliderDuctingIn(_ glider: Glider) {
        glider.mode = GC.gliderDuctingIn
        glider.whole = glider.dest
        glider.dontDraw = false
    }

    func startGliderTransporting(_ glider: Glider, who: HotSpot) {
        let whoLinked = who.who
        let targetRoom = masterObjects[whoLinked].roomLink
        let objLinked = masterObjects[whoLinked].objectLink
        var stairDirection = 0
        if isGlider4Era {
            stairDirection = glider4StairDirection(
                room: masterObjects[whoLinked].roomNum,
                slot: masterObjects[whoLinked].objectNum)
        }
        // Imported Glider 4 houses mark "leave the house" transports with a
        // sentinel object link; reaching one wins the house (the final room
        // still pays its room score and time bonus first).
        if objLinked == Int(Glider4Importer.exitHouseWho) {
            if isGlider4Era {
                if stairDirection == 0 {
                    playSound(Snd.dontExit, 906)
                }
            } else {
                playSound(Snd.transOut, 906)
            }
            if stairDirection == 1 {
                glider4RoomExit(side: 1)
            } else if stairDirection == 2 {
                glider4RoomExit(side: 2)
            } else {
                glider4RoomExit(side: 0)
            }
            glider.dontDraw = true
            flagGameOver(.wonHouse)
            return
        }
        guard isValidTransportTarget(room: targetRoom, object: objLinked) else { return }
        if isGlider4Era {
            // Glider 4's moveIt (exit rects, ducts) plays the "Hey!" sound;
            // stair trips (ascendIt/descendIt) are silent.
            if stairDirection == 0 {
                playSound(Snd.dontExit, 906)
            }
        } else {
            playSound(Snd.transOut, 906)
        }
        if glider.mode == GC.gliderGoingFoil {
            deckGliderInFoil(glider)
        } else if glider.mode == GC.gliderLosingFoil {
            removeFoilFromGlider(glider)
        }
        transRoom = targetRoom
        linkedToWhat = rt.whatAreWeLinkedTo(room: transRoom, object: objLinked)
        if isGlider4Era && objLinked == Int(Glider4Importer.defaultArrivalWho) {
            transRect = QDRect(x: 232, y: 24 + Glider4Importer.vShift, width: GC.gliderWide, height: GC.gliderHigh)
        } else if let obj = rt.house.rooms[transRoom].objects[objLinked] {
            transRect = rt.objectRect(obj, customPictSize: customPictRect)
        }
        glider.dest.right = Int16(clamping: Int(glider.dest.left) + GC.gliderWide)
        glider.dest.bottom = Int16(clamping: Int(glider.dest.top) + GC.gliderHigh)
        glider.destShadow.right = Int16(clamping: Int(glider.destShadow.left) + GC.gliderWide)
        glider.destShadow.bottom = Int16(clamping: Int(glider.destShadow.top) + GC.shadowHigh)
        glider.mode = GC.gliderTransporting
        glider.whole = glider.dest
        if isGlider4Era {
            // Glider 4's Transport switches rooms immediately - no fade-out.
            g4StairArrival = stairDirection
            glider.frame = 0
            glider.dontDraw = true
            return
        }
        glider.frame = GC.lastFadeSequence - 1
        let offset: Int
        if glider.facingRight {
            offset = 0
        } else {
            offset = GC.leftFadeOffset
        }
        setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
    }

    func flagGliderNormal(_ glider: Glider) {
        glider.dest.right = Int16(Int(glider.dest.left) + GC.gliderWide)
        glider.dest.bottom = Int16(Int(glider.dest.top) + GC.gliderHigh)
        glider.destShadow.right = Int16(Int(glider.destShadow.left) + GC.gliderWide)
        glider.destShadow.bottom = Int16(Int(glider.destShadow.top) + GC.shadowHigh)
        glider.mode = GC.gliderNormal
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.tipped = false
        glider.ignoreLeft = false
        glider.ignoreRight = false
        glider.ignoreGround = false
        glider.dontDraw = false
        glider.frame = 0
        shadowVisible = rt.shadowVisible(thisRoom)
    }

    func flagGliderShredding(_ glider: Glider, bounds: QDRect) {
        if isGlider4Era {
            glider.mode = GC.gliderShredding
            glider.frame = 0
            glider.dest = QDRect(x: Int(bounds.left) + 12, y: Int(bounds.bottom), width: 48, height: 0)
            return
        }
        playSound(Snd.caughtFire, 902)
        glider.dest.left = bounds.left + 36
        glider.dest.right = Int16(Int(glider.dest.left) + GC.gliderWide)
        glider.dest.bottom = Int16(Int(glider.dest.top) + GC.gliderHigh)
        if glider.dest.left > glider.whole.left {
            glider.whole.right = glider.dest.right
            glider.wholeShadow.right = glider.dest.right
        } else {
            glider.whole.left = glider.dest.left
            glider.wholeShadow.left = glider.dest.left
        }
        glider.destShadow.left = glider.dest.left
        glider.destShadow.right = Int16(Int(glider.destShadow.left) + GC.gliderWide)
        glider.destShadow.bottom = Int16(Int(glider.destShadow.top) + GC.shadowHigh)
        glider.mode = GC.gliderShredding
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.frame = Int(bounds.bottom) - 3
        glider.tipped = false
    }

    func flagGliderBurning(_ glider: Glider) {
        playSound(Snd.caughtFire, 902)
        glider.dest.right = Int16(Int(glider.dest.left) + GC.gliderWide)
        glider.dest.top = Int16(Int(glider.dest.bottom) - GC.gliderBurningHigh)
        glider.destShadow.right = Int16(Int(glider.destShadow.left) + GC.gliderWide)
        glider.destShadow.bottom = Int16(Int(glider.destShadow.top) + GC.shadowHigh)
        glider.mode = GC.gliderBurning
        setGliderFrame(glider, glider.facingRight ? 21 : 25)
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.frame = 0
        if isGlider4Era {
            // Glider 4 burns for 300 ticks (five seconds) before fading out.
            glider.dest.top = glider.dest.bottom - 36
            glider.wasMode = 150
        } else {
            glider.wasMode = 60  // kFramesToBurn
        }
        glider.tipped = false
    }

    func flagGliderFaceLeft(_ glider: Glider) {
        glider.mode = GC.gliderFaceLeft
        if isGlider4Era {
            g4TurnStartFrame = gameFrame
            glider.frame = 0
            return
        }
        glider.frame = GC.lastAboutFaceFrame
        setGliderFrame(glider, GC.lastAboutFaceFrame)
    }

    func flagGliderFaceRight(_ glider: Glider) {
        glider.mode = GC.gliderFaceRight
        if isGlider4Era {
            g4TurnStartFrame = gameFrame
            glider.frame = 0
            return
        }
        glider.frame = GC.firstAboutFaceFrame
        setGliderFrame(glider, GC.firstAboutFaceFrame)
    }

    func toggleGliderFacing(_ glider: Glider) {
        guard glider.mode == GC.gliderNormal else { return }
        if glider.facingRight {
            flagGliderFaceLeft(glider)
        } else {
            flagGliderFaceRight(glider)
        }
    }

    func insureGliderFacingRight(_ glider: Glider) {
        if !glider.facingRight && glider.mode != GC.gliderBurning {
            flagGliderFaceRight(glider)
        }
    }

    func insureGliderFacingLeft(_ glider: Glider) {
        if glider.facingRight && glider.mode != GC.gliderBurning {
            flagGliderFaceLeft(glider)
        }
    }

    func readyGliderForTripUpStairs(_ glider: Glider) {
        glider.facingRight = false
        glider.mode = GC.gliderComingUp
        setGliderFrame(glider, 2)
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.tipped = false
        rightClip = upStairsRightEdge()
        glider.dest = QDRect(x: rightClip, y: 100, width: glider.src.width, height: glider.src.height)
        glider.whole = glider.dest
        glider.destShadow.left = glider.dest.left
        glider.destShadow.right = glider.dest.right
        glider.wholeShadow = glider.destShadow
        finishGliderUpStairs(glider)
    }

    func readyGliderForTripDownStairs(_ glider: Glider) {
        glider.facingRight = true
        glider.mode = GC.gliderComingDown
        setGliderFrame(glider, 0)
        glider.hVel = 0
        glider.vVel = 0
        glider.hDesiredVel = 0
        glider.vDesiredVel = 0
        glider.tipped = false
        leftClip = downStairsLeftEdge()
        glider.dest = QDRect(x: leftClip - GC.gliderWide, y: 100, width: glider.src.width, height: glider.src.height)
        glider.whole = glider.dest
        glider.destShadow.left = glider.dest.left
        glider.destShadow.right = glider.dest.right
        glider.wholeShadow = glider.destShadow
        finishGliderDownStairs(glider)
    }

    func startGliderFoilGoing(_ glider: Glider) {
        if glider.mode == GC.gliderGoingFoil || glider.mode == GC.gliderInLimbo {
            return
        }
        glider.mode = GC.gliderGoingFoil
        glider.whole = glider.dest
        glider.frame = 0
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, 10 - glider.frame + offset)
    }

    func startGliderFoilLosing(_ glider: Glider) {
        if glider.mode == GC.gliderLosingFoil || glider.mode == GC.gliderInLimbo {
            return
        }
        playSound(Snd.fizzle, 703)
        glider.mode = GC.gliderLosingFoil
        glider.whole = glider.dest
        glider.frame = 0
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, 10 - glider.frame + offset)
    }

    func deckGliderInFoil(_ glider: Glider) {
        showFoil = true
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, glider.frame + 2 + offset)
    }

    func removeFoilFromGlider(_ glider: Glider) {
        showFoil = false
        let offset = glider.facingRight ? 0 : GC.leftFadeOffset
        setGliderFrame(glider, glider.frame + 2 + offset)
    }

    // MARK: - Physics (Player.c)

    private static let kGravity = 3
    private static let kHImpulse = 2
    private static let kVImpulse = 2
    private static let kMaxHVel = 16
    private static let kShredderCountdown = -68

    func moveGlider(_ glider: Glider, wasSliding: Bool = false) {
        if isGlider4Era, g4WindowOpen {
            // An open window in Glider 4 buffets the glider: MoveGlider
            // adds Randomize(11)-5 to the lift and shift every frame.
            glider.hDesiredVel += randomInt(11) - 5
            glider.vDesiredVel += randomInt(11) - 5
        }
        if isGlider4Era {
            // Glider 4 has no horizontal inertia either: forVel is set
            // fresh each frame from the keys, fans and battery - the
            // glider starts and stops on a dime.
            glider.hVel = glider.hDesiredVel + g4FanShift
        } else if glider.hVel > glider.hDesiredVel {
            glider.hVel -= Self.kHImpulse
            if glider.hVel < glider.hDesiredVel {
                glider.hVel = glider.hDesiredVel
            }
        } else if glider.hVel < glider.hDesiredVel {
            glider.hVel += Self.kHImpulse
            if glider.hVel > glider.hDesiredVel {
                glider.hVel = glider.hDesiredVel
            }
        }
        glider.hDesiredVel = 0

        if isGlider4Era {
            // Glider 4 has no vertical inertia (MoveGlider in
            // G-PlayActive): the lift or gravity amount is applied to the
            // position directly each frame, so the glider rides vent tops
            // several pixels lower than with PRO's eased velocity. While
            // sliding on grease the slide snap (set by slideIt) is kept
            // and gravity is skipped, like the original's liftAmount := 0.
            if !wasSliding {
                glider.vVel = glider.vDesiredVel
            }
        } else if glider.vVel > glider.vDesiredVel {
            glider.vVel -= Self.kVImpulse
            if glider.vVel < glider.vDesiredVel {
                glider.vVel = glider.vDesiredVel
            }
        } else if glider.vVel < glider.vDesiredVel {
            glider.vVel += Self.kVImpulse
            if glider.vVel > glider.vDesiredVel {
                glider.vVel = glider.vDesiredVel
            }
        }
        glider.vDesiredVel = Self.kGravity

        if glider.hVel < 0 {
            if glider.hVel < -Self.kMaxHVel, !isGlider4Era {
                glider.hVel = -Self.kMaxHVel
            }
            glider.wasHVel = glider.hVel
            glider.whole.right = glider.dest.right
            glider.dest.offset(dh: glider.hVel, dv: 0)
            glider.whole.left = glider.dest.left
            glider.wholeShadow.right = glider.destShadow.right
            glider.destShadow.offset(dh: glider.hVel, dv: 0)
            glider.wholeShadow.left = glider.destShadow.left
        } else {
            if glider.hVel > Self.kMaxHVel, !isGlider4Era {
                glider.hVel = Self.kMaxHVel
            }
            glider.wasHVel = glider.hVel
            glider.whole.left = glider.dest.left
            glider.dest.offset(dh: glider.hVel, dv: 0)
            glider.whole.right = glider.dest.right
            glider.wholeShadow.left = glider.destShadow.left
            glider.destShadow.offset(dh: glider.hVel, dv: 0)
            glider.wholeShadow.right = glider.destShadow.right
        }

        glider.wasVVel = glider.vVel
        if glider.vVel < 0 {
            glider.whole.bottom = glider.dest.bottom
            glider.dest.offset(dh: 0, dv: glider.vVel)
            glider.whole.top = glider.dest.top
        } else {
            glider.whole.top = glider.dest.top
            glider.dest.offset(dh: 0, dv: glider.vVel)
            glider.whole.bottom = glider.dest.bottom
        }
    }

    func moveGliderNormal(_ glider: Glider) {
        let wasSliding = glider.sliding
        if !glider.facingRight {
            if glider.sliding {
                setGliderFrame(glider, 30)
                glider.sliding = false
            } else {
                setGliderFrame(glider, glider.tipped ? 3 : 2)
            }
        } else {
            if glider.sliding {
                setGliderFrame(glider, 29)
                glider.sliding = false
            } else {
                setGliderFrame(glider, glider.tipped ? 1 : 0)
            }
        }
        moveGlider(glider, wasSliding: wasSliding)
    }

    func moveGliderBurning(_ glider: Glider) {
        glider.frame += 1
        if glider.frame > 3 {
            glider.frame = 0
        }
        setGliderFrame(glider, (glider.facingRight ? 21 : 25) + glider.frame)
        glider.wasMode -= 1
        if glider.wasMode <= 0 {
            startGliderFadingOut(glider)
            playSound(Snd.fadeOut, 901)
        }
        moveGlider(glider)
    }

    func fadeGliderIn(_ glider: Glider) {
        if glider.frame == 0 {
            playSound(Snd.fadeIn, 900)
        }
        glider.frame += 1
        if glider.frame >= GC.lastFadeSequence {
            flagGliderNormal(glider)
            glider.enteredRect = glider.dest
        } else {
            let offset = glider.facingRight ? 0 : GC.leftFadeOffset
            setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
        }
    }

    func transportGliderIn(_ glider: Glider) {
        if glider.frame == 0 {
            playSound(Snd.transIn, 905)
        }
        glider.frame += 1
        if glider.frame >= GC.lastFadeSequence {
            flagGliderNormal(glider)
            glider.enteredRect = glider.dest
        } else {
            let offset = glider.facingRight ? 0 : GC.leftFadeOffset
            setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
        }
    }

    func fadeGliderOut(_ glider: Glider) {
        glider.frame -= 1
        if glider.frame < 0 {
            offAMortal(glider)
        } else {
            let offset = glider.facingRight ? 0 : GC.leftFadeOffset
            setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
        }
    }

    func moveGliderUpStairs(_ glider: Glider) {
        let kClimbStairsSpeed = -4
        setGliderFrame(glider, glider.facingRight ? 1 : 2)
        glider.whole.bottom = glider.dest.bottom
        glider.dest.offset(dh: 0, dv: kClimbStairsSpeed)
        glider.whole.top = glider.dest.top

        let vNotClipped = Int(glider.dest.bottom) - 29
        if vNotClipped < GC.gliderHigh {
            if vNotClipped <= 0 {
                glider.dest.top = glider.dest.bottom
                glider.src.top = glider.src.bottom
                glider.mask.top = glider.mask.bottom
                takingTheStairs = true
                moveRoomToRoom(glider, where: GC.above)
            } else {
                glider.dest.top = Int16(Int(glider.dest.bottom) - vNotClipped)
                glider.src.top = Int16(Int(glider.src.bottom) - vNotClipped)
                glider.mask.top = glider.src.top
            }
        }
    }

    func finishGliderUpStairs(_ glider: Glider) {
        let kV = -4
        let kH = -4
        setGliderFrame(glider, 2)
        glider.whole.bottom = glider.dest.bottom
        glider.dest.offset(dh: 0, dv: kV)
        glider.whole.top = glider.dest.top
        glider.whole.right = glider.dest.right
        glider.dest.offset(dh: kH, dv: 0)
        glider.whole.left = glider.dest.left
        glider.wholeShadow.right = glider.destShadow.right
        glider.destShadow.offset(dh: kH, dv: 0)
        glider.wholeShadow.left = glider.destShadow.left

        let hNotClipped = rightClip - Int(glider.dest.left)
        if hNotClipped < GC.gliderWide {
            glider.dest.right = Int16(Int(glider.dest.left) + hNotClipped)
            glider.src.right = Int16(Int(glider.src.left) + hNotClipped)
            glider.mask.right = glider.src.right
            glider.destShadow.right = glider.dest.right
        } else {
            if glider.frame == GC.wasBurning {
                flagGliderBurning(glider)
            } else {
                flagGliderNormal(glider)
            }
            glider.hVel = kH
            glider.hDesiredVel = kH
            glider.vVel = kV
            glider.vDesiredVel = kV
            glider.enteredRect = glider.dest
        }
    }

    /// Glider 4 ascending mode (G-PlayActive): after an up-stair trip the
    /// glider keeps its position from the previous room and drifts up and
    /// to the left until its top passes y=220 (Glider 4 screen coordinates).
    func moveGliderG4Ascending(_ glider: Glider) {
        glider.whole.bottom = glider.dest.bottom
        glider.whole.right = glider.dest.right
        glider.dest.offset(dh: -2, dv: -6)
        glider.whole.top = glider.dest.top
        glider.whole.left = glider.dest.left
        glider.wholeShadow.right = glider.destShadow.right
        glider.destShadow.offset(dh: -2, dv: 0)
        glider.wholeShadow.left = glider.destShadow.left
        if Int(glider.dest.top) < 220 + Glider4Importer.vShift {
            flagGliderNormal(glider)
            glider.enteredRect = glider.dest
        }
    }

    /// Glider 4 descending mode: drift down and to the right until the
    /// glider's top passes y=120 (Glider 4 screen coordinates).
    func moveGliderG4Descending(_ glider: Glider) {
        glider.whole.top = glider.dest.top
        glider.whole.left = glider.dest.left
        glider.dest.offset(dh: 2, dv: 6)
        glider.whole.bottom = glider.dest.bottom
        glider.whole.right = glider.dest.right
        glider.wholeShadow.left = glider.destShadow.left
        glider.destShadow.offset(dh: 2, dv: 0)
        glider.wholeShadow.right = glider.destShadow.right
        if Int(glider.dest.top) > 120 + Glider4Importer.vShift {
            flagGliderNormal(glider)
            glider.enteredRect = glider.dest
        }
    }

    func moveGliderDownStairs(_ glider: Glider) {
        let kV = 4
        let kH = 4
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        glider.whole.left = glider.dest.left
        glider.dest.offset(dh: kH, dv: 0)
        glider.whole.right = glider.dest.right
        glider.wholeShadow.left = glider.destShadow.left
        glider.destShadow.offset(dh: kH, dv: 0)
        glider.wholeShadow.right = glider.destShadow.right
        glider.whole.top = glider.dest.top
        glider.dest.offset(dh: 0, dv: kV)
        glider.whole.bottom = glider.dest.bottom

        let hNotClipped = rightClip - Int(glider.dest.left)
        if hNotClipped < GC.gliderWide {
            if hNotClipped <= 0 {
                glider.dest.right = glider.dest.left
                glider.src.right = glider.src.left
                glider.mask.right = glider.src.left
                glider.destShadow.right = glider.dest.right
                takingTheStairs = true
                moveRoomToRoom(glider, where: GC.below)
            } else {
                glider.dest.right = Int16(Int(glider.dest.left) + hNotClipped)
                glider.src.right = Int16(Int(glider.src.left) + hNotClipped)
                glider.mask.right = glider.src.right
                glider.destShadow.right = glider.dest.right
            }
        }
    }

    func finishGliderDownStairs(_ glider: Glider) {
        let kV = 4
        let kH = 4
        setGliderFrame(glider, 0)
        glider.whole.left = glider.dest.left
        glider.dest.offset(dh: kH, dv: 0)
        glider.whole.right = glider.dest.right
        glider.wholeShadow.left = glider.destShadow.left
        glider.destShadow.offset(dh: kH, dv: 0)
        glider.wholeShadow.right = glider.destShadow.right
        glider.whole.top = glider.dest.top
        glider.dest.offset(dh: 0, dv: kV)
        glider.whole.bottom = glider.dest.bottom

        let hNotClipped = Int(glider.dest.right) - leftClip
        if hNotClipped < GC.gliderWide {
            glider.dest.left = Int16(Int(glider.dest.right) - hNotClipped)
            glider.src.left = Int16(Int(glider.src.right) - hNotClipped)
            glider.mask.left = glider.src.left
            glider.destShadow.left = glider.dest.left
        } else {
            if glider.frame == GC.wasBurning {
                flagGliderBurning(glider)
            } else {
                flagGliderNormal(glider)
            }
            glider.hVel = kH
            glider.hDesiredVel = kH
            glider.vVel = kV
            glider.vDesiredVel = kV
            glider.enteredRect = glider.dest
        }
    }

    func moveGliderFaceLeft(_ glider: Glider) {
        if isGlider4Era {
            moveGlider4Turn(glider, toRight: false)
            return
        }
        setGliderFrame(glider, glider.frame)
        moveGlider(glider)
        glider.frame -= 1
        if glider.frame < GC.firstAboutFaceFrame {
            glider.mode = GC.gliderNormal
            glider.facingRight = false
        }
    }

    func moveGliderFaceRight(_ glider: Glider) {
        if isGlider4Era {
            moveGlider4Turn(glider, toRight: true)
            return
        }
        setGliderFrame(glider, glider.frame)
        moveGlider(glider)
        glider.frame += 1
        if glider.frame > GC.lastAboutFaceFrame {
            glider.mode = GC.gliderNormal
            glider.facingRight = true
        }
    }

    func transportGliderOut(_ glider: Glider) {
        glider.frame -= 1
        if glider.frame < 0 {
            glider.dontDraw = true
            transportRoomToRoom(glider)
        } else {
            let offset = glider.facingRight ? 0 : GC.leftFadeOffset
            setGliderFrame(glider, GC.fadeInSequence[glider.frame] + offset)
        }
    }

    func moveGliderDownDuct(_ glider: Glider) {
        let kVDropDuctSpeed = 4
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        if glider.dest.left < glider.clip.left {
            glider.whole.left = glider.dest.left
            glider.dest.offset(dh: 1, dv: 0)
            glider.whole.right = glider.dest.right
            glider.wholeShadow.left = glider.destShadow.left
            glider.destShadow.offset(dh: 1, dv: 0)
            glider.wholeShadow.right = glider.destShadow.right
        } else if glider.dest.left > glider.clip.left {
            glider.whole.right = glider.dest.right
            glider.dest.offset(dh: -1, dv: 0)
            glider.whole.left = glider.dest.left
            glider.wholeShadow.right = glider.destShadow.right
            glider.destShadow.offset(dh: -1, dv: 0)
            glider.wholeShadow.left = glider.destShadow.left
        }
        glider.whole.top = glider.dest.top
        glider.dest.offset(dh: 0, dv: kVDropDuctSpeed)
        glider.whole.bottom = glider.dest.bottom

        let vNotClipped = 315 - Int(glider.dest.top)
        if vNotClipped < GC.gliderHigh {
            if vNotClipped <= 0 {
                glider.dontDraw = true
                moveDuctToDuct(glider)
            } else {
                glider.dest.bottom = Int16(Int(glider.dest.top) + vNotClipped)
                glider.src.bottom = Int16(Int(glider.src.top) + vNotClipped)
                glider.mask.bottom = glider.src.bottom
            }
        }
    }

    func moveGliderUpDuct(_ glider: Glider) {
        let kVRiseDuctSpeed = -4
        let kCeilingTransTop = 6
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        if glider.dest.left < glider.clip.left {
            glider.whole.left = glider.dest.left
            glider.dest.offset(dh: 1, dv: 0)
            glider.whole.right = glider.dest.right
            glider.wholeShadow.left = glider.destShadow.left
            glider.destShadow.offset(dh: 1, dv: 0)
            glider.wholeShadow.right = glider.destShadow.right
        } else if glider.dest.left > glider.clip.left {
            glider.whole.right = glider.dest.right
            glider.dest.offset(dh: -1, dv: 0)
            glider.whole.left = glider.dest.left
            glider.wholeShadow.right = glider.destShadow.right
            glider.destShadow.offset(dh: -1, dv: 0)
            glider.wholeShadow.left = glider.destShadow.left
        }
        glider.whole.bottom = glider.dest.bottom
        glider.dest.offset(dh: 0, dv: kVRiseDuctSpeed)
        glider.whole.top = glider.dest.top

        let vNotClipped = Int(glider.dest.bottom) - (kCeilingTransTop + 1)
        if vNotClipped < GC.gliderHigh {
            if vNotClipped <= 0 {
                glider.dontDraw = true
                moveDuctToDuct(glider)
            } else {
                glider.dest.top = Int16(Int(glider.dest.bottom) - vNotClipped)
                glider.src.top = Int16(Int(glider.src.bottom) - vNotClipped)
                glider.mask.top = glider.src.top
            }
        }
    }

    func finishGliderDuctingIn(_ glider: Glider) {
        let kVDropDuctSpeed = 4
        let kCeilingTransTop = 6
        if glider.dest.top == glider.dest.bottom {
            playSound(Snd.transIn, 905)
        }
        glider.whole.top = glider.dest.top
        glider.dest.offset(dh: 0, dv: kVDropDuctSpeed)
        glider.whole.bottom = glider.dest.bottom

        let vNotClipped = Int(glider.dest.bottom) - (kCeilingTransTop + 1)
        if vNotClipped < GC.gliderHigh {
            glider.dest.top = Int16(Int(glider.dest.bottom) - vNotClipped)
            glider.src.top = Int16(Int(glider.src.bottom) - vNotClipped)
            glider.mask.top = glider.src.top
        } else {
            if glider.frame == GC.wasBurning {
                flagGliderBurning(glider)
            } else {
                flagGliderNormal(glider)
            }
            glider.enteredRect = glider.dest
            flagStillOvers(glider)
        }
    }

    func moveGliderInMailLeft(_ glider: Glider) {
        let kHMailPullSpeed = 4
        let kVMailDropSpeed = 2
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        if glider.dest.top < glider.clip.top {
            var fromIdealTop = Int(glider.clip.top) - Int(glider.dest.top)
            if fromIdealTop > kVMailDropSpeed {
                fromIdealTop = kVMailDropSpeed
            }
            glider.whole.top = glider.dest.top
            glider.dest.offset(dh: 0, dv: fromIdealTop)
            glider.whole.bottom = glider.dest.bottom
        }
        glider.whole.left = glider.dest.left
        glider.dest.offset(dh: kHMailPullSpeed, dv: 0)
        glider.whole.right = glider.dest.right
        glider.wholeShadow.left = glider.destShadow.left
        glider.destShadow.offset(dh: kHMailPullSpeed, dv: 0)
        glider.wholeShadow.right = glider.destShadow.right

        let hNotClipped = Int(glider.clip.right) - Int(glider.dest.left)
        if hNotClipped < GC.gliderWide {
            if hNotClipped <= 0 {
                glider.dontDraw = true
                moveMailToMail(glider)
            } else {
                glider.dest.right = Int16(Int(glider.dest.left) + hNotClipped)
                glider.src.right = Int16(Int(glider.src.left) + hNotClipped)
                glider.mask.right = glider.src.right
                glider.destShadow.right = glider.dest.right
            }
        }
    }

    func moveGliderInMailRight(_ glider: Glider) {
        let kHMailPullRtSpeed = -4
        let kVMailDropSpeed = 2
        setGliderFrame(glider, glider.facingRight ? 0 : 2)
        if glider.dest.top < glider.clip.top {
            var fromIdealTop = Int(glider.clip.top) - Int(glider.dest.top)
            if fromIdealTop > kVMailDropSpeed {
                fromIdealTop = kVMailDropSpeed
            }
            glider.whole.top = glider.dest.top
            glider.dest.offset(dh: 0, dv: fromIdealTop)
            glider.whole.bottom = glider.dest.bottom
        }
        glider.whole.right = glider.dest.right
        glider.dest.offset(dh: kHMailPullRtSpeed, dv: 0)
        glider.whole.left = glider.dest.left
        glider.wholeShadow.right = glider.destShadow.right
        glider.destShadow.offset(dh: kHMailPullRtSpeed, dv: 0)
        glider.wholeShadow.left = glider.destShadow.left

        let hNotClipped = Int(glider.dest.right) - Int(glider.clip.left)
        if hNotClipped < GC.gliderWide {
            if hNotClipped <= 0 {
                glider.dontDraw = true
                moveMailToMail(glider)
            } else {
                glider.dest.left = Int16(Int(glider.dest.right) - hNotClipped)
                glider.src.left = Int16(Int(glider.src.right) - hNotClipped)
                glider.mask.left = glider.src.left
                glider.destShadow.left = glider.dest.left
            }
        }
    }

    func finishGliderMailingLeft(_ glider: Glider) {
        let kHPushMailSpeed = -4
        if glider.dest.left == glider.dest.right {
            playSound(Snd.transIn, 905)
        }
        glider.whole.right = glider.dest.right
        glider.dest.offset(dh: kHPushMailSpeed, dv: 0)
        glider.whole.left = glider.dest.left
        glider.wholeShadow.right = glider.destShadow.right
        glider.destShadow.offset(dh: kHPushMailSpeed, dv: 0)
        glider.wholeShadow.left = glider.destShadow.left

        let hNotClipped = Int(glider.clip.right) - Int(glider.dest.left)
        if hNotClipped < GC.gliderWide {
            glider.dest.right = Int16(Int(glider.dest.left) + hNotClipped)
            glider.src.right = Int16(Int(glider.src.left) + hNotClipped)
            glider.mask.right = glider.src.right
            glider.destShadow.right = glider.dest.right
        } else {
            if glider.frame == GC.wasBurning {
                flagGliderBurning(glider)
            } else {
                flagGliderNormal(glider)
            }
            glider.enteredRect = glider.dest
        }
    }

    func finishGliderMailingRight(_ glider: Glider) {
        let kHPushMailRtSpeed = 4
        if glider.dest.left == glider.dest.right {
            playSound(Snd.transIn, 905)
        }
        glider.whole.left = glider.dest.left
        glider.dest.offset(dh: kHPushMailRtSpeed, dv: 0)
        glider.whole.right = glider.dest.right
        glider.wholeShadow.left = glider.destShadow.left
        glider.destShadow.offset(dh: kHPushMailRtSpeed, dv: 0)
        glider.wholeShadow.right = glider.destShadow.right

        let hNotClipped = Int(glider.dest.right) - Int(glider.clip.left)
        if hNotClipped < GC.gliderWide {
            glider.dest.left = Int16(Int(glider.dest.right) - hNotClipped)
            glider.src.left = Int16(Int(glider.src.right) - hNotClipped)
            glider.mask.left = glider.src.left
            glider.destShadow.left = glider.dest.left
        } else {
            if glider.frame == GC.wasBurning {
                flagGliderBurning(glider)
            } else {
                flagGliderNormal(glider)
            }
            glider.enteredRect = glider.dest
        }
    }

    func moveGliderFoilGoing(_ glider: Glider) {
        glider.frame += 1
        if glider.frame > 8 {
            flagGliderNormal(glider)
        } else {
            if glider.frame < 5 {
                let offset = glider.facingRight ? 0 : GC.leftFadeOffset
                setGliderFrame(glider, 10 - glider.frame + offset)
            } else {
                deckGliderInFoil(glider)
            }
        }
        moveGlider(glider)
    }

    func moveGliderFoilLosing(_ glider: Glider) {
        glider.frame += 1
        if glider.frame > 8 {
            flagGliderNormal(glider)
        } else {
            if glider.frame < 5 {
                let offset = glider.facingRight ? 0 : GC.leftFadeOffset
                setGliderFrame(glider, 10 - glider.frame + offset)
            } else {
                removeFoilFromGlider(glider)
            }
        }
        moveGlider(glider)
    }

    func moveGliderShredding(_ glider: Glider) {
        if isGlider4Era {
            if glider.dest.height < 36 {
                playSound(Snd.shred, 903)
                glider.dest.bottom += 1
            } else {
                glider.dest.offset(dh: 0, dv: 8)
                if Int(glider.dest.top) > 342 + Glider4Importer.vShift { offAMortal(glider) }
            }
            return
        }
        let kDropShredSlow = 1
        let kDropShredFast = 4
        if glider.frame > 0 {
            setGliderFrame(glider, glider.facingRight ? 0 : 2)
            var vNotClipped = glider.frame - Int(glider.dest.top)
            if vNotClipped < GC.gliderHigh {
                glider.whole.top = glider.dest.top
                glider.dest.offset(dh: 0, dv: kDropShredSlow)
                glider.whole.bottom = glider.dest.bottom
                shadowVisible = false
                playSound(Snd.shred, 903)
            } else {
                glider.whole.top = glider.dest.top
                glider.dest.offset(dh: 0, dv: kDropShredFast)
                glider.whole.bottom = glider.dest.bottom
            }
            vNotClipped = glider.frame - Int(glider.dest.top)
            if vNotClipped < GC.gliderHigh {
                if vNotClipped <= 0 {
                    addAShreddedGlider(glider.dest)
                    glider.frame = Self.kShredderCountdown
                } else {
                    glider.dest.bottom = Int16(Int(glider.dest.top) + vNotClipped)
                    glider.src.bottom = Int16(Int(glider.src.top) + vNotClipped)
                    glider.mask.bottom = glider.src.bottom
                }
            }
        } else {
            glider.frame += 1
            if glider.frame >= 0 {
                offAMortal(glider)
            }
        }
    }

    func handleGlider(_ glider: Glider) {
        switch glider.mode {
        case GC.gliderNormal: moveGliderNormal(glider)
        case GC.gliderFadingIn: fadeGliderIn(glider)
        case GC.gliderFadingOut: fadeGliderOut(glider)
        case GC.gliderGoingUp: moveGliderUpStairs(glider)
        case GC.gliderComingUp: finishGliderUpStairs(glider)
        case GC.gliderGoingDown: moveGliderDownStairs(glider)
        case GC.gliderComingDown: finishGliderDownStairs(glider)
        case GC.gliderFaceLeft: moveGliderFaceLeft(glider)
        case GC.gliderFaceRight: moveGliderFaceRight(glider)
        case GC.gliderBurning: moveGliderBurning(glider)
        case GC.gliderTransporting: transportGliderOut(glider)
        case GC.gliderDuctingDown: moveGliderDownDuct(glider)
        case GC.gliderDuctingUp: moveGliderUpDuct(glider)
        case GC.gliderDuctingIn: finishGliderDuctingIn(glider)
        case GC.gliderMailInLeft: moveGliderInMailLeft(glider)
        case GC.gliderMailOutLeft: finishGliderMailingLeft(glider)
        case GC.gliderMailInRight: moveGliderInMailRight(glider)
        case GC.gliderMailOutRight: finishGliderMailingRight(glider)
        case GC.gliderGoingFoil: moveGliderFoilGoing(glider)
        case GC.gliderLosingFoil: moveGliderFoilLosing(glider)
        case GC.gliderShredding: moveGliderShredding(glider)
        case GC.gliderTransportingIn: transportGliderIn(glider)
        case GC.gliderG4Ascending: moveGliderG4Ascending(glider)
        case GC.gliderG4Descending: moveGliderG4Descending(glider)
        default: break
        }
        glider.ignoreLeft = false
        glider.ignoreRight = false
        glider.ignoreGround = false
    }

    /// OffAMortal.
    func offAMortal(_ glider: Glider) {
        if gameOver {
            return
        }
        if !shreds.isEmpty {
            shreds.removeAll()
        }
        mortals -= 1
        if mortals < 0 {
            flagGameOver(.died)
            glider.dontDraw = true
        }
        if mortals >= 0 {
            if glider.mode == GC.gliderGoingFoil {
                deckGliderInFoil(glider)
            }
            flagGliderNormal(glider)
            startGliderFadingIn(glider)
            glider.dest = glider.enteredRect
            if isGlider4Era {
                // ResetGlider always re-forms the glider high in the corner
                // it entered the room from (y=40 in G4 coords -> y=27 shifted).
                var respawnX = 0
                if !g4EnteredLeft {
                    respawnX = GC.roomWide - GC.gliderWide
                }
                glider.dest = QDRect(
                    x: respawnX,
                    y: 40 + Glider4Importer.vShift, width: GC.gliderWide, height: GC.gliderHigh)
            }
            glider.whole = glider.dest
            glider.destShadow.left = glider.dest.left
            glider.destShadow.right = glider.dest.right
            glider.wholeShadow = glider.destShadow
            onScoreChanged()
        }
    }

    // MARK: - Input (Input.c)

    private static let kNormalThrust = 5
    private static let kHyperThrust = 8
    private static let kHeliumLift = 4

    func getInput() {
        if theGlider.mode == GC.gliderBurning {
            // A burning Glider 4 glider creeps forward 1 px per frame
            // (G-PlayActive: forVel := 1); PRO burns at full thrust.
            var burnThrust = Self.kNormalThrust
            if isGlider4Era {
                burnThrust = 1
            }
            if !theGlider.facingRight {
                theGlider.hDesiredVel -= burnThrust
            } else {
                theGlider.hDesiredVel += burnThrust
            }
            return
        }
        if isGlider4Era, theGlider.mode != GC.gliderNormal { return }

        theGlider.heldLeft = false
        theGlider.heldRight = false
        if isGlider4Era, input.leftHeld {
            // Glider 4's GetInput tests the left key first and never turns
            // the glider around from the keyboard - only a fan can flip it
            // (isRight is written nowhere else in G-PlayActive) - so both
            // keys down simply means "left".
            theGlider.hDesiredVel -= Self.kNormalThrust
            theGlider.tipped = theGlider.facingRight
            theGlider.heldLeft = true
        } else if input.rightHeld {
            if input.leftHeld {
                toggleGliderFacing(theGlider)
                theGlider.heldLeft = true
            } else {
                theGlider.hDesiredVel += Self.kNormalThrust
                theGlider.tipped = !theGlider.facingRight
                theGlider.heldRight = true
            }
        } else if input.leftHeld {
            theGlider.hDesiredVel -= Self.kNormalThrust
            theGlider.tipped = theGlider.facingRight
            theGlider.heldLeft = true
        } else {
            theGlider.tipped = false
        }

        // PRO reads both items here. Glider 4 checks Fire then Energize
        // after collecting rewards and before MoveGlider.
        guard !isGlider4Era else { return }
        guard theGlider.mode == GC.gliderNormal else {
            batteryWasEngaged = false
            theGlider.fireHeld = false
            return
        }
        getBatteryInput()
        getBandInput()
    }

    func getBatteryInput() {
        if input.batteryHeld, batteryTotal != 0 {
            if batteryTotal > 0 {
                doBatteryEngaged(theGlider)
            } else {
                doHeliumEngaged(theGlider)
            }
        } else {
            batteryWasEngaged = false
        }
    }

    func getBandInput() {
        if input.bandHeld, bandsTotal > 0 {
            // Glider 4 gates firing on "is a band already in the air"
            // (bandBorne) rather than on a fresh key press, so holding the
            // fire control keeps launching bands as each one flies off.
            if isGlider4Era || !theGlider.fireHeld {
                if addBand(theGlider, h: Int(theGlider.dest.left) + 24, v: Int(theGlider.dest.top) + 10, facingRight: theGlider.facingRight) {
                    bandsTotal -= 1
                    theGlider.fireHeld = true
                    onScoreChanged()
                }
            }
        } else {
            theGlider.fireHeld = false
        }
    }

    private func doBatteryEngaged(_ glider: Glider) {
        if isGlider4Era {
            // Glider 4's PushIt sets forVel to a flat 16 in the direction
            // of travel, replacing the key thrust.
            var direction = 1
            if glider.facingRight == glider.tipped {
                direction = -1
            }
            glider.hDesiredVel = direction * 16
        } else if !glider.facingRight {
            if glider.tipped {
                glider.hVel += Self.kHyperThrust
            } else {
                glider.hVel -= Self.kHyperThrust
            }
        } else {
            if glider.tipped {
                glider.hVel -= Self.kHyperThrust
            } else {
                glider.hVel += Self.kHyperThrust
            }
        }
        batteryTotal -= 1
        if batteryTotal == 0 {
            if !isGlider4Era {
                playSound(Snd.fizzle, 703)
            }
            onScoreChanged()
        } else {
            if !batteryWasEngaged {
                batteryFrame = 0
            }
            if batteryFrame == 0 {
                playSound(Snd.thrust, 300)
            }
            batteryFrame += 1
            if batteryFrame >= 4 {
                batteryFrame = 0
            }
            batteryWasEngaged = true
        }
    }

    private func doHeliumEngaged(_ glider: Glider) {
        glider.vDesiredVel = -Self.kHeliumLift
        batteryTotal += 1
        if batteryTotal == 0 {
            playSound(Snd.fizzle, 703)
            batteryWasEngaged = false
            onScoreChanged()
        } else {
            if !batteryWasEngaged {
                batteryFrame = 0
            }
            if batteryFrame == 0 {
                playSound(Snd.hiss, 311)
            }
            batteryFrame += 1
            if batteryFrame >= 4 {
                batteryFrame = 0
            }
            batteryWasEngaged = true
        }
    }
}
