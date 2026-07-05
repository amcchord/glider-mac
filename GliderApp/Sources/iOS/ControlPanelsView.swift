import SwiftUI

/// The pillarbox areas flanking the game screen, themed to feel like part
/// of the classic Mac cabinet and doubling as the control legend. Glyphs
/// brighten while a finger is down in the zone they describe.
enum PanelSide {
    case left
    case right
}

struct ControlPanelView: View {
    let side: PanelSide
    let activeZones: Set<TouchZone>

    private var moveZone: TouchZone {
        if side == .left {
            return .moveLeft
        }
        return .moveRight
    }

    private var moveArrowName: String {
        if side == .left {
            return "arrowtriangle.left.fill"
        }
        return "arrowtriangle.right.fill"
    }

    var body: some View {
        VStack(spacing: 0) {
            GlyphBlock(active: activeZones.contains(.energize), label: "ENERGIZE") {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .bold))
            }
            .padding(.top, 18)

            Spacer(minLength: 0)

            GlyphBlock(active: activeZones.contains(moveZone), label: "MOVE") {
                Image(systemName: moveArrowName)
                    .font(.system(size: 34, weight: .bold))
            }

            pauseHint
                .padding(.top, 20)

            Spacer(minLength: 0)

            GlyphBlock(active: activeZones.contains(.fire), label: "FIRE") {
                RubberBandGlyph()
            }
            .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PanelBackground())
    }

    /// Small reminder that the center of the screen pauses the game.
    private var pauseHint: some View {
        VStack(spacing: 4) {
            Image(systemName: "pause.fill")
                .font(.system(size: 10, weight: .bold))
            Text("PAUSE")
                .font(.system(size: 7, weight: .semibold, design: .rounded))
                .tracking(1)
        }
        .foregroundStyle(PanelTheme.idleGlyph.opacity(0.55))
        .padding(6)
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
                .frame(height: 36)
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .tracking(2)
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
            .frame(width: 34, height: 16)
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
