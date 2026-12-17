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
                HouseList(classic: Self.classic, pro: Self.pro, error: error, open: open)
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
            if defaults.bool(forKey: "autopause") { session?.togglePause() }
        }
        #endif
    }

    private func open(_ house: HouseBundle, _ resume: Bool) {
        guard let game = GameSession(bundle: house.resolvingGlider4()) else {
            error = "Couldn’t open \(house.name)."
            return
        }
        game.startNewGame()
        if resume && !game.resumeSavedGame() {
            error = "Couldn’t resume \(house.name). Select the house to start again."
            return
        }
        error = nil
        session = game
    }
}

struct RoomImage: View {
    @ObservedObject var frames: GameSession.FrameStore

    var body: some View {
        let area = CGRect(x: 0, y: GC.scoreboardTall, width: GC.roomWide, height: GC.tileHigh)
        if let room = frames.image?.cropping(to: area) {
            Image(decorative: room, scale: 1)
                .resizable().interpolation(.none).scaledToFit()
        }
    }
}
