import SwiftUI
import ImageIO

struct HouseList: View {
    let classic: [HouseBundle]
    let pro: [HouseBundle]
    let error: String?
    let open: (HouseBundle, Bool) -> Void

    private static let titleArt: CGImage? = {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("GameAssets/Images/1000.png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()

    @ViewBuilder private var artwork: some View {
        if let art = Self.titleArt {
            Image(decorative: art, scale: 1)
                .resizable().interpolation(.none).scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Glider")
        }
    }

    var body: some View {
        #if os(tvOS)
        HStack(spacing: 100) {
            VStack(alignment: .leading, spacing: 36) {
                artwork
                ControlGuide()
            }
            .frame(maxWidth: 790)
            VStack(alignment: .leading) {
                Text("Choose a house").font(.title2.bold())
                houses
            }
        }
        .padding(.horizontal, 48)
        .background(Color.flightInk.ignoresSafeArea())
        #else
        houses
        #endif
    }

    private var houses: some View {
        let state = SavedGameStore.standard.pickerState(for: classic + pro)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: listSpacing) {
                #if os(watchOS)
                artwork
                    .frame(maxHeight: 60).frame(maxWidth: .infinity)
                #endif
                if let error { Text(error).foregroundStyle(.orange) }
                if let last = state.continueHouse {
                    Button { open(last, true) } label: {
                        VStack(alignment: .leading) {
                            Text("Continue").font(.caption)
                            Text(last.name).bold()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("continue-house")
                }
                section("Glider 4", classic, saved: state.savedKeys)
                section("Glider PRO", pro, saved: state.savedKeys)
            }
            #if os(tvOS)
            .padding(40)
            #else
            .padding(.horizontal, 7)
            #endif
        }
    }

    private var listSpacing: CGFloat {
        #if os(tvOS)
        return 28
        #else
        return 6
        #endif
    }

    @ViewBuilder
    private func section(_ title: String, _ houses: [HouseBundle], saved: Set<String>) -> some View {
        Text(title).font(.headline).foregroundStyle(.yellow)
        ForEach(houses) { house in
            Button { open(house, false) } label: {
                HStack {
                    Text(house.name).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if saved.contains(house.storageKey) {
                        Image(systemName: "bookmark.fill").accessibilityLabel("Saved")
                    }
                }
            }
            .accessibilityIdentifier("house-\(house.name)")
        }
    }
}

extension Color {
    static let flightInk = Color(red: 0.055, green: 0.089, blue: 0.14)
}

struct ControlGuide: View {
    var body: some View {
        #if os(tvOS)
        VStack(alignment: .leading, spacing: 10) {
            Label("Left / Right to steer", systemImage: "arrow.left.and.right")
            Label("Select to energize", systemImage: "bolt.fill")
            Label("Play/Pause to fire a band", systemImage: "playpause.fill")
            Label("Back to pause", systemImage: "chevron.backward")
        }
        .font(.callout)
        .labelStyle(FlightLabelStyle())
        #else
        Text("Hold an arrow or turn the Crown to steer. Slide to the bolt to energize or the ring to fire. Tap the room to pause.")
            .font(.footnote).foregroundStyle(.secondary)
        #endif
    }
}

#if os(tvOS)
private struct FlightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 22) {
            configuration.icon.foregroundStyle(.yellow).frame(width: 46)
            configuration.title
        }
    }
}
#endif
