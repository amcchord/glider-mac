import SwiftUI

/// Indivisible content, including secondary sheets, follows the available
/// pane as the keyboard, window bounds or hinge changes. Keep its view
/// identity stable so an active search does not lose focus on resize.
struct MobilePane<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        GeometryReader { geo in
            let area = geo.gliderPreferredPane(layoutDirection: direction)
            content()
                .environment(\.layoutDirection, direction)
                .frame(width: area.width, height: area.height)
                .position(x: area.midX, y: area.midY)
                .environment(\.layoutDirection, .leftToRight)
        }
        .ignoresSafeArea(.container, edges: .horizontal)
    }
}

extension GeometryProxy {
    var gliderDisplayRegions: MobileDisplayRegions {
        MobileDisplayRegions(size: size, divisions: gliderDivisions, occlusions: gliderOcclusions)
    }

    var gliderPreferredPane: CGRect { gliderDisplayRegions.preferredPane }

    func gliderPreferredPane(layoutDirection: LayoutDirection) -> CGRect {
        gliderDisplayRegions.preferredPane(
            safeEdgeInsets: gliderHorizontalSafeInsets(layoutDirection: layoutDirection)
        )
    }

    /// Physical left/right horizontal safe-area insets in local coordinates,
    /// invariant to RTL layout direction just like `gliderDivisions`.
    func gliderHorizontalSafeInsets(layoutDirection: LayoutDirection) -> TouchEdgeInsets {
        if layoutDirection == .rightToLeft {
            return TouchEdgeInsets(leading: safeAreaInsets.trailing, trailing: safeAreaInsets.leading)
        }
        return TouchEdgeInsets(leading: safeAreaInsets.leading, trailing: safeAreaInsets.trailing)
    }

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
