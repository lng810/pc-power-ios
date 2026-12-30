import AppIntents
import Foundation
import WidgetKit

struct PowerActionIntent: AppIntent {
    static var title: LocalizedStringResource = "PC Power Action"
    static var description = IntentDescription("Send a Wake, Lock, Sleep, Reboot, or Shutdown command to your PC.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Action", default: "refresh")
    var action: String

    init() {
        self.action = "refresh"
    }

    init(action: String) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        switch action {
        case "refresh":
            SharedStore.clearArm()
            _ = await WidgetAPI.fetchSnapshot()

        case "reboot", "shutdown":
            if SharedStore.isArmed(action) {
                SharedStore.clearArm()
                let ok = await WidgetAPI.sendAction(action)
                if ok {
                    var snap = SharedStore.loadSnapshot()
                    snap.isPaired = true
                    snap.online = false
                    snap.latency = nil
                    snap.powerState = action == "reboot" ? "reboot" : "shutdown"
                    snap.lastActionText = SharedStore.formatRelativeAction(action: action, timestamp: Date().timeIntervalSince1970)
                    snap.updatedAt = Date().timeIntervalSince1970
                    SharedStore.saveSnapshot(snap)
                }
            } else {
                SharedStore.arm(action)
            }

        case "wake":
            SharedStore.clearArm()
            let ok = await WidgetAPI.sendAction("wake")
            if ok {
                var snap = SharedStore.loadSnapshot()
                snap.isPaired = true
                snap.online = false
                snap.latency = nil
                snap.powerState = "waking"
                snap.lastActionText = SharedStore.formatRelativeAction(action: "wake", timestamp: Date().timeIntervalSince1970)
                snap.updatedAt = Date().timeIntervalSince1970
                SharedStore.saveSnapshot(snap)
            }

        case "sleep":
            SharedStore.clearArm()
            let ok = await WidgetAPI.sendAction("sleep")
            if ok {
                var snap = SharedStore.loadSnapshot()
                snap.isPaired = true
                snap.online = false
                snap.latency = nil
                snap.powerState = "sleep"
                snap.lastActionText = SharedStore.formatRelativeAction(action: "sleep", timestamp: Date().timeIntervalSince1970)
                snap.updatedAt = Date().timeIntervalSince1970
                SharedStore.saveSnapshot(snap)
            }

        case "lock":
            SharedStore.clearArm()
            let ok = await WidgetAPI.sendAction("lock")
            if ok {
                var snap = SharedStore.loadSnapshot()
                snap.isPaired = true
                snap.lastActionText = SharedStore.formatRelativeAction(action: "lock", timestamp: Date().timeIntervalSince1970)
                snap.updatedAt = Date().timeIntervalSince1970
                SharedStore.saveSnapshot(snap)
            }

        default:
            SharedStore.clearArm()
            _ = await WidgetAPI.fetchSnapshot()
        }

        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        return .result()
    }
}
