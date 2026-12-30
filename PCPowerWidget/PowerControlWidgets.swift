import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct WakeCCIntent: AppIntent {
    static var title: LocalizedStringResource = "Wake PC"
    static var description = IntentDescription("Send a Wake-on-LAN signal to turn on your PC.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetAPI.sendAction("wake")
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        return .result()
    }
}

@available(iOS 18.0, *)
struct SleepCCIntent: AppIntent {
    static var title: LocalizedStringResource = "Sleep PC"
    static var description = IntentDescription("Put your PC to sleep.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetAPI.sendAction("sleep")
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        return .result()
    }
}

@available(iOS 18.0, *)
struct LockCCIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock PC"
    static var description = IntentDescription("Lock your PC screen.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetAPI.sendAction("lock")
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        return .result()
    }
}

@available(iOS 18.0, *)
struct WakeControlWidget: ControlWidget {
    static let kind: String = "com.lng810.pcpower.control.wake"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: WakeCCIntent()) {
                Label("Wake PC", systemImage: "bolt.fill")
            }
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
            ControlWidgetButton(action: SleepCCIntent()) {
                Label("Sleep PC", systemImage: "moon.fill")
            }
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
            ControlWidgetButton(action: LockCCIntent()) {
                Label("Lock PC", systemImage: "lock.fill")
            }
        }
        .displayName("Lock PC")
        .description("Lock your PC screen.")
    }
}