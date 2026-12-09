import AppKit
import SwiftUI

/// An NSView that displays a CGImage frame buffer with nearest-neighbor
/// scaling, preserving the crisp look of the original 512x342 screen.
final class PixelScreenNSView: NSView {
    override var acceptsFirstResponder: Bool { true }

    var onKeyDown: ((NSEvent) -> Bool)?
    var onKeyUp: ((NSEvent) -> Bool)?
    var onFlagsChanged: ((NSEvent) -> Void)?
    var onInputLost: (() -> Void)?
    var onWindowInactive: (() -> Void)?
    var onWindowActive: (() -> Void)?
    var onSheetDidEnd: (() -> Void)?

    var accessibleDescription: String = "Glider game screen"

    private weak var observedWindow: NSWindow?
    private var appAndMenuObserversInstalled = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
        addAppAndMenuObserversIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        removeAllObservers()
    }

    func present(_ image: CGImage) {
        layer?.contents = image
    }

    override func keyDown(with event: NSEvent) {
        if let handler = onKeyDown, handler(event) {
            return
        }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if let handler = onKeyUp, handler(event) {
            return
        }
        super.keyUp(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        onFlagsChanged?(event)
        super.flagsChanged(with: event)
    }

    override func resignFirstResponder() -> Bool {
        onInputLost?()
        return super.resignFirstResponder()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let previous = observedWindow {
            removeWindowObservers(from: previous)
            if previous.isKeyWindow {
                onWindowInactive?()
            }
            observedWindow = nil
        }
        if newWindow == nil {
            removeAppAndMenuObservers()
        }
        super.viewWillMove(toWindow: newWindow)
        if let newWindow {
            addWindowObservers(to: newWindow)
            addAppAndMenuObserversIfNeeded()
            observedWindow = newWindow
        }
    }

    private func addWindowObservers(to window: NSWindow) {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(windowInactive),
            name: NSWindow.didResignKeyNotification, object: window)
        center.addObserver(
            self, selector: #selector(windowActive),
            name: NSWindow.didBecomeKeyNotification, object: window)
        center.addObserver(
            self, selector: #selector(windowInactive),
            name: NSWindow.willStartLiveResizeNotification, object: window)
        center.addObserver(
            self, selector: #selector(sheetDidEnd),
            name: NSWindow.didEndSheetNotification, object: window)
    }

    private func removeWindowObservers(from window: NSWindow) {
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        center.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
        center.removeObserver(self, name: NSWindow.willStartLiveResizeNotification, object: window)
        center.removeObserver(self, name: NSWindow.didEndSheetNotification, object: window)
    }

    private func addAppAndMenuObserversIfNeeded() {
        guard !appAndMenuObserversInstalled else { return }
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(menuDidBeginTracking),
            name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(
            self, selector: #selector(windowInactive),
            name: NSApplication.willResignActiveNotification, object: nil)
        appAndMenuObserversInstalled = true
    }

    private func removeAppAndMenuObservers() {
        guard appAndMenuObserversInstalled else { return }
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSMenu.didBeginTrackingNotification, object: nil)
        center.removeObserver(self, name: NSApplication.willResignActiveNotification, object: nil)
        appAndMenuObserversInstalled = false
    }

    private func removeAllObservers() {
        if let window = observedWindow {
            removeWindowObservers(from: window)
            observedWindow = nil
        }
        removeAppAndMenuObservers()
    }

    @objc private func windowInactive() {
        onWindowInactive?()
    }

    @objc private func menuDidBeginTracking() {
        onWindowInactive?()
    }

    @objc private func windowActive() {
        onWindowActive?()
    }

    @objc private func sheetDidEnd() {
        onSheetDidEnd?()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window, window.isKeyWindow, window.attachedSheet == nil {
            window.makeFirstResponder(self)
        }
        if window?.isKeyWindow == true {
            onWindowActive?()
        }
    }

    // MARK: - Accessibility

    override func isAccessibilityElement() -> Bool {
        true
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        .image
    }

    override func accessibilityLabel() -> String? {
        accessibleDescription
    }
}
