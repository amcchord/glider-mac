import SwiftUI

@main
struct ConsoleApp: App {
    var body: some Scene {
        WindowGroup { ConsoleLibrary() }
    }
}

struct ConsoleLibrary: View {
    @State private var session: GameSession?
    @State private var error: String?
    @Environment(\.scenePhase) private var phase
    private static let classic = featured("The House", in: AssetStore.startingGlider4Houses(
        from: AssetStore.bundledGlider4Houses))
    private static let pro = featured("Slumberland", in: AssetStore.bundledHouses.filter { $0.name != "Empty House" })

    private static func featured(_ name: String, in houses: [HouseBundle]) -> [HouseBundle] {
        houses.filter { $0.name == name } + houses.filter { $0.name != name }
    }

    var body: some View {
        Group {
            if let session {
                Flight(session: session) {
                    session.confirmHighScoreIfNeeded()
                    session.clearAllInput()
                    session.sounds.stopEngine()
                    MusicPlayer.shared.stop(owner: session)
                    self.session = nil
                }
            } else {
                #if os(tvOS)
                TVHouseList(classic: Self.classic, pro: Self.pro, error: error) { house, launch in
                    open(house, launch == .resume)
                    if launch == .play { session?.beginPlay() }
                }
                #else
                HouseList(classic: Self.classic, pro: Self.pro, error: error, open: open)
                #endif
            }
        }
        .tint(.yellow)
        .preferredColorScheme(.dark)
        .onChange(of: phase) { _, state in
            if state != .active { session?.handleAppBackgrounded() }
        }
        #if DEBUG
        .onAppear {
            let defaults = UserDefaults.standard
            guard session == nil, let name = defaults.string(forKey: "autostartHouse"),
                  let house = (Self.classic + Self.pro).first(where: { $0.name == name }) else { return }
            open(house, false)
            if defaults.bool(forKey: "autoplay") { session?.beginPlay() }
            if defaults.bool(forKey: "autoStatusPreview") { session?.prepareStatusPreview() }
            if defaults.bool(forKey: "autopause") { session?.togglePause() }
            #if os(tvOS)
            // Only simulator QA uses these outcomes. Drive the real game-over
            // transition, score book and practice rules on the test device.
            if let result = defaults.string(forKey: "autoTVResult"), let game = session {
                game.play.theScore = 198_400
                if result == "lost" {
                    game.play.mortals = 0
                    game.play.flagGameOver(.died)
                }
                if result == "won" { game.play.flagGameOver(.wonHouse) }
            }
            #endif
        }
        #endif
    }

    private func open(_ house: HouseBundle, _ resume: Bool) {
        guard let game = GameSession(bundle: house.resolvingGlider4()) else {
            error = "Couldn’t open \(house.name)."
            return
        }
        #if os(tvOS)
        // Even a house with no author message needs a chance to review
        // controls and display settings before gravity takes over.
        game.startNewGame(waitForStart: true)
        #else
        game.startNewGame()
        #endif
        if resume && !game.resumeSavedGame() {
            error = "Couldn’t resume \(house.name). Select the house to start again."
            return
        }
        #if os(tvOS)
        UserDefaults.standard.set(house.storageKey, forKey: "tvSelectedHouse")
        #endif
        error = nil
        session = game
    }
}

struct RoomImage: View {
    @ObservedObject var frames: GameSession.FrameStore
    var stretch = false

    var body: some View {
        let area = CGRect(x: 0, y: GC.scoreboardTall, width: GC.roomWide, height: GC.tileHigh)
        if let room = frames.image?.cropping(to: area) {
            let image = Image(decorative: room, scale: 1).resizable().interpolation(.none)
            if stretch { image }
            else { image.scaledToFit() }
        }
    }
}
