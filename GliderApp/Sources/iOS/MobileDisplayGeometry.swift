import SwiftUI

extension GeometryProxy {
    var gliderDisplayRegions: MobileDisplayRegions {
        MobileDisplayRegions(size: size, divisions: gliderDivisions, occlusions: gliderOcclusions)
    }

    var gliderPreferredPane: CGRect { gliderDisplayRegions.preferredPane }

    /// Physical left and right are gameplay directions, even in an RTL locale.
    var gliderDivisions: [CGRect] {
        #if GLIDER_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).map(\.frame)
        }
        #endif
        return []
    }

    var gliderOcclusions: [CGRect] {
        #if GLIDER_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed).map(\.frame)
        }
        #endif
        return []
    }
}
