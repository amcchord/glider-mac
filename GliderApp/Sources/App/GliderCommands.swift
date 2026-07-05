import SwiftUI

struct GliderCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(after: .appInfo) {
            Divider()
            Text("Based on Glider PRO by John Calhoun")
        }
    }
}
