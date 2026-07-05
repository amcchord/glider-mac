import SwiftUI

/// App-wide navigation state.
final class AppModel: ObservableObject {
    @Published var session: GameSession?
    @Published var editorModel: EditorModel?

    func openHouse(_ bundle: HouseBundle) {
        editorModel = nil
        session = GameSession(bundle: resolveGlider4(bundle))
    }

    /// Raw Glider 4.0 house files are converted to a playable bundle with
    /// era artwork and sounds.
    private func resolveGlider4(_ bundle: HouseBundle) -> HouseBundle {
        guard bundle.url.pathExtension == "glider4" || !bundle.url.hasDirectoryPath,
              let data = try? Data(contentsOf: bundle.url),
              Glider4Importer.looksLikeGlider4House(data),
              let converted = try? Glider4Bundle.makeBundle(from: data, name: bundle.name) else {
            return bundle
        }
        return converted
    }

    func editHouse(_ bundle: HouseBundle) {
        session = nil
        editorModel = EditorModel(bundle: resolveGlider4(bundle))
    }

    func backToPicker() {
        session = nil
        editorModel = nil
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
        .sheet(isPresented: $settings.showControlsSheet) {
            ControlsSheet(isPresented: $settings.showControlsSheet)
        }
        .onReceive(settings.$showAirflow) { show in
            model.session?.play.showAirflow = show
        }
        .onReceive(settings.$musicEnabled) { enabled in
            if enabled {
                // Resume appropriate music for the current context.
                if let session = model.session {
                    session.resumeMusicForCurrentPhase()
                } else {
                    MusicPlayer.shared.play(mode: .wholeScore)
                }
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
    @State private var selection: HouseBundle?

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
                        selection = (houses + glider4Houses).first { $0.id == id }
                    }
                )) {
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
                            model.openHouse(selection)
                            model.session?.startNewGame()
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
            glider4Houses = AssetStore.bundledGlider4Houses
            selection = houses.first { $0.name == "Slumberland" } ?? houses.first
            MusicPlayer.shared.play(mode: .wholeScore)
        }
        .onDisappear {
            MusicPlayer.shared.stop()
        }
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
            let name = url.deletingPathExtension().lastPathComponent
            // Glider 4.0 house files are converted on the fly, bringing the
            // Glider 4-era artwork and sounds along.
            if let data = try? Data(contentsOf: url), Glider4Importer.looksLikeGlider4House(data),
               let bundle = try? Glider4Bundle.makeBundle(from: data, name: name) {
                model.openHouse(bundle)
                model.session?.startNewGame()
                return
            }
            let bundle = HouseBundle(name: name, url: url)
            model.openHouse(bundle)
            model.session?.startNewGame()
        }
    }
}
