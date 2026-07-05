import AVFoundation
import Foundation

/// Plays the classic game sounds (extracted snd resources as WAV files).
/// Approximates the original's single-channel priority scheme with a small
/// pool of players so overlapping effects still sound right.
final class SoundPlayer {
    private var buffers: [Int: AVAudioPCMBuffer] = [:]
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var urlForID: (Int) -> URL?
    private var started = false
    var isMuted = false

    init(urlForID: @escaping (Int) -> URL?) {
        self.urlForID = urlForID
        for _ in 0..<8 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            players.append(node)
        }
    }

    private func startIfNeeded(format: AVAudioFormat) {
        guard !started else { return }
        for node in players {
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        do {
            try engine.start()
            started = true
        } catch {
            NSLog("SoundPlayer: engine failed to start: \(error)")
        }
    }

    private func buffer(for soundIndex: Int) -> AVAudioPCMBuffer? {
        if let cached = buffers[soundIndex] {
            return cached
        }
        guard let url = urlForID(1000 + soundIndex),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)) else {
            return nil
        }
        do {
            try file.read(into: buffer)
        } catch {
            return nil
        }
        buffers[soundIndex] = buffer
        return buffer
    }

    /// PlayPrioritySound. Priority is currently used only to avoid drowning
    /// important sounds; every sound gets its own voice from the pool.
    func play(_ soundIndex: Int, priority: Int) {
        guard !isMuted, let buffer = buffer(for: soundIndex) else { return }
        startIfNeeded(format: buffer.format)
        guard started else { return }
        let node = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: [])
        node.play()
    }

    func stopAll() {
        for node in players {
            node.stop()
        }
    }
}
