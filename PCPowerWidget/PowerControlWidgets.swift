import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct WakeControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.lng810.pcpower.control.wake") {
            ControlWidgetButton(action: WakeControlIntent()) {
                Label {
                    Text("Wake PC")
                } icon: {
                    Image(systemName: "bolt.fill")
                }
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
            ControlWidgetButton(action: SleepControlIntent()) {
                Label {
                    Text("Sleep PC")
                } icon: {
                    Image(systemName: "moon.fill")
                }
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
            ControlWidgetButton(action: LockControlIntent()) {
                Label {
                    Text("Lock PC")
                } icon: {
                    Image(systemName: "lock.fill")
                }
            }
        }
        .displayName("Lock PC")
        .description("Lock your PC screen.")
    }
}