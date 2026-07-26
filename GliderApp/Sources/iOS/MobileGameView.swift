import SwiftUI

/// The in-game screen for iPhone: the pixel-exact frame centered between
/// the themed control panels, with a full-screen touch layer on top and
/// SwiftUI overlays for banner / pause / game over.
struct MobileGameView: View {
    @EnvironmentObject var model: MobileAppModel
    @ObservedObject var session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var touch = TouchControlsModel()
    @StateObject private var gameController = GameControllerInput()

    var body: some View {
        GeometryReader { geo in
            // One layout drives the pad legend and the hit testing, so the
            // labels always sit on the regions that trigger them.
            let layout = TouchLayout.standard(for: geo.size)
            ZStack {
                PanelTheme.base

                HStack(spacing: 0) {
                    ControlPanelView()
                    GameScreenView(session: session)
                        .frame(width: layout.gameSize.width, height: layout.gameSize.height)
                        .overlay(alignment: .top) {
                            MobileScoreboardView(session: session)
                                .frame(height: layout.gameSize.height
                                    * CGFloat(GC.scoreboardTall)
                                    / CGFloat(GC.tileHigh + GC.scoreboardTall))
                        }
                        .overlay(ScreenBevel())
                    ControlPanelView()
                }

                ControlPadsView(layout: layout, activeZones: touch.activeZones)

                TouchControlsView(session: session, model: touch, layout: layout)

                overlay
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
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

    @ViewBuilder
    private var overlay: some View {
        switch session.phase {
        case .banner:
            overlayCard {
                Text(session.bundle.name)
                    .font(.title.bold())
                if !session.bannerText.isEmpty {
                    Text(session.bannerText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
                Text("Fire above, move in the middle, energize below. "
                     + "A held move sets the direction for either energize button.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Text("Keyboard: arrows or A/D move, Q/E energize, Space fires. "
                     + "Controller: stick or D-pad moves, X/A energize, shoulders fire.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Begin") {
                        session.beginPlay()
                    }
                    .buttonStyle(.borderedProminent)
                    if session.hasSavedGame {
                        Button("Resume Saved Game") {
                            session.resumeSavedGame()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.top, 4)
            }
        case .paused:
            overlayCard {
                Text("Paused")
                    .font(.title.bold())
                HStack {
                    Button("Resume") {
                        session.togglePause()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Save Game") {
                        session.saveGame()
                    }
                    .buttonStyle(.bordered)
                    Button("End Game") {
                        session.quitGame()
                    }
                    .buttonStyle(.bordered)
                }
                HStack(spacing: 24) {
                    Toggle("Music", isOn: $settings.musicEnabled)
                    Toggle("Show Airflow", isOn: $settings.showAirflow)
                }
                .fixedSize()
                .padding(.top, 4)
            }
        case let .gameOver(outcome, score):
            overlayCard {
                switch outcome {
                case .wonHouse:
                    Text("Congratulations!")
                        .font(.title.bold())
                    if !session.trailerText.isEmpty {
                        Text(session.trailerText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                case .died:
                    Text("Game Over")
                        .font(.title.bold())
                case .quit:
                    Text("Game Ended")
                        .font(.title.bold())
                }
                Text("Score: \(score)")
                    .font(.title3)
                if session.highScore > 0 {
                    Text("Best: \(session.highScore)")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Play Again") {
                        session.startNewGame()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("House Select") {
                        model.backToPicker()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
        case .playing:
            EmptyView()
        }
    }

    @ViewBuilder
    private func overlayCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 12) {
            content()
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 20)
    }
}
