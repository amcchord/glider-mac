import Foundation

#if os(iOS)
import AVFAudio

/// One-time AVAudioSession configuration for iOS. macOS has no session;
/// the sound and music players call this before starting their engines.
enum AudioSessionSetup {
    private static var configured = false

    static func configureIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        do {
            if !configured {
                try session.setCategory(.playback, mode: .default)
                configured = true
            }
            // Interruptions can deactivate the session without changing its category.
            try session.setActive(true)
        } catch {
            NSLog("AudioSessionSetup: failed to activate session: \(error)")
        }
    }
}
#else
enum AudioSessionSetup {
    static func configureIfNeeded() {}
}
#endif
