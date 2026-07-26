import SwiftUI
import UIKit

/// A UIView that displays a CGImage frame buffer with nearest-neighbor
/// scaling, preserving the crisp look of the original 512x342 screen.
/// Sibling of the macOS PixelScreenNSView; input is handled separately by
/// the full-screen touch layer.
final class PixelScreenUIView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        // MobileGameView gives this view the exact source aspect ratio at an
        // integer physical-pixel scale, so fill it without a second layout
        // or rounding pass.
        layer.contentsGravity = .resize
        backgroundColor = .black
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present(_ image: CGImage) {
        layer.contents = image
    }
}

/// Bridges the frame buffer into SwiftUI.
struct GameScreenView: UIViewRepresentable {
    @ObservedObject var session: GameSession

    func makeUIView(context: Context) -> PixelScreenUIView {
        PixelScreenUIView(frame: .zero)
    }

    func updateUIView(_ uiView: PixelScreenUIView, context: Context) {
        if let frame = session.frame {
            uiView.present(frame)
        }
    }
}
