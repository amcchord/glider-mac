#if os(watchOS)
import SwiftUI

struct WatchFlight: View {
    @ObservedObject var session: GameSession
    @State private var controls = WristControls()
    @State private var rotation = 0.0
    @State private var previousOffset = 0.0
    @GestureState private var dragging = false
    @FocusState private var steering: Bool

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 2) {
                Instruments(session: session)
                    .font(.system(size: 13))
                    .frame(height: 18)
                    .padding(.horizontal, 12)
                RoomImage(frames: session.frameStore)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: session.togglePause)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Pause: \(session.play.displayedRoomName)")
                pads
                    .frame(height: max(40, proxy.size.height * 0.23))
            }
            .padding(.top, max(25, proxy.size.height * 0.14))
            .padding(.bottom, 12)
        }
        .ignoresSafeArea()
        .focusable()
        .focused($steering)
        .onAppear { steering = true }
        .digitalCrownRotation(detent: $rotation, from: -1_000_000, through: 1_000_000, by: 1,
                              isContinuous: true, isHapticFeedbackEnabled: false) { event in
            // Some Crown events report zero velocity even as the offset moves.
            let delta = event.offset - previousOffset
            previousOffset = event.offset
            guard delta != 0 else { return }
            controls.turn(delta)
            publish()
        } onIdle: {
            controls.turn(0)
            publish()
        }
        .onDisappear { session.clearInput(.touch) }
    }

    private var pads: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(WristControls.Pad.allCases, id: \.self) { pad in
                    Image(systemName: pad.symbol)
                        .font(.body.bold())
                        .foregroundStyle(pad.color)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if controls.held == pad { Color.white.opacity(0.22) }
                        }
                        .overlay(alignment: .leading) {
                            if pad != .left {
                                Capsule().fill(.white.opacity(0.28)).frame(width: 1, height: 17)
                            }
                        }
                        .accessibilityLabel(pad.name)
                }
            }
            .background(Color.flightInk, in: Capsule())
            .clipShape(Capsule())
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                    .updating($dragging) { _, active, _ in active = true }
                    .onEnded { _ in
                        controls.touch(nil)
                        publish()
                    }
                .onChanged { gesture in
                    let pad = WristControls.Pad.at(x: gesture.location.x, width: proxy.size.width)
                    if pad != controls.held {
                        controls.touch(pad)
                        publish()
                    }
                })
            // GestureState also resets when the system cancels a touch.
            .onChange(of: dragging) { _, active in
                if !active {
                    controls.touch(nil)
                    publish()
                }
            }
        }
    }

    private func publish() {
        let input = controls.input
        session.setInput(left: input.leftHeld, right: input.rightHeld, battery: input.batteryHeld,
                         band: input.bandHeld, source: .touch)
    }
}

private extension WristControls.Pad {
    var symbol: String {
        switch self {
        case .left: return "arrow.left"
        case .energize: return "bolt.fill"
        case .fire: return "oval"
        case .right: return "arrow.right"
        }
    }

    var name: String {
        switch self {
        case .left: return "Move left"
        case .energize: return "Energize"
        case .fire: return "Fire band"
        case .right: return "Move right"
        }
    }

    var color: Color {
        switch self {
        case .left, .right: return .white
        case .energize: return .yellow
        case .fire: return .orange
        }
    }
}
#endif
