import CoreGraphics

/// Local window regions, after the system safe area has been applied.
/// A partially folded display supplies a division; an open display does not.
struct MobileDisplayRegions {
    struct Panes {
        var first: CGRect
        var second: CGRect
        var horizontal: Bool
    }

    private(set) var bounds: CGRect
    private(set) var panes: Panes?
    let occlusions: [CGRect]

    /// A dialog or other indivisible view belongs entirely in one pane.
    /// Choose the larger usable one; prefer the upper/leading pane on ties.
    var preferredPane: CGRect {
        guard let panes else { return unobstructed(bounds) }
        let first = unobstructed(panes.first)
        let second = unobstructed(panes.second)
        if second.width * second.height > first.width * first.height { return second }
        return first
    }

    init(size: CGSize, divisions: [CGRect] = [], occlusions: [CGRect] = []) {
        bounds = CGRect(origin: .zero, size: size)
        self.occlusions = occlusions
        for division in divisions {
            let cut = bounds.intersection(division)
            guard !cut.isNull else { continue }
            let horizontal = division.width > division.height
            let first: CGRect
            let second: CGRect
            if horizontal {
                first = CGRect(x: 0, y: 0, width: size.width, height: cut.minY)
                second = CGRect(x: 0, y: cut.maxY, width: size.width, height: size.height - cut.maxY)
            } else {
                first = CGRect(x: 0, y: 0, width: cut.minX, height: size.height)
                second = CGRect(x: cut.maxX, y: 0, width: size.width - cut.maxX, height: size.height)
            }
            // A resized window can end just a few points beyond the hinge.
            // Never assign the room or a bank of buttons to an unusable sliver.
            if min(first.width, second.width) < 120 || min(first.height, second.height) < 144 {
                if first.width * first.height >= second.width * second.height {
                    bounds = first
                } else {
                    bounds = second
                }
            } else {
                panes = Panes(first: first, second: second, horizontal: horizontal)
            }
            break  // A Duo has one physical fold.
        }
    }

    /// The largest rectangular space that excludes the camera or window controls.
    /// Apple's reported frames already include the margin around the hardware.
    func unobstructed(_ area: CGRect) -> CGRect {
        var region = area
        for obstacle in occlusions {
            let cut = region.intersection(obstacle)
            guard !cut.isNull, !cut.isEmpty else { continue }
            let candidates = [
                CGRect(x: region.minX, y: region.minY, width: region.width, height: cut.minY - region.minY),
                CGRect(x: region.minX, y: cut.maxY, width: region.width, height: region.maxY - cut.maxY),
                CGRect(x: region.minX, y: region.minY, width: cut.minX - region.minX, height: region.height),
                CGRect(x: cut.maxX, y: region.minY, width: region.maxX - cut.maxX, height: region.height)
            ]
            region = candidates.max { $0.width * $0.height < $1.width * $1.height } ?? .zero
        }
        return region
    }
}
