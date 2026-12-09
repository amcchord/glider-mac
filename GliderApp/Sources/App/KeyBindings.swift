import Carbon.HIToolbox
import Foundation

/// The four gameplay keys, stored as macOS virtual key codes.
struct KeyBindings: Codable, Equatable {
    var left: UInt16 = 123  // left arrow
    var right: UInt16 = 124  // right arrow
    var battery: UInt16 = 125  // down arrow
    var band: UInt16 = 49  // space

    enum Control: String, CaseIterable {
        case left = "Glide Left"
        case right = "Glide Right"
        case battery = "Energize"
        case band = "Fire Rubber Band"

        var key: WritableKeyPath<KeyBindings, UInt16> {
            switch self {
            case .left: return \.left
            case .right: return \.right
            case .battery: return \.battery
            case .band: return \.band
            }
        }
    }

    // Return starts/resumes, Escape and Tab pause, and standalone modifiers
    // arrive as flagsChanged rather than playable keys.
    static func canAssign(_ code: UInt16) -> Bool {
        !([36, 48, 53, 76].contains(code) || (54...63).contains(code))
    }

    mutating func assign(_ code: UInt16, to control: Control) -> Bool {
        guard Self.canAssign(code) else { return false }
        if let other = Control.allCases.first(where: { $0 != control && self[keyPath: $0.key] == code }) {
            self[keyPath: other.key] = self[keyPath: control.key]
        }
        self[keyPath: control.key] = code
        return true
    }

    private static let cacheLock = NSLock()
    private static var cachedBindings: KeyBindings?
    private static var defaultsObserver: NSObjectProtocol?

    private static func installDefaultsObserverIfNeeded() {
        guard defaultsObserver == nil else { return }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: nil
        ) { _ in
            cacheLock.lock()
            cachedBindings = nil
            cacheLock.unlock()
        }
    }

    static func invalidateCache() {
        cacheLock.lock()
        cachedBindings = nil
        cacheLock.unlock()
    }

    private static func loadFromDefaults() -> KeyBindings {
        guard let data = UserDefaults.standard.data(forKey: "keyBindings"),
              let bindings = try? JSONDecoder().decode(KeyBindings.self, from: data) else {
            return KeyBindings()
        }
        let codes = Control.allCases.map { bindings[keyPath: $0.key] }
        guard Set(codes).count == codes.count, codes.allSatisfy(canAssign) else {
            return KeyBindings()
        }
        return bindings
    }

    static var current: KeyBindings {
        get {
            cacheLock.lock()
            defer { cacheLock.unlock() }
            installDefaultsObserverIfNeeded()
            if let cached = cachedBindings {
                return cached
            }
            let loaded = loadFromDefaults()
            cachedBindings = loaded
            return loaded
        }
        set {
            cacheLock.lock()
            installDefaultsObserverIfNeeded()
            cachedBindings = newValue
            cacheLock.unlock()
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: "keyBindings")
            }
            cacheLock.lock()
            cachedBindings = newValue
            cacheLock.unlock()
        }
    }

    /// Non-printing, numpad, modifier, and function keys whose names do not
    /// vary by keyboard layout.
    private static let fixedKeyNames: [UInt16: String] = [
        // Arrows & navigation
        123: "Left Arrow", 124: "Right Arrow", 125: "Down Arrow", 126: "Up Arrow",
        115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
        114: "Help", 117: "Forward Delete", 51: "Delete", 71: "Clear",
        // Core control keys
        49: "Space", 36: "Return", 48: "Tab", 53: "Escape",
        // Modifiers
        54: "Right Command", 55: "Command", 56: "Shift", 57: "Caps Lock",
        58: "Option", 59: "Control", 60: "Right Shift", 61: "Right Option",
        62: "Right Control", 63: "Fn",
        // Numpad
        65: "Numpad .", 67: "Numpad *", 69: "Numpad +", 75: "Numpad /",
        76: "Numpad Enter", 78: "Numpad -", 81: "Numpad =",
        82: "Numpad 0", 83: "Numpad 1", 84: "Numpad 2", 85: "Numpad 3",
        86: "Numpad 4", 87: "Numpad 5", 88: "Numpad 6", 89: "Numpad 7",
        91: "Numpad 8", 92: "Numpad 9",
        // Function keys
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17",
        79: "F18", 80: "F19", 90: "F20",
    ]

    /// Fallback ANSI US-QWERTY names used if the current layout resource is unavailable.
    private static let fallbackPrintingNames: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
        8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 32: "U", 34: "I", 31: "O", 35: "P",
        37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6",
        26: "7", 28: "8", 25: "9", 29: "0",
        24: "= (equals)", 27: "- (minus)", 30: "] (right bracket)",
        33: "[ (left bracket)", 39: "' (apostrophe)", 41: "; (semicolon)",
        42: "\\ (backslash)", 43: ", (comma)", 44: "/ (slash)",
        47: ". (period)", 50: "` (grave)", 10: "§ (section)",
    ]

    private static let punctuationLabels: [String: String] = [
        ",": ", (comma)",
        ".": ". (period)",
        "/": "/ (slash)",
        ";": "; (semicolon)",
        "'": "' (apostrophe)",
        "[": "[ (left bracket)",
        "]": "] (right bracket)",
        "\\": "\\ (backslash)",
        "-": "- (minus)",
        "=": "= (equals)",
        "`": "` (grave)",
        "§": "§ (section)",
    ]

    /// Human-readable name for a virtual key code, respecting the active macOS keyboard layout.
    static func keyName(_ code: UInt16) -> String {
        if let fixed = fixedKeyNames[code] {
            return fixed
        }
        if let translated = translateKeyCode(code) {
            return formatTranslatedCharacter(translated)
        }
        if let fallback = fallbackPrintingNames[code] {
            return fallback
        }
        return "Key \(code)"
    }

    private static func formatTranslatedCharacter(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .controlCharacters)
        if trimmed.isEmpty {
            return raw
        }
        if let pretty = punctuationLabels[trimmed] {
            return pretty
        }
        return trimmed.uppercased()
    }

    private static func translateKeyCode(_ code: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return nil
        }
        guard let rawLayout = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(rawLayout).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var actualLength = 0
        let status: OSStatus = layoutData.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else {
                return OSStatus(paramErr)
            }
            let layoutPtr = base.assumingMemoryBound(to: UCKeyboardLayout.self)
            return UCKeyTranslate(
                layoutPtr,
                code,
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &actualLength,
                &chars
            )
        }
        guard status == noErr, actualLength > 0 else {
            return nil
        }
        let result = String(utf16CodeUnits: chars, count: actualLength)
        let filtered = result.trimmingCharacters(in: .controlCharacters)
        if filtered.isEmpty {
            return nil
        }
        return filtered
    }
}
