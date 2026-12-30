import AppIntents
import Foundation
import WidgetKit

// MARK: - Networking Helper for Siri & Shortcuts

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

        enum CodingKeys: String, CodingKey {
            case online
            case rdpReady = "rdp_ready"
            case powerState = "power_state"
            case latency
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

    static func sendAction(_ action: String, successDialog: String) async -> (ok: Bool, dialog: String) {
        let creds = loadCredentials()
        guard !creds.token.isEmpty else {
            return (false, "PC Power isn't paired yet. Open the app to pair your device.")
        }

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/action") else {
            return (false, "The relay URL is invalid.")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["action": action])

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return (false, "Received an invalid response from the relay.")
            }

            if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
                return (false, "Authorization failed. Re-pair your device in PC Power.")
            }

            let decoded = try? JSONDecoder().decode(ActionResponse.self, from: data)

            if (200...299).contains(http.statusCode), decoded?.success == true {
                var snap = SharedStore.loadSnapshot()
                snap.isPaired = true
                snap.lastActionText = SharedStore.formatRelativeAction(action: action, timestamp: Date().timeIntervalSince1970)
                snap.updatedAt = Date().timeIntervalSince1970
                switch action {
                case "wake":
                    snap.online = false
                    snap.latency = nil
                    snap.powerState = "waking"
                case "sleep":
                    snap.online = false
                    snap.latency = nil
                    snap.powerState = "sleep"
                case "reboot":
                    snap.online = false
                    snap.latency = nil
                    snap.powerState = "reboot"
                case "shutdown":
                    snap.online = false
                    snap.latency = nil
                    snap.powerState = "shutdown"
                default:
                    break
                }
                SharedStore.saveSnapshot(snap)
                WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
                return (true, successDialog)
            }

            let errMsg = decoded?.error ?? "HTTP \(http.statusCode)"
            return (false, "Couldn't complete \(action): \(errMsg)")
        } catch {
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
        let res = await PCSiriAPI.sendAction("wake", successDialog: "Wake signal sent to your PC.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct SleepPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Sleep PC"
    static var description = IntentDescription("Put your PC to sleep.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await PCSiriAPI.sendAction("sleep", successDialog: "Putting your PC to sleep.")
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
        try await requestConfirmation(
            result: .result(dialog: "Are you sure you want to restart your PC?")
        )
        let res = await PCSiriAPI.sendAction("reboot", successDialog: "Restarting your PC.")
        return .result(dialog: IntentDialog(stringLiteral: res.dialog))
    }
}

struct ShutdownPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Shut Down PC"
    static var description = IntentDescription("Shut down your PC after confirmation.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await requestConfirmation(
            result: .result(dialog: "Are you sure you want to shut down your PC?")
        )
        let res = await PCSiriAPI.sendAction("shutdown", successDialog: "Shutting down your PC.")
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