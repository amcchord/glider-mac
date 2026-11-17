import SwiftUI

/// App-wide navigation state.
final class AppModel: ObservableObject {
    @Published var session: GameSession?
    @Published var editorModel: EditorModel?

    @discardableResult
    func openHouse(_ bundle: HouseBundle) -> Bool {
        guard let opened = GameSession(bundle: bundle.resolvingGlider4()) else { return false }
        editorModel = nil
        session = opened
        return true
    }

    func editHouse(_ bundle: HouseBundle) {
        guard let editor = EditorModel(bundle: bundle.resolvingGlider4()) else { return }
        session = nil
        editorModel = editor
    }

    func tryOutEditor() {
        guard let editorModel else { return }
        var house = editorModel.house
        house.firstRoom = Int16(editorModel.roomIndex)
        guard let preview = GameSession(bundle: editorModel.bundle, previewHouse: house,
                                        previewMetadata: editorModel.rt.glider4Rooms) else { return }
        session = preview
        preview.startNewGame()
    }

    func finishTryOut() {
        guard editorModel != nil else { return }
        session = nil
        MusicPlayer.shared.stop()
    }

    func backToPicker() {
        session = nil
        editorModel = nil
    }
}

struct RootView: View {
    @StateObject private var model = AppModel()
    @State private var documentNotice: String?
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
        .onOpenURL { url in
            documentNotice = ImportedHouseLibrary.standard.receiveDocument(
                at: url, busy: model.editorModel != nil || model.session != nil
            ) { house in
                guard model.openHouse(house) else { return false }
                model.session?.startNewGame()
                return true
            }
        }
        .overlay(alignment: .top) { HouseOpenNotice(message: $documentNotice) }
        .sheet(isPresented: $settings.showControlsSheet) {
            ControlsSheet(isPresented: $settings.showControlsSheet)
        }
        .onReceive(settings.$showAirflow) { show in
            model.session?.setAirflowVisible(show)
        }
        .onChange(of: settings.musicEnabled) { _, enabled in
            if enabled {
                // Resume in-game music; the menus stay silent.
                model.session?.resumeMusicForCurrentPhase()
            }
        }
    }
}

/// The splash screen with the classic artwork and the list of houses.
struct HousePickerView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var settings = AppSettings.shared
    @State private var houses: [HouseBundle] = []
    @State private var glider4Houses: [HouseBundle] = []
    @State private var importedHouses: [HouseBundle] = []
    @State private var openError = false
    @State private var openErrorMessage = "Choose a Glider PRO house file or folder, or an original Glider 4 file."
    @State private var selection: HouseBundle?
    @State private var explorerDocument: HouseExplorerDocument?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                if let splash = splashImage {
                    Image(nsImage: splash)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(contentMode: .fit)
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 320)
            .background(Color.black)

            VStack(alignment: .leading, spacing: 12) {
                Text("Houses")
                    .font(.title2.bold())
                    .padding(.top, 16)
                List(selection: Binding(
                    get: { selection?.id },
                    set: { id in
                        selection = (houses + glider4Houses + importedHouses).first { $0.id == id }
                    }
                )) {
                    if !importedHouses.isEmpty {
                        Section("Imported") {
                            ForEach(importedHouses) { house in Text(house.name).tag(house.id) }
                        }
                    }
                    Section("Glider PRO") {
                        ForEach(houses) { house in
                            Text(house.name).tag(house.id)
                        }
                    }
                    Section("Glider 4.0") {
                        ForEach(glider4Houses) { house in
                            Text(house.name).tag(house.id)
                        }
                    }
                }
                .listStyle(.inset)

                HStack {
                    Button("Play House") {
                        if let selection {
                            play(selection)
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)

                    Button("Edit House") {
                        if let selection {
                            model.editHouse(selection)
                        }
                    }
                    .disabled(selection == nil)

                    Button("Explore House") {
                        if let selection {
                            explorerDocument = HouseExplorerDocument.load(bundle: selection)
                        }
                    }
                    .disabled(selection == nil)

                    Spacer()

                    Button {
                        settings.musicEnabled.toggle()
                    } label: {
                        Image(systemName: settings.musicEnabled ? "speaker.wave.2.fill" : "speaker.slash")
                    }
                    .help(settings.musicEnabled ? "Turn music off" : "Turn music on")

                    Button("Open Other…") {
                        openOtherHouse()
                    }
                }
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 16)
            .frame(minWidth: 260, maxWidth: 340)
        }
        .frame(minWidth: 720, minHeight: 480)
        .onAppear {
            houses = AssetStore.bundledHouses
            glider4Houses = AssetStore.startingGlider4Houses(from: AssetStore.bundledGlider4Houses)
            importedHouses = ImportedHouseLibrary.standard.houses
            selection = houses.first { $0.name == "Slumberland" } ?? houses.first
            MusicPlayer.shared.stop()
            if let name = UserDefaults.standard.string(forKey: "autoexploreHouse"),
               let house = (houses + glider4Houses).first(where: { $0.name == name }) {
                explorerDocument = HouseExplorerDocument.load(bundle: house)
            }
        }
        .onDisappear {
            MusicPlayer.shared.stop()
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
        .alert("Couldn’t open house", isPresented: $openError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(openErrorMessage)
        }
    }

    private func play(_ house: HouseBundle) {
        if model.openHouse(house) { model.session?.startNewGame() } else { reportOpenError() }
    }

    private func reportOpenError(_ issue: HouseImportIssue? = nil) {
        openErrorMessage = issue?.localizedDescription ?? "Choose a Glider PRO house file or folder, or an original Glider 4 file."
        openError = true
    }

    private var splashImage: NSImage? {
        let url = Bundle.main.resourceURL!
            .appendingPathComponent("GameAssets")
            .appendingPathComponent("Images")
            .appendingPathComponent("\(GC.splash8BitPICT).png")
        return NSImage(contentsOf: url)
    }

    private func openOtherHouse() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Glider PRO house, .glider-house bundle, or Glider 4.0 house"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let house = try ImportedHouseLibrary.standard.importDocument(at: url)
                importedHouses = ImportedHouseLibrary.standard.houses
                play(house)
            } catch {
                reportOpenError(error as? HouseImportIssue)
            }
        }
    }
}
