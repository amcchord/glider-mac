import Foundation

/// Master object list, hot spots and object state - ported from Objects.c
/// and ObjectRects.c.
extension GamePlay {
    func customPictRect(_ pictID: Int) -> QDRect? {
        guard let img = sprites.image(pictID) else { return nil }
        return QDRect(x: 0, y: 0, width: img.width, height: img.height)
    }

    func srcRect(_ what: Int16) -> QDRect {
        rt.objectRectOverrides[what] ?? SrcRects.object[what] ?? .zero
    }

    // MARK: - ListAllLocalObjects

    func listAllLocalObjects() {
        masterObjects.removeAll()
        numLocalMasterObjects = 0
        hotSpots.removeAll()
        numChimes = 0

        listOneRoomsObjects(GC.centralRoom)

        // Correlate links to local list indices.
        for i in masterObjects.indices {
            if masterObjects[i].roomLink != -1 && masterObjects[i].objectLink != -1 {
                for n in masterObjects.indices {
                    if masterObjects[i].roomLink == masterObjects[n].roomNum
                        && masterObjects[i].objectLink == masterObjects[n].objectNum {
                        masterObjects[i].localLink = n
                    }
                }
            }
        }
    }

    private func listOneRoomsObjects(_ which: Int) {
        let roomNum = localNumbers[which]
        guard roomNum != GC.roomIsEmpty else { return }
        for n in 0..<GC.maxRoomObs {
            guard masterObjects.count < GC.maxMasterObjects else { break }
            let obj = rt.house.rooms[roomNum].objects[n]
            var master = MasterObject()
            master.roomNum = roomNum
            master.objectNum = n
            if let obj {
                master.roomLink = rt.roomLinked(obj)
                master.objectLink = rt.objectLinked(obj)
            }
            master.localLink = -1
            master.theObject = obj
            let index = masterObjects.count
            masterObjects.append(master)
            // A saved G4 trick bonus may carry the spent state from an
            // older conversion. Its authored amount resets on each entry.
            let isVisitBonus = isGlider4Era && obj?.what == ObjectWhat.invisBonus
                && rt.glider4Rooms.indices.contains(roomNum)
                && rt.glider4Rooms[roomNum].objects[n]?.objectIs == 19
            if which == GC.centralRoom, isVisitBonus || rt.isValid(room: roomNum, index: n) {
                masterObjects[index].hotNum = createActiveRects(index)
            }
            if which == GC.centralRoom {
                numLocalMasterObjects += 1
            }
        }
    }

    // MARK: - AddActiveRect / CreateActiveRects

    @discardableResult
    func addActiveRect(_ bounds: QDRect, action: Int, who: Int, isOn: Bool, doScrutinize: Bool) -> Int {
        guard hotSpots.count < GC.maxHotSpots else { return -1 }
        var spot = HotSpot()
        spot.bounds = bounds
        spot.action = action
        spot.who = who
        spot.isOn = isOn
        spot.stillOver = false
        spot.doScrutinize = doScrutinize
        hotSpots.append(spot)
        return hotSpots.count - 1
    }

    /// Validates a transport link target before activating or entering it.
    func isValidTransportTarget(room: Int, object: Int) -> Bool {
        if isGlider4Era {
            if object == Int(Glider4Importer.exitHouseWho) {
                return true
            }
            if object == Int(Glider4Importer.defaultArrivalWho) {
                return room >= 0 && room < rt.numberOfRooms
            }
        }
        guard room >= 0, room < rt.numberOfRooms,
              object >= 0, object < GC.maxRoomObs else {
            return false
        }
        return rt.house.rooms[room].objects[object] != nil
    }

    /// CreateActiveRects (ObjectRects.c): the collision rectangles for one
    /// master object. Returns the (last) hot spot index created.
    func createActiveRects(_ who: Int) -> Int {
        if let result = createGlider4ActiveRects(who) { return result }
        let master = masterObjects[who]
        if isGlider4Era, rt.glider4Rooms.indices.contains(master.roomNum),
           rt.glider4Rooms[master.roomNum].objects[master.objectNum] == nil,
           let object = master.theObject, object.what == ObjectWhat.invisTrans,
           case let .transport(_, _, _, target, _) = object.data,
           target == Glider4Importer.exitHouseWho {
            // The synthetic right-wall marker is for the explorer. Actual
            // G4 exits use destRect.left > 500, not token overlap.
            return -1
        }
        // Glider 4 air columns are 16 px wide for both floor and ceiling
        // vents (G-PlayUtils ExtractEventRects: mid-8 to mid+8), and its
        // fan wind is a 20 px band starting 10 px below the fan's top.
        let kFloorColumnWide: Int
        let kCeilingColumnWide: Int
        let kFanColumnThick: Int
        let kFanColumnDown: Int
        let kDeadlyFlameHeight: Int
        if isGlider4Era {
            kFloorColumnWide = 16
            kCeilingColumnWide = 16
            kFanColumnThick = 20
            kFanColumnDown = 10
            kDeadlyFlameHeight = 27
        } else {
            kFloorColumnWide = 4
            kCeilingColumnWide = 24
            kFanColumnThick = 16
            kFanColumnDown = 20
            kDeadlyFlameHeight = 24
        }
        let kStoolThick = 25
        let kShredderActiveHigh = 40

        guard let theObject = masterObjects[who].theObject else { return -1 }
        var hotSpotNumber = -1
        let what = theObject.what

        func halfWide(_ what: Int16) -> Int {
            (SrcRects.object[what]?.width ?? 0) / 2
        }

        switch theObject.data {
        case let .blower(topLeft, distance, _, state, vector, tall):
            let isOn = state != 0
            switch what {
            case ObjectWhat.floorVent, ObjectWhat.floorBlower, ObjectWhat.sewerGrate,
                 ObjectWhat.grecoVent, ObjectWhat.sewerBlower:
                var bounds = QDRect(top: Int16(clamping: -Int(distance)), left: 0, bottom: 0, right: Int16(kFloorColumnWide))
                bounds.offset(dh: halfWide(what) - kFloorColumnWide / 2, dv: 0)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.liftIt, who: who, isOn: isOn, doScrutinize: false)
            case ObjectWhat.ceilingVent, ObjectWhat.ceilingBlower:
                var bounds = QDRect(top: 0, left: 0, bottom: distance, right: Int16(kCeilingColumnWide))
                bounds.offset(dh: halfWide(what) - kCeilingColumnWide / 2, dv: 0)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dropIt, who: who, isOn: isOn, doScrutinize: false)
            case ObjectWhat.leftFan:
                var bounds = QDRect(x: 0, y: 0, width: 13, height: 43)
                bounds.offset(dh: Int(topLeft.h) + 16, dv: Int(topLeft.v) + 12)
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
                bounds = QDRect(x: 0, y: 0, width: Int(distance), height: kFanColumnThick)
                bounds.offset(dh: -Int(distance), dv: kFanColumnDown)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.pushItLeft, who: who, isOn: isOn, doScrutinize: false)
            case ObjectWhat.rightFan:
                var bounds = QDRect(x: 0, y: 0, width: 13, height: 43)
                bounds.offset(dh: Int(topLeft.h) + 6, dv: Int(topLeft.v) + 12)
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
                bounds = QDRect(x: 0, y: 0, width: Int(distance), height: kFanColumnThick)
                bounds.offset(dh: SrcRects.object[ObjectWhat.rightFan]?.width ?? 40, dv: kFanColumnDown)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.pushItRight, who: who, isOn: isOn, doScrutinize: false)
            case ObjectWhat.taper, ObjectWhat.candle, ObjectWhat.stubby, ObjectWhat.tiki, ObjectWhat.bbq:
                // flame column
                var hOffset = halfWide(what) - kFloorColumnWide / 2
                if what == ObjectWhat.candle {
                    // PRO offsets left by 2 via topLeft.h - 2; Glider 4's
                    // FrameCandle builds the column as mid-12 ... mid+4.
                    if isGlider4Era {
                        hOffset -= 4
                    } else {
                        hOffset -= 2
                    }
                }
                if what == ObjectWhat.stubby {
                    hOffset -= 1
                }
                var bottomExtra = 0
                if what == ObjectWhat.bbq {
                    bottomExtra = 8
                }
                var bounds = QDRect(top: Int16(clamping: -Int(distance)), left: 0, bottom: Int16(bottomExtra), right: Int16(kFloorColumnWide))
                bounds.offset(dh: hOffset, dv: 0)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                if bounds.height > kDeadlyFlameHeight {
                    var lift = bounds
                    lift.bottom = Int16(clamping: Int(lift.bottom) - kDeadlyFlameHeight)
                    hotSpotNumber = addActiveRect(lift, action: GC.liftIt, who: who, isOn: true, doScrutinize: false)
                    var burn = bounds
                    burn.top = Int16(clamping: Int(burn.bottom) - kDeadlyFlameHeight + 2)
                    hotSpotNumber = addActiveRect(burn, action: GC.burnIt, who: who, isOn: true, doScrutinize: false)
                } else {
                    hotSpotNumber = addActiveRect(bounds, action: GC.burnIt, who: who, isOn: true, doScrutinize: false)
                }
                // dissolve body
                var body = QDRect.zero
                switch what {
                case ObjectWhat.taper:
                    body = QDRect(x: Int(topLeft.h) + 6, y: Int(topLeft.v) + 11, width: 7, height: 48)
                case ObjectWhat.candle:
                    body = QDRect(x: Int(topLeft.h) + 9, y: Int(topLeft.v) + 11, width: 8, height: 20)
                case ObjectWhat.stubby:
                    body = QDRect(x: Int(topLeft.h) + 1, y: Int(topLeft.v) + 11, width: 15, height: 26)
                case ObjectWhat.tiki:
                    body = QDRect(x: Int(topLeft.h) + 6, y: Int(topLeft.v) + 6, width: 15, height: 14)
                case ObjectWhat.bbq:
                    body = QDRect(x: Int(topLeft.h) + 6, y: Int(topLeft.v) + 8, width: 52, height: 17)
                default:
                    break
                }
                hotSpotNumber = addActiveRect(body, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.invisBlower:
                switch Int(vector) & 0x0F {
                case 1:
                    var bounds = QDRect(top: Int16(clamping: -Int(distance) - 24), left: 0, bottom: 0, right: Int16(kFloorColumnWide))
                    bounds.offset(dh: 12 - kFloorColumnWide / 2, dv: 24)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.liftIt, who: who, isOn: isOn, doScrutinize: false)
                case 2:
                    var bounds = QDRect(x: 0, y: 0, width: Int(distance) + 24, height: kFanColumnThick)
                    bounds.offset(dh: 0, dv: 12 - kFanColumnThick / 2)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.pushItRight, who: who, isOn: isOn, doScrutinize: false)
                case 4:
                    var bounds = QDRect(x: 0, y: 0, width: kFloorColumnWide, height: Int(distance) + 24)
                    bounds.offset(dh: 12 - kFloorColumnWide / 2, dv: 0)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.dropIt, who: who, isOn: isOn, doScrutinize: false)
                case 8:
                    var bounds = QDRect(x: 0, y: 0, width: Int(distance) + 24, height: kFanColumnThick)
                    bounds.offset(dh: -Int(distance), dv: 12 - kFanColumnThick / 2)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.pushItLeft, who: who, isOn: isOn, doScrutinize: false)
                default:
                    break
                }
            case ObjectWhat.liftArea:
                let bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: Int(distance), height: Int(tall) * 2)
                var action = GC.liftIt
                switch Int(vector) & 0x0F {
                case 1: action = GC.liftIt
                case 2: action = GC.pushItRight
                case 4: action = GC.dropIt
                case 8: action = GC.pushItLeft
                default: break
                }
                _ = bounds
                hotSpotNumber = addActiveRect(bounds, action: action, who: who, isOn: isOn, doScrutinize: false)
            default:
                break
            }

        case let .furniture(bounds, _):
            switch what {
            case ObjectWhat.books:
                var b = bounds
                b.right -= 2
                hotSpotNumber = addActiveRect(b, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.manhole:
                var b = bounds
                b.left = Int16(Int(b.left) + GC.gliderWide + 3)
                b.right = Int16(Int(b.right) - GC.gliderWide - 3)
                b.top = Int16(GC.floorLimit - 1)
                b.bottom = Int16(GC.tileHigh)
                hotSpotNumber = addActiveRect(b, action: GC.ignoreGround, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.invisBounce:
                hotSpotNumber = addActiveRect(bounds, action: GC.bounceIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.stool:
                var b = bounds
                b.left += 1
                b.right -= 1
                b.top += 1
                b.bottom = Int16(Int(b.top) + kStoolThick)
                hotSpotNumber = addActiveRect(b, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            default:
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            }

        case let .bonus(topLeft, length, _, state, _):
            switch what {
            case ObjectWhat.greaseRt:
                if state != 0 {
                    var bounds = zeroCorner(srcRect(what))
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.rewardIt, who: who, isOn: true, doScrutinize: false)
                } else {
                    var bounds: QDRect
                    if isGlider4Era {
                        let art = srcRect(what)
                        bounds = QDRect(
                            top: Int16(clamping: art.height - 5), left: Int16(clamping: art.width),
                            bottom: Int16(clamping: art.height), right: Int16(clamping: art.width + Int(length)))
                    } else {
                        bounds = QDRect(top: -2, left: 0, bottom: 0, right: Int16(clamping: Int(length) - 5))
                        bounds.offset(dh: 32 - 1, dv: 27)
                    }
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.slideIt, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.greaseLf:
                if state != 0 {
                    var bounds = zeroCorner(srcRect(what))
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.rewardIt, who: who, isOn: true, doScrutinize: false)
                } else {
                    var bounds = QDRect(top: -2, left: Int16(clamping: -Int(length) + 5), bottom: 0, right: 0)
                    bounds.offset(dh: 1, dv: 27)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.slideIt, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.sparkle:
                break
            case ObjectWhat.slider:
                let bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: Int(length), height: 16)
                hotSpotNumber = addActiveRect(bounds, action: GC.slideIt, who: who, isOn: true, doScrutinize: false)
            default:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.rewardIt, who: who, isOn: state != 0, doScrutinize: false)
            }

        case let .transport(topLeft, tall, where_, whoByte, wide):
            switch what {
            case ObjectWhat.upStairs:
                let bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: 112, height: 32)
                hotSpotNumber = addActiveRect(bounds, action: GC.moveItUp, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.downStairs:
                var bounds = QDRect(top: -56, left: -80, bottom: 0, right: 0)
                bounds.offset(dh: SrcRects.object[ObjectWhat.downStairs]?.width ?? 160, dv: 170)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.moveItDown, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.mailboxLf:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    var bounds = QDRect(top: 0, left: -72, bottom: 40, right: 0)
                    bounds.offset(dh: 30, dv: 16)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.mailItLeft, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.mailboxRt:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    var bounds = QDRect(x: 0, y: 0, width: 72, height: 40)
                    bounds.offset(dh: 79, dv: 16)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.mailItRight, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.floorTrans:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    var bounds = QDRect(top: -48, left: 0, bottom: 0, right: 76)
                    bounds.offset(dh: -8, dv: SrcRects.object[ObjectWhat.floorTrans]?.height ?? 15)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.ductItDown, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.ceilingTrans:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    var bounds = QDRect(x: 0, y: 0, width: 76, height: 48)
                    bounds.offset(dh: -8, dv: 0)
                    bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                    hotSpotNumber = addActiveRect(bounds, action: GC.ductItUp, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.doorInLf:
                var bounds = QDRect(x: 0, y: 52, width: 16, height: 240)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreLeftWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.doorInRt:
                var bounds = QDRect(x: 128, y: 52, width: 16, height: 240)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreRightWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.doorExRt:
                var bounds = QDRect(x: 0, y: 52, width: 16, height: 240)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreRightWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.doorExLf:
                var bounds = QDRect(x: 0, y: 52, width: 16, height: 240)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreLeftWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.windowInLf:
                var bounds = QDRect(x: 0, y: 96, width: 16, height: 44)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreLeftWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.windowInRt:
                var bounds = QDRect(x: 4, y: 96, width: 16, height: 44)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreRightWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.windowExRt:
                var bounds = QDRect(x: 0, y: 96, width: 16, height: 44)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreRightWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.windowExLf:
                var bounds = QDRect(x: 0, y: 96, width: 16, height: 44)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreLeftWall, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.invisTrans:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    var bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: 64, height: 32)
                    bounds.bottom = Int16(clamping: Int(bounds.top) + Int(tall))
                    bounds.right = Int16(clamping: Int(bounds.right) + Int(wide))
                    hotSpotNumber = addActiveRect(bounds, action: GC.transportIt, who: who, isOn: true, doScrutinize: false)
                }
            case ObjectWhat.deluxeTrans:
                if whoByte != 255, isValidTransportTarget(room: master.roomLink, object: master.objectLink) {
                    let w = (Int(tall) & 0xFF00) >> 8
                    let t = Int(tall) & 0x00FF
                    let bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: w * 4, height: t * 4)
                    let isOn = (Int(wide) & 0x0F) != 0
                    hotSpotNumber = addActiveRect(bounds, action: GC.transportIt, who: who, isOn: isOn, doScrutinize: false)
                }
            default:
                break
            }
            _ = where_

        case let .switchObj(topLeft, _, where_, _, _):
            switch what {
            case ObjectWhat.soundTrigger:
                let bounds = QDRect(x: Int(topLeft.h), y: Int(topLeft.v), width: 48, height: 48)
                hotSpotNumber = addActiveRect(bounds, action: GC.soundIt, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.trigger, ObjectWhat.lgTrigger:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                if where_ != -1 {
                    hotSpotNumber = addActiveRect(bounds, action: GC.triggerIt, who: who, isOn: true, doScrutinize: false)
                }
            default:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                // Glider 4 thermostats are room-wide airOnIt controls, not
                // switches linked to a single object.
                let isGlider4Thermostat = isGlider4Era && what == ObjectWhat.thermostat
                if where_ != -1 || isGlider4Thermostat {
                    hotSpotNumber = addActiveRect(bounds, action: GC.switchIt, who: who, isOn: true, doScrutinize: false)
                }
            }

        case .light:
            break

        case let .appliance(topLeft, _, _, _, _, state):
            switch what {
            case ObjectWhat.shredder:
                var bounds = srcRect(what)
                bounds.bottom = Int16(Int(bounds.top) + kShredderActiveHigh)
                bounds.right = Int16(Int(bounds.right) + 48)
                bounds = zeroCorner(bounds)
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                bounds.offset(dh: -24, dv: -36)
                hotSpotNumber = addActiveRect(bounds, action: GC.shredIt, who: who, isOn: state != 0, doScrutinize: true)
            case ObjectWhat.guitar:
                var bounds = QDRect(x: 0, y: 0, width: 8, height: 96)
                bounds.offset(dh: Int(topLeft.h) + 34, dv: Int(topLeft.v) + 32)
                hotSpotNumber = addActiveRect(bounds, action: GC.strumIt, who: who, isOn: true, doScrutinize: false)
            case ObjectWhat.outlet:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreIt, who: who, isOn: state != 0, doScrutinize: false)
            case ObjectWhat.macPlus where isGlider4Era:
                // In Glider 4 the Mac is furniture with teeth: macTsh is on
                // the crashIt list, so flying into it kills you.
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.microwave:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
                var zapZone = bounds
                zapZone.bottom = zapZone.top
                zapZone.top = 0
                hotSpotNumber = addActiveRect(zapZone, action: GC.microwaveIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.customPict, ObjectWhat.cds:
                if what == ObjectWhat.customPict {
                    break
                }
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            default:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            }

        case let .enemy(topLeft, _, _, _, _, _):
            switch what {
            case ObjectWhat.fish:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.dissolveIt, who: who, isOn: true, doScrutinize: true)
            case ObjectWhat.cobweb:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                bounds.left -= 24
                bounds.right += 24
                bounds.top -= 10
                bounds.bottom += 10
                hotSpotNumber = addActiveRect(bounds, action: GC.webIt, who: who, isOn: true, doScrutinize: true)
            default:
                var bounds = zeroCorner(srcRect(what))
                bounds.offset(dh: Int(topLeft.h), dv: Int(topLeft.v))
                hotSpotNumber = addActiveRect(bounds, action: GC.ignoreIt, who: who, isOn: true, doScrutinize: false)
            }

        case let .clutter(bounds, _):
            if what == ObjectWhat.chimes {
                numChimes += 1
                var b = zeroCorner(srcRect(ObjectWhat.chimes))
                b.offset(dh: Int(bounds.left), dv: Int(bounds.top))
                hotSpotNumber = addActiveRect(b, action: GC.chimeIt, who: who, isOn: true, doScrutinize: false)
            }
        }

        return hotSpotNumber
    }

    func zeroCorner(_ r: QDRect) -> QDRect {
        QDRect(x: 0, y: 0, width: r.width, height: r.height)
    }

    // MARK: - Object state (Objects.c SetObjectState / GetObjectState)

    /// SetObjectState. `local` is the master-object index of the target
    /// object if it is in the current locale.
    @discardableResult
    func setObjectState(room: Int, object: Int, action: Int16, local: Int) -> Bool {
        guard room >= 0, room < rt.numberOfRooms,
              object >= 0, object < GC.maxRoomObs,
              var obj = rt.house.rooms[room].objects[object] else {
            return false
        }
        var changed = false

        func applyAction(_ current: Bool) -> (Bool, Bool) {
            switch action {
            case GC.toggle:
                return (!current, true)
            case GC.forceOn:
                return (true, current == false)
            case GC.forceOff:
                return (false, current == true)
            default:
                return (current, false)
            }
        }

        switch obj.data {
        case let .blower(topLeft, distance, initial, state, vector, tall):
            switch obj.what {
            case ObjectWhat.taper, ObjectWhat.candle, ObjectWhat.stubby, ObjectWhat.tiki, ObjectWhat.bbq:
                changed = false
            default:
                let (new, didChange) = applyAction(state != 0)
                newState = new
                changed = didChange
                let stateByte: UInt8
                if new {
                    stateByte = 1
                } else {
                    stateByte = 0
                }
                obj.data = .blower(topLeft: topLeft, distance: distance, initial: initial,
                                   state: stateByte, vector: vector, tall: tall)
                if changed, local != -1 {
                    masterObjects[local].theObject = obj
                    if new {
                        playSound(Snd.blowerOn, 701)
                    } else if !isGlider4Era {
                        playSound(Snd.blowerOff, 701)
                    }
                    if masterObjects[local].hotNum != -1 {
                        hotSpots[masterObjects[local].hotNum].isOn = new
                    }
                }
            }
        case let .bonus(topLeft, length, points, state, initial):
            changed = state != 0
            newState = false
            obj.data = .bonus(topLeft: topLeft, length: length, points: points, state: 0, initial: initial)
            if changed, local != -1 {
                masterObjects[local].theObject = obj
                if room == thisRoomNumber, masterObjects[local].hotNum != -1 {
                    hotSpots[masterObjects[local].hotNum].isOn = false
                }
            }
        case let .transport(topLeft, tall, where_, who, wide) where obj.what == ObjectWhat.deluxeTrans:
            let current = (Int(wide) & 0x0F) != 0
            let (new, didChange) = applyAction(current)
            newState = new
            changed = didChange
            let lowNibble: Int
            if new {
                lowNibble = 1
            } else {
                lowNibble = 0
            }
            let newWide = UInt8((Int(wide) & 0xF0) + lowNibble)
            obj.data = .transport(topLeft: topLeft, tall: tall, where_: where_, who: who, wide: newWide)
            if changed, local != -1 {
                masterObjects[local].theObject = obj
                if masterObjects[local].hotNum != -1 {
                    hotSpots[masterObjects[local].hotNum].isOn = new
                }
            }
        case let .light(topLeft, length, byte0, byte1, initial, state):
            let (new, didChange) = applyAction(state != 0)
            newState = new
            changed = didChange
            let stateByte: UInt8
            if new {
                stateByte = 1
            } else {
                stateByte = 0
            }
            obj.data = .light(topLeft: topLeft, length: length, byte0: byte0, byte1: byte1,
                              initial: initial, state: stateByte)
            if changed, local != -1 {
                masterObjects[local].theObject = obj
            }
        case let .appliance(topLeft, height, byte0, delay, initial, state):
            switch obj.what {
            case ObjectWhat.stereo:
                let (new, _) = applyAction(isMusicPlaying)
                isMusicPlaying = new
                newState = new
                changed = true
                let stateByte: UInt8
                if new {
                    stateByte = 1
                } else {
                    stateByte = 0
                }
                obj.data = .appliance(topLeft: topLeft, height: height, byte0: byte0, delay: delay,
                                      initial: initial, state: stateByte)
                syncStereoObjects(isOn: new)
            case ObjectWhat.shredder, ObjectWhat.toaster, ObjectWhat.macPlus, ObjectWhat.tv,
                 ObjectWhat.coffee, ObjectWhat.outlet, ObjectWhat.vcr, ObjectWhat.microwave:
                let (new, didChange) = applyAction(state != 0)
                newState = new
                changed = didChange
                let stateByte: UInt8
                if new {
                    stateByte = 1
                } else {
                    stateByte = 0
                }
                obj.data = .appliance(topLeft: topLeft, height: height, byte0: byte0, delay: delay,
                                      initial: initial, state: stateByte)
                if changed, local != -1 {
                    masterObjects[local].theObject = obj
                    if room == thisRoomNumber, obj.what == ObjectWhat.shredder,
                       masterObjects[local].hotNum != -1 {
                        hotSpots[masterObjects[local].hotNum].isOn = new
                    }
                }
            default:
                changed = false
            }
        case let .enemy(topLeft, length, delay, byte0, initial, state):
            if obj.what == ObjectWhat.cobweb {
                changed = false
            } else {
                let (new, didChange) = applyAction(state != 0)
                newState = new
                changed = didChange
                let stateByte: UInt8
                if new {
                    stateByte = 1
                } else {
                    stateByte = 0
                }
                obj.data = .enemy(topLeft: topLeft, length: length, delay: delay, byte0: byte0,
                                  initial: initial, state: stateByte)
                if changed, local != -1 {
                    masterObjects[local].theObject = obj
                }
            }
        default:
            changed = false
        }

        if changed {
            rt.house.rooms[room].objects[object] = obj
        }
        return changed
    }

    /// GetObjectState.
    func getObjectState(room: Int, object: Int) -> Bool {
        guard room >= 0, room < rt.numberOfRooms,
              object >= 0, object < GC.maxRoomObs,
              let obj = rt.house.rooms[room].objects[object] else {
            return true
        }
        switch obj.data {
        case let .blower(_, _, _, state, _, _):
            return state != 0
        case let .bonus(_, _, _, state, _):
            return state != 0
        case let .transport(_, _, _, _, wide) where obj.what == ObjectWhat.deluxeTrans:
            return (Int(wide) & 0x0F) != 0
        case let .light(_, _, _, _, _, state):
            return state != 0
        case let .appliance(_, _, _, _, _, state):
            return state != 0
        case let .enemy(_, _, _, _, _, state):
            return state != 0
        default:
            return true
        }
    }

    func flagStillOvers(_ glider: Glider) {
        for i in hotSpots.indices {
            if hotSpots[i].isOn {
                hotSpots[i].stillOver = sectGlider(glider, hotSpots[i].bounds, hotSpots[i].doScrutinize)
            } else {
                hotSpots[i].stillOver = false
            }
        }
    }
}
