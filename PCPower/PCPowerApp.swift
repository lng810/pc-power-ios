import SwiftUI

@main
struct PCPowerApp: App {
    @StateObject private var vm = PowerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(vm: vm)
                .preferredColorScheme(.dark)
                .task {
                    PCAppShortcuts.updateAppShortcutParameters()
                }
        }
    }
}