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

    /// Dialog/panel pane that respects horizontal safe areas (such as a
    /// landscape Dynamic Island) without double-subtracting an edge whose
    /// corner cutout is already avoided through `occlusions` (such as an
    /// iPhone Duo cover display camera trimmed as a top band).
    func preferredPane(safeEdgeInsets: TouchEdgeInsets) -> CGRect {
        let base = preferredPane
        guard !base.isEmpty else { return base }
        let leadingCovered = safeEdgeInsets.leading > 0 && occlusions.contains {
            !$0.isEmpty && $0.minX < safeEdgeInsets.leading
        }
        let trailingCovered = safeEdgeInsets.trailing > 0 && occlusions.contains {
            !$0.isEmpty && $0.maxX > bounds.width - safeEdgeInsets.trailing
        }
        let leftInset: CGFloat
        if leadingCovered {
            leftInset = 0
        } else {
            leftInset = safeEdgeInsets.leading
        }
        let rightInset: CGFloat
        if trailingCovered {
            rightInset = 0
        } else {
            rightInset = safeEdgeInsets.trailing
        }
        let left = max(base.minX, leftInset)
        let right = min(base.maxX, bounds.width - rightInset)
        if right <= left {
            return base
        }
        return CGRect(x: left, y: base.minY, width: right - left, height: base.height)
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
            // A resized window or corner occlusion can leave one pane too small
            // to hold a room or usable bank of controls. Evaluate minimums after
            // subtracting occlusions so a camera never collapses a live pane.
            let clearFirst = unobstructed(first)
            let clearSecond = unobstructed(second)
            if min(clearFirst.width, clearSecond.width) < 120 || min(clearFirst.height, clearSecond.height) < 144 {
                if clearFirst.width * clearFirst.height >= clearSecond.width * clearSecond.height {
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
            let above = CGRect(x: region.minX, y: region.minY, width: region.width, height: cut.minY - region.minY)
            let below = CGRect(x: region.minX, y: cut.maxY, width: region.width, height: region.maxY - cut.maxY)
            let left = CGRect(x: region.minX, y: region.minY, width: cut.minX - region.minX, height: region.height)
            let right = CGRect(x: cut.maxX, y: region.minY, width: region.maxX - cut.maxX, height: region.height)
            let candidates = [above, below, left, right]

            // A shallow corner camera or status cutout tucked along the top or
            // bottom edge should trim a slim horizontal band rather than slicing
            // a full-height edge column that pushes one thumb bank off its bezel.
            let topBand = cut.maxY - region.minY
            let bottomBand = region.maxY - cut.minY
            let maxShallowBand = min(96, region.height * 0.22)
            let isCompactWidth = cut.width <= region.width * 0.35
            if isCompactWidth && (cut.minY - region.minY) <= 16 && topBand <= maxShallowBand
                && topBand <= max(cut.width, 44) * 1.6 && below.height > 0 {
                region = below
            } else if isCompactWidth && (region.maxY - cut.maxY) <= 16 && bottomBand <= maxShallowBand
                && bottomBand <= max(cut.width, 44) * 1.6 && above.height > 0 {
                region = above
            } else {
                region = candidates.max { $0.width * $0.height < $1.width * $1.height } ?? .zero
            }
        }
        return region
    }
}
