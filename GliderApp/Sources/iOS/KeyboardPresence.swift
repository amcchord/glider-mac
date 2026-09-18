import Combine
import GameController
import UIKit

/// Observe hardware attachment, not software-keyboard visibility or whether
/// a key happened to be pressed. This also finds keyboards attached at launch.
final class KeyboardPresence: ObservableObject {
    @Published private(set) var isConnected = false
    private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        let center = NotificationCenter.default
        for name in [Notification.Name.GCKeyboardDidConnect, .GCKeyboardDidDisconnect,
                     UIApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private func refresh() {
        #if DEBUG
        if let fixture = UserDefaults.standard.object(forKey: "autoKeyboardAttached") as? String {
            isConnected = fixture == "1"
            return
        }
        #endif
        isConnected = GCKeyboard.coalesced != nil
    }
}
