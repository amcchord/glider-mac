import AppKit
import SwiftUI

/// An NSView that displays a CGImage frame buffer with nearest-neighbor
/// scaling, preserving the crisp look of the original 512x342 screen.
final class PixelScreenNSView: NSView {
    override var acceptsFirstResponder: Bool { true }

    var onKeyDown: ((NSEvent) -> Void)?
    var onKeyUp: ((NSEvent) -> Void)?
    var onInputLost: (() -> Void)?
    var onWindowInactive: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present(_ image: CGImage) {
        layer?.contents = image
    }

    override func keyDown(with event: NSEvent) {
        if let handler = onKeyDown {
            handler(event)
        } else {
            super.keyDown(with: event)
        }
    }

    override func keyUp(with event: NSEvent) {
        if let handler = onKeyUp {
            handler(event)
        } else {
            super.keyUp(with: event)
        }
    }

    override func resignFirstResponder() -> Bool {
        onInputLost?()
        return super.resignFirstResponder()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let window {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        }
        super.viewWillMove(toWindow: newWindow)
        if let newWindow {
            NotificationCenter.default.addObserver(self, selector: #selector(windowInactive),
                                                   name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    @objc private func windowInactive() { onWindowInactive?() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }
}
