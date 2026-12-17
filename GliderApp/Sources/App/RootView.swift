import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// Per-window navigation and UI state.
final class AppModel: ObservableObject {
    @Published var session: GameSession? {
        didSet {
            if oldValue !== session { confirmRestart = false }
            observeSession()
        }
    }
    @Published var editorModel: EditorModel? {
        didSet {
            observeEditor()
        }
    }
    @Published var showControlsSheet = false
    @Published var showLicensesSheet = false
    @Published var confirmRestart = false
    @Published var selectedHouseID: URL?
    @Published var isPickerSheetOpen = false
    @Published var importedHousesRevision = 0
    @Published var openErrorMessage: String?
    @Published var documentNotice: String?
    @Published var editorActionRevision = 0
    @Published var sessionPhaseRevision = 0
    @Published var integerScalingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(integerScalingEnabled, forKey: "integerScalingEnabled")
        }
    }

    weak var window: NSWindow? {
        didSet {
            syncWindowDocumentEdited()
        }
    }

    private var sessionCancellable: AnyCancellable?
    private var editorCancellables = Set<AnyCancellable>()
    private var registryID: ObjectIdentifier?

    init() {
        if UserDefaults.standard.object(forKey: "integerScalingEnabled") == nil {
            integerScalingEnabled = true
        } else {
            integerScalingEnabled = UserDefaults.standard.bool(forKey: "integerScalingEnabled")
        }
        registryID = ObjectIdentifier(self)
        AppWindowRegistry.shared.register(self)
    }

    deinit {
        if let registryID {
            AppWindowRegistry.shared.unregister(registryID)
        }
    }

    var isBusyForExternalDocument: Bool {
        editorModel != nil
            || session != nil
            || showControlsSheet
            || showLicensesSheet
            || isPickerSheetOpen
    }

    private func observeSession() {
        sessionCancellable = nil
        guard let session else { return }
        sessionCancellable = session.$phase.sink { [weak self] _ in
            self?.sessionPhaseRevision += 1
        }
    }

    private func observeEditor() {
        editorCancellables.removeAll()
        syncWindowDocumentEdited()
        guard let editor = editorModel else { return }
        editor.$isDirty
            .sink { [weak self] dirty in
                self?.window?.isDocumentEdited = dirty
            }
            .store(in: &editorCancellables)
        editor.$selectedObject
            .sink { [weak self] _ in
                self?.editorActionRevision += 1
            }
            .store(in: &editorCancellables)
    }

    func syncWindowDocumentEdited() {
        window?.isDocumentEdited = editorModel?.isDirty ?? false
    }

    @discardableResult
    func openHouse(_ bundle: HouseBundle, resumeSaved: Bool = false) -> Bool {
        guard let opened = GameSession(bundle: bundle.resolvingGlider4()) else { return false }
        if resumeSaved && !opened.resumeSavedGame() { return false }
        selectedHouseID = bundle.id
        editorModel = nil
        session = opened
        return true
    }

    @discardableResult
    func editHouse(_ bundle: HouseBundle) -> Bool {
        guard let editor = EditorModel(bundle: bundle.resolvingGlider4()) else {
            openErrorMessage = "Couldn’t open “\(bundle.name)” for editing."
            return false
        }
        selectedHouseID = bundle.id
        session = nil
        editorModel = editor
        return true
    }

    @MainActor
    func createNewHouse() {
        if let editor = editorModel, editor.isDirty {
            if !AppWindowRegistry.confirmClosingDirtyEditor(editor, forTermination: false) {
                return
            }
        }
        if let session {
            session.handleAppBackgrounded()
        }
        session = nil
        editorModel = EditorModel.newHouse()
    }

    func requestRestart() {
        guard let session, !session.hardwareControlsSuspended, !confirmRestart else { return }
        switch session.phase {
        case .playing, .paused:
            if case .playing = session.phase { session.togglePause() }
            confirmRestart = true
        case .banner, .gameOver:
            session.startNewGame()
        }
    }

    func tryOutEditor() {
        guard let editorModel else { return }
        var house = editorModel.house
        house.firstRoom = Int16(editorModel.roomIndex)
        guard let preview = GameSession(
            bundle: editorModel.bundle,
            previewHouse: house,
            previewMetadata: editorModel.rt.glider4Rooms
        ) else {
            openErrorMessage = "Couldn’t start preview for “\(editorModel.displayName)”."
            return
        }
        session = preview
        preview.startNewGame()
    }

    func finishTryOut() {
        guard editorModel != nil else { return }
        if let activeSession = session {
            MusicPlayer.shared.stop(owner: activeSession)
        }
        session = nil
    }

    func backToPicker() {
        if let activeSession = session {
            MusicPlayer.shared.stop(owner: activeSession)
        }
        session = nil
        editorModel = nil
    }

    func receiveExternalURL(_ url: URL) {
        let notice = ImportedHouseLibrary.standard.receiveDocument(
            at: url,
            busy: isBusyForExternalDocument
        ) { house in
            guard openHouse(house) else { return false }
            session?.startNewGame()
            return true
        }
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        importedHousesRevision += 1
        documentNotice = notice
    }

    @MainActor
    func openHouseFromPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Glider PRO house, .glider-house bundle, or Glider 4.0 house"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if isBusyForExternalDocument {
            receiveExternalURL(url)
            return
        }
        do {
            let house = try ImportedHouseLibrary.standard.importDocument(at: url)
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            importedHousesRevision += 1
            selectedHouseID = house.id
            if openHouse(house) {
                session?.startNewGame()
            } else {
                openErrorMessage = "Couldn’t open “\(house.name)”."
            }
        } catch let issue as HouseImportIssue {
            openErrorMessage = issue.localizedDescription
        } catch {
            openErrorMessage = "Choose a Glider PRO house file or folder, or an original Glider 4 file."
        }
    }

    func resizeWindow(scale: Int) {
        guard let window else { return }
        let clampedScale = max(1, min(3, scale))
        var targetWidth = CGFloat(GC.roomWide * clampedScale)
        var targetHeight = CGFloat((GC.tileHigh + GC.scoreboardTall) * clampedScale)
        if let screenFrame = window.screen?.visibleFrame {
            let maxContent = window.contentRect(forFrameRect: screenFrame).size
            targetWidth = min(targetWidth, maxContent.width)
            targetHeight = min(targetHeight, maxContent.height)
        }
        window.setContentSize(NSSize(width: targetWidth, height: targetHeight))
        window.center()
    }
}

/// Bridges the SwiftUI hosting window's `NSWindowDelegate` so Cmd+W and the red
/// close button confirm unsaved editor changes and autosave active flights.
private struct WindowLifecycleBridge: NSViewRepresentable {
    @ObservedObject var model: AppModel

    func makeNSView(context: Context) -> LifecycleObserverNSView {
        let view = LifecycleObserverNSView()
        view.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ nsView: LifecycleObserverNSView, context: Context) {
        context.coordinator.model = model
        nsView.attachIfNeeded()
        model.syncWindowDocumentEdited()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    final class Coordinator: NSObject, NSWindowDelegate {
        var model: AppModel
        weak var previousDelegate: NSWindowDelegate?
        private weak var installedWindow: NSWindow?

        init(model: AppModel) {
            self.model = model
        }

        func install(on window: NSWindow) {
            if installedWindow === window {
                model.window = window
                model.syncWindowDocumentEdited()
                return
            }
            installedWindow = window
            model.window = window
            if window.delegate !== self {
                previousDelegate = window.delegate
                window.delegate = self
            }
            model.syncWindowDocumentEdited()
        }

        override func responds(to aSelector: Selector!) -> Bool {
            if super.responds(to: aSelector) {
                return true
            }
            return previousDelegate?.responds(to: aSelector) ?? false
        }

        override func forwardingTarget(for aSelector: Selector!) -> Any? {
            if super.responds(to: aSelector) {
                return nil
            }
            if previousDelegate?.responds(to: aSelector) == true {
                return previousDelegate
            }
            return super.forwardingTarget(for: aSelector)
        }

        @MainActor
        func windowShouldClose(_ sender: NSWindow) -> Bool {
            if let editor = model.editorModel, editor.isDirty {
                if !AppWindowRegistry.confirmClosingDirtyEditor(editor, forTermination: false) {
                    return false
                }
            } else if let session = model.session {
                session.handleAppBackgrounded()
                MusicPlayer.shared.stop(owner: session)
            }
            if let previousDelegate, previousDelegate.responds(to: #selector(NSWindowDelegate.windowShouldClose(_:))) {
                return previousDelegate.windowShouldClose?(sender) ?? true
            }
            return true
        }
    }

    final class LifecycleObserverNSView: NSView {
        weak var coordinator: Coordinator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            if let window {
                coordinator?.install(on: window)
            }
        }
    }
}

struct RootView: View {
    @StateObject private var model = AppModel()
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Group {
            if let session = model.session {
                GameView(session: session)
                    .environmentObject(model)
            } else if let editor = model.editorModel {
                EditorView(model: editor)
                    .environmentObject(model)
            } else {
                HousePickerView()
                    .environmentObject(model)
            }
        }
        .environmentObject(model)
        .background(WindowLifecycleBridge(model: model))
        .focusedSceneValue(\.gliderWindowActions, windowActions)
        .onOpenURL { url in
            model.receiveExternalURL(url)
        }
        .overlay(alignment: .top) { HouseOpenNotice(message: $model.documentNotice) }
        .sheet(isPresented: $model.showControlsSheet) {
            ControlsSheet(isPresented: $model.showControlsSheet)
        }
        .sheet(isPresented: $model.showLicensesSheet) {
            LicensesSheetView(onClose: { model.showLicensesSheet = false })
                .frame(minWidth: 560, minHeight: 460)
        }
        .alert(
            "Couldn’t open house",
            isPresented: Binding(
                get: { model.openErrorMessage != nil },
                set: { shown in
                    if !shown {
                        model.openErrorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.openErrorMessage ?? "")
        }
        .onReceive(settings.$showAirflow) { show in
            model.session?.setAirflowVisible(show)
        }
        .onChange(of: settings.musicEnabled) { _, enabled in
            if enabled, model.window?.isKeyWindow == true {
                model.session?.resumeMusicForCurrentPhase()
            }
        }
    }

    private var windowActions: GliderWindowActions {
        let canPause: Bool
        let isPaused: Bool
        if let session = model.session {
            switch session.phase {
            case .playing:
                canPause = true
                isPaused = false
            case .paused:
                canPause = true
                isPaused = true
            default:
                canPause = false
                isPaused = false
            }
        } else {
            canPause = false
            isPaused = false
        }

        let canRestart = model.session != nil
        var editorSave: (() -> Void)? = nil
        var editorSaveAs: (() -> Void)? = nil
        var editorDuplicate: (() -> Void)? = nil
        var editorHasSelection = false
        if let editor = model.editorModel, model.session == nil {
            editorSave = { _ = editor.saveInPlaceOrAs() }
            editorSaveAs = { _ = editor.saveAs() }
            editorDuplicate = { editor.duplicateSelectedObject() }
            editorHasSelection = editor.selectedObject != nil
        }

        return GliderWindowActions(
            openHouse: {
                Task { @MainActor in
                    model.openHouseFromPanel()
                }
            },
            newHouse: {
                Task { @MainActor in
                    model.createNewHouse()
                }
            },
            showControls: { model.showControlsSheet = true },
            showLicenses: { model.showLicensesSheet = true },
            setWindowScale: { scale in model.resizeWindow(scale: scale) },
            setIntegerScaling: { enabled in model.integerScalingEnabled = enabled },
            isIntegerScaling: model.integerScalingEnabled,
            canPauseGame: canPause && !model.confirmRestart,
            isGamePaused: isPaused,
            togglePause: {
                guard model.session?.hardwareControlsSuspended == false, !model.confirmRestart else { return }
                model.session?.togglePause()
            },
            canRestartGame: canRestart && !model.confirmRestart,
            restartGame: { model.requestRestart() },
            editorSave: editorSave,
            editorSaveAs: editorSaveAs,
            editorDuplicate: editorDuplicate,
            editorHasSelection: editorHasSelection
        )
    }
}

/// The splash screen with the classic artwork and the list of houses.
struct HousePickerView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var settings = AppSettings.shared

    @State private var houses: [HouseBundle] = []
    @State private var glider4Houses: [HouseBundle] = []
    @State private var importedHouses: [HouseBundle] = []
    @State private var savedHouseKeys: Set<String> = []
    @State private var explorerDocument: HouseExplorerDocument?
    @State private var renamingHouse: HouseBundle?
    @State private var renameText = ""
    @State private var deletingHouse: HouseBundle?
    @State private var isDropTargeted = false
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool

    private static let cachedSplashImage: NSImage? = {
        guard let url = Bundle.main.resourceURL?
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
            .appendingPathComponent("\(GC.splash8BitPICT).png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }()

    private var allHouses: [HouseBundle] {
        importedHouses + houses + glider4Houses
    }

    private var selectedHouse: HouseBundle? {
        guard let id = model.selectedHouseID else { return nil }
        return allHouses.first { $0.id == id && $0.matchesHouseSearch(searchText) }
    }

    private var selectedHouseHasSave: Bool {
        guard let selectedHouse else { return false }
        return savedHouseKeys.contains(selectedHouse.storageKey)
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                if let splash = Self.cachedSplashImage {
                    Image(nsImage: splash)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(contentMode: .fit)
                        .accessibilityLabel("Glider title artwork")
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 320)
            .background(Color.black)

            VStack(alignment: .leading, spacing: 10) {
                Text("Houses")
                    .font(.title2.bold())
                    .padding(.top, 16)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a house", text: $searchText)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .onSubmit {
                            guard let house = selectedHouse else { return }
                            activate(house)
                        }
                        .onExitCommand { searchText = ""; searchFocused = false }
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(7)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                .onChange(of: searchText) { _, query in
                    if selectedHouse == nil {
                        model.selectedHouseID = allHouses.first { $0.matchesHouseSearch(query) }?.id
                    }
                }

                List(selection: $model.selectedHouseID) {
                    houseSection("Imported", importedHouses, imported: true)
                    houseSection("Glider PRO", houses)
                    houseSection("Glider 4.0", glider4Houses)
                    if !allHouses.contains(where: { $0.matchesHouseSearch(searchText) }) {
                        Text("No matching houses").foregroundStyle(.secondary)
                    }
                }
                .listStyle(.inset)
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                            .padding(2)
                    }
                }

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        if let house = selectedHouse, selectedHouseHasSave {
                            Button("Resume") {
                                resume(house)
                            }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)

                            Button("New Game") {
                                play(house)
                            }
                        } else {
                            Button("Play House") {
                                if let house = selectedHouse {
                                    play(house)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .disabled(selectedHouse == nil)
                        }

                        Spacer(minLength: 4)

                        Button {
                            settings.musicEnabled.toggle()
                        } label: {
                            Image(systemName: musicIconName)
                        }
                        .accessibilityLabel("Music")
                        .accessibilityValue(musicStatusLabel)
                        .help(musicHelpLabel)
                    }

                    HStack(spacing: 8) {
                        Button("Edit") {
                            if let house = selectedHouse {
                                model.editHouse(house)
                            }
                        }
                        .disabled(selectedHouse == nil)

                        Button("Explore") {
                            if let house = selectedHouse {
                                explore(house)
                            }
                        }
                        .disabled(selectedHouse == nil)

                        Spacer(minLength: 4)

                        Button("New…") {
                            model.createNewHouse()
                        }

                        Button("Open…") {
                            model.openHouseFromPanel()
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 16)
            .frame(minWidth: 300, maxWidth: 380)
        }
        .frame(minWidth: 740, minHeight: 480)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedFiles(providers)
        }
        .onAppear {
            refreshHouses()
            if let name = UserDefaults.standard.string(forKey: "autoexploreHouse"),
               let house = (houses + glider4Houses).first(where: { $0.name == name }) {
                explore(house)
            }
        }
        .onChange(of: model.importedHousesRevision) { _, _ in
            refreshHouses()
        }
        .onChange(of: pickerSheetActive) { _, active in
            model.isPickerSheetOpen = active
        }
        .sheet(item: $explorerDocument) { document in
            HouseExplorerSheet(
                document: document,
                onDismiss: { explorerDocument = nil },
                onPlay: {
                    explorerDocument = nil
                    play(document.bundle)
                })
                .frame(
                    idealWidth: 1040,
                    maxWidth: .infinity,
                    idealHeight: 720,
                    maxHeight: .infinity)
        }
        .alert(
            "Rename House",
            isPresented: Binding(
                get: { renamingHouse != nil },
                set: { shown in
                    if !shown {
                        renamingHouse = nil
                    }
                }
            )
        ) {
            TextField("House name", text: $renameText)
            Button("Rename") {
                commitRename()
            }
            Button("Cancel", role: .cancel) {
                renamingHouse = nil
            }
        } message: {
            Text("Enter a new display name for this imported house.")
        }
        .confirmationDialog(
            "Delete imported house?",
            isPresented: Binding(
                get: { deletingHouse != nil },
                set: { shown in
                    if !shown {
                        deletingHouse = nil
                    }
                }
            ),
            presenting: deletingHouse
        ) { house in
            Button("Delete “\(house.name)”", role: .destructive) {
                commitDelete(house)
            }
            Button("Cancel", role: .cancel) {
                deletingHouse = nil
            }
        } message: { house in
            Text("This removes “\(house.name)” and its saved flight and high scores from your library.")
        }
    }

    private var pickerSheetActive: Bool {
        explorerDocument != nil || renamingHouse != nil || deletingHouse != nil
    }

    private var musicIconName: String {
        if settings.musicEnabled {
            return "speaker.wave.2.fill"
        }
        return "speaker.slash"
    }

    private var musicStatusLabel: String {
        if settings.musicEnabled {
            return "On"
        }
        return "Off"
    }

    private var musicHelpLabel: String {
        if settings.musicEnabled {
            return "Turn music off"
        }
        return "Turn music on"
    }

    @ViewBuilder
    private func houseSection(_ title: String, _ entries: [HouseBundle], imported: Bool = false) -> some View {
        let visible = entries.filter { $0.matchesHouseSearch(searchText) }
        if !visible.isEmpty {
            Section(title) {
                ForEach(visible) { house in houseRow(house, isImported: imported) }
            }
        }
    }

    private func activate(_ house: HouseBundle) {
        if savedHouseKeys.contains(house.storageKey) { resume(house) }
        else { play(house) }
    }

    private func houseRow(_ house: HouseBundle, isImported: Bool) -> some View {
        let hasSave = savedHouseKeys.contains(house.storageKey)
        return HStack(spacing: 6) {
            Text(house.name)
                .lineLimit(1)
            Spacer(minLength: 4)
            if hasSave {
                Label("Saved", systemImage: "bookmark.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .accessibilityLabel("Has saved flight")
            }
        }
        .contentShape(Rectangle())
        .tag(house.id)
        .onTapGesture(count: 2) {
            model.selectedHouseID = house.id
            activate(house)
        }
        .contextMenu {
            if hasSave {
                Button("Resume Saved Game") {
                    resume(house)
                }
            }
            Button("Play House") {
                play(house)
            }
            Button("Edit House") {
                model.editHouse(house)
            }
            Button("Explore House") {
                explore(house)
            }
            if isImported {
                Divider()
                Button("Rename…") {
                    renameText = house.name
                    renamingHouse = house
                }
                Button("Delete Import…", role: .destructive) {
                    deletingHouse = house
                }
            }
        }
    }

    private func refreshHouses() {
        houses = AssetStore.bundledHouses
        glider4Houses = AssetStore.startingGlider4Houses(from: AssetStore.bundledGlider4Houses)
        importedHouses = ImportedHouseLibrary.standard.houses

        var saved = Set<String>()
        for house in allHouses {
            if SavedGameStore.standard.hasSave(for: house.storageKey) {
                saved.insert(house.storageKey)
            }
        }
        savedHouseKeys = saved

        if let currentID = model.selectedHouseID,
           allHouses.contains(where: { $0.id == currentID }) {
            return
        }
        let fallbackID: URL?
        if let slumberland = houses.first(where: { $0.name == "Slumberland" }) {
            fallbackID = slumberland.id
        } else {
            fallbackID = allHouses.first?.id
        }
        if model.selectedHouseID != fallbackID {
            DispatchQueue.main.async {
                if model.selectedHouseID == nil || !allHouses.contains(where: { $0.id == model.selectedHouseID }) {
                    model.selectedHouseID = fallbackID
                }
            }
        }
    }

    private func play(_ house: HouseBundle) {
        if model.openHouse(house) {
            model.session?.startNewGame()
        } else {
            model.openErrorMessage = "Couldn’t open “\(house.name)”."
        }
    }

    private func resume(_ house: HouseBundle) {
        if !model.openHouse(house, resumeSaved: true) {
            refreshHouses()
            model.openErrorMessage = "Couldn’t resume “\(house.name)”. You can still start a new game."
        }
    }

    private func explore(_ house: HouseBundle) {
        if let doc = HouseExplorerDocument.load(bundle: house) {
            explorerDocument = doc
        } else {
            model.openErrorMessage = "Couldn’t open House Explorer for “\(house.name)”."
        }
    }

    private func commitRename() {
        guard let house = renamingHouse else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        renamingHouse = nil
        guard !trimmed.isEmpty else { return }
        do {
            let renamed = try ImportedHouseLibrary.standard.renameHouse(house, to: trimmed)
            model.selectedHouseID = renamed.id
            refreshHouses()
        } catch {
            model.openErrorMessage = error.localizedDescription
        }
    }

    private func commitDelete(_ house: HouseBundle) {
        deletingHouse = nil
        do {
            try ImportedHouseLibrary.standard.deleteHouse(house)
            if model.selectedHouseID == house.id {
                model.selectedHouseID = nil
            }
            refreshHouses()
        } catch {
            model.openErrorMessage = error.localizedDescription
        }
    }

    private func handleDroppedFiles(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let droppedURL: URL?
            if let data = item as? Data {
                droppedURL = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                droppedURL = url
            } else {
                droppedURL = nil
            }
            guard let url = droppedURL else { return }
            DispatchQueue.main.async {
                model.receiveExternalURL(url)
                refreshHouses()
            }
        }
        return true
    }
}
