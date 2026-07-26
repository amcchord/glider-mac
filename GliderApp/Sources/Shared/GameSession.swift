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
    private(set) var play: GamePlay

    @Published var frame: CGImage?
    @Published var phase: Phase = .banner
    @Published var bannerText: String = ""
    @Published var trailerText: String = ""

    private var timer: Timer?
    private var inputMixer = ControlInputMixer()

    init?(bundle: HouseBundle) {
        self.bundle = bundle
        guard let data = try? Data(contentsOf: bundle.houseDataURL),
              let house = try? HouseFile.read(data) else {
            return nil
        }
        var boundsRes: [Int: [Int]] = [:]
        if let boundsURL = bundle.boundsURL,
           let boundsData = try? Data(contentsOf: boundsURL),
           let dict = try? JSONSerialization.jsonObject(with: boundsData) as? [String: [Int]] {
            for (key, value) in dict {
                if let id = Int(key) {
                    boundsRes[id] = value
                }
            }
        }

        let mainImages = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets").appendingPathComponent("Images")
        let mainSounds = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets").appendingPathComponent("Sounds")
        let houseImages = bundle.imagesURL
        let houseSounds = bundle.soundsURL

        let sprites = SpriteStore(resolve: { id in
            if let houseImages {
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
            if let houseSounds {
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
            guard let self else { return }
            self.stopTimer()
            self.recordHighScore(score)
            MusicPlayer.shared.play(mode: .wholeScore)
            self.phase = .gameOver(outcome, score: score)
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
            applyGlider4Overrides(rt)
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
        saveGame()
    }

    func togglePause() {
        switch phase {
        case .playing:
            stopTimer()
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
        stopTimer()
        MusicPlayer.shared.play(mode: .wholeScore)
        phase = .gameOver(.quit, score: play.theScore)
    }

    private func startTimer() {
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

    // MARK: - Input

    func setInput(
        left: Bool, right: Bool, battery: Bool, band: Bool,
        source: ControlInputSource = .keyboard
    ) {
        inputMixer.set(
            ControlInputState(
                leftHeld: left, rightHeld: right,
                batteryHeld: battery, bandHeld: band),
            for: source)
        applyMixedInput()
    }

    func setInput(_ controls: ControlZoneSnapshot, source: ControlInputSource) {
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

    /// Hardware Return and any gameplay control start, resume, or restart
    /// without requiring a touch on the screen.
    func handlePrimaryControl() {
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

    var hasSavedGame: Bool {
        SavedGameStore.hasSave(for: bundle.name)
    }

    func saveGame() {
        switch phase {
        case .playing, .paused:
            break
        default:
            return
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
            starsRemaining: play.numStarsRemaining)
        try? SavedGameStore.save(state, houseName: bundle.name)
    }

    func resumeSavedGame() {
        guard let state = SavedGameStore.load(houseName: bundle.name) else {
            startNewGame()
            return
        }
        stopTimer()
        inputMixer.reset()
        rt.house = state.house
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
        play.rt.house = state.house
        play.forceThisRoom(state.roomNumber)
        play.theGlider.dest = state.gliderDest
        play.theGlider.whole = state.gliderDest
        play.theGlider.facingRight = state.facingRight
        play.theGlider.enteredRect = state.gliderDest
        play.readyLevel()
        play.startGliderFadingIn(play.theGlider)
        play.renderFrame()
        frame = play.currentFrameImage()
        phase = .playing
        startGameMusic()
        startTimer()
    }

    // MARK: - High scores

    private var scoresKey: String {
        "highScores-\(bundle.name)"
    }

    var highScore: Int {
        UserDefaults.standard.integer(forKey: scoresKey)
    }

    private func recordHighScore(_ score: Int) {
        if score > highScore {
            UserDefaults.standard.set(score, forKey: scoresKey)
        }
    }

    deinit {
        timer?.invalidate()
    }
}
