import AppIntents
import Foundation
import WidgetKit

struct PCPowerWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "PC Power Settings"
    static var description = IntentDescription("Enter your Relay URL and Device Token to pair this widget.")

    @Parameter(title: "Relay URL", default: "https://wake.lng810.com")
    var relayURL: String

    @Parameter(title: "Device Token", default: "")
    var deviceToken: String
}

struct PowerActionIntent: AppIntent {
    static var title: LocalizedStringResource = "PC Power Action"
    static var description = IntentDescription("Send a Wake, Lock, Sleep, Reboot, or Shutdown command to your PC.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Action", default: "refresh")
    var action: String

    @Parameter(title: "Relay URL", default: "")
    var overrideURL: String

    @Parameter(title: "Device Token", default: "")
    var overrideToken: String

    init() {
        self.action = "refresh"
        self.overrideURL = ""
        self.overrideToken = ""
    }

    init(action: String, overrideURL: String = "", overrideToken: String = "") {
        self.action = action
        self.overrideURL = overrideURL
        self.overrideToken = overrideToken
    }

    func perform() async throws -> some IntentResult {
        switch action {
        case "refresh":
            SharedStore.clearArm()
            _ = await WidgetAPI.fetchSnapshot(overrideURL: overrideURL, overrideToken: overrideToken)

        case "reboot", "shutdown":
            if SharedStore.isArmed(action) {
                SharedStore.clearArm()
                let ok = await WidgetAPI.sendAction(action, overrideURL: overrideURL, overrideToken: overrideToken)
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
            let ok = await WidgetAPI.sendAction("wake", overrideURL: overrideURL, overrideToken: overrideToken)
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
            let ok = await WidgetAPI.sendAction("sleep", overrideURL: overrideURL, overrideToken: overrideToken)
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
            let ok = await WidgetAPI.sendAction("lock", overrideURL: overrideURL, overrideToken: overrideToken)
            if ok {
                var snap = SharedStore.loadSnapshot()
                snap.isPaired = true
                snap.lastActionText = SharedStore.formatRelativeAction(action: "lock", timestamp: Date().timeIntervalSince1970)
                snap.updatedAt = Date().timeIntervalSince1970
                SharedStore.saveSnapshot(snap)
            }

        default:
            SharedStore.clearArm()
            _ = await WidgetAPI.fetchSnapshot(overrideURL: overrideURL, overrideToken: overrideToken)
        }

        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        return .result()
    }
}
