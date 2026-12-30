import ActivityKit
import AppIntents
import Foundation
import UIKit
import WidgetKit

// MARK: - Networking & Live Activity Helper for Siri & Shortcuts

enum PCSiriAPI {
    private struct ActionResponse: Decodable {
        let success: Bool
        let message: String?
        let error: String?
    }

    private struct StatusResponse: Decodable {
        let online: Bool
        let rdpReady: Bool?
        let powerState: String?
        let latency: Double?
        let targetIP: String?

        enum CodingKeys: String, CodingKey {
            case online
            case rdpReady = "rdp_ready"
            case powerState = "power_state"
            case latency
            case targetIP = "target_ip"
        }
    }

    private static func loadCredentials() -> (url: String, token: String) {
        let appURL = KeychainStore.load(forKey: KeychainStore.serverURLKey)
        let appToken = KeychainStore.load(forKey: KeychainStore.deviceTokenKey)
        if let token = appToken, !token.isEmpty {
            let url = (appURL?.isEmpty == false ? appURL : nil) ?? KeychainStore.defaultServerURL
            return (url, token)
        }
        return SharedStore.loadCredentials()
    }

    private static func activeLabels(for action: String) -> (title: String, detail: String) {
        switch action {
        case "wake": return ("Waking...", "Waiting for PC")
        case "sleep": return ("Sleeping...", "Putting PC to sleep")
        case "lock": return ("Locking...", "Locking workstation")
        case "reboot": return ("Rebooting...", "Waiting for shutdown")
        case "shutdown": return ("Shutting Down...", "Powering off PC")
        default: return ("Working...", "Sending command")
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

    private static func endLiveActivity(_ activity: Activity<PowerActivityAttributes>?, action: String, title: String, detail: String, phase: String) async {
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

    private static func updateSnapshot(online: Bool, powerState: String, latency: Double?, targetIP: String?, action: String) {
        var snap = SharedStore.loadSnapshot()
        snap.isPaired = true
        snap.online = online
        snap.powerState = online ? "online" : powerState
        snap.latency = online ? latency : nil
        if let ip = targetIP { snap.targetIP = ip }
        snap.lastActionText = SharedStore.formatRelativeAction(action: action, timestamp: Date().timeIntervalSince1970)
        snap.updatedAt = Date().timeIntervalSince1970
        SharedStore.saveSnapshot(snap)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
    }

    private static func monitorTransitionInBackground(action: String, creds: (url: String, token: String), activity: Activity<PowerActivityAttributes>?) {
        Task.detached(priority: .userInitiated) {
            let bgTaskId: UIBackgroundTaskIdentifier = await MainActor.run {
                var id: UIBackgroundTaskIdentifier = .invalid
                id = UIApplication.shared.beginBackgroundTask(withName: "PCPowerSiriMonitor") {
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

            let start = Date()

            switch action {
            case "wake":
                let timeout: TimeInterval = 90
                while Date().timeIntervalSince(start) < timeout {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if let status = await fetchRawStatus(creds: creds), status.online {
                        let latText = status.latency.map { " (\(Int($0.rounded())) ms)" } ?? ""
                        updateSnapshot(online: true, powerState: "online", latency: status.latency, targetIP: status.targetIP, action: "wake")
                        await endLiveActivity(activity, action: "wake", title: "Online", detail: "PC is online\(latText)", phase: "done")
                        return
                    }
                }
                await endLiveActivity(activity, action: "wake", title: "Timed Out", detail: "PC didn't respond yet", phase: "error")

            case "sleep":
                let timeout: TimeInterval = 45
                while Date().timeIntervalSince(start) < timeout {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if let status = await fetchRawStatus(creds: creds), !status.online {
                        updateSnapshot(online: false, powerState: "sleep", latency: nil, targetIP: status.targetIP, action: "sleep")
                        await endLiveActivity(activity, action: "sleep", title: "Asleep", detail: "PC is asleep", phase: "done")
                        return
                    }
                }
                await endLiveActivity(activity, action: "sleep", title: "Timed Out", detail: "Could not confirm sleep", phase: "error")

            case "shutdown":
                let timeout: TimeInterval = 60
                while Date().timeIntervalSince(start) < timeout {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if let status = await fetchRawStatus(creds: creds), !status.online {
                        updateSnapshot(online: false, powerState: "shutdown", latency: nil, targetIP: status.targetIP, action: "shutdown")
                        await endLiveActivity(activity, action: "shutdown", title: "Shut Down", detail: "PC is shut down", phase: "done")
                        return
                    }
                }
                await endLiveActivity(activity, action: "shutdown", title: "Timed Out", detail: "Could not confirm shutdown", phase: "error")

            case "reboot":
                var wentOffline = false
                let downTimeout: TimeInterval = 45
                while Date().timeIntervalSince(start) < downTimeout {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if let status = await fetchRawStatus(creds: creds), !status.online {
                        wentOffline = true
                        await updateLiveActivity(activity, action: "reboot", title: "Rebooting...", detail: "Waiting to come back")
                        break
                    }
                }
                if wentOffline {
                    let backStart = Date()
                    let backTimeout: TimeInterval = 90
                    while Date().timeIntervalSince(backStart) < backTimeout {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        if let status = await fetchRawStatus(creds: creds), status.online {
                            let latText = status.latency.map { " (\(Int($0.rounded())) ms)" } ?? ""
                            updateSnapshot(online: true, powerState: "online", latency: status.latency, targetIP: status.targetIP, action: "reboot")
                            await endLiveActivity(activity, action: "reboot", title: "Online", detail: "PC is back online\(latText)", phase: "done")
                            return
                        }
                    }
                }
                await endLiveActivity(activity, action: "reboot", title: "Timed Out", detail: "Could not confirm reboot", phase: "error")

            default:
                await endLiveActivity(activity, action: action, title: "Done", detail: "Command sent", phase: "done")
            }
        }
    }

    static func sendAction(_ action: String, successDialog: String) async -> (ok: Bool, dialog: String) {
        let creds = loadCredentials()
        guard !creds.token.isEmpty else {
            return (false, "PC Power isn't paired yet. Open the app to pair your device.")
        }

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/action") else {
            return (false, "The relay URL is invalid.")
        }

        let activity = await startLiveActivity(action: action)

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["action": action])

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                await endLiveActivity(activity, action: action, title: "Failed", detail: "Invalid relay response", phase: "error")
                return (false, "Received an invalid response from the relay.")
            }

            if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
                await endLiveActivity(activity, action: action, title: "Auth Error", detail: "Re-pair device", phase: "error")
                return (false, "Authorization failed. Re-pair your device in PC Power.")
            }

            let decoded = try? JSONDecoder().decode(ActionResponse.self, from: data)

            if (200...299).contains(http.statusCode), decoded?.success == true {
                if action == "lock" {
                    updateSnapshot(online: true, powerState: "online", latency: nil, targetIP: nil, action: "lock")
                    await endLiveActivity(activity, action: "lock", title: "Locked", detail: "Workstation locked", phase: "done")
                } else {
                    let interimState = action == "wake" ? "waking" : action
                    updateSnapshot(online: false, powerState: interimState, latency: nil, targetIP: nil, action: action)
                    monitorTransitionInBackground(action: action, creds: creds, activity: activity)
                }
                return (true, successDialog)
            }

            let errMsg = decoded?.error ?? "HTTP \(http.statusCode)"
            await endLiveActivity(activity, action: action, title: "Failed", detail: errMsg, phase: "error")
            return (false, "Couldn't complete \(action): \(errMsg)")
        } catch {
            await endLiveActivity(activity, action: action, title: "Unreachable", detail: "Check connection", phase: "error")
            return (false, "Couldn't reach the PC relay. Check your connection.")
        }
    }

    static func fetchStatusDialog() async -> String {
        let creds = loadCredentials()
        guard !creds.token.isEmpty else {
            return "PC Power isn't paired yet. Open the app to pair your device."
        }

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(base)/api/status?_t=\(ts)") else {
            return "The relay URL is invalid."
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 10
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return "Received an invalid response from the relay."
            }
            guard http.statusCode == 200 else {
                if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
                    return "Authorization failed. Re-pair your device in PC Power."
                }
                return "Couldn't check PC status (HTTP \(http.statusCode))."
            }

            let decoded = try JSONDecoder().decode(StatusResponse.self, from: data)
            if decoded.online {
                var parts: [String] = ["Your PC is online"]
                if let latency = decoded.latency {
                    parts.append("with \(Int(latency.rounded())) milliseconds latency")
                }
                if decoded.rdpReady == true {
                    parts.append("and Remote Desktop is ready")
                }
                return parts.joined(separator: " ") + "."
            }

            switch decoded.powerState {
            case "sleep":
                return "Your PC is asleep."
            case "shutdown":
                return "Your PC is shut down."
            case "reboot":
                return "Your PC is rebooting."
            default:
                return "Your PC is offline."
            }
        } catch {
            return "Couldn't reach the PC relay. Check your connection."
        }
    }
}

// MARK: - Siri & Shortcuts App Intents

struct WakePCIntent: AppIntent {
    static var title: LocalizedStringResource = "Wake PC"
    static var description = IntentDescription("Send a Wake-on-LAN signal to turn on your PC.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await PCSiriAPI.sendAction("wake", successDialog: "Wake signal sent. Tracking progress in Dynamic Island.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct SleepPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Sleep PC"
    static var description = IntentDescription("Put your PC to sleep.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await PCSiriAPI.sendAction("sleep", successDialog: "Putting your PC to sleep. Tracking progress in Dynamic Island.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct LockPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock PC"
    static var description = IntentDescription("Lock your PC screen.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await PCSiriAPI.sendAction("lock", successDialog: "Your PC has been locked.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct RebootPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Restart PC"
    static var description = IntentDescription("Restart your PC after confirmation.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if #available(iOS 18.0, *) {
            try await requestConfirmation(dialog: "Are you sure you want to restart your PC?")
        } else {
            try await requestConfirmation(result: .result(dialog: "Are you sure you want to restart your PC?"))
        }
        let res = await PCSiriAPI.sendAction("reboot", successDialog: "Restarting your PC. Tracking progress in Dynamic Island.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct ShutdownPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Shut Down PC"
    static var description = IntentDescription("Shut down your PC after confirmation.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if #available(iOS 18.0, *) {
            try await requestConfirmation(dialog: "Are you sure you want to shut down your PC?")
        } else {
            try await requestConfirmation(result: .result(dialog: "Are you sure you want to shut down your PC?"))
        }
        let res = await PCSiriAPI.sendAction("shutdown", successDialog: "Shutting down your PC. Tracking progress in Dynamic Island.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct PCStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Check PC Status"
    static var description = IntentDescription("Check whether your PC is online, asleep, or shut down.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = await PCSiriAPI.fetchStatusDialog()
        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

// MARK: - App Shortcuts Provider (Siri & Apple Intelligence)

struct PCAppShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .grayGreen

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: WakePCIntent(),
            phrases: [
                "Wake my PC with \(.applicationName)",
                "Turn on my PC with \(.applicationName)"
            ],
            shortTitle: "Wake PC",
            systemImageName: "bolt.fill"
        )
        AppShortcut(
            intent: SleepPCIntent(),
            phrases: [
                "Put my PC to sleep with \(.applicationName)",
                "Sleep my PC with \(.applicationName)"
            ],
            shortTitle: "Sleep PC",
            systemImageName: "moon.fill"
        )
        AppShortcut(
            intent: LockPCIntent(),
            phrases: [
                "Lock my PC with \(.applicationName)"
            ],
            shortTitle: "Lock PC",
            systemImageName: "lock.fill"
        )
        AppShortcut(
            intent: RebootPCIntent(),
            phrases: [
                "Restart my PC with \(.applicationName)",
                "Reboot my PC with \(.applicationName)"
            ],
            shortTitle: "Restart PC",
            systemImageName: "arrow.clockwise"
        )
        AppShortcut(
            intent: ShutdownPCIntent(),
            phrases: [
                "Turn off my PC with \(.applicationName)",
                "Shut down my PC with \(.applicationName)"
            ],
            shortTitle: "Shut Down PC",
            systemImageName: "power"
        )
        AppShortcut(
            intent: PCStatusIntent(),
            phrases: [
                "Check my PC status with \(.applicationName)",
                "Is my PC on with \(.applicationName)"
            ],
            shortTitle: "PC Status",
            systemImageName: "desktopcomputer"
        )
    }
}