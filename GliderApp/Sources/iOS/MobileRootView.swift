import SwiftUI
import UniformTypeIdentifiers

/// App-wide navigation state for iPhone: house picker or a running game
/// (no editor on iOS).
final class MobileAppModel: ObservableObject {
    @Published var session: GameSession?

    /// Returns false when the house could not be loaded.
    @discardableResult
    func openHouse(_ bundle: HouseBundle) -> Bool {
        guard let newSession = GameSession(bundle: bundle.resolvingGlider4()) else {
            return false
        }
        session = newSession
        newSession.startNewGame()
        UserDefaults.standard.set(bundle.name, forKey: "lastPlayedHouse")
        return true
    }

    func backToPicker() {
        session = nil
    }
}

struct MobileRootView: View {
    @StateObject private var model = MobileAppModel()
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let session = model.session {
                MobileGameView(session: session)
                    .environmentObject(model)
            } else {
                MobileHousePickerView()
                    .environmentObject(model)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onReceive(settings.$showAirflow) { show in
            model.session?.play.showAirflow = show
        }
        .onReceive(settings.$musicEnabled) { enabled in
            if enabled {
                // Resume in-game music; the menus stay silent.
                model.session?.resumeMusicForCurrentPhase()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Leaving the app pauses the game and snapshots progress, so
            // coming back (even after a relaunch) picks up where you were.
            if newPhase == .background || newPhase == .inactive {
                model.session?.handleAppBackgrounded()
            }
        }
    }
}

/// The splash screen with the classic artwork and the list of houses.
/// Tapping a house starts it immediately.
struct MobileHousePickerView: View {
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject private var settings = AppSettings.shared
    @State private var houses: [HouseBundle] = []
    @State private var glider4Houses: [HouseBundle] = []
    @State private var continueHouse: HouseBundle?
    @State private var showImporter = false
    @State private var showOpenError = false
    @State private var didAutostart = false
    @State private var explorerDocument: HouseExplorerDocument?

    var body: some View {
        HStack(spacing: 0) {
            VStack {
                Spacer(minLength: 0)
                if let splash = splashImage {
                    Image(uiImage: splash)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(contentMode: .fit)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .background(Color.black)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Houses")
                        .font(.title2.bold())
                    Spacer()
                    Button {
                        settings.musicEnabled.toggle()
                    } label: {
                        Image(systemName: musicIconName)
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "folder")
                    }
                }
                .padding(.top, 12)
                .padding(.horizontal, 16)

                List {
                    if let continueHouse {
                        Section {
                            Button {
                                if model.openHouse(continueHouse) {
                                    model.session?.resumeSavedGame()
                                } else {
                                    showOpenError = true
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "play.circle.fill")
                                        .font(.title3)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Continue")
                                            .fontWeight(.semibold)
                                        Text(continueHouse.name)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                            .listRowBackground(Color.clear)
                        }
                    }
                    Section("Glider PRO") {
                        ForEach(houses) { house in
                            houseRow(house)
                        }
                    }
                    Section("Glider 4.0") {
                        ForEach(glider4Houses) { house in
                            houseRow(house)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .frame(width: 300)
            .background(PanelTheme.base)
        }
        .ignoresSafeArea(edges: [.top, .bottom])
        .onAppear {
            houses = AssetStore.bundledHouses
            glider4Houses = AssetStore.bundledGlider4Houses
            MusicPlayer.shared.stop()
            // Offer to pick up the last game left mid-house.
            continueHouse = nil
            if let lastName = UserDefaults.standard.string(forKey: "lastPlayedHouse"),
               SavedGameStore.hasSave(for: lastName) {
                continueHouse = (houses + glider4Houses).first { $0.name == lastName }
            }
            autostartIfRequested()
        }
        .onDisappear {
            MusicPlayer.shared.stop()
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item, .folder],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                importHouse(url)
            }
        }
        .alert("Couldn't open that house.", isPresented: $showOpenError) {
            Button("OK", role: .cancel) {}
        }
        .fullScreenCover(item: $explorerDocument) { document in
            HouseExplorerSheet(
                document: document,
                onDismiss: { explorerDocument = nil },
                onPlay: {
                    explorerDocument = nil
                    if !model.openHouse(document.bundle) {
                        showOpenError = true
                    }
                })
        }
    }

    private var musicIconName: String {
        if settings.musicEnabled {
            return "speaker.wave.2.fill"
        }
        return "speaker.slash"
    }

    private func houseRow(_ house: HouseBundle) -> some View {
        HStack(spacing: 8) {
            Button {
                if !model.openHouse(house) {
                    showOpenError = true
                }
            } label: {
                HStack {
                    Text(house.name)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            Button {
                if let document = HouseExplorerDocument.load(bundle: house) {
                    explorerDocument = document
                } else {
                    showOpenError = true
                }
            } label: {
                Image(systemName: "map")
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Explore \(house.name)")
        }
        .listRowBackground(Color.clear)
    }

    private var splashImage: UIImage? {
        let url = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
            .appendingPathComponent("\(GC.splash8BitPICT).png")
        return UIImage(contentsOfFile: url.path)
    }

    /// Development hook: `simctl launch ... -autostartHouse <name>` jumps
    /// straight into a house. `-autoplay 1`, `-autogameover 1`, and
    /// `-autohighscores 1` expose states needed for headless visual checks.
    private func autostartIfRequested() {
        guard !didAutostart else {
            return
        }
        if let explorerName = UserDefaults.standard.string(forKey: "autoexploreHouse"),
           let explorerHouse = (houses + glider4Houses).first(where: { $0.name == explorerName }) {
            didAutostart = true
            explorerDocument = HouseExplorerDocument.load(bundle: explorerHouse)
            return
        }
        guard let name = UserDefaults.standard.string(forKey: "autostartHouse"),
              let house = (houses + glider4Houses).first(where: { $0.name == name }) else {
            return
        }
        didAutostart = true
        guard model.openHouse(house), let session = model.session else {
            return
        }
        if UserDefaults.standard.bool(forKey: "autogameover") {
            session.beginPlay()
            session.play.theScore = 12_345
            session.play.displayedScore = 12_345
            session.play.flagGameOver(.died)
            for _ in 0..<16 {
                _ = session.play.stepFrame()
            }
        } else if UserDefaults.standard.bool(forKey: "autoplay") {
            session.beginPlay()
        }
    }

    /// Copy the picked file (or .glider-house directory) out of its
    /// security scope, then open it like the Mac's "Open Other" flow.
    private func importHouse(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let name = url.deletingPathExtension().lastPathComponent
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("Imported", isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: dst)
        do {
            try FileManager.default.createDirectory(
                at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: dst)
        } catch {
            showOpenError = true
            return
        }
        var opened = false
        if let data = try? Data(contentsOf: url),
           Glider4Importer.looksLikeGlider4House(data),
           let bundle = try? Glider4Bundle.makeBundle(from: url, name: name) {
            opened = model.openHouse(bundle)
        } else {
            opened = model.openHouse(HouseBundle(name: name, url: dst))
        }
        if !opened {
            showOpenError = true
        }
    }
}
