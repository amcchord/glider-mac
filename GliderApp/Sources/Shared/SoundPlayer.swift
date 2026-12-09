import AVFoundation
import Foundation

/// Plays the classic game sounds (extracted snd resources as WAV files).
/// Approximates the original's priority scheme with a small pool of voices
/// so overlapping effects sound right without drowning high-priority cues.
final class SoundPlayer {
    private struct Voice {
        let node: AVAudioPlayerNode
        var isActive = false
        var priority = 0
        var sequence: UInt64 = 0
        var generation: UInt64 = 0
    }

    private struct PendingPlay {
        let resourceID: Int
        let priority: Int
    }

    private static let voiceCount = 8
    private static let voiceVolume: Float = 0.65

    private var buffers: [Int: AVAudioPCMBuffer] = [:]
    private var engine = AVAudioEngine()
    private var voices: [Voice] = []
    private var urlForID: (Int) -> URL?
    private var connected = false
    private var isStartingEngine = false
    private var isInterrupted = false
    private var engineGeneration: UInt64 = 0
    private var pendingPlays: [PendingPlay] = []
    private var playSequence: UInt64 = 0
    private var engineObserver: NSObjectProtocol?
    private var sessionObservers: [NSObjectProtocol] = []
    var isMuted = false

    init(urlForID: @escaping (Int) -> URL?) {
        self.urlForID = urlForID
        buildEngineGraph()
        installSessionObservers()
    }

    deinit {
        removeObservers()
        for voice in voices {
            voice.node.stop()
        }
        engine.stop()
    }

    private func buildEngineGraph() {
        if let engineObserver {
            NotificationCenter.default.removeObserver(engineObserver)
            self.engineObserver = nil
        }
        voices.removeAll()
        engine = AVAudioEngine()
        connected = false
        for _ in 0..<Self.voiceCount {
            let node = AVAudioPlayerNode()
            node.volume = Self.voiceVolume
            engine.attach(node)
            voices.append(Voice(node: node))
        }
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        }
    }

    private func installSessionObservers() {
        #if os(iOS)
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        })
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleRouteChange()
        })
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleMediaServicesReset()
        })
        #endif
    }

    private func removeObservers() {
        if let engineObserver {
            NotificationCenter.default.removeObserver(engineObserver)
            self.engineObserver = nil
        }
        for observer in sessionObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        sessionObservers.removeAll()
    }

    private func handleConfigurationChange() {
        connected = false
        for index in voices.indices {
            voices[index].isActive = false
            voices[index].generation &+= 1
        }
    }

    #if os(iOS)
    private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
            return
        }
        switch type {
        case .began:
            isInterrupted = true
            AudioSessionSetup.markDeactivated()
            stopEngine()
        case .ended:
            isInterrupted = false
        @unknown default:
            break
        }
    }

    private func handleRouteChange() {
        if !engine.isRunning {
            connected = false
        }
    }

    private func handleMediaServicesReset() {
        engineGeneration &+= 1
        isInterrupted = false
        isStartingEngine = false
        pendingPlays.removeAll()
        AudioSessionSetup.markReset()
        buildEngineGraph()
    }
    #endif

    private func connectIfNeeded() {
        guard !connected else { return }
        for voice in voices {
            engine.connect(voice.node, to: engine.mainMixerNode, format: GameAudioBuffer.format)
        }
        connected = true
    }

    private func startEngineSync() -> Bool {
        connectIfNeeded()
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                NSLog("SoundPlayer: engine failed to start: \(error)")
                return false
            }
        }
        return true
    }

    private func buffer(forResourceID resourceID: Int) -> AVAudioPCMBuffer? {
        if let cached = buffers[resourceID] {
            return cached
        }
        guard let url = urlForID(resourceID),
              let buffer = GameAudioBuffer.load(url) else {
            return nil
        }
        buffers[resourceID] = buffer
        return buffer
    }

    /// PlayPrioritySound for standard effect indices (loads `<1000 + index>.wav`).
    func play(_ soundIndex: Int, priority: Int) {
        playResource(id: 1000 + soundIndex, priority: priority)
    }

    /// Plays a sound resource directly by its classic snd resource ID (`<id>.wav`).
    func playResource(id resourceID: Int, priority: Int) {
        guard !isMuted, !isInterrupted else { return }
        guard let buffer = buffer(forResourceID: resourceID) else { return }
        if engine.isRunning && connected {
            schedulePlay(buffer: buffer, priority: priority)
            return
        }
        if pendingPlays.count >= 4 {
            pendingPlays.removeFirst()
        }
        pendingPlays.append(PendingPlay(resourceID: resourceID, priority: priority))
        guard !isStartingEngine else { return }
        isStartingEngine = true
        let startGeneration = engineGeneration
        let musicActive = MusicPlayer.shared.isPlaying && MusicPlayer.shared.isEnabled
        AudioSessionSetup.configureAsync(musicActive: musicActive) { [weak self] ok in
            guard let self else { return }
            guard self.engineGeneration == startGeneration else { return }
            self.isStartingEngine = false
            let queued = self.pendingPlays
            self.pendingPlays.removeAll()
            guard ok, !queued.isEmpty, !self.isMuted, !self.isInterrupted else { return }
            guard self.startEngineSync() else { return }
            for item in queued {
                if let queuedBuffer = self.buffer(forResourceID: item.resourceID) {
                    self.schedulePlay(buffer: queuedBuffer, priority: item.priority)
                }
            }
        }
    }

    private func schedulePlay(buffer: AVAudioPCMBuffer, priority: Int) {
        guard let index = selectVoiceIndex(forPriority: priority) else { return }
        playSequence &+= 1
        voices[index].generation &+= 1
        let generation = voices[index].generation
        voices[index].isActive = true
        voices[index].priority = priority
        voices[index].sequence = playSequence

        let node = voices[index].node
        node.stop()
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.voices.indices.contains(index) else { return }
                if self.voices[index].generation == generation {
                    self.voices[index].isActive = false
                }
            }
        }
        node.play()
    }

    /// Picks an idle voice first; otherwise steals the lowest-priority (oldest)
    /// active voice as long as the incoming priority is at least as high.
    func selectVoiceIndex(forPriority priority: Int) -> Int? {
        for index in voices.indices {
            if !voices[index].isActive || !voices[index].node.isPlaying {
                return index
            }
        }
        var victimIndex: Int?
        for index in voices.indices {
            guard let currentVictim = victimIndex else {
                victimIndex = index
                continue
            }
            let candidate = voices[index]
            let best = voices[currentVictim]
            if candidate.priority < best.priority {
                victimIndex = index
            } else if candidate.priority == best.priority && candidate.sequence < best.sequence {
                victimIndex = index
            }
        }
        guard let victimIndex else { return nil }
        if voices[victimIndex].priority > priority {
            return nil
        }
        return victimIndex
    }

    func stopAll() {
        engineGeneration &+= 1
        isStartingEngine = false
        pendingPlays.removeAll()
        for index in voices.indices {
            voices[index].generation &+= 1
            voices[index].isActive = false
            voices[index].node.stop()
        }
    }

    /// Stops all voices and tears down active playback hardware when paused,
    /// backgrounded, or deallocated.
    func stopEngine() {
        stopAll()
        if engine.isRunning {
            engine.stop()
        }
    }

    var isEngineRunning: Bool {
        engine.isRunning
    }
}
