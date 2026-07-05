import Foundation

#if os(iOS)
import AVFAudio

/// One-time AVAudioSession configuration for iOS. macOS has no session;
/// the sound and music players call this before starting their engines.
enum AudioSessionSetup {
    private static var configured = false

    static func configureIfNeeded() {
        guard !configured else { return }
        configured = true
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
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
