import SwiftUI

struct MobileGameView: View {
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    @StateObject private var keyboardPresence = KeyboardPresence()
    @StateObject private var touch = TouchControlsModel()
    @StateObject private var gameController = GameControllerInput()

    var body: some View {
        GeometryReader { geo in
            let layout = TouchLayout.standard(
                for: geo.size, tablet: UIDevice.current.userInterfaceIdiom == .pad, displayScale: displayScale,
                keyboardAttached: keyboardPresence.isConnected,
                leadingInset: geo.safeAreaInsets.leading, trailingInset: geo.safeAreaInsets.trailing)
            ZStack {
                PanelTheme.base
                ControlPanelView()
                GameScreenView(session: session)
                    .frame(width: layout.roomRect.width, height: layout.roomRect.height)
                    .position(x: layout.roomRect.midX, y: layout.roomRect.midY)
                if !keyboardPresence.isConnected {
                    ControlPadsView(layout: layout, activeZones: touch.activeZones)
                        .accessibilityIdentifier("touch.controls")
                }
                TouchControlsView(session: session, model: touch, layout: layout)
                MobileScoreboardView(session: session, stacked: layout.scoreboardHeight > 60,
                                     showsLabels: layout.isTablet, narrow: layout.scoreboardHeight > 100)
                    .frame(width: layout.gameSize.width, height: layout.scoreboardHeight)
                    .position(x: layout.gameRect.midX,
                              y: layout.gameRect.minY + layout.scoreboardHeight / 2)

            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .accessibilityHidden(menuVisible)
        // Menus have their own safe area, including the software keyboard.
        .overlay { MobileFlightMenus(session: session).environmentObject(model) }
        .background(PanelTheme.base.ignoresSafeArea())
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gameController.attach(session: session, controlsModel: touch)
        }
        .onChange(of: keyboardPresence.isConnected) { _, _ in
            session.clearInput(.touch)
            session.clearInput(.keyboard)
            touch.clear(.touch)
            touch.clear(.keyboard)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            gameController.detach()
        }
    }

    private var menuVisible: Bool {
        if case .playing = session.phase { return false }
        return true
    }
}
