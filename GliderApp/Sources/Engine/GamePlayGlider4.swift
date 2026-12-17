import Foundation

extension HouseObject {
    var isGlider4Vent: Bool {
        what == ObjectWhat.floorVent || what == ObjectWhat.ceilingVent || what == ObjectWhat.ceilingBlower
    }
}

/// Glider 4 rules that cannot be expressed by a PRO object alone. The
/// source is G-PlayUtils ExtractEventRects / ResetAnimate and G-PlayActive.
extension GamePlay {
    func resetGlider4RoomInteractions() {
        g4NextInteractionFrame.removeAll()
        g4FanShift = 0
        g4AirOut = false
        guard isGlider4Era else { return }
        // SetRoomState clears conditionCode when a thermostat restores air.
        // Converted houses store that mutable state on the vents; the
        // sidecar stays at its authored setting, even after restoring a save.
        for case let object? in thisRoom.objects where object.isGlider4Vent {
            if case let .blower(_, _, _, state, _, _) = object.data {
                g4AirOut = state == 0
                return
            }
        }
        if rt.glider4Rooms.indices.contains(thisRoomNumber) {
            g4AirOut = rt.glider4Rooms[thisRoomNumber].conditionCode == 1
        }
    }

    /// After the frame that catches the wind, DoSpecial moves a turning
    /// plane by shiftAmount only. Falling and steering resume after phase 11.
    func moveGlider4Turn(_ glider: Glider, toRight: Bool) {
        if gameFrame == g4TurnStartFrame {
            moveGlider(glider)
            return
        }
        glider.frame += 1
        glider.hVel = g4FanShift
        glider.vVel = 0
        glider.dest.offset(dh: g4FanShift, dv: 0)
        glider.destShadow.offset(dh: g4FanShift, dv: 0)
        if glider.frame >= 12 {
            glider.facingRight = toRight
            flagGliderNormal(glider)
        }
    }

    func createGlider4ActiveRects(_ who: Int) -> Int? {
        let master = masterObjects[who]
        guard isGlider4Era, rt.glider4Rooms.indices.contains(master.roomNum),
              let original = rt.glider4Rooms[master.roomNum].objects[master.objectNum],
              let object = master.theObject else { return nil }
        var bounds = original.bounds.offsetBy(dh: 0, dv: Glider4Importer.vShift).normalized
        var action = GC.ignoreIt
        var enabled = true
        switch object.data {
        case let .blower(_, _, _, state, _, _): enabled = state != 0
        case let .bonus(_, _, _, state, _): enabled = state != 0
        case let .appliance(_, _, _, _, _, state): enabled = state != 0
        default: break
        }
        let middle = (Int(bounds.left) + Int(bounds.right)) / 2
        let far = original.amount + Glider4Importer.vShift
        switch original.objectIs {
        case 1...4, 6, 42, 43:
            action = GC.dissolveIt
        case 5:
            action = GC.transportIt
        case 8:
            enabled = !g4AirOut
            bounds = QDRect(
                top: Int16(clamping: far),
                left: Int16(clamping: middle - 8),
                bottom: Int16(clamping: 325 + Glider4Importer.vShift),
                right: Int16(clamping: middle + 8)
            ).normalized
            action = GC.liftIt
        case 9, 10:
            if original.objectIs == 10, !original.isOn {
                bounds.bottom = Int16(clamping: Int(bounds.top) + 8)
                action = GC.ductItUp
            } else {
                enabled = !g4AirOut
                bounds = QDRect(
                    top: Int16(clamping: 24 + Glider4Importer.vShift),
                    left: Int16(clamping: middle - 8),
                    bottom: Int16(clamping: far),
                    right: Int16(clamping: middle + 8)
                ).normalized
                action = GC.dropIt
            }
        case 11:
            // G-PlayUtils.p:1608-1609 FrameCandle: 16 px wide column
            // (mid - 12, amount, mid + 4, boundRect.top); burn threshold is
            // boundRect.bottom - 48 (= top - 27 for 21 px candle); NO static body.
            let column = QDRect(
                top: Int16(clamping: far),
                left: Int16(clamping: middle - 12),
                bottom: bounds.top,
                right: Int16(clamping: middle + 4)
            ).normalized
            _ = addActiveRect(column, action: GC.liftIt, who: who, isOn: true, doScrutinize: false)
            let burnIndex = addActiveRect(column, action: GC.burnIt, who: who, isOn: true, doScrutinize: false)
            if burnIndex >= 0, burnIndex < hotSpots.count {
                hotSpots[burnIndex].g4BurnThreshold = Int(bounds.bottom) - 48
            }
            return burnIndex
        case 12:
            bounds = QDRect(
                top: Int16(clamping: Int(bounds.top) + 10),
                left: Int16(clamping: original.amount),
                bottom: Int16(clamping: Int(bounds.top) + 30),
                right: bounds.left
            ).normalized
            action = GC.pushItLeft
        case 13:
            bounds = QDRect(
                top: Int16(clamping: Int(bounds.top) + 10),
                left: bounds.right,
                bottom: Int16(clamping: Int(bounds.top) + 30),
                right: Int16(clamping: original.amount)
            ).normalized
            action = GC.pushItRight
        case 16, 17, 19, 20, 21:
            action = GC.rewardIt
        case 24, 26, 28:
            if original.objectIs == 28, case let .switchObj(_, _, link, _, _) = object.data, link == -1 {
                return -1
            }
            action = GC.switchIt
        case 27:
            bounds.top = Int16(clamping: Int(bounds.top) - 4)
            bounds.bottom = Int16(clamping: Int(bounds.bottom) - 12)
            bounds = bounds.normalized
            action = GC.shredIt
        case 29:
            bounds = QDRect(
                top: Int16(clamping: Int(bounds.top) + 24),
                left: Int16(clamping: Int(bounds.left) + 36),
                bottom: Int16(clamping: Int(bounds.bottom) - 56),
                right: Int16(clamping: Int(bounds.left) + 38)
            ).normalized
            action = GC.strumIt
        case 32, 33, 34, 35, 36:
            // G-PlayUtils.p:1637-1739, 1973-1974, 2080: drip, toaster, ball,
            // fishbowl, and tea kettle have NO lethal static base hotspots;
            // moving projectiles and kettle steam are handled natively.
            return -1
        case 44, 45:
            guard object.what == ObjectWhat.invisTrans else { return -1 }
            bounds.left = Int16(clamping: Int(bounds.left) + 32)
            bounds.right = Int16(clamping: Int(bounds.right) - 32)
            if original.objectIs == 44 {
                bounds.bottom = Int16(clamping: Int(bounds.top) + 8)
            } else {
                bounds.top = Int16(clamping: Int(bounds.bottom) - 8)
            }
            bounds = bounds.normalized
            action = GC.transportIt
        default:
            return nil
        }
        return addActiveRect(bounds, action: action, who: who, isOn: enabled, doScrutinize: false)
    }

    // MARK: - Native Glider 4 cycle objects (drip, toaster, ball, fish)

    private func g4ComputeLaunchVelocity(apexAmount: Int, resetFixed: Int, accel: Int) -> Int {
        // G-PlayUtils.p: tempInt := (amount + 32) * 32; velocity := 0;
        // repeat velocity += accel; tempInt += velocity until tempInt > reset;
        // velocity := -velocity
        var temp = (apexAmount + Glider4Importer.vShift + 32) * 32
        var velocity = 0
        var safety = 0
        repeat {
            velocity += accel
            temp += velocity
            safety += 1
        } while temp <= resetFixed && safety < 2000
        return -velocity
    }

    func configureGlider4Dynamic(_ d: inout Dinah, what: Int16, rect: QDRect, room: Int, index: Int) {
        guard rt.glider4Rooms.indices.contains(room),
              let original = rt.glider4Rooms[room].objects[index] else { return }
        let bounds = original.bounds.offsetBy(dh: 0, dv: Glider4Importer.vShift).normalized
        switch what {
        case ObjectWhat.toaster where original.objectIs == 33:
            // ReadyToast (G-PlayUtils.p:1653-1681): launches immediately on room
            // entry, accel = 8 (0.25 px/f^2), waits extra ticks between launches.
            let toastLeft = Int(bounds.left) + 3
            let baseBottom = Int(bounds.bottom) - 3
            d.dest = QDRect(x: toastLeft, y: baseBottom - 31, width: 32, height: 31)
            d.whole = d.dest
            d.hVel = Int(bounds.top)  // clip bottom against toaster top
            d.g4Reset = baseBottom * 32
            d.g4Position = d.g4Reset
            d.g4Velocity = g4ComputeLaunchVelocity(apexAmount: original.amount, resetFixed: d.g4Reset, accel: 8)
            d.g4DelayFrames = max(0, original.extra) / 2
            d.g4Phase = 60
            d.frame = 0
            d.timer = 0
            d.moving = true
            d.isG4Native = true
        case ObjectWhat.ball where original.objectIs == 34:
            // FrameBall (G-PlayUtils.p:1693-1713): accel = 8, bounces continuously.
            let baseBottom = Int(bounds.bottom)
            d.dest = QDRect(x: Int(bounds.left), y: baseBottom - 32, width: 32, height: 32)
            d.whole = d.dest
            d.g4Reset = baseBottom * 32
            d.g4Position = d.g4Reset
            d.g4Velocity = g4ComputeLaunchVelocity(apexAmount: original.amount, resetFixed: d.g4Reset, accel: 8)
            d.frame = 0
            d.moving = true
            d.isG4Native = true
        case ObjectWhat.fish where original.objectIs == 35:
            // ReadyFish (G-PlayUtils.p:1717-1739): launches immediately on room
            // entry, accel = 8, waits extra ticks between leaps.
            let fishLeft = Int(bounds.left) + 8
            let baseBottom = Int(bounds.top) + 24
            d.dest = QDRect(x: fishLeft, y: baseBottom - 16, width: 16, height: 16)
            d.whole = d.dest
            d.g4Reset = baseBottom * 32
            d.g4Position = d.g4Reset
            d.g4Velocity = g4ComputeLaunchVelocity(apexAmount: original.amount, resetFixed: d.g4Reset, accel: 8)
            d.g4DelayFrames = max(0, original.extra) / 2
            d.g4Phase = 69
            d.frame = 3
            d.timer = 0
            d.moving = true
            d.isG4Native = true
        case ObjectWhat.drip where original.objectIs == 32:
            // FrameDrip (G-PlayUtils.p:1637-1648): 8-frame swell, +5 px release,
            // accel = 12 (0.375 px/f^2), landing-only drop sound.
            let holdRect = QDRect(x: Int(bounds.left), y: Int(bounds.top), width: 16, height: 13)
            d.g4HoldRect = holdRect
            d.dest = holdRect
            d.whole = holdRect
            d.g4Position = Int(holdRect.bottom) * 32
            d.g4Reset = (original.amount + Glider4Importer.vShift) * 32
            d.g4Velocity = 0
            d.g4Phase = 53
            d.frame = 0
            d.moving = false
            d.isG4Native = true
        default:
            break
        }
    }

    func handleGlider4Dynamic(_ who: Int) {
        switch dinahs[who].type {
        case ObjectWhat.toaster:
            handleGlider4Toast(who)
        case ObjectWhat.ball:
            handleGlider4Ball(who)
        case ObjectWhat.fish:
            handleGlider4Fish(who)
        case ObjectWhat.drip:
            handleGlider4Drip(who)
        default:
            break
        }
    }

    private func handleGlider4Toast(_ who: Int) {
        if dinahs[who].moving {
            if !evenFrame {
                dinahs[who].frame = (dinahs[who].frame + 1) % GC.numBreadPicts
            }
            dinahs[who].g4Velocity += 8
            dinahs[who].g4Position += dinahs[who].g4Velocity
            if dinahs[who].g4Position > dinahs[who].g4Reset {
                playSound(Snd.toastLand, 305)
                dinahs[who].g4Velocity = -dinahs[who].g4Velocity
                dinahs[who].g4Position = dinahs[who].g4Reset
                dinahs[who].timer = dinahs[who].g4DelayFrames
                dinahs[who].moving = false
                dinahs[who].g4Phase = 0
            }
            let newBottom = dinahs[who].g4Position >> 5
            let diff = newBottom - Int(dinahs[who].dest.bottom)
            dinahs[who].dest.offset(dh: 0, dv: diff)
            dinahs[who].whole = dinahs[who].dest
            if dinahs[who].moving {
                checkDynamicCollision(who, theGlider)
            }
        } else {
            if dinahs[who].timer <= 0 {
                playSound(Snd.toastLaunch, 304)
                dinahs[who].moving = true
                dinahs[who].g4Phase = 60
                dinahs[who].frame = 0
            } else {
                dinahs[who].timer -= 1
            }
        }
    }

    private func handleGlider4Ball(_ who: Int) {
        checkDynamicCollision(who, theGlider)
        dinahs[who].g4Velocity += 8
        dinahs[who].g4Position += dinahs[who].g4Velocity
        if dinahs[who].g4Position > dinahs[who].g4Reset {
            playSound(Snd.bounce, 307)
            dinahs[who].g4Velocity = -dinahs[who].g4Velocity
            dinahs[who].g4Position = dinahs[who].g4Reset
        }
        let newBottom = dinahs[who].g4Position >> 5
        let diff = newBottom - Int(dinahs[who].dest.bottom)
        dinahs[who].dest.offset(dh: 0, dv: diff)
        dinahs[who].whole = dinahs[who].dest
    }

    private func handleGlider4Fish(_ who: Int) {
        if dinahs[who].moving {
            let v = dinahs[who].g4Velocity
            if v > -16 && v < 16 {
                dinahs[who].frame = 3
            } else if v < 0 {
                dinahs[who].frame = 0
            } else {
                dinahs[who].frame = 2
            }
            dinahs[who].g4Velocity += 8
            dinahs[who].g4Position += dinahs[who].g4Velocity
            if dinahs[who].g4Position > dinahs[who].g4Reset {
                playSound(Snd.drop, 309)
                dinahs[who].g4Velocity = -dinahs[who].g4Velocity
                dinahs[who].g4Position = dinahs[who].g4Reset
                dinahs[who].timer = dinahs[who].g4DelayFrames
                dinahs[who].moving = false
                dinahs[who].frame = 3
            }
            let newBottom = dinahs[who].g4Position >> 5
            let diff = newBottom - Int(dinahs[who].dest.bottom)
            dinahs[who].dest.offset(dh: 0, dv: diff)
            dinahs[who].whole = dinahs[who].dest
            if dinahs[who].moving {
                checkDynamicCollision(who, theGlider)
            }
        } else {
            dinahs[who].frame = 3
            if dinahs[who].timer <= 0 {
                playSound(Snd.drop, 309)
                dinahs[who].moving = true
                dinahs[who].frame = 0
            } else {
                dinahs[who].timer -= 1
            }
        }
    }

    private func handleGlider4Drip(_ who: Int) {
        if dinahs[who].g4Phase < 57 {
            if evenFrame {
                dinahs[who].g4Phase += 1
                if dinahs[who].g4Phase == 57 {
                    dinahs[who].g4Position += 160  // +5 px release offset
                    dinahs[who].moving = true
                    let dropBottom = dinahs[who].g4Position >> 5
                    dinahs[who].dest = QDRect(
                        x: Int(dinahs[who].g4HoldRect.left),
                        y: dropBottom - 14, width: 16, height: 14)
                    dinahs[who].frame = 4
                } else {
                    dinahs[who].frame = dinahs[who].g4Phase - 53
                }
            }
            dinahs[who].whole = dinahs[who].dest
        } else {
            checkDynamicCollision(who, theGlider)
            dinahs[who].g4Velocity += 12
            dinahs[who].g4Position += dinahs[who].g4Velocity
            if dinahs[who].g4Position > dinahs[who].g4Reset {
                playSound(Snd.drop, 309)
                dinahs[who].g4Velocity = 0
                dinahs[who].g4Position = Int(dinahs[who].g4HoldRect.bottom) * 32
                dinahs[who].dest = dinahs[who].g4HoldRect
                dinahs[who].g4Phase = 53
                dinahs[who].frame = 0
                dinahs[who].moving = false
            } else {
                let newBottom = dinahs[who].g4Position >> 5
                let diff = newBottom - Int(dinahs[who].dest.bottom)
                dinahs[who].dest.offset(dh: 0, dv: diff)
            }
            dinahs[who].whole = dinahs[who].dest
        }
    }

    func isGlider4RoomEnemy(_ type: Int16) -> Bool {
        isGlider4Era && (type == ObjectWhat.dartLf || type == ObjectWhat.copterLf
                        || type == ObjectWhat.balloon)
    }

    func completeGlider4RoomEnemies() {
        guard isGlider4Era, rt.glider4Rooms.indices.contains(thisRoomNumber) else { return }
        let room = rt.glider4Rooms[thisRoomNumber]
        let types = [ObjectWhat.dartLf, ObjectWhat.copterLf, ObjectWhat.balloon]
        guard types.indices.contains(room.animateKind) else { return }
        let desired = max(0, min(16, room.animateNumber))
        let present = dinahs.filter { isGlider4RoomEnemy($0.type) }.count
        guard desired > present else { return }
        // PRO only has 24 object slots, while G4 has 16 objects PLUS 16
        // animates. Additional animates must not displace room furniture.
        for _ in present..<desired {
            let type = types[room.animateKind]
            let object = HouseObject(what: type, data: .enemy(
                topLeft: .zero, length: 0, delay: 0, byte0: 0, initial: 1, state: 1))
            addDynamicObject(what: type, where: .zero, who: object,
                             room: thisRoomNumber, index: -1, isOn: true)
        }
    }

    private var hasNativeG4Balloons: Bool {
        guard let sheet = sprites.image(GC.balloonPictID) else { return false }
        return sheet.width == 32 && sheet.height >= 288
    }

    /// ResetAnimate starts completely outside the room and randomizes the
    /// first appearance. Subsequent appearances use the house's exact delay.
    func resetGlider4Enemy(_ enemy: inout Dinah, firstAppearance: Bool) {
        let ticksPerFrame = 2
        var delayTicks = enemy.count * ticksPerFrame
        if rt.glider4Rooms.indices.contains(enemy.room) {
            delayTicks = rt.glider4Rooms[enemy.room].animateDelay
        }
        enemy.count = max(1, delayTicks / ticksPerFrame)
        enemy.timer = enemy.count
        if firstAppearance {
            enemy.timer = (randomInt(delayTicks + 120) + 60) / ticksPerFrame
        }
        switch enemy.type {
        case ObjectWhat.dartLf:
            enemy.dest = QDRect(x: 512, y: randomInt(150) + Glider4Importer.vShift, width: 64, height: 22)
            enemy.hVel = -8
            enemy.vVel = 1
            enemy.frame = 0
        case ObjectWhat.copterLf:
            enemy.dest = QDRect(x: randomInt(256) + 256, y: -32 + Glider4Importer.vShift, width: 32, height: 32)
            enemy.hVel = -4
            enemy.vVel = 2
            enemy.frame = randomInt(8)
        default:
            enemy.dest = QDRect(x: randomInt(400) + 50, y: 342 + Glider4Importer.vShift, width: 32, height: 32)
            enemy.hVel = 0
            enemy.vVel = -3
            if hasNativeG4Balloons {
                enemy.frame = randomInt(8)
            } else {
                enemy.frame = randomInt(6)
            }
        }
        enemy.whole = enemy.dest
        enemy.moving = false
    }

    func handleGlider4Enemy(_ who: Int) {
        guard dinahs[who].active else { return }
        if !dinahs[who].moving {
            dinahs[who].timer -= 1
            if dinahs[who].timer <= 0 { dinahs[who].moving = true }
            return
        }
        let falling = dinahs[who].vVel == 12
        if !falling {
            checkDynamicCollision(who, theGlider)
            if dinahs[who].type == ObjectWhat.copterLf {
                dinahs[who].frame = (dinahs[who].frame + 1) % 8
            } else if dinahs[who].type == ObjectWhat.balloon {
                if hasNativeG4Balloons {
                    dinahs[who].frame = (dinahs[who].frame + 1) % 8
                } else {
                    dinahs[who].frame = (dinahs[who].frame + 1) % 6
                }
            }
        }
        let old = dinahs[who].dest
        dinahs[who].dest.offset(dh: dinahs[who].hVel, dv: dinahs[who].vVel)
        let next = dinahs[who].dest
        dinahs[who].whole = QDRect(top: min(old.top, next.top), left: min(old.left, next.left),
                                  bottom: max(old.bottom, next.bottom), right: max(old.right, next.right))
        // MoveAnimates waits for the entire sprite to leave the 512x342
        // screen, including the area cropped away by the modern title bar.
        let visible = QDRect(x: 0, y: Glider4Importer.vShift, width: 512, height: 342)
        if !dinahs[who].whole.intersects(visible) {
            var enemy = dinahs[who]
            resetGlider4Enemy(&enemy, firstAppearance: false)
            dinahs[who] = enemy
        }
    }

    /// G4 HandleBand does not consume the band on impact. One shot can hit
    /// several enemies, but each enemy pays only once and then falls at 12.
    func hitGlider4Enemies(with band: QDRect) {
        for i in dinahs.indices where isGlider4RoomEnemy(dinahs[i].type)
            && dinahs[i].moving && dinahs[i].vVel != 12 {
            guard dinahs[i].dest.intersects(band) else { continue }
            var points = 300
            var frame = 1
            if dinahs[i].type == ObjectWhat.copterLf {
                points = 200
                frame = 8
            } else if dinahs[i].type == ObjectWhat.balloon {
                points = 100
                if hasNativeG4Balloons {
                    frame = 8
                } else {
                    frame = 6
                }
            }
            dinahs[i].frame = frame
            dinahs[i].hVel = 0
            dinahs[i].vVel = 12
            theScore += points
            if dinahs[i].type == ObjectWhat.balloon {
                playSound(Snd.pop, 407)
            } else {
                playSound(Snd.paperCrunch, 410)
            }
            onScoreChanged()
        }
    }
}
