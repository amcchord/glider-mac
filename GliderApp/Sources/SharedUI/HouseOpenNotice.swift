import SwiftUI

/// Nonmodal feedback for a file opened by Finder or Files. It does not
/// dismiss a sheet or take focus from a flight or editor.
struct HouseOpenNotice: View {
    @Binding var message: String?

    var body: some View {
        if let message {
            HStack(spacing: 12) {
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
                Button {
                    self.message = nil
                } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss message")
            }
            .foregroundStyle(FlightTheme.ink)
            .padding(.leading, 14).padding(.trailing, 4)
            .frame(maxWidth: 440)
            .background(FlightTheme.paper, in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(FlightTheme.rule) }
            .shadow(radius: 4)
            .padding(8)
            .onAppear { AccessibilityNotification.Announcement(message).post() }
            .onChange(of: message) { _, updated in
                AccessibilityNotification.Announcement(updated).post()
            }
        }
    }
}
