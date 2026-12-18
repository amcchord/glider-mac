#if os(tvOS)
import SwiftUI

struct TVHouseList: View {
    let classic: [HouseBundle]
    let pro: [HouseBundle]
    let error: String?
    enum Launch { case overview, play, resume }
    let open: (HouseBundle, Launch) -> Void

    private struct Choice: Identifiable {
        let house: HouseBundle
        var resume = false
        var id: String {
            if resume { return "continue-house" }
            return "house-" + house.storageKey
        }
    }

    private let saves: Set<String>
    private let recent: HouseBundle?
    @State private var showPRO: Bool
    @State private var selectedID: String
    @State private var preview: TVPreview?
    @State private var previewID: String?
    @FocusState private var focus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(classic: [HouseBundle], pro: [HouseBundle], error: String?,
         open: @escaping (HouseBundle, Launch) -> Void) {
        self.classic = classic
        self.pro = pro
        self.error = error
        self.open = open
        let state = SavedGameStore.standard.pickerState(for: classic + pro)
        saves = state.savedKeys
        recent = state.continueHouse
        let key = UserDefaults.standard.string(forKey: "tvSelectedHouse")
        let last = (classic + pro).first { $0.storageKey == key }
        let current = last ?? state.continueHouse ?? classic.first ?? pro.first
        _showPRO = State(initialValue: pro.contains { $0.id == current?.id })
        var initial = ""
        if let current {
            initial = Choice(house: current, resume: state.continueHouse?.id == current.id).id
        }
        _selectedID = State(initialValue: initial)
    }

    private var choices: [Choice] {
        var houses = classic
        if showPRO { houses = pro }
        var result = houses.map { Choice(house: $0) }
        if let recent, houses.contains(where: { $0.id == recent.id }) {
            result.insert(Choice(house: recent, resume: true), at: 0)
        }
        return result
    }

    var body: some View {
        let items = choices
        let selected = items.first(where: { $0.id == selectedID }) ?? items.first
        VStack(spacing: 30) {
            TVMasthead { selector }
            HStack(alignment: .top, spacing: 76) {
                if let selected {
                    feature(selected).frame(width: 984)
                }
                list(items)
            }
            HStack(spacing: 55) {
                TVHint(icon: "arrow.up.and.down", text: "Choose house")
                TVHint(icon: "arrow.left.and.right", text: "Switch edition")
                TVHint(icon: "circle.inset.filled", text: "Select")
                if let selected, saves.contains(selected.house.storageKey) {
                    TVHint(icon: "playpause.fill", text: "Continue")
                } else {
                    TVHint(icon: "playpause.fill", text: "Play now")
                }
                Spacer()
                if let error {
                    Text(error).font(TVInk.caption).foregroundStyle(TVInk.red).lineLimit(2)
                } else {
                    Text("John Calhoun").font(TVInk.caption).foregroundStyle(TVInk.muted)
                }
            }
        }
        .padding(.horizontal, 26).padding(.vertical, 12)
        .background { TVSky() }
        .onPlayPauseCommand {
            guard let selected else { return }
            if saves.contains(selected.house.storageKey) { open(selected.house, .resume) }
            else { open(selected.house, .play) }
        }
        .onChange(of: focus) { _, value in
            if let value { selectedID = value }
        }
        .task(id: selected?.id) {
            guard let selected else { return }
            // Skip transient focus stops when holding down the remote.
            if preview != nil { try? await Task.sleep(for: .milliseconds(75)) }
            guard !Task.isCancelled else { return }
            let card = await TVPreviewRenderer.shared.preview(selected.house, resume: selected.resume)
            guard !Task.isCancelled else { return }
            preview = card
            previewID = selected.id
        }
    }

    private var selector: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.left")
            edition("Glider 4", count: classic.count, selected: !showPRO)
            edition("Glider PRO", count: pro.count, selected: showPRO)
            Image(systemName: "chevron.right")
        }
        .foregroundStyle(TVInk.muted).font(TVInk.caption)
        .frame(width: 650)
    }

    private func edition(_ name: String, count: Int, selected: Bool) -> some View {
        HStack(spacing: 15) {
            Text(name).font(.system(size: 32, weight: .bold, design: .rounded))
            Text(String(count)).monospacedDigit().opacity(0.8)
        }
        .frame(width: 266, height: 66)
        .background {
            if selected {
                Capsule().fill(TVInk.light)
                Capsule().strokeBorder(TVInk.gold, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func list(_ items: [Choice]) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                // Seven whole rows at the TV's 1920 x 1080 point layout.
                VStack(spacing: 24) {
                    ForEach(items) { choice in
                        Button {
                            if choice.resume { open(choice.house, .resume) }
                            else { open(choice.house, .overview) }
                        } label: {
                            row(choice)
                        }
                        .buttonStyle(TVKeyStyle())
                        .focused($focus, equals: choice.id)
                        .accessibilityIdentifier(choice.id)
                        .id(choice.id)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .defaultFocus($focus, selectedID)
            .onAppear {
                reader.scrollTo(selectedID, anchor: .center)
                focus = selectedID
            }
            .onMoveCommand { direction in
                guard direction == .left || direction == .right else { return }
                showPRO.toggle()
                if let first = choices.first {
                    selectedID = first.id
                    focus = first.id
                    reader.scrollTo(first.id, anchor: .top)
                }
            }
        }
    }

    private func row(_ choice: Choice) -> some View {
        HStack(spacing: 14) {
            if choice.resume {
                Image(systemName: "play.fill")
                Text("Continue").bold()
                Text(choice.house.name).font(TVInk.caption).lineLimit(1)
            } else {
                Text(choice.house.name).lineLimit(1).minimumScaleFactor(0.72)
                if saves.contains(choice.house.storageKey) {
                    Image(systemName: "bookmark.fill").font(TVInk.caption).accessibilityLabel("Saved")
                }
            }
            Spacer(minLength: 0)
            if choice.id == selectedID {
                Image(systemName: "chevron.right").font(TVInk.caption)
            }
        }
    }

    private func feature(_ choice: Choice) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            TVRoomFrame {
                if let preview {
                    Image(decorative: preview.image, scale: 1)
                        .resizable().interpolation(.none)
                        .id(previewID)
                        .transition(.opacity)
                } else if previewID == choice.id {
                    Text("Preview unavailable").font(TVInk.body)
                } else {
                    ProgressView()
                }
            }
            .animation(previewAnimation, value: previewID)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Room preview")
            .accessibilityValue(previewID ?? "")
            .accessibilityIdentifier("preview")
            Text(choice.house.name).font(TVInk.title)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 24) {
                if previewID == choice.id, let preview {
                    Label("\(preview.rooms) rooms", systemImage: "door.left.hand.open")
                    if let score = preview.score {
                        Label(String(score), systemImage: "bookmark.fill")
                    }
                    Text("·")
                    Text(preview.roomName).lineLimit(1)
                }
            }
            .font(.system(size: 29, weight: .medium, design: .rounded))
            .foregroundStyle(TVInk.muted)
            .frame(height: 34)
        }
        .padding(.top, 12)
    }

    private var previewAnimation: Animation? {
        if reduceMotion { return nil }
        return .easeOut(duration: 0.14)
    }
}
#endif
