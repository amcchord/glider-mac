import SwiftUI

/// Cross-platform paper-and-ink viewer presenting credits and the bundled
/// open-source license texts (`GliderPRO-GPLv2.md` and `Glider4-MIT.txt`).
struct LicensesSheetView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case credits = "Credits"
        case gliderPRO = "Glider PRO (GPLv2)"
        case glider4 = "Glider 4 (MIT)"

        var id: String { rawValue }
    }

    var onClose: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: Tab = .credits

    init(onClose: (() -> Void)? = nil) {
        self.onClose = onClose
    }

    var body: some View {
        #if os(iOS)
        FlightDialog(title: "Licenses & Credits", onClose: onClose) { _ in
            VStack(alignment: .leading, spacing: 14) {
                Picker("Document", selection: $selectedTab) {
                    ForEach(Tab.allCases) { tab in Text(tab.rawValue).tag(tab) }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .accessibilityIdentifier("licenses.tabs")
                FlightRule()
                tabContent.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        #else
        VStack(spacing: 0) {
            header
            FlightRule()
            Picker("License document", selection: $selectedTab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .accessibilityIdentifier("licenses.tabs")

            FlightRule()

            ScrollView {
                tabContent
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            }
            .scrollIndicators(.visible)
        }
        .foregroundStyle(FlightTheme.ink)
        .tint(FlightTheme.ink)
        .background(FlightTheme.paper)
        .environment(\.colorScheme, .light)
        .frame(minWidth: 540, idealWidth: 660, minHeight: 420, idealHeight: 560)
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Licenses & Credits")
                    .font(.system(.title2, design: .serif).weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Glider PRO (GPLv2) and Glider 4.0 (MIT)")
                    .font(.subheadline)
                    .foregroundStyle(FlightTheme.muted)
            }
            Spacer(minLength: 8)
            Button {
                if let onClose {
                    onClose()
                } else {
                    dismiss()
                }
            } label: {
                Text("Done")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(FlightTheme.rule))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("licenses.close")
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .credits:
            creditsBody
        case .gliderPRO:
            licenseDocument(Self.gliderPROLicenseText)
        case .glider4:
            licenseDocument(Self.glider4LicenseText)
        }
    }

    private var creditsBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            creditBlock(
                heading: "Original Games",
                body: "Glider, Glider 4.0, and Glider PRO — along with their classic pixel art, sound effects, music, and bundled houses — were created by John Calhoun and originally published by Casady & Greene. Classic community houses are credited to their respective authors in each house release.")
            FlightRule()
            creditBlock(
                heading: "Glider PRO Source Release",
                body: "The Glider PRO engine and assets are derived from John Calhoun’s open-source release (github.com/softdorothy/GliderPRO), licensed under the GNU General Public License, Version 2 (GPLv2). Switch to the Glider PRO (GPLv2) tab for the complete license text.")
            FlightRule()
            creditBlock(
                heading: "Glider 4.0 Source Release",
                body: "Glider 4.0 compatibility, classic art, sounds, and houses are derived from the Glider 4 source release (github.com/softdorothy/Glider4), licensed under the MIT License. Switch to the Glider 4 (MIT) tab for the complete notice.")
            FlightRule()
            creditBlock(
                heading: "Swift Remake",
                body: "This native Mac, iPhone, iPhone Duo, and iPad remake is an independent project by Austin McChord and is not an official Casady & Greene release.")
        }
    }

    private func creditBlock(heading: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading)
                .font(.system(.headline, design: .serif))
                .accessibilityAddTraits(.isHeader)
            Text(body)
                .font(.body)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func licenseDocument(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(.footnote, design: .monospaced))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    static func loadBundledLicense(filename: String, fallback: String) -> String {
        if let resources = Bundle.main.resourceURL {
            let candidates = [
                resources.appendingPathComponent("Licenses").appendingPathComponent(filename),
                resources.appendingPathComponent("Resources").appendingPathComponent("Licenses").appendingPathComponent(filename),
                resources.appendingPathComponent(filename),
            ]
            for url in candidates {
                if let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty {
                    return text
                }
            }
        }
        return fallback
    }

    private static let gliderPROLicenseText: String = loadBundledLicense(
        filename: "GliderPRO-GPLv2.md",
        fallback: "GNU General Public License, Version 2 (GPLv2). See GliderPRO-GPLv2.md in the application bundle.")

    private static let glider4LicenseText: String = loadBundledLicense(
        filename: "Glider4-MIT.txt",
        fallback: "The MIT License (MIT), Copyright (c) 2016 softdorothy. See Glider4-MIT.txt in the application bundle.")
}
