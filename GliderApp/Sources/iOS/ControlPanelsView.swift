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

            divider(centerX: layout.padWidth / 2, y: layout.fireEndY)
            divider(centerX: layout.padWidth / 2, y: layout.energizeStartY)
            divider(centerX: layout.size.width - layout.padWidth / 2, y: layout.fireEndY)
            divider(
                centerX: layout.size.width - layout.padWidth / 2,
                y: layout.energizeStartY)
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
                GlyphBlock(active: active, label: label, icon: icon)
                    .padding(.leading, leadingInset(for: zone))
                    .padding(.trailing, trailingInset(for: zone))
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    private func leadingInset(for zone: TouchZone) -> CGFloat {
        if zone == .moveLeft || zone == .fireLeft || zone == .energizeLeft {
            return layout.leadingInset
        }
        return 0
    }

    private func trailingInset(for zone: TouchZone) -> CGFloat {
        if zone == .moveRight || zone == .fireRight || zone == .energizeRight {
            return layout.trailingInset
        }
        return 0
    }

    private func divider(centerX: CGFloat, y: CGFloat) -> some View {
        let width = layout.padWidth * 0.58
        return PadDivider()
            .frame(width: width, height: 7)
            .offset(x: centerX - width / 2, y: y - 3.5)
    }
}

/// A native-resolution replacement for the 20-pixel QuickDraw scoreboard.
/// The room itself remains the original nearest-neighbor raster; text and
/// status glyphs stay crisp at the larger fractional iPhone scale.
struct MobileScoreboardView: View {
    @ObservedObject var session: GameSession

    var body: some View {
        let play = session.play
        GeometryReader { geo in
        let fontSize = max(11, min(18, geo.size.height * 0.46))
        HStack(spacing: 5) {
            Text(play.thisRoom.name.string)
                .font(.system(size: fontSize + 1, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .truncationMode(.tail)
                .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

            if play.foilTotal > 0 {
                Image(systemName: "shield.fill")
                    .font(.system(size: 10, weight: .bold))
                    .accessibilityLabel("Foil")
            }

            counter(value: max(0, play.bandsTotal), label: "Rubber bands") {
                RubberBandGlyph()
                    .scaleEffect(0.36)
                    .frame(width: 14, height: 12)
            }
            counter(value: abs(play.batteryTotal), label: "Energy") {
                energyIcon(for: play)
            }
            counter(value: max(0, play.mortals), label: "Gliders") {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11, weight: .bold))
                    .rotationEffect(.degrees(-8))
            }
            Image(systemName: "star.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.yellow)
            Text("\(play.displayedScore)")
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minWidth: 32, alignment: .leading)
            Button {
                session.handlePauseControl()
            } label: {
                Image(systemName: "pause.fill")
                    .frame(width: max(24, geo.size.height), height: geo.size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pause game")
        }
        .font(.system(size: fontSize, weight: .bold, design: .rounded))
        .foregroundStyle(Color.white)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [Color(white: 0.42), Color(white: 0.28)],
                startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .top) {
            Color.white.opacity(0.32).frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Color.black.opacity(0.9).frame(height: 2)
        }
        .clipped()
        }
    }

    @ViewBuilder
    private func energyIcon(for play: GamePlay) -> some View {
        if play.batteryTotal < 0 {
            Image(systemName: "balloon.fill")
                .font(.system(size: 10, weight: .bold))
        } else {
            Image(systemName: "bolt.fill")
                .font(.system(size: 10, weight: .bold))
        }
    }

    private func counter<Icon: View>(
        value: Int, label: String, @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        HStack(spacing: 2) {
            icon()
            Text("\(value)")
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
    }
}

/// A pad's lit face. The pads reach a little past the pillarbox onto the
/// game screen on narrow phones, so the fill fades toward the inside edge
/// rather than laying a hard slab over the picture.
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
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        VStack(spacing: 6) {
            icon()
                .frame(height: 34)
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(foreground)
        .shadow(color: shadow, radius: 8)
        .animation(.easeOut(duration: 0.12), value: active)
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
    static let idleGlyph = Color(red: 0.55, green: 0.56, blue: 0.60).opacity(0.8)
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
