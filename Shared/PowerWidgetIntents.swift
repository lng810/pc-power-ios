import ActivityKit
import AppIntents
import Foundation
import WidgetKit

// MARK: - Shared Live Activity & Status Polling Helper (App + Widget Safe)

enum WidgetActionRunner {
    private struct ActionResponse: Decodable {
        let success: Bool
        let message: String?
        let error: String?
    }

    private struct StatusResponse: Decodable {
        let online: Bool
        let powerState: String?
        let latency: Double?
        let targetIP: String?

        enum CodingKeys: String, CodingKey {
            case online
            case powerState = "power_state"
            case latency
            case targetIP = "target_ip"
        }
    }

    private static func activeLabels(for action: String) -> (title: String, detail: String, interimState: String) {
        switch action {
        case "wake": return ("Waking...", "Waiting for PC", "waking")
        case "sleep": return ("Sleeping...", "Putting PC to sleep", "sleeping")
        case "lock": return ("Locking...", "Locking workstation", "locking")
        case "reboot": return ("Rebooting...", "Waiting for shutdown", "rebooting")
        case "shutdown": return ("Shutting Down...", "Powering off PC", "shutting_down")
        default: return ("Working...", "Sending command", "unknown")
        }
    }

    private static func startLiveActivity(action: String) async -> Activity<PowerActivityAttributes>? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        for existing in Activity<PowerActivityAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
        let labels = activeLabels(for: action)
        let attributes = PowerActivityAttributes(hostName: SharedConfig.hostName)
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: labels.title,
            detail: labels.detail,
            phase: "active",
            startedAt: Date(),
            completedAt: nil
        )
        do {
            return try Activity<PowerActivityAttributes>.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
        } catch {
            return nil
        }
    }

    private static func updateLiveActivity(_ activity: Activity<PowerActivityAttributes>?, action: String, title: String, detail: String) async {
        guard let activity else { return }
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: title,
            detail: detail,
            phase: "active",
            startedAt: activity.content.state.startedAt,
            completedAt: nil
        )
        await activity.update(ActivityContent(state: state, staleDate: nil))
    }

    private static func finishLiveActivity(_ activity: Activity<PowerActivityAttributes>?, action: String, title: String, detail: String, phase: String) async {
        guard let activity else { return }
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: title,
            detail: detail,
            phase: phase,
            startedAt: activity.content.state.startedAt,
            completedAt: Date()
        )
        let finalContent = ActivityContent(state: state, staleDate: nil)
        await activity.update(finalContent)
        try? await Task.sleep(nanoseconds: 4_500_000_000)
        await activity.end(finalContent, dismissalPolicy: .immediate)
    }

    private static func fetchRawStatus(creds: (url: String, token: String)) async -> StatusResponse? {
        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(base)/api/status?_t=\(ts)") else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(StatusResponse.self, from: data)
        } catch {
            return nil
        }
    }

    private static func saveAndReload(online: Bool, powerState: String, latency: Double? = nil, targetIP: String? = nil, action: String? = nil) {
        var snap = SharedStore.loadSnapshot()
        snap.isPaired = true
        snap.online = online
        snap.powerState = online ? "online" : powerState
        snap.latency = online ? latency : nil
        if let targetIP { snap.targetIP = targetIP }
        if let action {
            snap.lastActionText = SharedStore.formatRelativeAction(action: action, timestamp: Date().timeIntervalSince1970)
        }
        snap.updatedAt = Date().timeIntervalSince1970
        SharedStore.saveSnapshot(snap)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
    }

    static func runPowerAction(_ action: String) async {
        let creds = SharedStore.loadCredentials()
        guard !creds.token.isEmpty else {
            saveAndReload(online: false, powerState: "http_401")
            return
        }

        let labels = activeLabels(for: action)

        // Immediately show progress badge on the widget before network call finishes
        if action == "lock" {
            saveAndReload(online: true, powerState: "locking", action: nil)
        } else {
            saveAndReload(online: false, powerState: labels.interimState, action: action)
        }

        let activity = await startLiveActivity(action: action)

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/action") else {
            await finishLiveActivity(activity, action: action, title: "Failed", detail: "Invalid relay URL", phase: "error")
            _ = await WidgetAPI.fetchSnapshot()
            WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["action": action])

        let sendOK: Bool
        let errorText: String
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                let decoded = try? JSONDecoder().decode(ActionResponse.self, from: data)
                sendOK = decoded?.success ?? true
                errorText = decoded?.error ?? "Command failed"
            } else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                sendOK = false
                errorText = code > 0 ? "HTTP \(code)" : "Bad response"
            }
        } catch {
            sendOK = false
            errorText = "Relay unreachable"
        }

        guard sendOK else {
            await finishLiveActivity(activity, action: action, title: "Failed", detail: errorText, phase: "error")
            _ = await WidgetAPI.fetchSnapshot()
            WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
            return
        }

        if action == "lock" {
            saveAndReload(online: true, powerState: "online", action: "lock")
            await finishLiveActivity(activity, action: "lock", title: "Locked", detail: "Workstation locked", phase: "done")
            return
        }

        // Poll until the PC reaches the target state so Dynamic Island & widget show completion
        let start = Date()
        switch action {
        case "wake":
            while Date().timeIntervalSince(start) < 90 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if let status = await fetchRawStatus(creds: creds), status.online {
                    let latText = status.latency.map { " (\(Int($0.rounded())) ms)" } ?? ""
                    saveAndReload(online: true, powerState: "online", latency: status.latency, targetIP: status.targetIP, action: "wake")
                    await finishLiveActivity(activity, action: "wake", title: "Online", detail: "PC is online\(latText)", phase: "done")
                    return
                }
            }
            await finishLiveActivity(activity, action: "wake", title: "Timed Out", detail: "PC didn't respond yet", phase: "error")

        case "sleep":
            while Date().timeIntervalSince(start) < 45 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if let status = await fetchRawStatus(creds: creds), !status.online {
                    saveAndReload(online: false, powerState: "sleep", targetIP: status.targetIP, action: "sleep")
                    await finishLiveActivity(activity, action: "sleep", title: "Asleep", detail: "PC is asleep", phase: "done")
                    return
                }
            }
            await finishLiveActivity(activity, action: "sleep", title: "Timed Out", detail: "Could not confirm sleep", phase: "error")

        case "shutdown":
            while Date().timeIntervalSince(start) < 60 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if let status = await fetchRawStatus(creds: creds), !status.online {
                    saveAndReload(online: false, powerState: "shutdown", targetIP: status.targetIP, action: "shutdown")
                    await finishLiveActivity(activity, action: "shutdown", title: "Shut Down", detail: "PC is shut down", phase: "done")
                    return
                }
            }
            await finishLiveActivity(activity, action: "shutdown", title: "Timed Out", detail: "Could not confirm shutdown", phase: "error")

        case "reboot":
            var wentOffline = false
            while Date().timeIntervalSince(start) < 45 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if let status = await fetchRawStatus(creds: creds), !status.online {
                    wentOffline = true
                    await updateLiveActivity(activity, action: "reboot", title: "Rebooting...", detail: "Waiting to come back")
                    break
                }
            }
            if wentOffline {
                let backStart = Date()
                while Date().timeIntervalSince(backStart) < 90 {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if let status = await fetchRawStatus(creds: creds), status.online {
                        let latText = status.latency.map { " (\(Int($0.rounded())) ms)" } ?? ""
                        saveAndReload(online: true, powerState: "online", latency: status.latency, targetIP: status.targetIP, action: "reboot")
                        await finishLiveActivity(activity, action: "reboot", title: "Online", detail: "PC is back online\(latText)", phase: "done")
                        return
                    }
                }
            }
            await finishLiveActivity(activity, action: "reboot", title: "Timed Out", detail: "Could not confirm reboot", phase: "error")

        default:
            await finishLiveActivity(activity, action: action, title: "Done", detail: "Command sent", phase: "done")
        }

        _ = await WidgetAPI.fetchSnapshot()
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
    }
}

// MARK: - Home Screen Widget Intent (LiveActivityIntent runs in App Process)

struct PowerActionIntent: LiveActivityIntent {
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
            WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)

        case "reboot", "shutdown":
            if SharedStore.isArmed(action) {
                SharedStore.clearArm()
                await WidgetActionRunner.runPowerAction(action)
            } else {
                SharedStore.arm(action)
                WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
            }

        case "wake", "sleep", "lock":
            SharedStore.clearArm()
            await WidgetActionRunner.runPowerAction(action)

        default:
            SharedStore.clearArm()
            _ = await WidgetAPI.fetchSnapshot()
            WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        }

        return .result()
    }
}

// MARK: - Zero-Parameter Intents for iOS 18 Control Center & Lock Screen

struct WakeControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Wake PC Control"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetActionRunner.runPowerAction("wake")
        return .result()
    }
}

struct SleepControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Sleep PC Control"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetActionRunner.runPowerAction("sleep")
        return .result()
    }
}

struct LockControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Lock PC Control"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        SharedStore.clearArm()
        await WidgetActionRunner.runPowerAction("lock")
        return .result()
    }
}