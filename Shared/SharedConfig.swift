import Foundation

enum SharedConfig {
    static let fallbackAppGroup = "group.com.lng810.pcpower"
    static let widgetKind = "PCPowerWidget"
    static let hostName = "DESKTOP-LOKOFB2"
    static let armDuration: TimeInterval = 5.0
    static let defaultServerURL = "https://wake.lng810.com"
}

struct WidgetSnapshot: Codable, Equatable {
    var isPaired: Bool
    var online: Bool
    var powerState: String
    var latency: Double?
    var targetIP: String
    var lastActionText: String
    var updatedAt: TimeInterval

    static let unconfigured = WidgetSnapshot(
        isPaired: false,
        online: false,
        powerState: "unknown",
        latency: nil,
        targetIP: "—",
        lastActionText: "—",
        updatedAt: 0
    )

    static let placeholder = WidgetSnapshot(
        isPaired: true,
        online: true,
        powerState: "online",
        latency: 18.4,
        targetIP: "192.168.1.100",
        lastActionText: "Wake · 14m ago",
        updatedAt: Date().timeIntervalSince1970
    )

    var statusLabel: String {
        if !isPaired { return "Unpaired" }
        if online { return "Online" }
        switch powerState {
        case "sleep": return "Asleep"
        case "shutdown": return "Shut Down"
        case "reboot": return "Rebooting"
        case "waking": return "Waking..."
        case "http_401", "http_403", "http_404": return "Auth Error"
        case "err_http": return "Bad Resp"
        case "unreachable": return "Offline"
        default: return "Offline"
        }
    }

    var statusShortLabel: String {
        if !isPaired { return "Setup" }
        if online { return "Online" }
        switch powerState {
        case "sleep": return "Asleep"
        case "shutdown": return "Off"
        case "reboot": return "Reboot"
        case "waking": return "Waking"
        default: return "Off"
        }
    }

    var latencyFullText: String {
        guard online, let latency else { return "—" }
        return String(format: "%.1f ms", latency)
    }

    var latencyShortText: String {
        guard online, let latency else { return "—" }
        return String(format: "%.0fms", latency)
    }
}

enum SharedStore {
    private static let serverURLKey = "shared_server_url"
    private static let deviceTokenKey = "shared_device_token"
    private static let snapshotKey = "shared_widget_snapshot"
    private static let armedActionKey = "shared_armed_action"
    private static let armedUntilKey = "shared_armed_until"

    /// Dynamically discovers the first valid App Group entitlement embedded in the signed app/extension
    /// so sharing works with any certificate or signer without hardcoding private group IDs.
    static let activeAppGroup: String? = {
        var candidates: [String] = [SharedConfig.fallbackAppGroup]
        candidates.append(contentsOf: readEmbeddedAppGroups(from: Bundle.main.bundleURL))
        if Bundle.main.bundleURL.pathExtension == "appex" {
            let appURL = Bundle.main.bundleURL
                .deletingLastPathComponent() // PlugIns
                .deletingLastPathComponent() // .app
            candidates.append(contentsOf: readEmbeddedAppGroups(from: appURL))
        }

        var seen = Set<String>()
        for group in candidates where seen.insert(group).inserted {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil {
                return group
            }
        }
        return nil
    }()

    static var isAppGroupAvailable: Bool {
        activeAppGroup != nil
    }

    private static var defaults: UserDefaults {
        if let group = activeAppGroup, let shared = UserDefaults(suiteName: group) {
            return shared
        }
        return .standard
    }

    private static func readEmbeddedAppGroups(from bundleURL: URL) -> [String] {
        let profileURL = bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: profileURL),
              let raw = String(data: data, encoding: .isoLatin1),
              let xmlStart = raw.range(of: "<?xml"),
              let xmlEnd = raw.range(of: "</plist>") else {
            return []
        }
        let xml = String(raw[xmlStart.lowerBound..<xmlEnd.upperBound])
        guard let keyRange = xml.range(of: "<key>com.apple.security.application-groups</key>"),
              let arrayStart = xml.range(of: "<array>", range: keyRange.upperBound..<xml.endIndex),
              let arrayEnd = xml.range(of: "</array>", range: arrayStart.upperBound..<xml.endIndex) else {
            return []
        }
        let slice = String(xml[arrayStart.upperBound..<arrayEnd.lowerBound])
        guard let regex = try? NSRegularExpression(pattern: "<string>([^<]+)</string>") else {
            return []
        }
        let nsSlice = slice as NSString
        return regex.matches(in: slice, range: NSRange(location: 0, length: nsSlice.length)).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let val = nsSlice.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            return val.isEmpty ? nil : val
        }
    }

    static func saveCredentials(url: String, token: String) {
        let d = defaults
        d.set(url, forKey: serverURLKey)
        d.set(token, forKey: deviceTokenKey)
    }

    static func loadCredentials() -> (url: String, token: String) {
        let d = defaults
        let url = d.string(forKey: serverURLKey) ?? SharedConfig.defaultServerURL
        let token = d.string(forKey: deviceTokenKey) ?? ""
        return (url, token)
    }

    static func clearCredentials() {
        let d = defaults
        d.removeObject(forKey: serverURLKey)
        d.removeObject(forKey: deviceTokenKey)
        d.removeObject(forKey: snapshotKey)
        clearArm()
    }

    static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
    }

    static func loadSnapshot() -> WidgetSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            let creds = loadCredentials()
            return creds.token.isEmpty ? .unconfigured : WidgetSnapshot(
                isPaired: true,
                online: false,
                powerState: "unknown",
                latency: nil,
                targetIP: "—",
                lastActionText: "—",
                updatedAt: 0
            )
        }
        return snapshot
    }

    static func arm(_ action: String) {
        let d = defaults
        d.set(action, forKey: armedActionKey)
        d.set(Date().timeIntervalSince1970 + SharedConfig.armDuration, forKey: armedUntilKey)
    }

    static func currentArmedAction() -> String? {
        let d = defaults
        guard let action = d.string(forKey: armedActionKey) else { return nil }
        let until = d.double(forKey: armedUntilKey)
        if Date().timeIntervalSince1970 < until {
            return action
        }
        clearArm()
        return nil
    }

    static func isArmed(_ action: String) -> Bool {
        currentArmedAction() == action
    }

    static func clearArm() {
        let d = defaults
        d.removeObject(forKey: armedActionKey)
        d.removeObject(forKey: armedUntilKey)
    }

    static func formatRelativeAction(action: String, timestamp: TimeInterval) -> String {
        let verb: String
        switch action.lowercased() {
        case "wake": verb = "Wake"
        case "lock": verb = "Lock"
        case "sleep": verb = "Sleep"
        case "reboot": verb = "Reboot"
        case "shutdown": verb = "Off"
        default: verb = action.capitalized
        }
        let elapsed = max(0, Int(Date().timeIntervalSince1970 - timestamp))
        if elapsed < 60 { return "\(verb) · \(elapsed)s ago" }
        if elapsed < 3600 { return "\(verb) · \(elapsed / 60)m ago" }
        if elapsed < 86400 { return "\(verb) · \(elapsed / 3600)h ago" }
        return "\(verb) · \(elapsed / 86400)d ago"
    }
}

enum WidgetAPI {
    private struct StatusPayload: Decodable {
        let online: Bool
        let powerState: String?
        let latency: Double?
        let targetIP: String?
        let lastAction: LastActionPayload?

        enum CodingKeys: String, CodingKey {
            case online
            case powerState = "power_state"
            case latency
            case targetIP = "target_ip"
            case lastAction = "last_action"
        }
    }

    private struct LastActionPayload: Decodable {
        let action: String
        let timestamp: TimeInterval
    }

    static func fetchSnapshot() async -> WidgetSnapshot {
        let creds = SharedStore.loadCredentials()
        guard !creds.token.isEmpty else {
            let unconfigured = WidgetSnapshot.unconfigured
            SharedStore.saveSnapshot(unconfigured)
            return unconfigured
        }

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(base)/api/status?_t=\(ts)") else {
            return SharedStore.loadSnapshot()
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return WidgetSnapshot(
                    isPaired: true,
                    online: false,
                    powerState: "err_http",
                    latency: nil,
                    targetIP: "—",
                    lastActionText: "Bad response",
                    updatedAt: Date().timeIntervalSince1970
                )
            }
            guard http.statusCode == 200 else {
                return WidgetSnapshot(
                    isPaired: true,
                    online: false,
                    powerState: "http_\(http.statusCode)",
                    latency: nil,
                    targetIP: "—",
                    lastActionText: "HTTP \(http.statusCode)",
                    updatedAt: Date().timeIntervalSince1970
                )
            }
            let decoded = try JSONDecoder().decode(StatusPayload.self, from: data)
            let lastText = decoded.lastAction.map {
                SharedStore.formatRelativeAction(action: $0.action, timestamp: $0.timestamp)
            } ?? "—"
            let snap = WidgetSnapshot(
                isPaired: true,
                online: decoded.online,
                powerState: decoded.online ? "online" : (decoded.powerState ?? "unknown"),
                latency: decoded.online ? decoded.latency : nil,
                targetIP: decoded.targetIP ?? "—",
                lastActionText: lastText,
                updatedAt: Date().timeIntervalSince1970
            )
            SharedStore.saveSnapshot(snap)
            return snap
        } catch {
            var fallback = SharedStore.loadSnapshot()
            fallback.isPaired = true
            fallback.lastActionText = "Net error"
            return fallback
        }
    }

    @discardableResult
    static func sendAction(_ action: String) async -> Bool {
        let creds = SharedStore.loadCredentials()
        guard !creds.token.isEmpty else { return false }

        let base = creds.url.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/action") else { return false }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(creds.token, forHTTPHeaderField: "X-Device-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["action": action])

        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return false
            }
            return true
        } catch {
            return false
        }
    }
}
