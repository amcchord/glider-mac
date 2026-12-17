import Foundation

/// Collision and interaction handling - ported from Interactions.c.
extension GamePlay {
    private static let kFloorVentLift = -6
    private static let kCeilingVentDrop = 8
    private static let kFanStrength = 12
    private static let kBatterySupply = 50
    private static let kHeliumSupply = 150
    private static let kBandsSupply = 8
    private static let kFoilSupply = 8

    func sectGlider(_ glider: Glider, _ rect: QDRect, _ scrutinize: Bool) -> Bool {
        var glideBounds = glider.dest
        if isGlider4Era {
            // Glider 4 maintains touchRect separately from the 48x20 sprite
            // and uses it for every event and animated-hazard collision
            // (ResetGlider / MoveGlider in G-PlayUtils/G-PlayActive).
            // It is inset 10 px horizontally and 5 vertically. PRO's
            // optional "scrutinize" rectangle is a different 5 px rule.
            glideBounds.left += 10
            // Burning extends only destRect for the flame art. Pascal's
            // separate touchRect still covers the 20-pixel paper body.
            glideBounds.top = glideBounds.bottom - Int16(GC.gliderHigh) + 5
            glideBounds.right -= 10
            glideBounds.bottom -= 5
            // SearchRects calls QuickDraw SectRect: edges alone do not overlap.
            return rect.width > 0 && rect.height > 0 && glideBounds.intersects(rect)
        } else {
            if glider.mode == GC.gliderBurning {
                glideBounds.top += 6
            }
            if scrutinize {
                glideBounds.left += 5
                glideBounds.top += 5
                glideBounds.right -= 5
                glideBounds.bottom -= 5
            }
        }
        if rect.bottom < glideBounds.top { return false }
        if rect.top > glideBounds.bottom { return false }
        if rect.right < glideBounds.left { return false }
        if rect.left > glideBounds.right { return false }
        return true
    }

    func gliderInRect(_ glider: Glider, _ rect: QDRect) -> Bool {
        let b = glider.dest
        if b.top < rect.top { return false }
        if b.bottom > rect.bottom { return false }
        if b.left < rect.left { return false }
        if b.right > rect.right { return false }
        return true
    }

    /// GliderHitTop: foil bounce logic against dissolve objects.
    func gliderHitTop(_ glider: Glider, _ rect: QDRect) -> Bool {
        var glideBounds = QDRect(
            top: glider.dest.top + 5, left: glider.dest.left + 5,
            bottom: glider.dest.bottom - 5, right: glider.dest.right - 5)
        glideBounds.left = Int16(Int(glideBounds.left) - glider.wasHVel)
        glideBounds.right = Int16(Int(glideBounds.right) - glider.wasHVel)

        var hitTop = true
        if rect.bottom < glideBounds.top {
            hitTop = false
        } else if rect.top > glideBounds.bottom {
            hitTop = false
        } else if rect.right < glideBounds.left {
            hitTop = false
        } else if rect.left > glideBounds.right {
            hitTop = false
        }

        if !hitTop {
            playSound(Snd.foilHit, 400)
            foilTotal -= 1
            if foilTotal <= 0 {
                startGliderFoilLosing(glider)
            }
            onScoreChanged()
            glideBounds.left = Int16(clamping: Int(glideBounds.left) + glider.wasHVel)
            glideBounds.right = Int16(clamping: Int(glideBounds.right) + glider.wasHVel)
            let offset: Int
            if glider.hVel > 0 {
                offset = 2 + Int(glideBounds.right) - Int(rect.left)
            } else {
                offset = 2 + Int(glideBounds.left) - Int(rect.right)
            }
            glider.hVel = -glider.hVel - offset
        }
        return hitTop
    }

    func bounceGlider(_ glider: Glider, _ rect: QDRect) {
        let glideBounds = glider.dest
        if (Int(rect.right) - Int(glideBounds.left)) < (Int(glideBounds.right) - Int(rect.left)) {
            glider.hVel = Int(rect.right) - Int(glideBounds.left)
        } else {
            glider.hVel = Int(rect.left) - Int(glideBounds.right)
        }
        if foilTotal > 0 {
            playSound(Snd.foilHit, 400)
        } else {
            playSound(Snd.hitWall, 100)
        }
    }

    // MARK: - Room escape checks

    func checkEscapeUp(_ glider: Glider) {
        if topOpen {
            if Int(glider.dest.top) < GC.noCeilingLimit {
                moveRoomToRoom(glider, where: GC.above)
            }
        } else if thisBackground == GC.dirt {
            let leftTile = Int(glider.dest.left) >> 6
            let rightTile = Int(glider.dest.right) >> 6
            if leftTile >= 0, leftTile < 8, rightTile >= 0, rightTile < 8,
               (thisTiles[leftTile] == 5 || thisTiles[leftTile] == 6),
               (thisTiles[rightTile] == 5 || thisTiles[rightTile] == 6) {
                if Int(glider.dest.top) < GC.noCeilingLimit {
                    moveRoomToRoom(glider, where: GC.above)
                }
            } else {
                glider.vVel = GC.ceilingLimit - Int(glider.dest.top)
            }
        } else {
            glider.vVel = GC.ceilingLimit - Int(glider.dest.top)
        }
    }

    func checkEscapeDown(_ glider: Glider) {
        func hitFloor() {
            if glider.ignoreGround {
                if Int(glider.dest.bottom) > GC.noFloorLimit {
                    moveRoomToRoom(glider, where: GC.below)
                }
            } else {
                glider.vVel = GC.floorLimit - Int(glider.dest.bottom)
                startGliderFadingOut(glider)
                playSound(Snd.fadeOut, 901)
            }
        }

        if bottomOpen {
            if Int(glider.dest.bottom) > GC.noFloorLimit {
                moveRoomToRoom(glider, where: GC.below)
            }
        } else if thisBackground == GC.dirt {
            let leftTile = Int(glider.dest.left) >> 6
            let rightTile = Int(glider.dest.right) >> 6
            if leftTile >= 0, leftTile < 8, rightTile >= 0, rightTile < 8,
               (thisTiles[leftTile] == 2 || thisTiles[leftTile] == 3),
               (thisTiles[rightTile] == 2 || thisTiles[rightTile] == 3) {
                if Int(glider.dest.bottom) > GC.noFloorLimit {
                    moveRoomToRoom(glider, where: GC.below)
                }
            } else {
                hitFloor()
            }
        } else {
            hitFloor()
        }
    }

    func checkRoofCollision(_ glider: Glider) {
        let offset = (Int(glider.dest.left) + GC.halfGliderWide) >> 6
        guard offset >= 0, offset <= 7, !glider.sliding else { return }
        let tileOver = thisTiles[offset]
        let x = Int(glider.dest.left) + GC.halfGliderWide - (offset << 6)
        var collides = false
        switch tileOver {
        case 1:
            collides = x > (250 - Int(glider.dest.bottom))
        case 2:
            collides = x > (186 - Int(glider.dest.bottom))
        case 5:
            collides = (64 - x) > (186 - Int(glider.dest.bottom))
        case 6:
            collides = (64 - x) > (250 - Int(glider.dest.bottom))
        default:
            collides = true
        }
        if collides {
            glider.vVel = GC.floorLimit - Int(glider.dest.bottom)
            startGliderFadingOut(glider)
            playSound(Snd.fadeOut, 901)
        }
    }

    func checkEscapeLeft(_ glider: Glider) {
        if leftThresh == GC.leftWallLimit {
            if glider.ignoreLeft {
                if Int(glider.dest.left) < GC.noLeftWallLimit {
                    moveRoomToRoom(glider, where: GC.toLeft)
                }
            } else if isGlider4Era {
                // GetItLegal: Glider 4 walls sit at the screen edge; the
                // glider is pushed back inside, silently (velocities are
                // rebuilt from the keys every frame, so no bounce).
                let outside = -Int(glider.dest.left)
                if outside > 0 {
                    offsetGliderHorizontally(glider, by: outside)
                }
            } else {
                if foilTotal > 0 {
                    playSound(Snd.foilHit, 400)
                } else {
                    playSound(Snd.hitWall, 100)
                }
                let offset = GC.leftWallLimit - Int(glider.dest.left)
                glider.hVel = -glider.hVel + offset
            }
        } else {
            moveRoomToRoom(glider, where: GC.toLeft)
        }
    }

    func checkEscapeRight(_ glider: Glider) {
        if rightThresh == GC.rightWallLimit {
            if glider.ignoreRight {
                if Int(glider.dest.right) > GC.noRightWallLimit {
                    moveRoomToRoom(glider, where: GC.toRight)
                }
            } else if isGlider4Era {
                let outside = GC.roomWide - Int(glider.dest.right)
                if outside < 0 {
                    offsetGliderHorizontally(glider, by: outside)
                }
            } else {
                if foilTotal > 0 {
                    playSound(Snd.foilHit, 400)
                } else {
                    playSound(Snd.hitWall, 100)
                }
                let offset = GC.rightWallLimit - Int(glider.dest.right)
                glider.hVel = -glider.hVel + offset
            }
        } else {
            moveRoomToRoom(glider, where: GC.toRight)
        }
    }

    private func offsetGliderHorizontally(_ glider: Glider, by offset: Int) {
        glider.dest.offset(dh: offset, dv: 0)
        glider.destShadow.offset(dh: offset, dv: 0)
        glider.whole = glider.dest
        glider.wholeShadow = glider.destShadow
    }

    func checkGliderInRoom(_ glider: Glider) {
        guard glider.mode == GC.gliderNormal || glider.mode == GC.gliderFaceLeft
                || glider.mode == GC.gliderFaceRight || glider.mode == GC.gliderBurning else {
            return
        }

        if isGlider4Era {
            if rightOpen, glider.dest.left > 500 {
                if localNumbers[GC.eastRoom] == GC.roomIsEmpty {
                    glider4RoomExit(side: 4)
                    flagGameOver(.wonHouse)
                } else {
                    moveRoomToRoom(glider, where: GC.toRight)
                }
                return
            }
            if leftOpen, glider.dest.right < 12 {
                if localNumbers[GC.westRoom] == GC.roomIsEmpty {
                    glider4RoomExit(side: 3)
                    flagGameOver(.wonHouse)
                } else {
                    moveRoomToRoom(glider, where: GC.toLeft)
                }
                return
            }
            if !rightOpen, glider.dest.right > 512 {
                offsetGliderHorizontally(glider, by: 512 - Int(glider.dest.right))
            }
            if !leftOpen, glider.dest.left < 0 {
                offsetGliderHorizontally(glider, by: -Int(glider.dest.left))
            }
            // SearchRects has no ceiling bounce. Its floor limit is five
            // pixels below the floor line, not PRO's floor line itself.
            if Int(glider.dest.bottom) > 330 + Glider4Importer.vShift {
                startGliderFadingOut(glider)
                playSound(Snd.fadeOut, 901)
            }
            return
        }

        func burnOut() {
            glider.wasMode = 0
            startGliderFadingOut(glider)
            playSound(Snd.fadeOut, 901)
        }

        if Int(glider.dest.top) < GC.ceilingLimit {
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else {
                checkEscapeUp(glider)
            }
        } else if Int(glider.dest.bottom) > GC.floorLimit {
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else {
                checkEscapeDown(glider)
            }
        } else if thisBackground == GC.roof, Int(glider.dest.bottom) > GC.roofLimit {
            checkRoofCollision(glider)
        }

        if Int(glider.dest.left) < leftThresh {
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else {
                checkEscapeLeft(glider)
            }
        } else if Int(glider.dest.right) > rightThresh {
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else {
                checkEscapeRight(glider)
            }
        }
    }

    // MARK: - Rewards

    /// Clocks normally have fixed values; imported Glider 4 clocks carry
    /// their own point value in the (otherwise unused) points field.
    private func clockValue(_ object: HouseObject, default defaultValue: Int) -> Int {
        let points = bonusPoints(object)
        if points > 0 {
            return points
        }
        return defaultValue
    }

    /// The points field of a bonus object (imported Glider 4 papers,
    /// batteries and band boxes carry their amounts here; 0 otherwise).
    private func bonusPoints(_ object: HouseObject) -> Int {
        guard isGlider4Era else { return 0 }
        if case let .bonus(_, _, points, _, _) = object.data {
            return Int(points)
        }
        return 0
    }

    /// Dispatch a custom soundTrigger WAV (resource ID in switchObj.where_)
    /// via playCustomSound, falling back to Snd.trigger if unset.
    func triggerSoundObject(_ object: HouseObject) {
        if case let .switchObj(_, _, where_, _, _) = object.data, where_ > 0 {
            if let playCustomSound {
                playCustomSound(Int(where_), 999)
                return
            }
        }
        playSound(Snd.trigger, 999)
    }

    func handleRewards(_ glider: Glider, _ hotIndex: Int) {
        let whoLinked = hotSpots[hotIndex].who
        let bounds = hotSpots[hotIndex].bounds
        guard let object = masterObjects[whoLinked].theObject else { return }
        let objectNum = masterObjects[whoLinked].objectNum

        switch object.what {
        case ObjectWhat.redClock:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.beeps, 800)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                let value = clockValue(object, default: GC.redClockPoints)
                addFlyingPoint(bounds, points: value, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                glider.hVel /= 4
                glider.vVel /= 4
                theScore += value
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.blueClock:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.buzzer, 801)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                let value = clockValue(object, default: GC.blueClockPoints)
                addFlyingPoint(bounds, points: value, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                glider.hVel /= 4
                glider.vVel /= 4
                theScore += value
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.yellowClock:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.ding, 802)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                let value = clockValue(object, default: GC.yellowClockPoints)
                addFlyingPoint(bounds, points: value, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                glider.hVel /= 4
                glider.vVel /= 4
                theScore += value
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.cuckoo:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.cuckoo, 805)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                stopPendulum(where_: thisRoomNumber, who: objectNum)
                addFlyingPoint(bounds, points: 1000, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                glider.hVel /= 4
                glider.vVel /= 4
                theScore += GC.cuckooClockPoints
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.paper:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                if isGlider4Era {
                    playSound(Snd.paper1, 803)
                } else {
                    playSound(Snd.energize, 803)
                }
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                // Glider 4 papers carry their own point value (extraIt).
                let points = bonusPoints(object)
                if points > 0 {
                    addFlyingPoint(bounds, points: points, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                    theScore += points
                } else {
                    addSparkle(bounds)
                }
                glider.hVel /= 2
                glider.vVel /= 2
                mortals += 1
                onScoreChanged()
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.battery:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.energize, 803)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                // Glider 4 batteries carry their own energy amount.
                let points = bonusPoints(object)
                if points > 0 {
                    addFlyingPoint(bounds, points: points, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                } else {
                    addSparkle(bounds)
                }
                glider.hVel /= 2
                glider.vVel /= 2
                var supply = Self.kBatterySupply
                if points > 0 {
                    supply = points
                }
                if batteryTotal > 0 {
                    batteryTotal += supply
                } else {
                    batteryTotal = supply
                }
                onScoreChanged()
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.bands:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                if isGlider4Era {
                    playSound(Snd.typing, 803)
                } else {
                    playSound(Snd.energize, 803)
                }
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                // Glider 4 band boxes carry their own band count.
                let points = bonusPoints(object)
                if points > 0 {
                    addFlyingPoint(bounds, points: points, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                } else {
                    addSparkle(bounds)
                }
                glider.hVel /= 2
                glider.vVel /= 2
                var supply = Self.kBandsSupply
                if points > 0 {
                    supply = points
                }
                bandsTotal += supply
                onScoreChanged()
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.greaseRt, ObjectWhat.greaseLf:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                spillGrease(who: masterObjects[whoLinked].dynaNum, index: masterObjects[whoLinked].hotNum)
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.foil:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.energize, 803)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                addSparkle(bounds)
                glider.hVel /= 2
                glider.vVel /= 2
                foilTotal += Self.kFoilSupply
                startGliderFoilGoing(glider)
                onScoreChanged()
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.invisBonus:
            if isGlider4Era {
                // SetRoomState writes trickIt's zero amount back to the
                // house just like paper, clocks, batteries and bands.
                guard setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) else { return }
                let points = bonusPoints(object)
                playSound(Snd.bird, 812)
                addFlyingPoint(bounds, points: points, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                theScore += points
                return
            }
            var points = 0
            if case let .bonus(_, _, p, _, _) = object.data {
                points = Int(p)
            }
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.bonus, 812)
                addFlyingPoint(bounds, points: points, hVel: glider.hVel / 2, vVel: glider.vVel / 2)
                glider.hVel /= 4
                glider.vVel /= 4
                theScore += points
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.star:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.energize, 803)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                addSparkle(bounds)
                stopStar(where_: thisRoomNumber, who: objectNum)
                numStarsRemaining -= 1
                // The final HUD snapshot must include the winning star.
                theScore += GC.starPoints
                if numStarsRemaining <= 0 {
                    flagGameOver(.wonHouse)
                }
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        case ObjectWhat.helium:
            if setObjectState(room: thisRoomNumber, object: objectNum, action: 0, local: whoLinked) {
                playSound(Snd.energize, 803)
                restoreFromSavedMap(where_: thisRoomNumber, who: objectNum, doSparkle: false)
                addSparkle(bounds)
                glider.hVel /= 2
                glider.vVel /= 2
                if batteryTotal < 0 {
                    batteryTotal -= Self.kHeliumSupply
                } else {
                    batteryTotal = -Self.kHeliumSupply
                }
                onScoreChanged()
                redrawAllGrease()
            }
            hotSpots[hotIndex].isOn = false
        default:
            break
        }
    }

    // MARK: - Switches

    func handleSwitches(_ hotIndex: Int) {
        let whoLinked = hotSpots[hotIndex].who
        let roomLinked = masterObjects[whoLinked].roomLink
        let objectLinked = masterObjects[whoLinked].objectLink
        let linkIndex = masterObjects[whoLinked].localLink
        guard let switchObject = masterObjects[whoLinked].theObject else { return }
        if isGlider4Era, switchObject.what == ObjectWhat.powerSwitch {
            // toggleIt is debounced for 90 ticks, including while held.
            if gameFrame < (g4NextInteractionFrame[hotIndex] ?? 0) { return }
            g4NextInteractionFrame[hotIndex] = gameFrame + 45
        } else if hotSpots[hotIndex].stillOver {
            return
        }

        // Glider 4 thermostats are not wired to a single object: airOnIt
        // turns every vent and duct blower in the room back on.
        if isGlider4Era, switchObject.what == ObjectWhat.thermostat {
            glider4ThermostatTouched()
            hotSpots[hotIndex].stillOver = true
            return
        }
        var switchType: Int16 = GC.toggle
        if case let .switchObj(_, _, _, _, type) = switchObject.data {
            switchType = Int16(type)
        }

        var linkedIsSoundTrigger = false
        if linkIndex != -1, let linkedObj = masterObjects[linkIndex].theObject,
           linkedObj.what == ObjectWhat.soundTrigger {
            linkedIsSoundTrigger = true
            newState = true
        }
        if setObjectState(room: roomLinked, object: objectLinked, action: switchType, local: linkIndex)
            || linkedIsSoundTrigger {
            var newRect = hotSpots[hotIndex].bounds
            if isGlider4Era {
                newRect = rt.objectRect(switchObject, customPictSize: customPictRect)
            }
            switch switchObject.what {
            case ObjectWhat.lightSwitch:
                playSound(Snd.switchSnd, 700)
                drawLightSwitch(newRect, state: newState)
            case ObjectWhat.machineSwitch:
                playSound(Snd.switchSnd, 700)
                drawMachineSwitch(newRect, state: newState)
            case ObjectWhat.thermostat:
                playSound(Snd.switchSnd, 700)
                drawThermostat(newRect, state: newState)
            case ObjectWhat.powerSwitch:
                playSound(Snd.switchSnd, 700)
                if !isGlider4Era || numLights > 0 {
                    drawPowerSwitch(newRect, state: newState)
                }
            case ObjectWhat.knifeSwitch:
                playSound(Snd.switchSnd, 700)
                drawKnifeSwitch(newRect, state: newState)
            default:
                break
            }
            copyRectBackToWork(&newRect)

            if linkIndex != -1, let linkedObj = masterObjects[linkIndex].theObject {
                switch linkedObj.what {
                case ObjectWhat.floorVent, ObjectWhat.ceilingVent, ObjectWhat.floorBlower,
                     ObjectWhat.ceilingBlower, ObjectWhat.sewerGrate, ObjectWhat.leftFan,
                     ObjectWhat.rightFan, ObjectWhat.invisBlower, ObjectWhat.grecoVent,
                     ObjectWhat.sewerBlower, ObjectWhat.liftArea:
                    if showAirflow {
                        redrawRoomAppearance()
                    }
                case ObjectWhat.redClock, ObjectWhat.blueClock, ObjectWhat.yellowClock,
                     ObjectWhat.paper, ObjectWhat.battery, ObjectWhat.bands,
                     ObjectWhat.foil, ObjectWhat.star, ObjectWhat.helium:
                    restoreFromSavedMap(where_: roomLinked, who: objectLinked, doSparkle: true)
                case ObjectWhat.cuckoo:
                    restoreFromSavedMap(where_: roomLinked, who: objectLinked, doSparkle: true)
                    stopPendulum(where_: roomLinked, who: objectLinked)
                case ObjectWhat.greaseRt, ObjectWhat.greaseLf:
                    spillGrease(who: masterObjects[linkIndex].dynaNum, index: masterObjects[linkIndex].hotNum)
                case ObjectWhat.soundTrigger:
                    triggerSoundObject(linkedObj)
                case ObjectWhat.ceilingLight, ObjectWhat.lightBulb, ObjectWhat.tableLamp,
                     ObjectWhat.hipLamp, ObjectWhat.decoLamp, ObjectWhat.flourescent,
                     ObjectWhat.trackLight, ObjectWhat.invisLight:
                    redrawRoomLighting()
                case ObjectWhat.toaster:
                    toggleToaster(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.macPlus:
                    toggleMacPlus(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.guitar:
                    playSound(Snd.chord, 302)
                case ObjectWhat.tv:
                    toggleTV(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.coffee:
                    toggleCoffee(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.outlet:
                    toggleOutlet(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.vcr:
                    toggleVCR(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.stereo:
                    toggleStereos(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.microwave:
                    toggleMicrowave(masterObjects[linkIndex].dynaNum)
                case ObjectWhat.balloon, ObjectWhat.copterLf, ObjectWhat.copterRt,
                     ObjectWhat.dartLf, ObjectWhat.dartRt, ObjectWhat.ball,
                     ObjectWhat.drip, ObjectWhat.fish:
                    toggleDinahActive(masterObjects[linkIndex].dynaNum)
                default:
                    break
                }
            }
        }
        hotSpots[hotIndex].stillOver = true
    }

    /// Glider 4 airOnIt: restore the room's air by forcing every vent and
    /// duct blower in the current room back on.
    private func glider4ThermostatTouched() {
        guard g4AirOut else { return }
        g4AirOut = false
        playSound(Snd.blowerOn, 701)
        for local in masterObjects.indices {
            let master = masterObjects[local]
            guard master.roomNum == thisRoomNumber, master.theObject?.isGlider4Vent == true else { continue }
            _ = setObjectState(room: thisRoomNumber, object: master.objectNum, action: GC.forceOn,
                               local: local, playBlowerSound: false)
        }
        drawAirflowIfVisible()
        restoreWorkMap()
    }

    private func handleMicrowaveAction(_ hotIndex: Int, _ glider: Glider) {
        if hotSpots[hotIndex].stillOver {
            return
        }
        var killed = false
        let whoLinked = hotSpots[hotIndex].who
        guard let object = masterObjects[whoLinked].theObject,
              case let .appliance(_, _, byte0, _, _, state) = object.data else { return }
        if state != 0 {
            let kills = Int(byte0)
            if (kills & 0x0001) == 0x0001, bandsTotal > 0 {
                bandsTotal = 0
                killed = true
                onScoreChanged()
            }
            if (kills & 0x0002) == 0x0002, batteryTotal != 0 {
                batteryTotal = 0
                killed = true
                onScoreChanged()
            }
            if (kills & 0x0004) == 0x0004, foilTotal > 0 {
                foilTotal = 0
                killed = true
                startGliderFoilLosing(glider)
                onScoreChanged()
            }
        }
        if killed {
            playSound(Snd.microwaved, 811)
        }
    }

    // MARK: - Hot spot dispatch

    func handleHotSpotCollision(_ glider: Glider, _ hotIndex: Int) {
        func burnOut() {
            glider.wasMode = 0
            startGliderFadingOut(glider)
            playSound(Snd.fadeOut, 901)
        }

        let action = hotSpots[hotIndex].action
        let bounds = hotSpots[hotIndex].bounds

        switch action {
        case GC.liftIt:
            glider.vDesiredVel = Self.kFloorVentLift
        case GC.dropIt:
            glider.vDesiredVel = Self.kCeilingVentDrop
        case GC.pushItLeft:
            // Glider 4 fan wind adds shiftAmount 7; PRO fans push harder.
            if isGlider4Era {
                g4FanShift = -7
                // turnItLeft: the wind spins the glider to face downwind.
                if glider.mode == GC.gliderNormal {
                    insureGliderFacingLeft(glider)
                }
            } else {
                glider.hDesiredVel += -Self.kFanStrength
            }
        case GC.pushItRight:
            if isGlider4Era {
                g4FanShift = 7
                if glider.mode == GC.gliderNormal {
                    insureGliderFacingRight(glider)
                }
            } else {
                glider.hDesiredVel += Self.kFanStrength
            }
        case GC.dissolveIt:
            if glider.mode != GC.gliderFadingOut {
                if foilTotal > 0 || glider.mode == GC.gliderLosingFoil {
                    if gliderHitTop(glider, bounds) {
                        startGliderFadingOut(glider)
                        playSound(Snd.fadeOut, 901)
                    } else {
                        if foilTotal > 0 {
                            foilTotal -= 1
                            if foilTotal <= 0 {
                                startGliderFoilLosing(glider)
                            }
                            onScoreChanged()
                        }
                    }
                } else {
                    startGliderFadingOut(glider)
                    playSound(Snd.fadeOut, 901)
                }
            }
        case GC.rewardIt:
            handleRewards(glider, hotIndex)
        case GC.moveItUp:
            if !glider.heldRight, gliderInRect(glider, bounds) {
                if glider.mode == GC.gliderBurning {
                    burnOut()
                } else {
                    startGliderGoingUpStairs(glider)
                }
            }
        case GC.moveItDown:
            if !glider.heldLeft, gliderInRect(glider, bounds) {
                if glider.mode == GC.gliderBurning {
                    burnOut()
                } else {
                    startGliderGoingDownStairs(glider)
                }
            }
        case GC.switchIt:
            handleSwitches(hotIndex)
        case GC.shredIt:
            if glider.mode != GC.gliderShredding, isGlider4Era || gliderInRect(glider, bounds) {
                if foilTotal > 0 || glider.mode == GC.gliderLosingFoil {
                    playSound(Snd.foilHit, 400)
                    if foilTotal > 0 {
                        foilTotal -= 1
                        if foilTotal <= 0 {
                            startGliderFoilLosing(glider)
                        }
                        onScoreChanged()
                    }
                } else {
                    flagGliderShredding(glider, bounds: bounds)
                }
            }
        case GC.strumIt:
            if isGlider4Era {
                // Glider 4's playIt: the guitar re-strums every 120 ticks
                // for as long as the glider touches the strings.
                if gameFrame >= (g4NextInteractionFrame[hotIndex] ?? 0) {
                    playSound(Snd.chord, 302)
                    g4NextInteractionFrame[hotIndex] = gameFrame + 60
                }
            } else if !hotSpots[hotIndex].stillOver {
                playSound(Snd.chord, 302)
                hotSpots[hotIndex].stillOver = true
            }
        case GC.triggerIt:
            armTrigger(hotIndex)
        case GC.burnIt:
            if isGlider4Era {
                // G-PlayActive.p:202-215: burnIt ALWAYS applies liftAmount := -7,
                // even on ignition and while already burning, and burns only
                // when dest.bottom > boundRect.bottom - 48 (top - 27).
                let threshold = hotSpots[hotIndex].g4BurnThreshold ?? (Int(bounds.bottom) - 27)
                if glider.mode == GC.gliderNormal, Int(glider.dest.bottom) > threshold {
                    flagGliderBurning(glider)
                }
                // MoveGlider adds one pixel of gravity to the raw lift.
                glider.vDesiredVel = Self.kFloorVentLift
            } else if glider.mode != GC.gliderBurning, glider.mode != GC.gliderFadingOut {
                if foilTotal > 0 || glider.mode == GC.gliderLosingFoil {
                    glider.vDesiredVel = Self.kFloorVentLift
                    if foilTotal > 0 {
                        playSound(Snd.sizzle, 413)
                        foilTotal -= 1
                        if foilTotal <= 0 {
                            startGliderFoilLosing(glider)
                        }
                        onScoreChanged()
                    }
                } else {
                    flagGliderBurning(glider)
                }
            }
        case GC.slideIt:
            glider.sliding = true
            if isGlider4Era {
                // G4 Collision(slideIt) aligns the grease top with the
                // bottom of the 5-pixel-inset touchRect, plus one pixel.
                let touchBottom = Int(glider.dest.bottom) - 5
                glider.vVel = Int(bounds.top) - touchBottom + 1
            } else {
                glider.vVel = Int(bounds.top) - Int(glider.dest.bottom)
            }
        case GC.transportIt:
            if !isGlider4Era && glider.mode == GC.gliderBurning {
                burnOut()
            } else {
                // Glider 4's moveIt (exit rects, stairs) fires on touch
                // overlap and lets a burning glider escape; PRO transports
                // require full containment and kill burning gliders.
                var triggered = gliderInRect(glider, bounds)
                if isGlider4Era {
                    triggered = sectGlider(glider, bounds, true)
                }
                if triggered,
                   glider.mode != GC.gliderTransporting,
                   glider.mode != GC.gliderFadingOut {
                    startGliderTransporting(glider, who: hotSpots[hotIndex])
                }
            }
        case GC.ignoreLeftWall:
            glider.ignoreLeft = true
        case GC.ignoreRightWall:
            glider.ignoreRight = true
        case GC.mailItLeft:
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else if gliderInRect(glider, bounds),
                      glider.mode != GC.gliderMailOutRight,
                      glider.mode != GC.gliderMailInLeft,
                      glider.mode != GC.gliderFadingOut,
                      (glider.facingRight && !glider.tipped) || (!glider.facingRight && glider.tipped) {
                startGliderMailingIn(glider, bounds: bounds, who: hotSpots[hotIndex])
                glider.mode = GC.gliderMailInLeft
            }
        case GC.mailItRight:
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else if gliderInRect(glider, bounds),
                      glider.mode != GC.gliderMailOutLeft,
                      glider.mode != GC.gliderMailInRight,
                      glider.mode != GC.gliderFadingOut,
                      (glider.facingRight && glider.tipped) || (!glider.facingRight && !glider.tipped) {
                startGliderMailingIn(glider, bounds: bounds, who: hotSpots[hotIndex])
                glider.mode = GC.gliderMailInRight
            }
        case GC.ductItDown:
            if glider.mode == GC.gliderBurning {
                burnOut()
            } else if gliderInRect(glider, bounds),
                      glider.mode != GC.gliderDuctingDown,
                      glider.mode != GC.gliderFadingOut {
                startGliderDuctingDown(glider, bounds: bounds, who: hotSpots[hotIndex])
            }
        case GC.ductItUp:
            var touched = gliderInRect(glider, bounds)
            if isGlider4Era { touched = sectGlider(glider, bounds, true) }
            if !isGlider4Era && glider.mode == GC.gliderBurning {
                burnOut()
            } else if touched,
                      glider.mode != GC.gliderDuctingUp,
                      glider.mode != GC.gliderDuctingIn,
                      glider.mode != GC.gliderFadingOut,
                      !hotSpots[hotIndex].stillOver {
                startGliderDuctingUp(glider, bounds: bounds, who: hotSpots[hotIndex])
                hotSpots[hotIndex].stillOver = true
            }
        case GC.microwaveIt:
            if gliderInRect(glider, bounds) {
                handleMicrowaveAction(hotIndex, glider)
            }
        case GC.ignoreGround:
            glider.ignoreGround = true
        case GC.bounceIt:
            bounceGlider(glider, bounds)
        case GC.chimeIt:
            if !hotSpots[hotIndex].stillOver {
                strikeChime()
                hotSpots[hotIndex].stillOver = true
            }
        case GC.webIt:
            if gliderInRect(glider, bounds), glider.mode != GC.gliderBurning {
                webGlider(glider, bounds)
            } else if glider.mode == GC.gliderBurning, gliderInRect(glider, bounds) {
                burnOut()
            }
        case GC.soundIt:
            if !hotSpots[hotIndex].stillOver {
                let whoLinked = hotSpots[hotIndex].who
                if whoLinked >= 0, whoLinked < masterObjects.count,
                   let obj = masterObjects[whoLinked].theObject {
                    triggerSoundObject(obj)
                } else {
                    playSound(Snd.trigger, 999)
                }
                hotSpots[hotIndex].stillOver = true
            }
        default:
            break
        }
    }

    func checkForHotSpots() {
        for i in hotSpots.indices {
            if hotSpots[i].isOn {
                if sectGlider(theGlider, hotSpots[i].bounds, hotSpots[i].doScrutinize) {
                    handleHotSpotCollision(theGlider, i)
                    if isGlider4Era, theGlider.mode == GC.gliderTransporting {
                        return  // Pascal clears hotRect immediately after Transport.
                    }
                } else {
                    hotSpots[i].stillOver = false
                }
            }
        }
    }

    func handleInteraction() {
        if isGlider4Era {
            // SearchRects runs during normal flight, fan turns and burning.
            // Re-forming, shredding, stairs and transports do not touch objects.
            let mode = theGlider.mode
            guard mode == GC.gliderNormal || mode == GC.gliderFaceLeft
                    || mode == GC.gliderFaceRight || mode == GC.gliderBurning else { return }
            let previousRoom = thisRoomNumber
            g4FanShift = 0
            checkGliderInRoom(theGlider)
            guard thisRoomNumber == previousRoom, !gameOver else { return }
            checkForHotSpots()
            applyGlider4KettleSteam()
            return
        }
        checkForHotSpots()
        checkGliderInRoom(theGlider)
    }

    /// Glider 4 steamIt (G-PlayActive.p:561-565): runs inside the SearchRects
    /// flight-mode window after getInput so Energize composes additively with
    /// kettle steam (-7 horizontal, -6 after gravity) and non-flight modes are unaffected.
    private func applyGlider4KettleSteam() {
        for dinah in dinahs where dinah.type == ObjectWhat.coffee && dinah.position > 0 {
            if sectGlider(theGlider, dinah.dest, false) {
                theGlider.vDesiredVel = Self.kFloorVentLift
                g4FanShift = -7
            }
        }
    }

    func webGlider(_ glider: Glider, _ webBounds: QDRect) {
        let kKillWebbedGlider = 150
        let hDist = ((Int(webBounds.right) - Int(glider.dest.right)) + (Int(webBounds.left) - Int(glider.dest.left))) >> 3
        let vDist = ((Int(webBounds.bottom) - Int(glider.dest.bottom)) + (Int(webBounds.top) - Int(glider.dest.top))) >> 3

        if glider.hDesiredVel != 0 {
            if evenFrame {
                glider.hVel = hDist
                glider.vVel = vDist
                playSound(Snd.webTwang, 310)
            }
        } else {
            glider.hDesiredVel = 0
            glider.vDesiredVel = 0
        }
        glider.wasMode += 1
        if glider.wasMode >= kKillWebbedGlider {
            glider.wasMode = 0
            startGliderFadingOut(glider)
            playSound(Snd.fadeOut, 901)
        }
    }
}
