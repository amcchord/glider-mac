import CoreGraphics

/// G-Initialize's glideRct, shadoRct and nextPhase, in the coordinates of
/// the unmodified color object sheet (PICT 128) and its mask (PICT 129).
enum Glider4FlightArt {
    static let sheetID = -128
    static let maskID = -129
    static let fadeIn = [0, 1, 0, 1, 2, 1, 2, 3, 2, 3, 4, 3, 4, 5, 4, 5, 6]

    struct Frame: Hashable {
        let art: QDRect
        let mask: QDRect

        init(_ art: QDRect, mask: QDRect? = nil) {
            self.art = art
            self.mask = mask ?? art
        }
    }

    static func shadow(_ right: Bool) -> Frame {
        var y = 12
        if right { y = 0 }
        return Frame(QDRect(x: 256, y: y, width: 48, height: 11))
    }

    static func player(_ g: Glider) -> Frame {
        var facing = 2
        if g.facingRight { facing = 0 }
        var tilted = 0
        if g.tipped, g.mode == GC.gliderNormal { tilted = 1 }
        let body = QDRect(x: 0, y: (facing + tilted) * 21, width: 48, height: 20)
        switch g.mode {
        case GC.gliderFadingIn, GC.gliderFadingOut:
            let phase = fadeIn[max(0, min(16, g.frame))]
            var x = 414
            if !g.facingRight { x = 463 }
            return Frame(body, mask: QDRect(x: x, y: 53 + 21 * phase, width: 48, height: 20))
        case GC.gliderFaceLeft, GC.gliderFaceRight:
            var pose = max(0, min(11, g.frame)) / 2
            if g.mode == GC.gliderFaceRight { pose = 5 - pose }
            return Frame(QDRect(x: 208, y: pose * 21, width: 48, height: 20))
        case GC.gliderBurning:
            return Frame(QDRect(x: 256, y: 24 + 37 * (facing + (g.frame & 1)), width: 48, height: 36))
        case GC.gliderShredding:
            let height = max(0, min(36, g.dest.height))
            return Frame(QDRect(x: 256, y: 208 - height, width: 48, height: height))
        default:
            return Frame(body)
        }
    }
}
