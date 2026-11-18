import SwiftUI

/// The pillarbox areas flanking the game screen, themed to feel like part
/// of the classic Mac cabinet, plus the control legend drawn on top of
/// them. The legend is laid out from the same `TouchLayout` the hit
/// testing uses, so every label marks exactly the region that triggers it.

/// Plain cabinet fill for one pillarbox.
struct ControlPanelView: View {
    var body: some View {
        PanelBackground()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The six side controls, drawn at their true hit rects. Each edge has fire
/// above movement and energize below it.
struct ControlPadsView: View {
    let layout: TouchLayout
    let activeZones: Set<TouchZone>

    var body: some View {
        ZStack(alignment: .topLeading) {
            controlPad(.moveLeft, label: "BACK", edge: .leading) {
                Image(systemName: "arrowtriangle.left.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            controlPad(.moveRight, label: "FORWARD", edge: .trailing) {
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            controlPad(.fireLeft, label: "FIRE", edge: .leading) {
                RubberBandGlyph()
            }
            controlPad(.fireRight, label: "FIRE", edge: .trailing) {
                RubberBandGlyph()
            }
            controlPad(.energizeLeft, label: "ENERGIZE", edge: .leading) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 20, weight: .bold))
            }
            controlPad(.energizeRight, label: "ENERGIZE", edge: .trailing) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 20, weight: .bold))
            }

            divider(centerX: layout.rect(of: .moveLeft).midX, y: layout.fireEndY)
            divider(centerX: layout.rect(of: .moveLeft).midX, y: layout.energizeStartY)
            divider(centerX: layout.rect(of: .moveRight).midX, y: layout.fireEndY)
            divider(centerX: layout.rect(of: .moveRight).midX, y: layout.energizeStartY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func controlPad<Icon: View>(
        _ zone: TouchZone, label: String, edge: HorizontalEdge,
        @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        let rect = layout.rect(of: zone)
        let active = activeZones.contains(zone)
        PadFace(active: active, edge: edge)
            .frame(width: rect.width, height: rect.height)
            .overlay {
                GlyphBlock(active: active, label: padCaption(zone, label: label, width: rect.width),
                           compact: min(rect.width, rect.height) < 66, icon: icon)
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    private func padCaption(_ zone: TouchZone, label: String, width: CGFloat) -> String {
        // The Duo's rotated cover screen can leave exactly a 44-point
        // gutter. "FORWA…" is not a useful direction caption.
        if zone == .moveRight && width < 54 { return "FWD" }
        return label
    }

    private func divider(centerX: CGFloat, y: CGFloat) -> some View {
        let width = layout.padWidth * 0.58
        return PadDivider()
            .frame(width: width, height: 7)
            .offset(x: centerX - width / 2, y: y - 3.5)
    }
}

/// A native status bar with protected space for the complete score.
struct MobileScoreboardView: View {
    @ObservedObject var session: GameSession
    var stacked = false
    var showsLabels = false
    var narrow = false

    var body: some View {
        Group {
            if stacked {
                VStack(spacing: 0) {
                    HStack(spacing: 12) { roomTitle; pauseButton }
                        .frame(height: 44)
                    if narrow {
                        VStack(spacing: 0) {
                            HStack {
                                bandMetric
                                Spacer(minLength: 8)
                                energyMetric
                            }.frame(height: 44)
                            HStack {
                                gliderMetric
                                Spacer(minLength: 8)
                                scoreMetric
                            }.frame(height: 44)
                        }.padding(.trailing, 8)
                    } else {
                        counters.frame(maxWidth: .infinity).frame(height: 44)
                    }
                }
            } else {
                HStack(spacing: 16) {
                    roomTitle
                    counters
                    pauseButton
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(FlightTheme.paper)
        .background(Color(red: 0.14, green: 0.17, blue: 0.18))
        .overlay(alignment: .bottom) { FlightTheme.accent.opacity(0.65).frame(height: 1) }
        .dynamicTypeSize(.medium ... .xxxLarge)
    }

    private var roomTitle: some View {
        Text(session.play.thisRoom.name.string)
            .font(.system(size: titleSize, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("status.room")
    }

    private var titleSize: CGFloat {
        if showsLabels { return 18 }
        return 14
    }

    private var counters: some View {
        HStack(spacing: counterSpacing) {
            bandMetric
            energyMetric
            gliderMetric
            Rectangle().fill(FlightTheme.paper.opacity(0.2)).frame(width: 1, height: 24)
            scoreMetric
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
    }

    private var bandMetric: some View {
        metric("Bands", value: max(0, session.play.bandsTotal), symbol: "oval", id: "bands")
    }
    private var energyMetric: some View {
        metric("Energy", value: abs(session.play.batteryTotal), symbol: energySymbol, id: "energy")
    }
    private var gliderMetric: some View {
        metric("Gliders", value: max(0, session.play.mortals), symbol: gliderSymbol, id: "gliders")
    }
    private var scoreMetric: some View {
        metric("Score", value: session.play.displayedScore, symbol: "star.fill", id: "score")
    }

    private var counterSpacing: CGFloat {
        if showsLabels { return 16 }
        return 10
    }

    private var energySymbol: String {
        if session.play.batteryTotal < 0 { return "balloon.fill" }
        return "bolt.fill"
    }

    private var gliderSymbol: String {
        if session.play.foilTotal > 0 { return "shield.fill" }
        return "paperplane.fill"
    }

    private func metric(_ label: String, value: Int, symbol: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if showsLabels {
                Text(label.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(FlightTheme.paper.opacity(0.6))
            }
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(FlightTheme.accent)
                Text(value.formatted())
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("status." + id + ".value")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(value.formatted())
        .accessibilityIdentifier("status." + id)
    }

    private var pauseButton: some View {
        Button { session.handlePauseControl() } label: {
            Image(systemName: "pause.fill")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pause game")
    }
}

/// A pad's lit face fades from the screen edge toward the room.
private struct PadFace: View {
    let active: Bool
    let edge: HorizontalEdge

    var body: some View {
        LinearGradient(
            colors: [tint, tint.opacity(0.0)],
            startPoint: startPoint,
            endPoint: endPoint)
            .animation(.easeOut(duration: 0.1), value: active)
    }

    private var tint: Color {
        if active {
            return PanelTheme.keyDown
        }
        return PanelTheme.keyUp
    }

    private var startPoint: UnitPoint {
        if edge == .leading {
            return .leading
        }
        return .trailing
    }

    private var endPoint: UnitPoint {
        if edge == .leading {
            return .trailing
        }
        return .leading
    }
}

/// An icon plus its caption, dim when idle and glowing while held.
private struct GlyphBlock<Icon: View>: View {
    let active: Bool
    let label: String
    let compact: Bool
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        VStack(spacing: iconSpacing) {
            icon()
                .frame(height: iconHeight)
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .tracking(letterSpacing)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(foreground)
        .shadow(color: shadow, radius: 8)
        .animation(.easeOut(duration: 0.12), value: active)
    }

    private var iconSpacing: CGFloat {
        if compact { return 2 }
        return 6
    }
    private var iconHeight: CGFloat {
        if compact { return 27 }
        return 34
    }
    private var letterSpacing: CGFloat {
        if compact { return 0 }
        return 1.2
    }

    private var foreground: Color {
        if active {
            return PanelTheme.activeGlyph
        }
        return PanelTheme.idleGlyph
    }

    private var shadow: Color {
        if active {
            return PanelTheme.glow
        }
        return .clear
    }
}

/// A restrained separator at the exact boundary between adjacent hit
/// regions. The tiny diamond echoes the beveled details of the cabinet.
private struct PadDivider: View {
    var body: some View {
        HStack(spacing: 5) {
            LinearGradient(
                colors: [Color.clear, PanelTheme.divider],
                startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
            RoundedRectangle(cornerRadius: 1)
                .fill(PanelTheme.dividerAccent)
                .frame(width: 4, height: 4)
                .rotationEffect(.degrees(45))
                .shadow(color: Color.black.opacity(0.8), radius: 0, x: 0, y: 1)
            LinearGradient(
                colors: [PanelTheme.divider, Color.clear],
                startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
        }
    }
}

/// A stretched rubber band; SF Symbols has nothing that reads as one.
struct RubberBandGlyph: View {
    var body: some View {
        Ellipse()
            .strokeBorder(style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .frame(width: 32, height: 15)
            .rotationEffect(.degrees(-18))
    }
}

/// Dark cabinet finish with a faint vertical sheen, in the spirit of the
/// classic platinum-era Mac rather than modern iOS chrome.
private struct PanelBackground: View {
    var body: some View {
        PanelTheme.base
            .overlay(
                LinearGradient(
                    colors: [Color.white.opacity(0.07), Color.clear, Color.black.opacity(0.25)],
                    startPoint: .top,
                    endPoint: .bottom))
    }
}

enum PanelTheme {
    static let base = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let idleGlyph = Color(red: 0.68, green: 0.70, blue: 0.74)
    static let activeGlyph = Color.white
    static let glow = Color(red: 0.6, green: 0.75, blue: 1.0).opacity(0.9)
    static let keyUp = Color.white.opacity(0.06)
    static let keyDown = Color(red: 0.32, green: 0.44, blue: 0.64)
    static let divider = Color.white.opacity(0.28)
    static let dividerAccent = Color(red: 0.62, green: 0.66, blue: 0.73).opacity(0.8)
}

/// Classic inset bevel drawn around the game screen so it reads as a CRT
/// set into the cabinet: dark on top/left, light on bottom/right.
struct ScreenBevel: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: 0, y: 0))
                    p.addLine(to: CGPoint(x: w, y: 0))
                }
                .stroke(Color.black.opacity(0.9), lineWidth: 3)
                Path { p in
                    p.move(to: CGPoint(x: w, y: 0))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                }
                .stroke(Color.white.opacity(0.14), lineWidth: 3)
            }
        }
        .allowsHitTesting(false)
    }
}
