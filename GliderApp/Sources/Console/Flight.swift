import SwiftUI

struct Flight: View {
    @ObservedObject var session: GameSession
    let leave: () -> Void

    var body: some View {
        switch session.phase {
        case .playing:
            #if os(watchOS)
            WatchFlight(session: session)
            #else
            TVFlight(session: session)
            #endif
        default:
            FlightMenu(session: session, leave: leave)
        }
    }
}

struct Instruments: View {
    @ObservedObject var session: GameSession

    var body: some View {
        let play = session.play
        HStack(spacing: 0) {
            #if os(tvOS)
            Text(play.displayedRoomName).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 24)
            #endif
            HStack {
                Text(String(play.displayedScore)).foregroundStyle(.yellow)
                    .accessibilityLabel("Score \(play.displayedScore)")
                if play.foilTotal > 0 {
                    count("shield.fill", "Gliders with foil", play.mortals)
                } else {
                    count("paperplane.fill", "Gliders", play.mortals)
                }
                if play.batteryTotal < 0 {
                    count("balloon.fill", "Helium", abs(play.batteryTotal))
                } else {
                    count("bolt.fill", "Energy", play.batteryTotal)
                }
                count("oval", "Bands", play.bandsTotal)
            }
            .layoutPriority(1)
        }
        .monospacedDigit().bold().lineLimit(1).minimumScaleFactor(0.65)
    }

    private func count(_ icon: String, _ label: String, _ value: Int) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(String(max(0, value)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(max(0, value))")
    }
}
