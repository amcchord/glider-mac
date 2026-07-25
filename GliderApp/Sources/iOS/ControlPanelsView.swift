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

/// The four thumb pads, drawn at their true hit rects. Left pad steers
/// (outer half LEFT, inner half RIGHT); right pad fires above and
/// energizes below. Faces light up while held.
struct ControlPadsView: View {
    let layout: TouchLayout
    let activeZones: Set<TouchZone>

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The steer pads run the full height, so their glyphs sit low -
            // clear of the camera housing that lands halfway up whichever
            // edge the phone was rotated onto, and next to the thumb.
            pad(.moveLeft, label: "LEFT", edge: .leading, glyphAt: 0.76) {
                Image(systemName: "arrowtriangle.left.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            pad(.moveRight, label: "RIGHT", edge: .leading, glyphAt: 0.76) {
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            pad(.fire, label: "FIRE", edge: .trailing) {
                RubberBandGlyph()
            }
            pad(.energize, label: "ENERGIZE", edge: .trailing) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 26, weight: .bold))
            }
            pauseHint
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// `glyphAt` is where in the pad the label sits, as a fraction of its
    /// height; the lit face always covers the whole hit rect.
    @ViewBuilder
    private func pad<Icon: View>(
        _ zone: TouchZone, label: String, edge: HorizontalEdge, glyphAt: CGFloat = 0.5,
        @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        let rect = layout.rect(of: zone)
        let active = activeZones.contains(zone)
        PadFace(active: active, edge: edge)
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .top) {
                GlyphBlock(active: active, label: label, icon: icon)
                    .offset(y: rect.height * glyphAt - 30)
            }
            .offset(x: rect.minX, y: rect.minY)
    }

    /// Small reminder that a tap in the middle of the screen pauses.
    private var pauseHint: some View {
        VStack(spacing: 3) {
            Image(systemName: "pause.fill")
                .font(.system(size: 9, weight: .bold))
            Text("TAP CENTER")
                .font(.system(size: 6, weight: .semibold, design: .rounded))
                .tracking(1)
        }
        .foregroundStyle(PanelTheme.idleGlyph.opacity(0.5))
        .frame(width: layout.padWidth, alignment: .center)
        .offset(x: 0, y: 12)
    }
}

/// A pad's lit face. The pads reach a little past the pillarbox onto the
/// game screen on narrow phones, so the fill fades toward the inside edge
/// rather than laying a hard slab over the picture.
private struct PadFace: View {
    let active: Bool
    let edge: HorizontalEdge

    var body: some View {
        let tint = active ? PanelTheme.keyDown : PanelTheme.keyUp
        LinearGradient(
            colors: [tint, tint.opacity(0.0)],
            startPoint: edge == .leading ? .leading : .trailing,
            endPoint: edge == .leading ? .trailing : .leading)
            .animation(.easeOut(duration: 0.1), value: active)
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
        .foregroundStyle(active ? PanelTheme.activeGlyph : PanelTheme.idleGlyph)
        .shadow(color: active ? PanelTheme.glow : .clear, radius: 8)
        .animation(.easeOut(duration: 0.12), value: active)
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
