import SwiftUI

@main
struct GliderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup("Glider") {
            RootView()
                .frame(minWidth: 512, minHeight: 342)
        }
        .windowResizability(.contentSize)
        .commands {
            GliderCommands()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
