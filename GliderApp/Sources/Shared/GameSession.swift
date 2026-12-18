import Combine
import CoreGraphics
import Foundation

/// Owns a running game: loads a house bundle, drives the 30 fps loop and
/// publishes frames through `frameStore` so the view layer doesn't re-diff
/// unrelated UI chrome at 30 Hz.
final class GameSession: ObservableObject {
    enum Phase {
        case banner
        case playing
        case paused
        case gameOver(GameOutcome, score: Int)
    }

    /// Isolates 30 Hz CGImage updates from the rest of `GameSession`'s
    /// `@Published` state so HUD, overlays, and touch pads only re-render when
    /// their own values change.
    final class FrameStore: ObservableObject {
        @Published var image: CGImage?
    }

    private struct HUDState: Equatable {
        var roomName = ""
        var displayedScore = 0
        var stars = 0
        var bandsTotal = 0
        var batteryTotal = 0
        var mortals = 0
        var foilTotal = 0
        var showFoil = false
    }

    let bundle: HouseBundle
    let rt: HouseRuntime
    let sprites: SpriteStore
    let sounds: SoundPlayer
    let isEditorPreview: Bool
    let frameStore = FrameStore()
    private let initialHouse: House
    private let previewMetadata: [Glider4Importer.RoomMetadata]?
    private let savedGames: SavedGameStore
    private let defaults: UserDefaults
    @Published private(set) var hasSavedGame = false
    @Published private(set) var hudRevision: UInt64 = 0
    private(set) var play: GamePlay

    var frame: CGImage? { frameStore.image }
    @Published var phase: Phase = .banner
    @Published var bannerText: String = ""
    @Published var trailerText: String = ""
    @Published private(set) var highScores: [HighScoreEntry] = []
    @Published private(set) var pendingHighScoreID: UUID?
    @Published private(set) var pendingHighScoreRank: Int?
    @Published private(set) var pendingHighScoreName = ""
    @Published private(set) var isHighScoreEligible = true
    /// Secondary panels and text entry own hardware input until dismissed.
    var hardwareControlsSuspended = false {
        didSet { if hardwareControlsSuspended { clearAllInput() } }
    }
    var acceptsGameplayInput: Bool {
        if case .playing = phase { return !hardwareControlsSuspended }
        return false
    }

    private var timer: Timer?
    private var runID = UUID()
    private var lastCheckpoint: (run: UUID, frame: Int, eligible: Bool)?
    private var inputMixer = ControlInputMixer()
    private var stereoMutedByRoom = false
    private var visitedRooms = Set<Int>()
    private var lastHUDState: HUDState?

    init?(bundle: HouseBundle, previewHouse: House? = nil, previewMetadata: [Glider4Importer.RoomMetadata]? = nil,
          savedGames: SavedGameStore = .standard,
          defaults: UserDefaults = .standard) {
        self.bundle = bundle
        self.savedGames = savedGames
        self.defaults = defaults
        isEditorPreview = previewHouse != nil
        self.previewMetadata = previewMetadata
        let house: House
        if let previewHouse { house = previewHouse }
        else if let data = try? Data(contentsOf: bundle.houseDataURL), let loaded = try? HouseFile.read(data) { house = loaded }
        else { return nil }
        guard house.rooms.contains(where: { Int($0.suite) != GC.roomIsEmpty }) else { return nil }
        guard let resourcesURL = Bundle.main.resourceURL else { return nil }
        self.initialHouse = house
        let boundsRes = bundle.loadBoundsResource()

        let mainImages = resourcesURL
            .appendingPathComponent("GameAssets").appendingPathComponent("Images")
        let mainSounds = resourcesURL
            .appendingPathComponent("GameAssets").appendingPathComponent("Sounds")
        let sprites = SpriteStore(resolve: { id in
            if id == Glider4FlightArt.sheetID || id == Glider4FlightArt.maskID {
                return resourcesURL.appendingPathComponent("GameAssets/Glider4/images/\(-id).png")
            }
            if let houseImages = bundle.imagesURL {
                let url = houseImages.appendingPathComponent("\(id).png")
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
            let url = mainImages.appendingPathComponent("\(id).png")
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            return nil
        })
        self.sprites = sprites

        let runtime = HouseRuntime(house: house, boundsResource: boundsRes) { id in
            sprites.pictExists(id)
        }
        self.rt = runtime

        self.sounds = SoundPlayer(urlForID: { id in
            if let houseSounds = bundle.soundsURL {
                let url = houseSounds.appendingPathComponent("\(id).wav")
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            }
            let url = mainSounds.appendingPathComponent("\(id).wav")
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            return nil
        })

        play = GamePlay(rt: runtime, sprites: sprites)
        if !isEditorPreview {
            savedGames.adoptLegacySave(for: bundle, house: house, defaults: defaults)
            if let sourceURL = bundle.originalSourceURL {
                HighScoreStore.seedGlider4ScoresIfNeeded(
                    from: sourceURL, for: bundle.storageKey, defaults: defaults)
            }
            highScores = HighScoreStore.entries(for: bundle.storageKey, defaults: defaults)
            hasSavedGame = savedGames.hasSave(for: bundle.storageKey)
        }
        bannerText = house.banner.string
        trailerText = house.trailer.string
        wireCallbacks()
    }

    /// Advance past the banner when the user presses any key or clicks.
    func dismissBanner() {
        beginPlay()
    }

    private func wireCallbacks() {
        play.playSound = { [weak self] index, priority in
            self?.sounds.play(index, priority: priority)
        }
        play.playCustomSound = { [weak self] resourceID, priority in
            self?.sounds.playResource(id: resourceID, priority: priority)
        }
        play.onGameOver = { [weak self] outcome, score in
            self?.finishGame(outcome, score: score)
        }
        play.onRoomTransition = { [weak self] kick in
            guard let self else { return }
            self.visitedRooms.insert(self.play.thisRoomNumber)
            if MusicPlayer.shared.glider4Active {
                if !self.play.lastTransitionWasSameRoom {
                    MusicPlayer.shared.glider4RoomChanged(owner: self)
                }
            } else if !self.stereoMutedByRoom {
                if kick {
                    MusicPlayer.shared.kick(owner: self)
                } else {
                    MusicPlayer.shared.prod(owner: self)
                }
            }
        }
        play.isGlider4Era = isGlider4House
        #if os(iOS) || os(tvOS) || os(watchOS)
        play.skipScoreboardRender = true
        #endif
        play.showAirflow = AppSettings.shared.showAirflow
        if isGlider4House {
            applyGlider4Overrides(rt, bundle: bundle)
            if let previewMetadata { rt.glider4Rooms = previewMetadata }
        }
        play.onStereoToggled = { [weak self] isOn in
            guard let self else { return }
            self.stereoMutedByRoom = !isOn
            if isOn {
                self.startGameMusic(playGlider4Theme: false)
            } else {
                MusicPlayer.shared.stop(owner: self)
            }
        }
    }

    private func publishFrame() {
        frameStore.image = play.currentFrameImage()
    }

    private func refreshHUDIfNeeded() {
        let current = HUDState(
            roomName: play.displayedRoomName,
            displayedScore: play.displayedScore,
            stars: play.numStarsRemaining,
            bandsTotal: play.bandsTotal,
            batteryTotal: play.batteryTotal,
            mortals: play.mortals,
            foilTotal: play.foilTotal,
            showFoil: play.showFoil)
        if current != lastHUDState {
            lastHUDState = current
            hudRevision &+= 1
        }
    }

    /// Sets up a fresh game and shows the house banner; call `beginPlay`
    /// to start the action.
    func startNewGame(waitForStart: Bool = false) {
        stopTimer()
        #if DEBUG && (os(watchOS) || os(tvOS))
        furthestX = 0
        #endif
        inputMixer.reset()
        MusicPlayer.shared.stop(owner: self)
        sounds.stopAll()
        stereoMutedByRoom = false
        runID = UUID()
        isHighScoreEligible = !isEditorPreview
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        if !isEditorPreview {
            hasSavedGame = savedGames.hasSave(for: bundle.storageKey)
        }
        rt.house = initialHouse
        play = GamePlay(rt: rt, sprites: sprites)
        wireCallbacks()
        play.newGame(isMusicEnabled: AppSettings.shared.musicEnabled)
        visitedRooms = [play.thisRoomNumber]
        publishFrame()
        refreshHUDIfNeeded()
        phase = .banner
        if !waitForStart && bannerText.isEmpty && !hasSavedGame {
            beginPlay()
        }
    }

    /// The Glider 4 music bundled with imported houses, if present.
    private var glider4MusicURL: URL? {
        let url = bundle.url.appendingPathComponent("g4music.wav")
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    private var glider4BassURL: URL? {
        let url = bundle.url.appendingPathComponent("g4bass.wav")
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    var isGlider4House: Bool {
        glider4MusicURL != nil
    }

    private func startGameMusic(playGlider4Theme: Bool = true) {
        guard !stereoMutedByRoom else { return }
        if let g4Music = glider4MusicURL {
            MusicPlayer.shared.playGlider4(
                theme: g4Music,
                bass: glider4BassURL,
                initialLoops: Double(play.g4LoopsThruRoom),
                playTheme: playGlider4Theme,
                owner: self)
        } else {
            MusicPlayer.shared.play(mode: .gameScore, owner: self)
        }
    }

    private func resumeGameMusicAfterPause() {
        guard !stereoMutedByRoom else { return }
        if MusicPlayer.shared.isPaused && MusicPlayer.shared.owns(self) {
            MusicPlayer.shared.resume(owner: self)
        } else {
            startGameMusic(playGlider4Theme: false)
        }
    }

    func beginPlay() {
        guard case .banner = phase else { return }
        phase = .playing
        startGameMusic(playGlider4Theme: true)
        startTimer()
    }

    /// Restart the right music after the user re-enables it mid-session.
    func resumeMusicForCurrentPhase() {
        switch phase {
        case .playing:
            resumeGameMusicAfterPause()
        case .banner, .paused:
            break
        case let .gameOver(outcome, _):
            if isGlider4House, case .died = outcome {
                MusicPlayer.shared.stop(owner: self)
            } else {
                MusicPlayer.shared.play(mode: .wholeScore, owner: self)
            }
        }
    }

    /// App moved to the background: pause the action, release audio hardware
    /// across all phases, and snapshot progress when safe.
    func handleAppBackgrounded() {
        clearAllInput()
        if case .playing = phase {
            togglePause()
        }
        if case .paused = phase {
            MusicPlayer.shared.pause(owner: self)
        } else {
            MusicPlayer.shared.stop(owner: self)
        }
        sounds.stopEngine()
        saveGame(automatic: true)
    }

    func togglePause() {
        switch phase {
        case .playing:
            stopTimer()
            clearAllInput()
            MusicPlayer.shared.pause(owner: self)
            sounds.stopEngine()
            phase = .paused
        case .paused:
            phase = .playing
            resumeGameMusicAfterPause()
            startTimer()
        default:
            break
        }
    }

    func quitGame() {
        finishGame(.quit, score: play.theScore)
    }

    private func finishGame(_ outcome: GameOutcome, score: Int) {
        switch phase {
        case .playing, .paused: break
        default: return
        }
        stopTimer()
        clearAllInput()
        let alreadyFinished = defaults.string(forKey: finishedCheckpointKey) == runID.uuidString
        if !isEditorPreview, var checkpoint = savedGames.load(houseName: bundle.storageKey), checkpoint.runID == runID {
            // Keep explicit checkpoints playable, but never rank the same
            // flight twice (even if an old checkpoint is resumed in a second window).
            defaults.set(runID.uuidString, forKey: finishedCheckpointKey)
            if checkpoint.automatic == true {
                if savedGames.retireAutosave(houseName: bundle.storageKey, runID: runID) { hasSavedGame = false }
            } else {
                checkpoint.highScoreEligible = false
                // The independent marker above also covers a disk write failure.
                try? savedGames.save(checkpoint, houseName: bundle.storageKey)
            }
        }
        if !alreadyFinished { recordHighScore(score, outcome: outcome) }
        if isGlider4House, case .died = outcome { MusicPlayer.shared.stop(owner: self) }
        else { MusicPlayer.shared.play(mode: .wholeScore, owner: self) }
        refreshHUDIfNeeded()
        phase = .gameOver(outcome, score: score)
    }

    /// Re-form in the room where the last glider was lost. The current
    /// score and world state remain, but this run can never post another
    /// leaderboard entry.
    func continueFromCurrentRoom() {
        guard case .gameOver(.died, _) = phase else { return }
        clearAllInput()
        confirmHighScoreIfNeeded()
        isHighScoreEligible = false
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        play.continueFromCurrentRoom()
        visitedRooms.insert(play.thisRoomNumber)
        publishFrame()
        refreshHUDIfNeeded()
        phase = .playing
        startGameMusic(playGlider4Theme: true)
        startTimer()
    }

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 1.0 / GC.framesPerSecond, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer = newTimer
        #if os(macOS)
        // Use .default on macOS so opening menus or live-resizing the window
        // pauses simulation ticks instead of letting the glider crash unseen.
        RunLoop.main.add(newTimer, forMode: .default)
        #else
        RunLoop.main.add(newTimer, forMode: .common)
        #endif
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard case .playing = phase else { return }
        if play.stepFrame() {
            #if DEBUG && (os(watchOS) || os(tvOS))
            furthestX = max(furthestX, Int(play.theGlider.dest.left))
            #endif
            publishFrame()
            refreshHUDIfNeeded()
        }
    }

    #if DEBUG
    #if os(watchOS) || os(tvOS)
    // XCTest waits for Crown inertia to settle. The glider can respawn
    // at x=0 before the test can pause and inspect the flight.
    private(set) var furthestX = 0
    #endif
    /// A stable room and long counters for screenshot/layout regression tests.
    func prepareStatusPreview() {
        stopTimer()
        play.thisRoom.name = PascalString("A very long room name for the status bar", capacity: 31)
        play.theScore = 123_456_789
        play.displayedScore = play.theScore
        play.bandsTotal = 999
        play.batteryTotal = 999
        play.mortals = 99
        refreshHUDIfNeeded()
    }
    #endif

    // MARK: - Input

    func setInput(
        left: Bool, right: Bool, battery: Bool, band: Bool,
        source: ControlInputSource = .keyboard
    ) {
        guard acceptsGameplayInput else { clearInput(source); return }
        inputMixer.set(
            ControlInputState(
                leftHeld: left, rightHeld: right,
                batteryHeld: battery, bandHeld: band),
            for: source)
        applyMixedInput()
    }

    func setInput(_ controls: ControlZoneSnapshot, source: ControlInputSource) {
        guard acceptsGameplayInput else { clearInput(source); return }
        inputMixer.set(controls, for: source)
        applyMixedInput()
    }

    func clearInput(_ source: ControlInputSource) {
        inputMixer.clear(source)
        applyMixedInput()
    }

    func clearAllInput() {
        inputMixer.reset()
        applyMixedInput()
    }

    func setAirflowVisible(_ visible: Bool) {
        play.showAirflow = visible
        publishFrame()
    }

    /// A direction or fire press can start the banner, but cannot dismiss
    /// pause or discard the result/continue/high-score choices.
    func handleGameplayControl() {
        guard !hardwareControlsSuspended else { return }
        if case .banner = phase { beginPlay() }
    }

    /// Persists any pending high-score name without discarding the results screen.
    func confirmHighScoreIfNeeded() {
        guard let id = pendingHighScoreID else { return }
        highScores = HighScoreStore.rename(
            id, to: pendingHighScoreName, for: bundle.storageKey, defaults: defaults)
    }

    /// Hardware Return explicitly starts, resumes, or restarts
    /// without requiring a touch on the screen. Never discards `.gameOver`
    /// while a qualifying high score is pending review/name entry.
    func handlePrimaryControl() {
        guard !hardwareControlsSuspended else { return }
        switch phase {
        case .banner:
            beginPlay()
        case .paused:
            togglePause()
        case .gameOver:
            if pendingHighScoreRank != nil {
                confirmHighScoreIfNeeded()
                return
            }
            startNewGame()
            if case .banner = phase {
                beginPlay()
            }
        case .playing:
            break
        }
    }

    /// Toggles pause only during active flight or pause — never restarts
    /// `.gameOver` or dismisses `.banner`.
    func handlePauseControl() {
        guard !hardwareControlsSuspended else { return }
        switch phase {
        case .playing, .paused:
            togglePause()
        case .banner, .gameOver:
            break
        }
    }

    private func applyMixedInput() {
        let input = inputMixer.combined
        play.input.leftHeld = input.leftHeld
        play.input.rightHeld = input.rightHeld
        play.input.batteryHeld = input.batteryHeld
        play.input.bandHeld = input.bandHeld
    }

    // MARK: - Saved games

    private var finishedCheckpointKey: String { "finishedCheckpoint-" + bundle.storageKey }

    @discardableResult
    func saveGame(automatic: Bool = false) -> Bool {
        guard !isEditorPreview else { return false }
        switch phase {
        case .playing, .paused:
            break
        default:
            return false
        }
        guard play.isSafeToSave else { return false }
        if automatic, let lastCheckpoint, lastCheckpoint.run == runID,
           lastCheckpoint.frame == play.gameFrame, lastCheckpoint.eligible == isHighScoreEligible,
           hasSavedGame {
            // Inactive and background are separate scene events. They should
            // neither write twice nor turn a just-saved manual checkpoint into an autosave.
            return true
        }
        let state = SavedGameState(
            house: play.rt.house,
            roomNumber: play.thisRoomNumber,
            gliderDest: play.theGlider.dest,
            facingRight: play.theGlider.facingRight,
            score: play.theScore,
            mortals: play.mortals,
            battery: play.batteryTotal,
            bands: play.bandsTotal,
            foil: play.foilTotal,
            starsRemaining: play.numStarsRemaining,
            highScoreEligible: isHighScoreEligible && defaults.string(forKey: finishedCheckpointKey) != runID.uuidString,
            enteredRect: play.theGlider.enteredRect,
            g4EntranceSide: play.g4EntranceSide, g4EnteredLeft: play.g4EnteredLeft,
            g4LoopsThruRoom: play.g4LoopsThruRoom,
            runID: runID, automatic: automatic)
        do {
            try savedGames.save(state, houseName: bundle.storageKey)
            hasSavedGame = true
            lastCheckpoint = (runID, play.gameFrame, isHighScoreEligible)
            defaults.set(bundle.storageKey, forKey: "lastPlayedHouse")
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func resumeSavedGame() -> Bool {
        guard !isEditorPreview, var state = savedGames.load(houseName: bundle.storageKey) else {
            hasSavedGame = false
            return false
        }
        stopTimer()
        inputMixer.reset()
        stereoMutedByRoom = false
        runID = state.runID ?? UUID()
        if state.runID == nil {
            // Give older checkpoints a stable identity before allowing them
            // to qualify. A read-only legacy checkpoint is still playable.
            state.runID = runID
            do { try savedGames.save(state, houseName: bundle.storageKey) }
            catch { state.highScoreEligible = false }
        }
        SavedGameStore.realignContinuation(&state, using: initialHouse, metadata: rt.glider4Rooms)
        let restoredHouse = SavedGameStore.upgradeHouseState(state.house, using: initialHouse)
        play = GamePlay(rt: rt, sprites: sprites)
        wireCallbacks()
        play.resumeSavedGame(
            house: restoredHouse,
            roomNumber: state.roomNumber,
            gliderDest: state.gliderDest,
            facingLeft: state.facingLeft,
            mortals: state.mortals,
            score: state.score,
            bands: state.bands,
            battery: state.battery,
            foil: state.foil,
            isMusicEnabled: AppSettings.shared.musicEnabled)
        play.numStarsRemaining = state.starsRemaining
        isHighScoreEligible = (state.highScoreEligible ?? true)
            && defaults.string(forKey: finishedCheckpointKey) != runID.uuidString
            && !HighScoreStore.entries(for: bundle.storageKey, defaults: defaults).contains { $0.id == runID }
        // Resuming is not new progress. An immediate interruption must not
        // turn a manual checkpoint into a disposable autosave.
        hasSavedGame = true
        lastCheckpoint = (runID, play.gameFrame, isHighScoreEligible)
        defaults.set(bundle.storageKey, forKey: "lastPlayedHouse")
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        play.theGlider.enteredRect = state.enteredRect ?? state.gliderDest
        if let side = state.g4EntranceSide { play.g4EntranceSide = side }
        if let left = state.g4EnteredLeft { play.g4EnteredLeft = left }
        if let loops = state.g4LoopsThruRoom { play.g4LoopsThruRoom = loops }
        visitedRooms = Set(play.rt.house.rooms.enumerated().compactMap { index, room in
            if room.visited != 0 {
                return index
            }
            return nil
        })
        visitedRooms.insert(play.thisRoomNumber)
        play.renderFrame()
        publishFrame()
        refreshHUDIfNeeded()
        phase = .playing
        startGameMusic(playGlider4Theme: false)
        startTimer()
        return true
    }

    // MARK: - High scores

    var highScore: Int {
        highScores.first?.score ?? 0
    }

    func renamePendingHighScore(_ name: String) {
        pendingHighScoreName = String(name.prefix(24))
        guard let id = pendingHighScoreID else { return }
        highScores = HighScoreStore.rename(
            id, to: name, for: bundle.storageKey, defaults: defaults)
    }

    private func recordHighScore(_ score: Int, outcome: GameOutcome) {
        guard isHighScoreEligible else { return }
        let completed: Bool
        switch outcome {
        case .wonHouse:
            completed = true
        case .died, .quit:
            completed = false
        }

        var roomsReached = 1
        if isGlider4House {
            // Glider 4's `roomsPassed` follows its linear room numbering.
            roomsReached = max(1, play.thisRoomNumber + 1)
        } else {
            var uniqueVisited = visitedRooms
            for (index, room) in play.rt.house.rooms.enumerated() where room.visited != 0 {
                uniqueVisited.insert(index)
            }
            uniqueVisited.insert(play.thisRoomNumber)
            roomsReached = min(max(1, play.rt.numberOfRooms), max(1, uniqueVisited.count))
        }
        var roomName = play.thisRoom.name.string
        if completed {
            roomsReached = play.rt.numberOfRooms
            roomName = "Completed the House"
        }
        guard let result = HighScoreStore.record(
            score: score,
            roomsReached: roomsReached,
            roomName: roomName,
            completedHouse: completed,
            for: bundle.storageKey, defaults: defaults, runID: runID) else {
            highScores = HighScoreStore.entries(for: bundle.storageKey, defaults: defaults)
            return
        }
        highScores = result.entries
        pendingHighScoreID = result.insertedID
        pendingHighScoreRank = result.rank
        pendingHighScoreName = HighScoreStore.lastPlayerName(defaults: defaults)
    }

    deinit {
        timer?.invalidate()
        sounds.stopEngine()
        MusicPlayer.shared.stop(owner: self)
    }
}
