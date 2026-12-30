import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct WakeControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.lng810.pcpower.control.wake") {
            ControlWidgetButton(action: PowerActionIntent(action: "wake")) {
                Label("Wake PC", systemImage: "bolt.fill")
            }
        }
        .displayName("Wake PC")
        .description("Send a Wake-on-LAN signal to turn on your PC.")
    }
}

@available(iOS 18.0, *)
struct SleepControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.lng810.pcpower.control.sleep") {
            ControlWidgetButton(action: PowerActionIntent(action: "sleep")) {
                Label("Sleep PC", systemImage: "moon.fill")
            }
        }
        .displayName("Sleep PC")
        .description("Put your PC to sleep.")
    }
}

@available(iOS 18.0, *)
struct LockControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.lng810.pcpower.control.lock") {
            ControlWidgetButton(action: PowerActionIntent(action: "lock")) {
                Label("Lock PC", systemImage: "lock.fill")
            }
        }
        .displayName("Lock PC")
        .description("Lock your PC screen.")
    }
}