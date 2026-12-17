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
/// above movement and energize below it. Icons and captions sit inside each
/// zone's safe glyph rect while the lit keycap bleeds to the physical edge.
struct ControlPadsView: View {
    let layout: TouchLayout
    let activeZones: Set<TouchZone>
    var hasBands: Bool = true
    var hasEnergy: Bool = true
    var hasHelium: Bool = false

    var body: some View {
        let energyArmed = hasEnergy || hasHelium
        let leftGlyph = layout.glyphRect(of: .moveLeft)
        let rightGlyph = layout.glyphRect(of: .moveRight)
        return ZStack(alignment: .topLeading) {
            controlPad(.moveLeft, label: "BACK", edge: .leading, available: true) {
                Image(systemName: "arrowtriangle.left.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            controlPad(.moveRight, label: "FORWARD", edge: .trailing, available: true) {
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            controlPad(.fireLeft, label: "FIRE", edge: .leading, available: hasBands) {
                RubberBandGlyph()
            }
            controlPad(.fireRight, label: "FIRE", edge: .trailing, available: hasBands) {
                RubberBandGlyph()
            }
            controlPad(.energizeLeft, label: "ENERGIZE", edge: .leading, available: energyArmed) {
                Image(systemName: energizeSymbolName)
                    .font(.system(size: 20, weight: .bold))
            }
            controlPad(.energizeRight, label: "ENERGIZE", edge: .trailing, available: energyArmed) {
                Image(systemName: energizeSymbolName)
                    .font(.system(size: 20, weight: .bold))
            }

            divider(in: leftGlyph, y: layout.fireEndY)
            divider(in: leftGlyph, y: layout.energizeStartY)
            divider(in: rightGlyph, y: layout.fireEndY)
            divider(in: rightGlyph, y: layout.energizeStartY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var energizeSymbolName: String {
        if hasHelium { return "balloon.fill" }
        return "bolt.fill"
    }

    @ViewBuilder
    private func controlPad<Icon: View>(
        _ zone: TouchZone, label: String, edge: HorizontalEdge, available: Bool,
        @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        let rect = layout.rect(of: zone)
        let glyphRect = layout.glyphRect(of: zone)
        let active = activeZones.contains(zone)
        PadFace(active: active, available: available, edge: edge)
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .topLeading) {
                GlyphBlock(
                    active: active,
                    available: available,
                    label: padCaption(zone, label: label, width: glyphRect.width),
                    compact: min(glyphRect.width, glyphRect.height) < 66,
                    icon: icon)
                    .frame(width: glyphRect.width, height: glyphRect.height)
                    .offset(x: glyphRect.minX - rect.minX, y: glyphRect.minY - rect.minY)
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    private func padCaption(_ zone: TouchZone, label: String, width: CGFloat) -> String {
        if zone == .moveRight && width < 64 { return "FWD" }
        if zone == .energizeLeft || zone == .energizeRight {
            if hasHelium {
                if width < 56 { return "FLOAT" }
                return "HELIUM"
            }
            if width < 56 { return "BOOST" }
            return "ENERGIZE"
        }
        return label
    }

    private func divider(in glyphRect: CGRect, y: CGFloat) -> some View {
        let width = min(glyphRect.width * 0.68, layout.padWidth * 0.58)
        return PadDivider()
            .frame(width: max(0, width), height: 7)
            .offset(x: glyphRect.midX - width / 2, y: y - 3.5)
    }
}

/// A native status bar with protected space for the complete score.
struct MobileScoreboardView: View {
    @ObservedObject var session: GameSession
    let rows: TouchLayout.ScoreboardRows
    var showsLabels = false

    private var leadingPadding: CGFloat {
        if rows == .column { return 4 }
        return 12
    }

    private var counterHeight: CGFloat {
        if rows == .compactPairs { return 22 }
        return 44
    }

    var body: some View {
        let _ = session.hudRevision
        return Group {
            if rows != .single {
                VStack(spacing: 0) {
                    HStack(spacing: 12) { roomTitle; pauseButton }
                        .frame(height: 44)
                    if rows == .column {
                        // A resized book page may be narrower than a single
                        // glider + score row. Keep every value on the page.
                        VStack(alignment: .leading, spacing: 0) {
                            bandMetric.frame(height: 22)
                            energyMetric.frame(height: 22)
                            gliderMetric.frame(height: 22)
                            scoreMetric.frame(height: 22)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    } else if rows == .pairs || rows == .compactPairs {
                        VStack(spacing: 0) {
                            HStack {
                                bandMetric
                                Spacer(minLength: 8)
                                energyMetric
                            }.frame(height: counterHeight)
                            HStack {
                                gliderMetric
                                Spacer(minLength: 8)
                                scoreMetric
                            }.frame(height: counterHeight)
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
        .padding(.leading, leadingPadding)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(FlightTheme.paper)
        .background(Color(red: 0.14, green: 0.17, blue: 0.18))
        .overlay(alignment: .bottom) { FlightTheme.accent.opacity(0.65).frame(height: 1) }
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
        metric("Bands", accessibilityLabel: "Bands", value: max(0, session.play.bandsTotal), symbol: "oval", id: "bands")
    }
    private var energyMetric: some View {
        metric(energyLabel, accessibilityLabel: energyLabel, value: abs(session.play.batteryTotal), symbol: energySymbol, id: "energy")
    }
    private var gliderMetric: some View {
        metric(gliderLabel, accessibilityLabel: gliderAccessibilityLabel, value: max(0, session.play.mortals), symbol: gliderSymbol, id: "gliders")
    }
    private var scoreMetric: some View {
        metric("Score", accessibilityLabel: "Score", value: session.play.displayedScore, symbol: "star.fill", id: "score")
    }

    private var counterSpacing: CGFloat {
        if showsLabels { return 16 }
        return 10
    }

    private var energyLabel: String {
        if session.play.batteryTotal < 0 { return "Helium" }
        return "Energy"
    }

    private var energySymbol: String {
        if session.play.batteryTotal < 0 { return "balloon.fill" }
        return "bolt.fill"
    }

    private var gliderLabel: String {
        if session.play.foilTotal > 0 { return "Foil" }
        return "Gliders"
    }

    private var gliderAccessibilityLabel: String {
        if session.play.foilTotal > 0 { return "Gliders with foil shield" }
        return "Gliders"
    }

    private var gliderSymbol: String {
        if session.play.foilTotal > 0 { return "shield.fill" }
        return "paperplane.fill"
    }

    private func metric(
        _ label: String, accessibilityLabel: String, value: Int, symbol: String, id: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if showsLabels && rows != .compactPairs && rows != .column {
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
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: rows != .column, vertical: true)
                    .accessibilityIdentifier("status." + id + ".value")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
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

/// A pad's lit face responds instantaneously on press-down and fades smoothly
/// on release, keeping an illuminated keycap rim visible around the thumb.
private struct PadFace: View {
    let active: Bool
    let available: Bool
    let edge: HorizontalEdge

    var body: some View {
        LinearGradient(
            colors: [tint, farTint],
            startPoint: startPoint,
            endPoint: endPoint)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .inset(by: 2)
                    .strokeBorder(rimColor, lineWidth: rimWidth)
            }
            .animation(releaseAnimation, value: active)
    }

    private var releaseAnimation: Animation? {
        if active { return nil }
        return .easeOut(duration: 0.1)
    }

    private var tint: Color {
        if active {
            if available { return PanelTheme.keyDown }
            return PanelTheme.keyDownDepleted
        }
        if available { return PanelTheme.keyUp }
        return PanelTheme.keyUpDepleted
    }

    private var farTint: Color {
        if active {
            if available { return PanelTheme.keyDown.opacity(0.5) }
            return PanelTheme.keyDownDepleted.opacity(0.35)
        }
        return tint.opacity(0.2)
    }

    private var rimColor: Color {
        if active {
            if available { return PanelTheme.glow.opacity(0.85) }
            return Color.white.opacity(0.25)
        }
        if available { return Color.white.opacity(0.08) }
        return Color.white.opacity(0.03)
    }

    private var rimWidth: CGFloat {
        if active { return 1.5 }
        return 0.75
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

/// An icon plus its caption, dim when idle or empty and glowing while held.
private struct GlyphBlock<Icon: View>: View {
    let active: Bool
    let available: Bool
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
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 3)
        .foregroundStyle(foreground)
        .shadow(color: shadow, radius: 8)
        .animation(releaseAnimation, value: active)
    }

    private var releaseAnimation: Animation? {
        if active { return nil }
        return .easeOut(duration: 0.1)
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
        return 1.0
    }

    private var foreground: Color {
        if active {
            if available { return PanelTheme.activeGlyph }
            return PanelTheme.idleGlyph.opacity(0.75)
        }
        if available { return PanelTheme.idleGlyph }
        return PanelTheme.idleGlyph.opacity(0.38)
    }

    private var shadow: Color {
        if active && available {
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
    static let idleGlyph = Color(red: 0.72, green: 0.74, blue: 0.78)
    static let activeGlyph = Color.white
    static let glow = Color(red: 0.62, green: 0.78, blue: 1.0).opacity(0.92)
    static let keyUp = Color.white.opacity(0.07)
    static let keyUpDepleted = Color.white.opacity(0.03)
    static let keyDown = Color(red: 0.34, green: 0.50, blue: 0.74)
    static let keyDownDepleted = Color(red: 0.24, green: 0.27, blue: 0.34)
    static let divider = Color.white.opacity(0.28)
    static let dividerAccent = Color(red: 0.62, green: 0.66, blue: 0.73).opacity(0.8)
}
