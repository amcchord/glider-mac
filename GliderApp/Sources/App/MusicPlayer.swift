import AVFoundation
import Foundation

/// The original Glider PRO music system (Music.c): seven short sampled
/// segments (snd resources 2000-2006) chained gaplessly on one channel.
///
/// Two scores exist. The "whole score" is the full theme, played on the
/// splash screen. The "game score" is a sparse loop that room changes
/// nudge forward: stairs/transports "kick" it (refrain + chorus), walking
/// out the side of a room "prods" it (a single refrain).
final class MusicPlayer {
    enum Mode {
        case wholeScore
        case gameScore
    }

    /// App-wide player, loading the segments from the main game assets.
    static let shared = MusicPlayer(urlForSegment: { id in
        Bundle.main.resourceURL?
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Sounds")
            .appendingPathComponent("\(id).wav")
    })

    // Segment indices from GliderDefines.h
    private static let playChorus = 4
    private static let refrainSparse1 = 5
    private static let refrainSparse2 = 6

    /// musicScore[] from InitMusic.
    private static let wholeScore: [Int] = [
        0, 1, 2, 3, 4, 4, 0, 1, 2, 3,
        playChorus, playChorus, refrainSparse1, refrainSparse2, playChorus, playChorus,
    ]

    /// gameScore[] from InitMusic. Negative entries jump the cursor back.
    private static let gameScore: [Int] = [
        refrainSparse2, refrainSparse1, -1, refrainSparse2, playChorus, playChorus,
    ]

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var buffers: [AVAudioPCMBuffer] = []
    private var started = false
    private var generation = 0

    private var mode = Mode.wholeScore
    private var cursor = 0

    var isPlaying = false

    var isEnabled = UserDefaults.standard.object(forKey: "musicEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "musicEnabled")
            if !isEnabled {
                stop()
            }
        }
    }

    init(urlForSegment: (Int) -> URL?) {
        for i in 0..<7 {
            guard let url = urlForSegment(2000 + i),
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat,
                    frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else {
                return  // music unavailable; player stays silent
            }
            buffers.append(buffer)
        }
        engine.attach(node)
    }

    private func startEngineIfNeeded() -> Bool {
        guard !buffers.isEmpty else { return false }
        if !started {
            engine.connect(node, to: engine.mainMixerNode, format: buffers[0].format)
            do {
                try engine.start()
                started = true
            } catch {
                NSLog("MusicPlayer: engine failed to start: \(error)")
                return false
            }
        }
        return true
    }

    // MARK: - Transport

    func play(mode: Mode) {
        guard isEnabled, startEngineIfNeeded() else { return }
        node.stop()
        generation += 1
        self.mode = mode
        cursor = 0
        isPlaying = true
        // Keep two segments queued so playback is gapless.
        scheduleSegment(currentSegment(), generation: generation)
        scheduleSegment(advance(), generation: generation)
        node.play()
    }

    /// Loop a standalone music file (the Glider 4 theme for imported houses).
    func playLoop(url: URL) {
        guard isEnabled,
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else {
            return
        }
        // The loop must match the engine format the sequencer buffers use.
        if buffers.isEmpty {
            buffers.append(buffer)  // establishes the engine format
        }
        guard startEngineIfNeeded() else { return }
        node.stop()
        generation += 1
        isPlaying = true
        node.scheduleBuffer(buffer, at: nil, options: [.loops])
        node.play()
    }

    func stop() {
        generation += 1
        isPlaying = false
        node.stop()
    }

    /// SetMusicalMode(kKickGameScoreMode): room changed via stairs, ducts,
    /// mailboxes or transports.
    func kick() {
        cursor = 2
    }

    /// SetMusicalMode(kProdGameScoreMode): room changed by flying out the side.
    func prod() {
        cursor = -1
    }

    // MARK: - Sequencer (MusicCallBack)

    private func currentSegment() -> Int {
        switch mode {
        case .wholeScore:
            return Self.wholeScore[max(0, min(Self.wholeScore.count - 1, cursor))]
        case .gameScore:
            return Self.gameScore[max(0, min(Self.gameScore.count - 1, cursor))]
        }
    }

    private func advance() -> Int {
        switch mode {
        case .wholeScore:
            cursor += 1
            if cursor >= Self.wholeScore.count - 1 {
                cursor = 0
            }
            return Self.wholeScore[cursor]
        case .gameScore:
            cursor += 1
            if cursor >= Self.gameScore.count {
                cursor = 1
            }
            var id = Self.gameScore[cursor]
            if id < 0 {
                cursor += id
                cursor = max(0, cursor)
                id = Self.gameScore[cursor]
            }
            return id
        }
    }

    private func scheduleSegment(_ index: Int, generation: Int) {
        guard index >= 0, index < buffers.count else { return }
        node.scheduleBuffer(buffers[index], completionCallbackType: .dataConsumed) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.isPlaying, self.generation == generation else { return }
                self.scheduleSegment(self.advance(), generation: generation)
            }
        }
    }
}
