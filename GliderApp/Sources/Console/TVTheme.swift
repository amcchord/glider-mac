#if os(tvOS)
import SwiftUI

// Colors and folds taken from the layered Apple TV icon.
enum TVInk {
    static let navy = Color(red: 0.055, green: 0.092, blue: 0.16)
    static let panel = Color(red: 0.118, green: 0.18, blue: 0.28)
    static let paper = Color(red: 1, green: 0.986, blue: 0.936)
    static let muted = Color(red: 0.72, green: 0.79, blue: 0.88)
    static let gold = Color(red: 1, green: 0.79, blue: 0.28)
    static let orange = Color(red: 1, green: 0.54, blue: 0.22)
    static let mint = Color(red: 0.44, green: 0.87, blue: 0.79)
    static let red = Color(red: 1, green: 0.45, blue: 0.38)
    static let light = Color.white.opacity(0.16)
    static let caption = Font.system(size: 24, weight: .semibold, design: .rounded)
    static let body = Font.system(size: 32, weight: .medium, design: .rounded)
    static let title = Font.system(size: 54, weight: .bold, design: .rounded)
}

struct TVPlane: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 552, y: size.height / 308)
            context.translateBy(x: -128, y: -69)
            func panel(_ color: Color, _ points: [(CGFloat, CGFloat)]) {
                var polygon = Path()
                polygon.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                polygon.closeSubpath()
                context.fill(polygon, with: .color(color))
            }
            let tip: (CGFloat, CGFloat) = (671,77)
            panel(TVInk.paper, [(136,190),tip,(239,236)])
            panel(Color(red: 0.59, green: 0.67, blue: 0.79), [(239,236),tip,(258,356)])
            panel(Color(red: 0.3, green: 0.36, blue: 0.5), [(258,356),(302,269),tip])
            panel(.white, [(302,269),tip,(402,368)])
            panel(Color(red: 0.86, green: 0.92, blue: 1), [(302,269),tip,(402,339)])
        }
        .aspectRatio(552/308, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct TVMasthead<Trailing: View>: View {
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 16) {
            TVPlane()
                .frame(width: 125)
                .shadow(color: TVInk.navy, radius: 2, y: 3)
                .background {
                    VStack(spacing: 0) {
                        TVInk.gold.frame(height: 38)
                        TVInk.orange.frame(height: 24)
                        TVInk.red
                    }
                    .frame(width: 89, height: 89)
                    .clipShape(Circle())
                }
            Text("GLIDER")
                .font(.system(size: 62, weight: .black, design: .rounded))
                .tracking(2).italic()
                .foregroundStyle(TVInk.paper)
            Spacer()
            trailing()
        }
        .frame(height: 84)
    }
}

struct TVKeyStyle: ButtonStyle {
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var surface: Color {
        if focused { return TVInk.gold }
        return TVInk.panel
    }

    private var ink: Color {
        if focused { return TVInk.navy }
        return TVInk.paper
    }

    private func zoom(pressed: Bool) -> CGFloat {
        if reduceMotion { return 1 }
        if pressed { return 0.99 }
        if focused { return 1.025 }
        return 1
    }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .font(TVInk.body)
            .foregroundStyle(ink)
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .background(surface, in: shape)
            .overlay {
                if focused { shape.strokeBorder(TVInk.paper, lineWidth: 4) }
                else { shape.strokeBorder(Color.white.opacity(0.08)) }
            }
            .shadow(color: .black.opacity(0.22), radius: 6, y: 5)
            .scaleEffect(zoom(pressed: configuration.isPressed))
            .animation(.easeOut(duration: 0.13), value: focused)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct TVKeyLabel: View {
    let title: String
    let icon: String
    var detail: String?
    var disclosure = false

    var body: some View {
        HStack(spacing: 22) {
            Image(systemName: icon).frame(width: 42).accessibilityHidden(true)
            Text(title).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let detail {
                Text(detail).font(TVInk.caption).lineLimit(1).opacity(0.88)
            }
            if disclosure { Image(systemName: "chevron.right").font(TVInk.caption) }
        }
    }
}

struct TVRoomFrame<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        Color.black
            .aspectRatio(CGFloat(GC.roomWide) / CGFloat(GC.tileHigh), contentMode: .fit)
            .overlay { content() }
            .clipped()
            .padding(9)
            .background(TVInk.paper, in: RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.34), radius: 16, y: 10)
    }
}

struct TVHint: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(TVInk.gold).accessibilityHidden(true)
            Text(text)
        }
        .font(TVInk.caption).foregroundStyle(TVInk.muted)
    }
}
struct TVSky: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [TVInk.panel, TVInk.navy, TVInk.navy],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, size in
                context.scaleBy(x: size.width / 1920, y: size.height / 1080)
                var route = Path()
                route.move(to: CGPoint(x: -8, y: 182))
                route.addQuadCurve(to: CGPoint(x: 130, y: 128), control: CGPoint(x: 67, y: 164))
                context.stroke(route, with: .color(.white.opacity(0.55)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [9, 14]))
            }
            VStack(spacing: 0) {
                Spacer()
                ForEach([TVInk.gold, TVInk.orange, TVInk.red], id: \.self) { color in
                    color.frame(height: 6)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
#endif
