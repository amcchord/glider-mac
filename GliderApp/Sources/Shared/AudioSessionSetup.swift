import Foundation

#if os(iOS)
import AVFAudio

/// Manages iOS AVAudioSession off the main thread on a serial queue.
/// Uses `.ambient` when in-game music is off (respects the hardware Silent
/// switch and mixes with background podcasts/music) and `.soloAmbient` when
/// in-game music is playing (respects Silent switch without music clashes).
enum AudioSessionSetup {
    private static let queue = DispatchQueue(label: "com.mcchord.glider.audio-session", qos: .userInitiated)
    private static var configuredCategory: AVAudioSession.Category?
    private static var isActive = false

    static func configureIfNeeded(musicActive: Bool = false) {
        configureAsync(musicActive: musicActive, completion: nil)
    }

    static func configureAsync(musicActive: Bool, completion: ((Bool) -> Void)? = nil) {
        queue.async {
            let session = AVAudioSession.sharedInstance()
            let desired: AVAudioSession.Category
            if musicActive {
                desired = .soloAmbient
            } else {
                desired = .ambient
            }
            var ok = true
            do {
                if configuredCategory != desired {
                    try session.setCategory(desired, mode: .default)
                    configuredCategory = desired
                }
                if !isActive {
                    try session.setActive(true)
                    isActive = true
                }
            } catch {
                // Retry activation cleanly if an interruption deactivated the session.
                do {
                    try session.setCategory(desired, mode: .default)
                    configuredCategory = desired
                    try session.setActive(true)
                    isActive = true
                } catch {
                    isActive = false
                    ok = false
                    NSLog("AudioSessionSetup: failed to activate session: \(error)")
                }
            }
            if let completion {
                DispatchQueue.main.async {
                    completion(ok)
                }
            }
        }
    }

    static func updateCategory(musicActive: Bool) {
        queue.async {
            let session = AVAudioSession.sharedInstance()
            let desired: AVAudioSession.Category
            if musicActive {
                desired = .soloAmbient
            } else {
                desired = .ambient
            }
            guard configuredCategory != desired else { return }
            do {
                try session.setCategory(desired, mode: .default)
                configuredCategory = desired
            } catch {
                NSLog("AudioSessionSetup: failed to update category: \(error)")
            }
        }
    }

    static func markDeactivated() {
        queue.async {
            isActive = false
        }
    }

    static func markReset() {
        queue.async {
            configuredCategory = nil
            isActive = false
        }
    }
}
#else
enum AudioSessionSetup {
    static func configureIfNeeded(musicActive: Bool = false) {}

    static func configureAsync(musicActive: Bool, completion: ((Bool) -> Void)? = nil) {
        completion?(true)
    }

    static func updateCategory(musicActive: Bool) {}

    static func markDeactivated() {}

    static func markReset() {}
}
#endif
