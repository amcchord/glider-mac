import SwiftUI

struct MobileGameView: View {
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    @StateObject private var touch = TouchControlsModel()
    @StateObject private var gameController = GameControllerInput()

    var body: some View {
        GeometryReader { geo in
            let layout = TouchLayout.standard(
                for: geo.size, tablet: UIDevice.current.userInterfaceIdiom == .pad,
                leadingInset: geo.safeAreaInsets.leading, trailingInset: geo.safeAreaInsets.trailing)
            ZStack {
                PanelTheme.base
                ControlPanelView()
                GameScreenView(session: session)
                    .frame(width: layout.gameSize.width, height: layout.gameSize.height)
                    .overlay(ScreenBevel())
                    .position(x: layout.gameRect.midX, y: layout.gameRect.midY)
                ControlPadsView(layout: layout, activeZones: touch.activeZones)
                TouchControlsView(session: session, model: touch, layout: layout)
                MobileScoreboardView(session: session)
                    .frame(width: layout.gameSize.width, height: layout.gameSize.height
                        * CGFloat(GC.scoreboardTall) / CGFloat(GC.tileHigh + GC.scoreboardTall))
                    .position(x: geo.size.width / 2, y: layout.gameRect.minY
                        + layout.gameSize.height * CGFloat(GC.scoreboardTall)
                        / CGFloat(GC.tileHigh + GC.scoreboardTall) / 2)
                if layout.isTablet {
                    Text("GLIDER")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .tracking(6)
                        .foregroundStyle(PanelTheme.idleGlyph)
                        .position(x: geo.size.width / 2, y: max(20, layout.gameRect.minY / 2))
                        .allowsHitTesting(false)
                }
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
