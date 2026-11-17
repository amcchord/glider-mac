import SwiftUI
import UniformTypeIdentifiers

/// App-wide navigation state for iPhone and iPad: picker or a running game
/// (no editor on iOS).
final class MobileAppModel: ObservableObject {
    @Published var session: GameSession?

    /// Returns false when the house could not be loaded.
    @discardableResult
    func openHouse(_ bundle: HouseBundle, resuming: Bool = false) -> Bool {
        guard let newSession = GameSession(bundle: bundle.resolvingGlider4()) else {
            return false
        }
        if resuming {
            guard newSession.resumeSavedGame() else { return false }
        } else {
            newSession.startNewGame()
        }
        session = newSession
        return true
    }

    func backToPicker() {
        session = nil
    }
}

struct MobileRootView: View {
    @StateObject private var model = MobileAppModel()
    @State private var documentNotice: String?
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
        .onOpenURL { url in
            documentNotice = ImportedHouseLibrary.standard.receiveDocument(at: url, busy: model.session != nil) {
                model.openHouse($0)
            }
        }
        .overlay(alignment: .top) { HouseOpenNotice(message: $documentNotice) }
        .statusBarHidden()
        .onReceive(settings.$showAirflow) { show in
            model.session?.setAirflowVisible(show)
        }
        .onChange(of: settings.musicEnabled) { _, enabled in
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
    @State private var startingGlider4Houses: [HouseBundle] = []
    @State private var importedHouses: [HouseBundle] = []
    @State private var continueHouse: HouseBundle?
    @State private var showImporter = false
    @State private var showOpenError = false
    private static let houseError = "Choose a Glider PRO house file or folder, or an original Glider 4 file. Download the house to this device first if it’s in iCloud."
    @State private var openErrorMessage = Self.houseError
    @State private var didAutostart = false
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var searchText = ""
    @Environment(\.layoutDirection) private var contentDirection

    var body: some View {
        GeometryReader { geo in
            let regions = geo.gliderDisplayRegions
            if let panes = regions.panes {
                let art = regions.unobstructed(panes.first)
                let list = regions.unobstructed(panes.second)
                ZStack(alignment: .topLeading) {
                    artwork.frame(width: art.width, height: art.height)
                        .position(x: art.midX, y: art.midY)
                    houseList.environment(\.layoutDirection, contentDirection)
                        .frame(width: list.width, height: list.height)
                        .position(x: list.midX, y: list.midY)
                }
                .environment(\.layoutDirection, .leftToRight)
            } else {
                let area = regions.preferredPane
                let layout = pickerLayout(for: area.size)
                layout {
                    artwork.frame(height: artworkHeight(for: area.size))
                    houseList.frame(width: pickerWidth(for: area.size))
                }
                .environment(\.layoutDirection, contentDirection)
                .frame(width: area.width, height: area.height)
                .position(x: area.midX, y: area.midY)
            }
        }
        .onAppear {
            houses = AssetStore.bundledHouses
            glider4Houses = AssetStore.bundledGlider4Houses
            startingGlider4Houses = AssetStore.startingGlider4Houses(from: glider4Houses)
            importedHouses = ImportedHouseLibrary.standard.houses
            MusicPlayer.shared.stop()
            // Offer to pick up the last game left mid-house.
            continueHouse = nil
            if let lastName = UserDefaults.standard.string(forKey: "lastPlayedHouse"),
               SavedGameStore.standard.hasSave(for: lastName) {
                continueHouse = (houses + glider4Houses + importedHouses).first { $0.storageKey == lastName }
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
            } else if case let .failure(error) = result {
                let failure = error as NSError
                if failure.domain == NSCocoaErrorDomain && failure.code == NSUserCancelledError { return }
                reportError("The file couldn’t be read. Download it to this device, then choose it again.")
            }
        }
        .accessibilityHidden(showOpenError)
        .overlay {
            if showOpenError {
                FlightDialog(title: "Couldn’t open house", maxWidth: 540,
                             onClose: { showOpenError = false }) { _ in
                    VStack(alignment: .leading, spacing: 16) {
                        Text(openErrorMessage).fixedSize(horizontal: false, vertical: true)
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
                        reportError()
                    }
                })
        }
    }

    private var artwork: some View {
        ZStack {
            Color.black
            if let splash = Self.splashImage {
                Image(uiImage: splash)
                    .resizable().interpolation(.none).aspectRatio(contentMode: .fit)
                    .accessibilityHidden(true)
            }
        }
    }

    private var houseList: some View {
        let pro = filtered(houses)
        let classic = filtered(startingGlider4Houses)
        let imported = filtered(importedHouses)
        return VStack(alignment: .leading, spacing: 8) {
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
                .accessibilityValue(musicState)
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
                if let continueHouse, !filtered([continueHouse]).isEmpty {
                    Section {
                        Button {
                            if !model.openHouse(continueHouse, resuming: true) {
                                reportError("The saved game couldn’t be opened. Choose the house below to start a new game.")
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
                if !imported.isEmpty {
                    Section("Imported") {
                        ForEach(imported) { house in houseRow(house) }
                    }
                }
                if !pro.isEmpty {
                    Section("Glider PRO") { ForEach(pro) { house in houseRow(house) } }
                }
                if !classic.isEmpty {
                    Section("Glider 4.0") { ForEach(classic) { house in houseRow(house) } }
                }
                if !searchText.isEmpty, pro.isEmpty, classic.isEmpty, imported.isEmpty {
                    Text("No matching houses").foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
        }
        .background(PanelTheme.base)
    }

    private func pickerWidth(for size: CGSize) -> CGFloat {
        if size.width <= size.height { return size.width }
        if UIDevice.current.userInterfaceIdiom == .pad {
            return min(440, max(min(340, size.width * 0.55), size.width * 0.38))
        }
        return min(330, size.width * 0.48)
    }

    private func pickerLayout(for size: CGSize) -> AnyLayout {
        if size.width <= size.height {
            return AnyLayout(VStackLayout(spacing: 0))
        }
        return AnyLayout(HStackLayout(spacing: 0))
    }

    private func artworkHeight(for size: CGSize) -> CGFloat? {
        if size.width <= size.height {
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

    private var musicState: String {
        if settings.musicEnabled { return "On" }
        return "Off"
    }

    private func houseRow(_ house: HouseBundle) -> some View {
        HStack(spacing: 8) {
            Button {
                if !model.openHouse(house) {
                    reportError()
                }
            } label: {
                HStack {
                    Text(house.name)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                if let document = HouseExplorerDocument.load(bundle: house) {
                    explorerDocument = document
                } else {
                    reportError()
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

    private static let splashImage: UIImage? = {
        let url = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
            .appendingPathComponent("\(GC.splash8BitPICT).png")
        return UIImage(contentsOfFile: url.path)
    }()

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
        do {
            let bundle = try ImportedHouseLibrary.standard.importDocument(at: url)
            importedHouses = ImportedHouseLibrary.standard.houses
            if !model.openHouse(bundle) { reportError() }
        } catch let issue as HouseImportIssue {
            reportError(issue.localizedDescription)
        } catch {
            reportError()
        }
    }

    private func reportError(_ message: String = Self.houseError) {
        openErrorMessage = message
        showOpenError = true
    }
}
