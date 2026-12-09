import SwiftUI

/// Bridges hardware Return, menu suspension, and gamepad menu actions between
/// `MobileGameView`, `TouchControlsView`, and `MobileFlightMenus`.
final class MobileMenuBridge: ObservableObject {
    @Published var controlsSuspended = false
    @Published var yieldResponder = false
    var handlePrimaryControl: (() -> Bool)?
    var handleCancelControl: (() -> Bool)?
    var handleMenuAction: ((GameControllerMenuAction) -> Bool)?
}

/// Observes HUD resource availability and active touch zones for the control
/// legend, isolated so 30 Hz frames never re-diff the touch pads.
private struct MobilePadsLayer: View {
    @ObservedObject var session: GameSession
    @ObservedObject var touch: TouchControlsModel
    let layout: TouchLayout

    var body: some View {
        let _ = session.hudRevision
        let hasBands = session.play.bandsTotal > 0
        let hasEnergy = session.play.batteryTotal > 0
        let hasHelium = session.play.batteryTotal < 0
        return ControlPadsView(
            layout: layout,
            activeZones: touch.activeZones,
            hasBands: hasBands,
            hasEnergy: hasEnergy,
            hasHelium: hasHelium)
            .accessibilityIdentifier("touch.controls")
    }
}

struct MobileGameView: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @EnvironmentObject var model: MobileAppModel
    let session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var keyboardPresence = KeyboardPresence()
    @StateObject private var touch = TouchControlsModel()
    @StateObject private var menuBridge = MobileMenuBridge()
    @State private var menuVisible = true

    private var showTouchPads: Bool {
        !keyboardPresence.isConnected || settings.alwaysShowTouchControls
    }

    var body: some View {
        GeometryReader { geo in
            let safeEdges = geo.gliderHorizontalSafeInsets(layoutDirection: layoutDirection)
            let layout = TouchLayout.standard(
                for: geo.size,
                displayScale: displayScale,
                keyboardAttached: !showTouchPads,
                divisions: geo.gliderDivisions,
                occlusions: geo.gliderOcclusions,
                safeEdgeInsets: safeEdges)
            ZStack {
                PanelTheme.base
                ControlPanelView()
                GameScreenView(frameStore: session.frameStore)
                    .frame(width: layout.roomRect.width, height: layout.roomRect.height)
                    .position(x: layout.roomRect.midX, y: layout.roomRect.midY)
                if showTouchPads {
                    MobilePadsLayer(session: session, touch: touch, layout: layout)
                }
                TouchControlsView(
                    session: session,
                    menuBridge: menuBridge,
                    model: touch,
                    layout: layout,
                    onPrimaryControl: {
                        if menuBridge.handlePrimaryControl?() != true {
                            session.handlePrimaryControl()
                        }
                    },
                    onCancelControl: {
                        menuBridge.handleCancelControl?() ?? false
                    }
                )
                MobileScoreboardView(session: session, stacked: layout.scoreboardHeight > 60,
                                     showsLabels: layout.showsMetricLabels, narrow: layout.scoreboardHeight > 100)
                    .frame(width: layout.scoreboardRect.width, height: layout.scoreboardHeight)
                    .position(x: layout.scoreboardRect.midX, y: layout.scoreboardRect.midY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.layoutDirection, .leftToRight)
        }
        .ignoresSafeArea(.container, edges: .horizontal)
        .accessibilityHidden(menuVisible)
        // Menus have their own safe area, including the software keyboard.
        .overlay { MobileFlightMenus(session: session, menuBridge: menuBridge).environmentObject(model) }
        .background(PanelTheme.base.ignoresSafeArea())
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            updateMenuVisibility(for: session.phase)
            UIApplication.shared.isIdleTimerDisabled = true
            if scenePhase == .active { attachController() }
        }
        .onReceive(session.$phase) { phase in
            updateMenuVisibility(for: phase)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { attachController() }
            else { GameControllerInput.shared.detach(session: session) }
        }
        .onChange(of: showTouchPads) { _, _ in
            session.clearInput(.touch)
            session.clearInput(.keyboard)
            touch.clear(.touch)
            touch.clear(.keyboard)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            GameControllerInput.shared.detach(session: session)
        }
    }

    private func attachController() {
        GameControllerInput.shared.attach(session: session) { [weak touch] zones in
            touch?.setActiveZones(zones, for: .gamepad)
        }
        GameControllerInput.shared.onMenuAction = { [weak menuBridge] action in
            menuBridge?.handleMenuAction?(action) ?? false
        }
    }

    private func updateMenuVisibility(for phase: GameSession.Phase) {
        if case .playing = phase {
            menuVisible = false
        } else {
            menuVisible = true
        }
    }
}
