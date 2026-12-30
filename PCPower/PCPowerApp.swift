import SwiftUI
import UIKit

@main
struct PCPowerApp: App {
    @StateObject private var vm = PowerViewModel()

    init() {
        WidgetActionRunner.backgroundTaskRunner = { name, work in
            let bgTaskId: UIBackgroundTaskIdentifier = await MainActor.run {
                var id: UIBackgroundTaskIdentifier = .invalid
                id = UIApplication.shared.beginBackgroundTask(withName: name) {
                    UIApplication.shared.endBackgroundTask(id)
                    id = .invalid
                }
                return id
            }
            defer {
                if bgTaskId != .invalid {
                    Task { @MainActor in
                        UIApplication.shared.endBackgroundTask(bgTaskId)
                    }
                }
            }
            await work()
        }
    }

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