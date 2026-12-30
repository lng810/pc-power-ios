import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct WakeControlWidget: ControlWidget {
    static let kind: String = "com.lng810.pcpower.control.wake"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: WakeControlIntent()) {
                Label("Wake PC", systemImage: "bolt.fill")
            }
            .tint(.green)
        }
        .displayName("Wake PC")
        .description("Send a Wake-on-LAN signal to turn on your PC.")
    }
}

@available(iOS 18.0, *)
struct SleepControlWidget: ControlWidget {
    static let kind: String = "com.lng810.pcpower.control.sleep"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: SleepControlIntent()) {
                Label("Sleep PC", systemImage: "moon.fill")
            }
            .tint(.indigo)
        }
        .displayName("Sleep PC")
        .description("Put your PC to sleep.")
    }
}

@available(iOS 18.0, *)
struct LockControlWidget: ControlWidget {
    static let kind: String = "com.lng810.pcpower.control.lock"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LockControlIntent()) {
                Label("Lock PC", systemImage: "lock.fill")
            }
            .tint(.orange)
        }
        .displayName("Lock PC")
        .description("Lock your PC screen.")
    }
}