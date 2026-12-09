import SwiftUI
import UIKit

/// A UIView that displays a CGImage frame buffer with nearest-neighbor
/// scaling, preserving the crisp look of the original 512×322 room.
/// Sibling of the macOS PixelScreenNSView; input is handled separately by
/// the full-screen touch layer.
final class PixelScreenUIView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        // TouchLayout sizes the viewport. A laptop fold uses its full upper
        // pane: resize the whole room without clipping either exit or the floor.
        layer.contentsGravity = .resize
        // The native status bar has its own height; only scale the room.
        layer.contentsRect = CGRect(x: 0, y: CGFloat(GC.scoreboardTall) / 342,
                                    width: 1, height: CGFloat(GC.tileHigh) / 342)
        backgroundColor = .black
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present(_ image: CGImage) {
        layer.contents = image
    }
}

/// Bridges the frame buffer into SwiftUI, observing only the frame store so
/// 30 Hz frame updates never re-evaluate controls, HUD, or menus.
struct GameScreenView: UIViewRepresentable {
    @ObservedObject var frameStore: GameSession.FrameStore

    func makeUIView(context: Context) -> PixelScreenUIView {
        PixelScreenUIView(frame: .zero)
    }

    func updateUIView(_ uiView: PixelScreenUIView, context: Context) {
        if let frame = frameStore.image {
            uiView.present(frame)
        }
    }
}
