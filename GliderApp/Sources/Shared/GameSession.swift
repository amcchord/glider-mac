import Combine
import CoreGraphics
import Foundation

/// Owns a running game: loads a house bundle, drives the 30 fps loop and
/// publishes frames for the view layer.
final class GameSession: ObservableObject {
    enum Phase {
        case banner
        case playing
        case paused
        case gameOver(GameOutcome, score: Int)
    }

    let bundle: HouseBundle
    let rt: HouseRuntime
    let sprites: SpriteStore
    let sounds: SoundPlayer
    let isEditorPreview: Bool
    private let previewMetadata: [Glider4Importer.RoomMetadata]?
    private let savedGames: SavedGameStore
    private let defaults: UserDefaults
    @Published private(set) var hasSavedGame = false
    private(set) var play: GamePlay

    @Published var frame: CGImage?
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
        let boundsRes = bundle.loadBoundsResource()

        let mainImages = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets").appendingPathComponent("Images")
        let mainSounds = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets").appendingPathComponent("Sounds")
        let sprites = SpriteStore(resolve: { id in
            if id == Glider4FlightArt.sheetID || id == Glider4FlightArt.maskID {
                return Bundle.main.resourceURL?.appendingPathComponent("GameAssets/Glider4/images/\(-id).png")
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
        play.onGameOver = { [weak self] outcome, score in
            self?.finishGame(outcome, score: score)
        }
        play.onRoomTransition = { kick in
            if MusicPlayer.shared.glider4Active {
                MusicPlayer.shared.glider4RoomChanged()
            } else if kick {
                MusicPlayer.shared.kick()
            } else {
                MusicPlayer.shared.prod()
            }
        }
        play.isGlider4Era = isGlider4House
        play.showAirflow = AppSettings.shared.showAirflow
        if isGlider4House {
            applyGlider4Overrides(rt, bundle: bundle)
            if let previewMetadata { rt.glider4Rooms = previewMetadata }
        }
        play.onStereoToggled = { [weak self] isOn in
            if isOn {
                self?.startGameMusic()
            } else {
                MusicPlayer.shared.stop()
            }
        }
    }

    /// Sets up a fresh game and shows the house banner; call `beginPlay`
    /// to start the action.
    func startNewGame() {
        stopTimer()
        inputMixer.reset()
        runID = UUID()
        isHighScoreEligible = !isEditorPreview
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        play = GamePlay(rt: rt, sprites: sprites)
        wireCallbacks()
        play.newGame()
        frame = play.currentFrameImage()
        phase = .banner
        if bannerText.isEmpty {
            beginPlay()
        }
    }

    /// The Glider 4 music bundled with imported houses, if present.
    private var glider4MusicURL: URL? {
        let url = bundle.url.appendingPathComponent("g4music.wav")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var isGlider4House: Bool {
        glider4MusicURL != nil
    }

    private func startGameMusic() {
        if let g4Music = glider4MusicURL {
            let bass = bundle.url.appendingPathComponent("g4bass.wav")
            MusicPlayer.shared.playGlider4(
                theme: g4Music,
                bass: FileManager.default.fileExists(atPath: bass.path) ? bass : nil)
        } else {
            MusicPlayer.shared.play(mode: .gameScore)
        }
    }

    func beginPlay() {
        guard case .banner = phase else { return }
        phase = .playing
        startGameMusic()
        startTimer()
    }

    /// Restart the right music after the user re-enables it mid-session.
    func resumeMusicForCurrentPhase() {
        switch phase {
        case .playing:
            startGameMusic()
        case .banner, .gameOver:
            MusicPlayer.shared.play(mode: .wholeScore)
        case .paused:
            break
        }
    }

    /// App moved to the background: pause the action and snapshot progress
    /// so the player can pick up exactly where they left off.
    func handleAppBackgrounded() {
        clearAllInput()
        if case .playing = phase {
            togglePause()
        }
        saveGame(automatic: true)
    }

    func togglePause() {
        switch phase {
        case .playing:
            stopTimer()
            clearAllInput()
            MusicPlayer.shared.stop()
            phase = .paused
        case .paused:
            phase = .playing
            startGameMusic()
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
        if isGlider4House, case .died = outcome { MusicPlayer.shared.stop() }
        else { MusicPlayer.shared.play(mode: .wholeScore) }
        phase = .gameOver(outcome, score: score)
    }

    /// Re-form in the room where the last glider was lost. The current
    /// score and world state remain, but this run can never post another
    /// leaderboard entry.
    func continueFromCurrentRoom() {
        guard case .gameOver(.died, _) = phase else { return }
        clearAllInput()
        isHighScoreEligible = false
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        play.continueFromCurrentRoom()
        frame = play.currentFrameImage()
        phase = .playing
        startGameMusic()
        startTimer()
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / GC.framesPerSecond, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard case .playing = phase else { return }
        if play.stepFrame() {
            frame = play.currentFrameImage()
        }
    }

    #if DEBUG
    /// A stable room and long counters for screenshot/layout regression tests.
    func prepareStatusPreview() {
        stopTimer()
        play.thisRoom.name = PascalString("A very long room name for the status bar", capacity: 31)
        play.theScore = 123_456_789
        play.displayedScore = play.theScore
        play.bandsTotal = 999
        play.batteryTotal = 999
        play.mortals = 99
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
        frame = play.currentFrameImage()
    }

    /// A direction or fire press can start the banner, but cannot dismiss
    /// pause or discard the result/continue/high-score choices.
    func handleGameplayControl() {
        guard !hardwareControlsSuspended else { return }
        if case .banner = phase { beginPlay() }
    }

    /// Hardware Return explicitly starts, resumes, or restarts
    /// without requiring a touch on the screen.
    func handlePrimaryControl() {
        guard !hardwareControlsSuspended else { return }
        switch phase {
        case .banner:
            beginPlay()
        case .paused:
            togglePause()
        case .gameOver:
            startNewGame()
            if case .banner = phase {
                beginPlay()
            }
        case .playing:
            break
        }
    }

    func handlePauseControl() {
        guard !hardwareControlsSuspended else { return }
        switch phase {
        case .playing, .paused:
            togglePause()
        case .banner, .gameOver:
            handlePrimaryControl()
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
        lastCheckpoint = nil
        runID = state.runID ?? UUID()
        if state.runID == nil {
            // Give older checkpoints a stable identity before allowing them
            // to qualify. A read-only legacy checkpoint is still playable.
            state.runID = runID
            do { try savedGames.save(state, houseName: bundle.storageKey) }
            catch { state.highScoreEligible = false }
        }
        var restoredHouse = state.house
        if isGlider4House {
            restoredHouse = SavedGameStore.upgradeHouseState(state.house, using: rt.house)
        }
        rt.house = restoredHouse
        play = GamePlay(rt: rt, sprites: sprites)
        wireCallbacks()
        play.newGame()
        // Restore progress on top of the fresh setup.
        play.theScore = state.score
        play.displayedScore = state.score
        play.mortals = state.mortals
        play.batteryTotal = state.battery
        play.bandsTotal = state.bands
        play.foilTotal = state.foil
        play.numStarsRemaining = state.starsRemaining
        isHighScoreEligible = (state.highScoreEligible ?? true)
            && defaults.string(forKey: finishedCheckpointKey) != runID.uuidString
            && !HighScoreStore.entries(for: bundle.storageKey, defaults: defaults).contains { $0.id == runID }
        pendingHighScoreID = nil
        pendingHighScoreRank = nil
        pendingHighScoreName = ""
        play.rt.house = restoredHouse
        play.forceThisRoom(state.roomNumber)
        play.theGlider.dest = state.gliderDest
        play.theGlider.whole = state.gliderDest
        play.theGlider.facingRight = state.facingRight
        play.theGlider.enteredRect = state.enteredRect ?? state.gliderDest
        if let side = state.g4EntranceSide { play.g4EntranceSide = side }
        if let left = state.g4EnteredLeft { play.g4EnteredLeft = left }
        if let loops = state.g4LoopsThruRoom { play.g4LoopsThruRoom = loops }
        play.readyLevel()
        play.startGliderFadingIn(play.theGlider)
        play.renderFrame()
        frame = play.currentFrameImage()
        phase = .playing
        startGameMusic()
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
        highScores = HighScoreStore.rename(id, to: name, for: bundle.storageKey, defaults: defaults)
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
            let visited = play.rt.house.rooms.reduce(0) { partial, room in
                if room.visited == 0 {
                    return partial
                }
                return partial + 1
            }
            roomsReached = max(1, visited + 1)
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
    }
}
