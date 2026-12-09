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
    enum Mode: Equatable {
        case wholeScore
        case gameScore
    }

    /// App-wide player, loading the segments from the main game assets.
    static let shared = MusicPlayer(urlForSegment: { id in
        Bundle.main.resourceURL?
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Sounds")
            .appendingPathComponent("\(id).wav")
    }, defaults: .standard)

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

    private var engine = AVAudioEngine()
    private var node = AVAudioPlayerNode()
    private var buffers: [AVAudioPCMBuffer] = []
    private var connected = false
    private var generation = 0
    private var engineObserver: NSObjectProtocol?
    private var sessionObservers: [NSObjectProtocol] = []

    private weak var activeOwner: AnyObject?
    private(set) var mode = Mode.wholeScore
    private(set) var cursor = 0

    private let defaults: UserDefaults?
    var isPlaying = false
    private(set) var isPaused = false
    private var wasPlayingBeforeInterruption = false

    var isEnabled: Bool {
        didSet {
            defaults?.set(isEnabled, forKey: "musicEnabled")
            if !isEnabled {
                stop()
                AudioSessionSetup.updateCategory(musicActive: false)
            }
        }
    }

    // MARK: - Glider 4 music
    //
    // Glider 4 plays the full theme once each time you enter a room, then
    // keeps time with the "duh-dum" bass line, whose pace picks up the
    // longer you linger (playBassTime in G-PlayActive.p).

    private var g4BufferCache: [URL: AVAudioPCMBuffer] = [:]
    private var g4Theme: AVAudioPCMBuffer?
    private var g4Bass: AVAudioPCMBuffer?
    private var g4BassTimer: Timer?
    private var g4ElapsedBeforeClock: TimeInterval = 0
    private var g4ClockStartedAt: TimeInterval?
    private(set) var glider4Active = false

    init(urlForSegment: (Int) -> URL?, defaults: UserDefaults? = nil) {
        self.defaults = defaults
        if let stored = defaults?.object(forKey: "musicEnabled") as? Bool {
            self.isEnabled = stored
        } else {
            self.isEnabled = true
        }
        buildEngineGraph()
        installSessionObservers()
        for i in 0..<7 {
            guard let url = urlForSegment(2000 + i),
                  let buffer = GameAudioBuffer.load(url) else {
                buffers.removeAll()
                return
            }
            buffers.append(buffer)
        }
    }

    deinit {
        g4BassTimer?.invalidate()
        removeObservers()
        node.stop()
        engine.stop()
    }

    private func buildEngineGraph() {
        if let engineObserver {
            NotificationCenter.default.removeObserver(engineObserver)
            self.engineObserver = nil
        }
        engine = AVAudioEngine()
        node = AVAudioPlayerNode()
        engine.attach(node)
        connected = false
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
        ) { [weak self] notification in
            self?.handleRouteChange(notification)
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
        guard isPlaying, !isPaused, isEnabled else { return }
        recoverActivePlayback()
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
            wasPlayingBeforeInterruption = isPlaying && !isPaused
            AudioSessionSetup.markDeactivated()
            if wasPlayingBeforeInterruption {
                pausePlaybackPreservingState()
            }
        case .ended:
            let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            let shouldRestore = wasPlayingBeforeInterruption && isEnabled && options.contains(.shouldResume)
            wasPlayingBeforeInterruption = false
            if shouldRestore {
                resumePlaybackFromPreservedState()
            }
        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard isPlaying, !isPaused, isEnabled else { return }
        if !engine.isRunning {
            connected = false
            recoverActivePlayback()
        }
    }

    private func handleMediaServicesReset() {
        let shouldRestore = isPlaying && !isPaused && isEnabled
        AudioSessionSetup.markReset()
        g4BassTimer?.invalidate()
        g4BassTimer = nil
        buildEngineGraph()
        if shouldRestore {
            recoverActivePlayback()
        }
    }
    #endif

    private func connectIfNeeded() {
        guard !connected else { return }
        engine.connect(node, to: engine.mainMixerNode, format: GameAudioBuffer.format)
        connected = true
    }

    private func startEngineSync() -> Bool {
        connectIfNeeded()
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                NSLog("MusicPlayer: engine failed to start: \(error)")
                return false
            }
        }
        return true
    }

    private func startEngineAsync(expectedGeneration: Int, onStarted: @escaping () -> Void) {
        if engine.isRunning && connected {
            onStarted()
            return
        }
        AudioSessionSetup.configureAsync(musicActive: true) { [weak self] ok in
            guard let self, ok, self.generation == expectedGeneration, self.isEnabled, self.isPlaying, !self.isPaused else {
                return
            }
            guard self.startEngineSync() else { return }
            onStarted()
        }
    }

    func owns(_ owner: AnyObject) -> Bool {
        activeOwner === owner
    }

    private func permitsControl(by owner: AnyObject?) -> Bool {
        guard let owner, let current = activeOwner else { return true }
        return current === owner
    }

    // MARK: - Transport

    func play(mode: Mode, owner: AnyObject? = nil) {
        guard isEnabled, !buffers.isEmpty else { return }
        activeOwner = owner
        node.stop()
        generation &+= 1
        let activeGen = generation
        glider4Active = false
        g4BassTimer?.invalidate()
        g4BassTimer = nil
        g4ClockStartedAt = nil
        g4ElapsedBeforeClock = 0
        self.mode = mode
        cursor = 0
        isPlaying = true
        isPaused = false
        wasPlayingBeforeInterruption = false

        startEngineAsync(expectedGeneration: activeGen) { [weak self] in
            guard let self, self.generation == activeGen, self.isPlaying, !self.isPaused else { return }
            self.node.stop()
            // Keep two segments queued so playback is gapless.
            self.scheduleSegment(self.currentSegment(), generation: activeGen)
            self.scheduleSegment(self.advance(), generation: activeGen)
            self.node.play()
        }
    }

    /// Start Glider 4 style music (imported houses).
    func playGlider4(
        theme themeURL: URL,
        bass bassURL: URL?,
        initialLoops: Double = 0,
        playTheme: Bool = true,
        owner: AnyObject? = nil
    ) {
        guard isEnabled, let theme = cachedGlider4Buffer(for: themeURL) else {
            stop(owner: owner)
            return
        }
        stop()
        activeOwner = owner
        g4Theme = theme
        if let bassURL {
            g4Bass = cachedGlider4Buffer(for: bassURL)
        } else {
            g4Bass = nil
        }
        glider4Active = true
        isPlaying = true
        isPaused = false
        wasPlayingBeforeInterruption = false
        g4ElapsedBeforeClock = max(0, initialLoops) / GC.framesPerSecond
        g4ClockStartedAt = ProcessInfo.processInfo.systemUptime
        if playTheme {
            glider4RoomChanged(owner: owner)
        } else {
            generation &+= 1
            let activeGen = generation
            startEngineAsync(expectedGeneration: activeGen) { [weak self] in
                guard let self, self.generation == activeGen, self.glider4Active, self.isPlaying, !self.isPaused else {
                    return
                }
                self.scheduleNextGlider4BassPulse()
            }
        }
    }

    /// DoTheMusic(kMusicSound): replay the theme on room entry and reset
    /// the bass clock.
    func glider4RoomChanged(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        guard glider4Active, isEnabled, isPlaying, !isPaused, let theme = g4Theme else { return }
        generation &+= 1
        let activeGen = generation
        g4ElapsedBeforeClock = 0
        g4ClockStartedAt = ProcessInfo.processInfo.systemUptime
        g4BassTimer?.invalidate()
        g4BassTimer = nil
        startEngineAsync(expectedGeneration: activeGen) { [weak self] in
            guard let self, self.generation == activeGen, self.glider4Active, self.isPlaying, !self.isPaused else {
                return
            }
            self.node.stop()
            self.node.scheduleBuffer(theme, at: nil, options: [])
            self.node.play()
            if self.g4Bass != nil {
                self.scheduleBassPulse(after: Double(theme.frameLength) / theme.format.sampleRate)
            }
        }
    }

    private func cachedGlider4Buffer(for url: URL) -> AVAudioPCMBuffer? {
        if let cached = g4BufferCache[url] {
            return cached
        }
        guard let loaded = GameAudioBuffer.load(url) else { return nil }
        if g4BufferCache.count >= 16 {
            g4BufferCache.removeAll()
        }
        g4BufferCache[url] = loaded
        return loaded
    }

    var currentGlider4Loops: Double {
        var elapsed = g4ElapsedBeforeClock
        if let started = g4ClockStartedAt {
            elapsed += max(0, ProcessInfo.processInfo.systemUptime - started)
        }
        return elapsed * GC.framesPerSecond
    }

    /// Computes the Glider 4 bass cadence in seconds from elapsed room loops
    /// (`playBassTime = (256 - loopsThruRoom) / 8 + 14` frames at 30 fps).
    static func glider4BassInterval(forLoops loops: Double) -> TimeInterval {
        let frames = max(14.0, (256.0 - loops) / 8.0 + 14.0)
        return frames / GC.framesPerSecond
    }

    private func scheduleNextGlider4BassPulse() {
        guard g4Bass != nil else { return }
        let interval = Self.glider4BassInterval(forLoops: currentGlider4Loops)
        scheduleBassPulse(after: interval)
    }

    private func scheduleBassPulse(after delay: TimeInterval) {
        g4BassTimer?.invalidate()
        let timer = Timer(timeInterval: max(0.1, delay), repeats: false) { [weak self] _ in
            self?.pulseBass()
        }
        g4BassTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func pulseBass() {
        guard glider4Active, isEnabled, isPlaying, !isPaused, let bass = g4Bass else { return }
        let activeGen = generation
        startEngineAsync(expectedGeneration: activeGen) { [weak self] in
            guard let self, self.generation == activeGen, self.glider4Active, self.isPlaying, !self.isPaused else {
                return
            }
            self.node.scheduleBuffer(bass, at: nil, options: [])
            if !self.node.isPlaying {
                self.node.play()
            }
            self.scheduleNextGlider4BassPulse()
        }
    }

    /// Pauses playback and stops the engine while preserving PRO score position
    /// and Glider 4 bass elapsed time so unpausing resumes cleanly.
    func pause(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        guard isPlaying else {
            if engine.isRunning {
                engine.stop()
            }
            return
        }
        pausePlaybackPreservingState()
    }

    /// Resumes from `pause(owner:)` without replaying the Glider 4 room theme
    /// or resetting bass tempo.
    func resume(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        guard isEnabled, isPaused else { return }
        resumePlaybackFromPreservedState()
    }

    private func pausePlaybackPreservingState() {
        if glider4Active, let started = g4ClockStartedAt {
            g4ElapsedBeforeClock += max(0, ProcessInfo.processInfo.systemUptime - started)
            g4ClockStartedAt = nil
        }
        generation &+= 1
        isPaused = true
        g4BassTimer?.invalidate()
        g4BassTimer = nil
        node.stop()
        if engine.isRunning {
            engine.stop()
        }
    }

    private func resumePlaybackFromPreservedState() {
        guard isEnabled else {
            stop()
            return
        }
        isPaused = false
        isPlaying = true
        if glider4Active {
            g4ClockStartedAt = ProcessInfo.processInfo.systemUptime
        }
        recoverActivePlayback()
    }

    private func recoverActivePlayback() {
        guard isPlaying, !isPaused, isEnabled else { return }
        generation &+= 1
        let activeGen = generation
        if glider4Active {
            startEngineAsync(expectedGeneration: activeGen) { [weak self] in
                guard let self, self.generation == activeGen, self.glider4Active, self.isPlaying, !self.isPaused else {
                    return
                }
                self.scheduleNextGlider4BassPulse()
            }
        } else {
            guard !buffers.isEmpty else { return }
            startEngineAsync(expectedGeneration: activeGen) { [weak self] in
                guard let self, self.generation == activeGen, !self.glider4Active, self.isPlaying, !self.isPaused else {
                    return
                }
                self.node.stop()
                var firstSegment = self.currentSegment()
                if firstSegment < 0 {
                    firstSegment = self.advance()
                }
                self.scheduleSegment(firstSegment, generation: activeGen)
                self.scheduleSegment(self.advance(), generation: activeGen)
                self.node.play()
            }
        }
    }

    func stop(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        generation &+= 1
        isPlaying = false
        isPaused = false
        wasPlayingBeforeInterruption = false
        glider4Active = false
        activeOwner = nil
        g4BassTimer?.invalidate()
        g4BassTimer = nil
        g4ClockStartedAt = nil
        g4ElapsedBeforeClock = 0
        node.stop()
        if engine.isRunning {
            engine.stop()
        }
    }

    /// SetMusicalMode(kKickGameScoreMode): room changed via stairs, ducts,
    /// mailboxes or transports.
    func kick(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        cursor = 2
        if isPlaying, !isPaused, !glider4Active, !engine.isRunning {
            recoverActivePlayback()
        }
    }

    /// SetMusicalMode(kProdGameScoreMode): room changed by flying out the side.
    func prod(owner: AnyObject? = nil) {
        guard permitsControl(by: owner) else { return }
        cursor = -1
        if isPlaying, !isPaused, !glider4Active, !engine.isRunning {
            recoverActivePlayback()
        }
    }

    var isEngineRunning: Bool {
        engine.isRunning
    }

    // MARK: - Sequencer (MusicCallBack)

    func currentSegment() -> Int {
        switch mode {
        case .wholeScore:
            return Self.wholeScore[max(0, min(Self.wholeScore.count - 1, cursor))]
        case .gameScore:
            return Self.gameScore[max(0, min(Self.gameScore.count - 1, cursor))]
        }
    }

    @discardableResult
    func advance() -> Int {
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
                guard let self, self.isPlaying, !self.isPaused, self.generation == generation else { return }
                self.scheduleSegment(self.advance(), generation: generation)
            }
        }
    }
}
