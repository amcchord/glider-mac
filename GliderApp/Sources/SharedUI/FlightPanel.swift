import SwiftUI

/// Paper, ink and ruled lines echo Glider's paper plane and score book.
/// These are app-owned panels; system file selection remains system-owned.
enum FlightTheme {
    static let paper = Color(red: 0.96, green: 0.94, blue: 0.87)
    static let ink = Color(red: 0.13, green: 0.19, blue: 0.22)
    static let muted = Color(red: 0.36, green: 0.40, blue: 0.39)
    static let rule = Color(red: 0.76, green: 0.79, blue: 0.75)
    static let accent = Color(red: 0.94, green: 0.72, blue: 0.24)
    static let warning = Color(red: 0.63, green: 0.20, blue: 0.16)
}

enum FlightButtonKind { case primary, secondary, quiet, destructive }

struct FlightButtonStyle: ButtonStyle {
    var kind: FlightButtonKind = .secondary
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(border, lineWidth: 1)
            }
            .opacity(opacity(pressed: configuration.isPressed))
            .contentShape(Rectangle())
    }

    private var foreground: Color {
        if kind == .primary { return FlightTheme.paper }
        if kind == .destructive { return FlightTheme.warning }
        return FlightTheme.ink
    }
    private var background: Color {
        if kind == .primary { return FlightTheme.ink }
        if kind == .quiet { return .clear }
        return Color.white.opacity(0.45)
    }
    private var border: Color {
        if kind == .quiet { return .clear }
        if kind == .primary { return FlightTheme.ink }
        return FlightTheme.rule
    }
    private func opacity(pressed: Bool) -> Double {
        if !enabled { return 0.45 }
        if pressed { return 0.65 }
        return 1
    }
}

struct FlightAction: View {
    let title: String
    var symbol: String? = nil
    var kind: FlightButtonKind = .secondary
    var id: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                if let symbol {
                    HStack(spacing: 8) {
                        Image(systemName: symbol).accessibilityHidden(true)
                        Text(title)
                    }
                    .fixedSize()
                }
                Text(title).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(FlightButtonStyle(kind: kind))
        .accessibilityIdentifier(id)
    }
}

struct FlightRule: View {
    var body: some View { Rectangle().fill(FlightTheme.rule).frame(height: 1) }
}

private struct FlightContentHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct FlightPaper<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .foregroundStyle(FlightTheme.ink)
            .tint(FlightTheme.ink)
            .background(FlightTheme.paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 12)
            .environment(\.colorScheme, .light)
    }
}

/// Header stays visible on spacious displays and folds inside the scroll view
/// in compact/accessibility heights so text fields and actions aren't crushed.
/// No tap-outside dismissal: a thumb must never throw away a run by accident.
struct FlightDialog<Content: View>: View {
    let title: String
    var subtitle: String = ""
    var maxWidth: CGFloat = 760
    var twoColumnWidth: CGFloat = 620
    var onClose: (() -> Void)? = nil
    @ViewBuilder var content: (_ wide: Bool) -> Content
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @Environment(\.layoutDirection) private var layoutDirection
    #endif
    @State private var contentHeight: CGFloat?

    var body: some View {
        dialogCanvas
        #if os(iOS)
            .ignoresSafeArea(.container, edges: .horizontal)
        #endif
    }

    private var dialogCanvas: some View {
        GeometryReader { geo in
            #if os(iOS)
            let pane = geo.gliderPreferredPane(layoutDirection: layoutDirection)
            #else
            let pane = CGRect(origin: .zero, size: geo.size)
            #endif
            let width = max(1, min(maxWidth, pane.width - 32))
            let wide = width >= twoColumnWidth && !typeSize.isAccessibilitySize
            let compactLandscape = pane.height < 430
            let keyboardHeight = pane.height < 260
            let compactHeader = keyboardHeight || (pane.height < 520 && typeSize.isAccessibilitySize)
            let dialogPadding = dialogInset(compactLandscape: compactLandscape)
            let stackSpacing = verticalSpacing(compactLandscape: compactLandscape)
            let outerVerticalMargin = outerMargin(compactLandscape: compactLandscape)
            let maxDialogHeight = max(1, pane.height - outerVerticalMargin * 2)
            let estimatedScrollMax = max(1, maxDialogHeight - dialogPadding * 2)
            let overflows = isOverflowing(contentHeight: contentHeight, availableHeight: estimatedScrollMax)

            ZStack {
                Color.black.opacity(0.64).ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { }
                    .accessibilityHidden(true)
                FlightPaper {
                    VStack(alignment: .leading, spacing: stackSpacing) {
                        if !compactHeader {
                            header(compact: compactLandscape)
                            FlightRule()
                        }
                        // Keep one ScrollView and content tree across height changes:
                        // swapping branches drops text-field focus as the keyboard appears.
                        ScrollView {
                            VStack(alignment: .leading, spacing: stackSpacing) {
                                if compactHeader {
                                    header(compact: true)
                                    FlightRule()
                                }
                                content(wide)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.bottom, 4)
                            .background {
                                GeometryReader { contentGeometry in
                                    Color.clear.preference(key: FlightContentHeight.self,
                                                           value: contentGeometry.size.height)
                                }
                            }
                        }
                        .frame(maxHeight: contentHeight)
                        .scrollIndicators(indicatorVisibility(overflows: overflows))
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollDismissesKeyboard(.interactively)
                        .onPreferenceChange(FlightContentHeight.self) { measured in
                            let clamped = max(1, measured)
                            if contentHeight != clamped {
                                var transaction = Transaction()
                                transaction.disablesAnimations = true
                                withTransaction(transaction) {
                                    contentHeight = clamped
                                }
                            }
                        }
                    }
                    .padding(dialogPadding)
                }
                .frame(width: max(1, width))
                .frame(maxHeight: maxDialogHeight)
                .padding(.vertical, outerVerticalMargin)
                .opacity(measuredOpacity)
                .accessibilityAddTraits(.isModal)
                .position(x: pane.midX, y: pane.midY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var measuredOpacity: Double {
        if contentHeight == nil {
            return 0
        }
        return 1
    }

    private func dialogInset(compactLandscape: Bool) -> CGFloat {
        if compactLandscape { return 14 }
        return 20
    }

    private func verticalSpacing(compactLandscape: Bool) -> CGFloat {
        if compactLandscape { return 10 }
        return 14
    }

    private func outerMargin(compactLandscape: Bool) -> CGFloat {
        if compactLandscape { return 6 }
        return 12
    }

    private func isOverflowing(contentHeight: CGFloat?, availableHeight: CGFloat) -> Bool {
        guard let contentHeight else { return false }
        return contentHeight > availableHeight - 24
    }

    private func indicatorVisibility(overflows: Bool) -> ScrollIndicatorVisibility {
        if overflows { return .visible }
        return .automatic
    }

    private func header(compact: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(headerTitleFont(compact: compact))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty && !compact {
                    Text(subtitle).font(.subheadline).foregroundStyle(FlightTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(FlightTheme.rule))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("dialog.close")
                .keyboardShortcut(.cancelAction)
            } else {
                Rectangle().fill(FlightTheme.accent).frame(width: 30, height: 4)
                    .padding(.top, 5).accessibilityHidden(true)
            }
        }
    }

    private func headerTitleFont(compact: Bool) -> Font {
        if compact {
            return .system(.title3, design: .serif).weight(.bold)
        }
        return .system(.title2, design: .serif).weight(.bold)
    }
}

struct FlightColumns<Leading: View, Trailing: View>: View {
    let wide: Bool
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let layout = columnLayout
        layout {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            trailing().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var columnLayout: AnyLayout {
        if wide { return AnyLayout(HStackLayout(alignment: .top, spacing: 20)) }
        return AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
    }
}

struct FlightSetting: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.medium))
                Spacer(minLength: 4)
                Text(stateLabel).font(.system(.caption, design: .monospaced).weight(.bold))
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(stateColor, in: RoundedRectangle(cornerRadius: 3))
            }
            .padding(.horizontal, 10).frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(title, isOn: $isOn) }
    }
    private var stateLabel: String {
        if isOn { return "ON" }
        return "OFF"
    }
    private var stateColor: Color {
        if isOn { return FlightTheme.accent }
        return FlightTheme.rule.opacity(0.5)
    }
}
