import Foundation

/// Glider 4 rules that cannot be expressed by a PRO object alone. The
/// source is G-PlayUtils ExtractEventRects / ResetAnimate and G-PlayActive.
extension GamePlay {
    func resetGlider4RoomInteractions() {
        g4NextInteractionFrame.removeAll()
        g4FanShift = 0
        g4AirOut = false
        guard isGlider4Era else { return }
        if rt.glider4Rooms.indices.contains(thisRoomNumber),
           let condition = rt.glider4Rooms[thisRoomNumber].conditionCode {
            g4AirOut = condition == 1
        } else {
            // Legacy converted bundles encode airOut in each vent's initial state.
            g4AirOut = thisRoom.objects.contains { object in
                guard let object,
                      [ObjectWhat.floorVent, ObjectWhat.ceilingVent, ObjectWhat.ceilingBlower].contains(object.what),
                      case let .blower(_, _, initial, _, _, _) = object.data else { return false }
                return initial == 0
            }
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
        var bounds = original.bounds.offsetBy(dh: 0, dv: Glider4Importer.vShift)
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
            bounds = QDRect(top: Int16(far), left: Int16(middle - 8),
                            bottom: Int16(325 + Glider4Importer.vShift), right: Int16(middle + 8))
            action = GC.liftIt
        case 9, 10:
            if original.objectIs == 10, !original.isOn {
                bounds.bottom = bounds.top + 8
                action = GC.ductItUp
            } else {
                enabled = !g4AirOut
                bounds = QDRect(top: Int16(24 + Glider4Importer.vShift), left: Int16(middle - 8),
                                bottom: Int16(far), right: Int16(middle + 8))
                action = GC.dropIt
            }
        case 12:
            bounds = QDRect(top: bounds.top + 10, left: Int16(original.amount),
                            bottom: bounds.top + 30, right: bounds.left)
            action = GC.pushItLeft
        case 13:
            bounds = QDRect(top: bounds.top + 10, left: bounds.right,
                            bottom: bounds.top + 30, right: Int16(original.amount))
            action = GC.pushItRight
        case 16, 17, 20, 21:
            action = GC.rewardIt
        case 19:
            action = GC.rewardIt
            enabled = original.amount > 0
        case 24, 26, 28:
            if original.objectIs == 28, case let .switchObj(_, _, link, _, _) = object.data, link == -1 {
                return -1
            }
            action = GC.switchIt
        case 27:
            bounds.top -= 4
            bounds.bottom -= 12
            action = GC.shredIt
        case 29:
            bounds = QDRect(top: bounds.top + 24, left: bounds.left + 36,
                            bottom: bounds.bottom - 56, right: bounds.left + 38)
            action = GC.strumIt
        case 44, 45:
            guard object.what == ObjectWhat.invisTrans else { return -1 }
            bounds.left += 32
            bounds.right -= 32
            if original.objectIs == 44 {
                bounds.bottom = bounds.top + 8
            } else {
                bounds.top = bounds.bottom - 8
            }
            action = GC.transportIt
        default:
            return nil
        }
        return addActiveRect(bounds, action: action, who: who, isOn: enabled, doScrutinize: false)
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
            // The converted PRO sheet contains six flying balloon frames.
            enemy.frame = randomInt(6)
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
                dinahs[who].frame = (dinahs[who].frame + 1) % 6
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
                frame = 6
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
