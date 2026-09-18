import SwiftUI
import UniformTypeIdentifiers

/// App-wide navigation state for iPhone and iPad: picker or a running game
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
            model.session?.setAirflowVisible(show)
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
    @State private var openErrorMessage = "Choose a Glider PRO house folder or an original Glider 4 house file. If it’s stored in iCloud, download it to this device first."
    @State private var didAutostart = false
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var searchText = ""

    var body: some View {
        GeometryReader { geo in
        let layout = pickerLayout(for: geo.size)
        layout {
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
            .frame(height: artworkHeight(for: geo.size))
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
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Toggle music")
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "folder")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Import a house")
                }
                .padding(.top, 12)
                .padding(.horizontal, 16)

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a house", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                        }.accessibilityLabel("Clear search")
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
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
                        ForEach(filtered(houses)) { house in
                            houseRow(house)
                        }
                    }
                    Section("Glider 4.0") {
                        ForEach(filtered(AssetStore.startingGlider4Houses(from: glider4Houses))) { house in
                            houseRow(house)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .frame(width: pickerWidth(for: geo.size))
            .background(PanelTheme.base)
        }
        }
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
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "autoImportError") { showOpenError = true }
            #endif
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
            } else if case .failure = result {
                openErrorMessage = "The file couldn’t be read. Try downloading it to this device, then choose it again."
                showOpenError = true
            }
        }
        .accessibilityHidden(showOpenError)
        .overlay {
            if showOpenError {
                FlightDialog(eyebrow: "House not opened", title: "Let’s try another door.", maxWidth: 540,
                             onClose: { showOpenError = false }) { _ in
                    VStack(alignment: .leading, spacing: 16) {
                        Text(openErrorMessage).fixedSize(horizontal: false, vertical: true)
                        Text("Your saved flights haven’t changed.")
                            .font(.subheadline).foregroundStyle(FlightTheme.muted)
                        FlightAction(title: "Choose another file", symbol: "folder", kind: .primary,
                                     id: "import.retry") {
                            showOpenError = false
                            showImporter = true
                        }
                        FlightAction(title: "Back to houses", kind: .quiet, id: "import.cancel") {
                            showOpenError = false
                        }
                    }
                }
            }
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

    private func pickerWidth(for size: CGSize) -> CGFloat {
        if UIDevice.current.userInterfaceIdiom == .pad {
            if size.width < size.height { return size.width }
            return min(440, max(340, size.width * 0.38))
        }
        return min(330, size.width * 0.48)
    }

    private func pickerLayout(for size: CGSize) -> AnyLayout {
        if UIDevice.current.userInterfaceIdiom == .pad, size.width < size.height {
            return AnyLayout(VStackLayout(spacing: 0))
        }
        return AnyLayout(HStackLayout(spacing: 0))
    }

    private func artworkHeight(for size: CGSize) -> CGFloat? {
        if UIDevice.current.userInterfaceIdiom == .pad, size.width < size.height {
            return min(300, size.height * 0.28)
        }
        return nil
    }

    private func filtered(_ houses: [HouseBundle]) -> [HouseBundle] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return houses }
        return houses.filter { $0.name.localizedCaseInsensitiveContains(query) }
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
                    .frame(width: 44, height: 44)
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
            // Repeated visual tests must still reach the qualifying-name UI.
            let score = max(12_345, session.highScore + 1)
            session.play.theScore = score
            session.play.displayedScore = score
            session.play.flagGameOver(.died)
            for _ in 0..<16 {
                _ = session.play.stepFrame()
            }
        } else if UserDefaults.standard.bool(forKey: "autoplay") {
            session.beginPlay()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "autoStatusPreview") { session.prepareStatusPreview() }
            #endif
        } else if UserDefaults.standard.bool(forKey: "autopause") {
            session.beginPlay()
            session.togglePause()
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
