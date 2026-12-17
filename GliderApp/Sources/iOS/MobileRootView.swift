import SwiftUI
import UniformTypeIdentifiers

/// App-wide navigation state for iPhone and iPad: picker or a running game
/// (no editor on iOS).
final class MobileAppModel: ObservableObject {
    @Published var session: GameSession?
    @Published var pickerModalPresented = false
    @Published var importRevision = 0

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
            let busy = model.session != nil || model.pickerModalPresented
            documentNotice = ImportedHouseLibrary.standard.receiveDocument(at: url, busy: busy) {
                model.openHouse($0)
            }
            model.importRevision += 1
        }
        .overlay {
            if documentNotice != nil {
                GeometryReader { geo in
                    let pane = geo.gliderPreferredPane
                    HouseOpenNotice(message: $documentNotice)
                        .frame(width: pane.width, height: pane.height, alignment: .top)
                        .position(x: pane.midX, y: pane.midY)
                }
            }
        }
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

private struct PickerPlacement {
    var artworkRect: CGRect?
    var listRect: CGRect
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
    @State private var savedKeys: Set<String> = []
    @State private var roomCounts: [URL: Int] = [:]
    @State private var continueHouse: HouseBundle?
    @State private var showImporter = false
    @State private var showOpenError = false
    @State private var showHelp = false
    @State private var showLicenses = false
    @State private var renamingHouse: HouseBundle?
    @State private var renameText = ""
    @State private var renameError = ""
    @State private var deletingHouse: HouseBundle?
    private static let houseError = "Choose a Glider PRO house file or folder, or an original Glider 4 file. Download the house to this device first if it’s in iCloud."
    @State private var openErrorMessage = Self.houseError
    @State private var didAutostart = false
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool
    @FocusState private var renameFocused: Bool
    @Environment(\.layoutDirection) private var contentDirection

    private var hasOverlayModal: Bool {
        showOpenError || showHelp || showLicenses || renamingHouse != nil || deletingHouse != nil
    }

    var body: some View {
        GeometryReader { geo in
            let regions = geo.gliderDisplayRegions
            let safeEdges = geo.gliderHorizontalSafeInsets(layoutDirection: contentDirection)
            let searchActive = searchFocused || !searchText.isEmpty
            let placement = pickerPlacement(in: regions, safeEdges: safeEdges, searchActive: searchActive)
            // Keep one stable ZStack identity for `houseList` across fold
            // and keyboard-height transitions so search focus is never dropped.
            ZStack(alignment: .topLeading) {
                if let artRect = placement.artworkRect, artRect.width > 0, artRect.height > 0 {
                    artwork
                        .frame(width: artRect.width, height: artRect.height)
                        .position(x: artRect.midX, y: artRect.midY)
                }
                houseList
                    .environment(\.layoutDirection, contentDirection)
                    .frame(width: max(1, placement.listRect.width), height: max(1, placement.listRect.height))
                    .position(x: placement.listRect.midX, y: placement.listRect.midY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.layoutDirection, .leftToRight)
        }
        .ignoresSafeArea(.container, edges: .horizontal)
        .background(PanelTheme.base.ignoresSafeArea())
        .onAppear {
            reloadHouses()
            MusicPlayer.shared.stop()
            #if DEBUG
            autostartIfRequested()
            if UserDefaults.standard.bool(forKey: "autoImportError") { showOpenError = true }
            #endif
        }
        .onChange(of: model.importRevision) { _, _ in
            reloadHouses()
        }
        .onChange(of: explorerDocument != nil) { _, _ in syncModalBusy() }
        .onChange(of: showImporter) { _, _ in syncModalBusy() }
        .onChange(of: showOpenError) { _, _ in syncModalBusy() }
        .onChange(of: showHelp) { _, _ in syncModalBusy() }
        .onChange(of: showLicenses) { _, _ in syncModalBusy() }
        .onChange(of: renamingHouse != nil) { _, _ in syncModalBusy() }
        .onChange(of: deletingHouse != nil) { _, _ in syncModalBusy() }
        .onDisappear {
            model.pickerModalPresented = false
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
        .accessibilityHidden(hasOverlayModal)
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
            } else if showHelp {
                MobileHelpDialog(onClose: { showHelp = false })
            } else if showLicenses {
                LicensesSheetView(onClose: { showLicenses = false })
            } else if let target = renamingHouse {
                renameDialog(for: target)
            } else if let target = deletingHouse {
                deleteDialog(for: target)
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

    private func syncModalBusy() {
        model.pickerModalPresented = explorerDocument != nil
            || showImporter
            || showOpenError
            || showHelp
            || showLicenses
            || renamingHouse != nil
            || deletingHouse != nil
    }

    private func reloadHouses() {
        // Hide the Mac house-editor template on iOS where there is no editor.
        houses = AssetStore.bundledHouses.filter { $0.name != "Empty House" }
        glider4Houses = AssetStore.bundledGlider4Houses
        startingGlider4Houses = AssetStore.startingGlider4Houses(from: glider4Houses)
        importedHouses = ImportedHouseLibrary.standard.houses
        refreshSaves()
        loadRoomCounts(for: houses + startingGlider4Houses + importedHouses)
    }

    private func refreshSaves() {
        let allHouses = houses + glider4Houses + importedHouses
        var keys = Set<String>()
        for house in allHouses {
            if SavedGameStore.standard.hasSave(for: house.storageKey) {
                keys.insert(house.storageKey)
            }
        }
        savedKeys = keys
        continueHouse = nil
        if let lastName = UserDefaults.standard.string(forKey: "lastPlayedHouse"),
           keys.contains(lastName) {
            continueHouse = allHouses.first { $0.storageKey == lastName }
        }
    }

    private func loadRoomCounts(for bundles: [HouseBundle]) {
        let missing = bundles.filter { roomCounts[$0.url] == nil }.map {
            (url: $0.url, dataURL: $0.houseDataURL, name: $0.name)
        }
        guard !missing.isEmpty else { return }
        Task.detached(priority: .utility) {
            var computed: [URL: Int] = [:]
            for item in missing {
                if let count = Self.countRooms(url: item.url, dataURL: item.dataURL, name: item.name) {
                    computed[item.url] = count
                }
            }
            let counts = computed
            await MainActor.run {
                for (url, count) in counts {
                    roomCounts[url] = count
                }
            }
        }
    }

    private nonisolated static func countRooms(url: URL, dataURL: URL, name: String) -> Int? {
        if !url.hasDirectoryPath,
           let raw = try? Data(contentsOf: url),
           Glider4Importer.looksLikeGlider4House(raw) {
            guard let chain = try? Glider4Bundle.sourceFiles(startingAt: url, requireContinuations: false),
                  let imported = try? Glider4Importer.importHouseWithMetadata(chain.map(\.data), name: name) else {
                return nil
            }
            return imported.house.rooms.count
        }
        guard let data = try? Data(contentsOf: dataURL),
              let loaded = try? HouseFile.read(data) else {
            return nil
        }
        return loaded.rooms.filter { Int($0.suite) != GC.roomIsEmpty }.count
    }

    private func pickerPlacement(
        in regions: MobileDisplayRegions, safeEdges: TouchEdgeInsets, searchActive: Bool
    ) -> PickerPlacement {
        if let panes = regions.panes {
            let first = regions.unobstructed(panes.first)
            let second = regions.unobstructed(panes.second)
            if (second.width < 300 && first.width > second.width) ||
                (second.height < 260 && first.height > second.height) {
                // A narrow book page or a keyboard-shortened laptop deck
                // cannot hold the search field, toolbar and results.
                return PickerPlacement(artworkRect: nil, listRect: first)
            }
            return PickerPlacement(artworkRect: first, listRect: second)
        }
        var area = regions.preferredPane
        // On landscape single-pane screens (Face ID iPhones), keep list controls
        // clear of horizontal camera/bezel safe areas; on portrait screens let
        // full width center cleanly.
        if area.width > area.height {
            let leftInset = min(safeEdges.leading, area.width * 0.2)
            let rightInset = min(safeEdges.trailing, area.width * 0.2)
            area = CGRect(
                x: area.minX + leftInset,
                y: area.minY,
                width: max(0, area.width - leftInset - rightInset),
                height: area.height)
        }
        if (searchActive && area.height < 320) || (area.width < 520 && area.width > area.height) {
            return PickerPlacement(artworkRect: nil, listRect: area)
        }
        if area.width <= area.height {
            if searchActive && area.height < 420 {
                return PickerPlacement(artworkRect: nil, listRect: area)
            }
            let artH = min(300, area.height * 0.28)
            let artRect = CGRect(x: area.minX, y: area.minY, width: area.width, height: artH)
            let listRect = CGRect(x: area.minX, y: area.minY + artH, width: area.width, height: max(0, area.height - artH))
            return PickerPlacement(artworkRect: artRect, listRect: listRect)
        }
        let listW = pickerWidth(for: area.size)
        let artW = max(0, area.width - listW)
        if contentDirection == .rightToLeft {
            let listRect = CGRect(x: area.minX, y: area.minY, width: listW, height: area.height)
            let artRect = CGRect(x: area.minX + listW, y: area.minY, width: artW, height: area.height)
            return PickerPlacement(artworkRect: artRect, listRect: listRect)
        }
        let artRect = CGRect(x: area.minX, y: area.minY, width: artW, height: area.height)
        let listRect = CGRect(x: area.minX + artW, y: area.minY, width: listW, height: area.height)
        return PickerPlacement(artworkRect: artRect, listRect: listRect)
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
            HStack(spacing: 2) {
                Text("Houses")
                    .font(.title2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    showHelp = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .tint(FlightTheme.accent)
                .accessibilityLabel("How to fly")
                .accessibilityIdentifier("picker.help")

                Button {
                    settings.musicEnabled.toggle()
                } label: {
                    Image(systemName: musicIconName)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .tint(FlightTheme.accent)
                .accessibilityLabel("Toggle music")
                .accessibilityValue(musicState)
                .accessibilityIdentifier("picker.music")

                Button {
                    showImporter = true
                } label: {
                    Image(systemName: "folder")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .tint(FlightTheme.accent)
                .accessibilityLabel("Import a house")
                .accessibilityIdentifier("picker.import")
            }
            .padding(.top, 12)
            .padding(.leading, 16)
            .padding(.trailing, 8)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Find a house", text: $searchText)
                    .submitLabel(.search)
                    .onSubmit { searchFocused = false }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .accessibilityIdentifier("picker.search")
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("picker.clearSearch")
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, searchTrailingPadding)
            .frame(minHeight: 44)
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
                            HStack(spacing: 10) {
                                Image(systemName: "play.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(FlightTheme.accent)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Continue")
                                        .fontWeight(.semibold)
                                    Text(continueHouse.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("picker.continue")
                        .listRowBackground(Color.clear)
                    }
                }
                if !imported.isEmpty {
                    Section("Imported") {
                        ForEach(imported) { house in
                            houseRow(house)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        deletingHouse = house
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .contextMenu {
                                    Button {
                                        beginRename(house)
                                    } label: {
                                        Label("Rename", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        deletingHouse = house
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                if !pro.isEmpty {
                    Section("Glider PRO") { ForEach(pro) { house in houseRow(house) } }
                }
                if !classic.isEmpty {
                    Section("Glider 4.0") { ForEach(classic) { house in houseRow(house) } }
                }
                if !searchText.isEmpty, pro.isEmpty, classic.isEmpty, imported.isEmpty {
                    Text("No matching houses")
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                }
                Section {
                    Button {
                        showLicenses = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .foregroundStyle(FlightTheme.accent)
                                .accessibilityHidden(true)
                            Text("Licenses & Credits")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("picker.licenses")
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PanelTheme.base)
    }

    private var searchTrailingPadding: CGFloat {
        if searchText.isEmpty { return 10 }
        return 0
    }

    private func pickerWidth(for size: CGSize) -> CGFloat {
        if size.width <= size.height { return size.width }
        if UIDevice.current.userInterfaceIdiom == .pad {
            return min(440, max(min(340, size.width * 0.55), size.width * 0.38))
        }
        return min(330, size.width * 0.48)
    }

    private func filtered(_ houses: [HouseBundle]) -> [HouseBundle] {
        houses.filter { $0.matchesHouseSearch(searchText) }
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
        let hasSave = savedKeys.contains(house.storageKey)
        let roomCount = roomCounts[house.url]
        return HStack(spacing: 8) {
            Button {
                if !model.openHouse(house) {
                    reportError()
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(house.name)
                            .fixedSize(horizontal: false, vertical: true)
                        if roomCount != nil || hasSave {
                            HStack(spacing: 6) {
                                if let roomCount {
                                    Text(roomCountLabel(roomCount))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if hasSave {
                                    Text("Saved")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(FlightTheme.ink)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(FlightTheme.accent, in: Capsule())
                                }
                            }
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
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
                    .contentShape(Rectangle())
            }
            .tint(FlightTheme.accent)
            .buttonStyle(.borderless)
            .accessibilityLabel("Explore \(house.name)")
        }
        .listRowBackground(Color.clear)
    }

    private func roomCountLabel(_ count: Int) -> String {
        if count == 1 { return "1 room" }
        return "\(count) rooms"
    }

    private func beginRename(_ house: HouseBundle) {
        renameText = house.name
        renameError = ""
        renamingHouse = house
        renameFocused = true
    }

    private func renameDialog(for house: HouseBundle) -> some View {
        FlightDialog(title: "Rename house", subtitle: house.name, maxWidth: 480,
                     onClose: { renamingHouse = nil }) { _ in
            VStack(alignment: .leading, spacing: 14) {
                TextField("House name", text: $renameText)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .padding(12)
                    .frame(minHeight: 44)
                    .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(FlightTheme.rule))
                    .focused($renameFocused)
                    .submitLabel(.done)
                    .onSubmit { commitRename(house) }
                    .accessibilityLabel("House name")
                    .accessibilityIdentifier("import.rename.field")
                if !renameError.isEmpty {
                    Text(renameError)
                        .font(.subheadline)
                        .foregroundStyle(FlightTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                FlightAction(title: "Save name", symbol: "checkmark", kind: .primary, id: "import.rename.save") {
                    commitRename(house)
                }
                FlightAction(title: "Cancel", kind: .quiet, id: "import.rename.cancel") {
                    renamingHouse = nil
                }
            }
        }
    }

    private func commitRename(_ house: HouseBundle) {
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            renameError = "Enter a name for this house."
            return
        }
        do {
            _ = try ImportedHouseLibrary.standard.renameHouse(house, to: trimmed)
            renamingHouse = nil
            renameError = ""
            reloadHouses()
        } catch {
            renameError = "Couldn’t rename this house. Try another name."
        }
    }

    private func deleteDialog(for house: HouseBundle) -> some View {
        FlightDialog(title: "Delete “\(house.name)”?", maxWidth: 480,
                     onClose: { deletingHouse = nil }) { _ in
            VStack(alignment: .leading, spacing: 16) {
                Text("This removes the imported house along with its saved flight and high scores from this device.")
                    .fixedSize(horizontal: false, vertical: true)
                FlightAction(title: "Delete house", symbol: "trash", kind: .destructive, id: "import.delete.confirm") {
                    do {
                        try ImportedHouseLibrary.standard.deleteHouse(house)
                        deletingHouse = nil
                        reloadHouses()
                    } catch {
                        deletingHouse = nil
                        reportError("Couldn’t remove “\(house.name)”.")
                    }
                }
                FlightAction(title: "Cancel", kind: .quiet, id: "import.delete.cancel") {
                    deletingHouse = nil
                }
            }
        }
    }

    private static let splashImage: UIImage? = {
        let url = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
            .appendingPathComponent("\(GC.splash8BitPICT).png")
        return UIImage(contentsOfFile: url.path)
    }()

    #if DEBUG
    /// Development hook: `simctl launch ... -autostartHouse <name>` jumps
    /// straight into a house. `-autoplay 1`, `-autogameover 1`, and
    /// `-autohighscores 1` expose states needed for headless visual checks.
    private func autostartIfRequested() {
        guard !didAutostart else {
            return
        }
        let allBundled = AssetStore.bundledHouses + glider4Houses
        if let explorerName = UserDefaults.standard.string(forKey: "autoexploreHouse"),
           let explorerHouse = allBundled.first(where: { $0.name == explorerName }) {
            didAutostart = true
            explorerDocument = HouseExplorerDocument.load(bundle: explorerHouse)
            return
        }
        guard let name = UserDefaults.standard.string(forKey: "autostartHouse"),
              let house = allBundled.first(where: { $0.name == name }) else {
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
            if UserDefaults.standard.bool(forKey: "autoStatusPreview") { session.prepareStatusPreview() }
        } else if UserDefaults.standard.bool(forKey: "autopause") {
            session.beginPlay()
            session.togglePause()
        }
    }
    #endif

    /// Copy the picked file (or .glider-house directory) out of its
    /// security scope, then open it like the Mac's "Open Other" flow.
    private func importHouse(_ url: URL) {
        do {
            let bundle = try ImportedHouseLibrary.standard.importDocument(at: url)
            reloadHouses()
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
