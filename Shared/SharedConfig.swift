import Foundation
import Security

enum SharedConfig {
    static let fallbackAppGroup = "group.com.lng810.pcpower"
    static let keychainService = "com.lng810.pcpower.shared"
    static let keychainGroupSuffix = "com.lng810.pcpower.shared"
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
        case "sleeping": return "Sleeping..."
        case "shutdown": return "Shut Down"
        case "shutting_down": return "Shutting Down..."
        case "reboot", "rebooting": return "Rebooting..."
        case "waking": return "Waking..."
        case "locking": return "Locking..."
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
        case "sleeping": return "Sleep..."
        case "shutdown": return "Off"
        case "shutting_down": return "Off..."
        case "reboot", "rebooting": return "Reboot..."
        case "waking": return "Waking..."
        case "locking": return "Lock..."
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

    private static var bundleURLs: [URL] {
        var urls: [URL] = [Bundle.main.bundleURL]
        if Bundle.main.bundleURL.pathExtension == "appex" {
            let appURL = Bundle.main.bundleURL
                .deletingLastPathComponent() // PlugIns
                .deletingLastPathComponent() // .app
            urls.append(appURL)
        }
        return urls
    }

    /// Dynamically discovers the first valid App Group entitlement embedded in the signed app/extension.
    static let activeAppGroup: String? = {
        var candidates: [String] = [SharedConfig.fallbackAppGroup]
        for url in bundleURLs {
            candidates.append(contentsOf: readEmbeddedPlistArray(from: url, key: "com.apple.security.application-groups"))
        }

        var seen = Set<String>()
        for group in candidates where seen.insert(group).inserted {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil {
                return group
            }
        }
        return nil
    }()

    /// Dynamically builds candidate Keychain Access Groups using the signing profile's wildcard team ID
    /// (zero private team IDs hardcoded in the public repository).
    static let activeKeychainGroup: String? = {
        var candidates: [String] = []
        for url in bundleURLs {
            if let appID = readEmbeddedPlistString(from: url, key: "application-identifier") {
                candidates.append(appID)
            }
            if let teamID = readEmbeddedPlistString(from: url, key: "com.apple.developer.team-identifier") {
                candidates.append("\(teamID).\(SharedConfig.keychainGroupSuffix)")
            }
            for raw in readEmbeddedPlistArray(from: url, key: "keychain-access-groups") {
                if raw.hasSuffix(".*") {
                    let prefix = String(raw.dropLast(2))
                    candidates.append("\(prefix).\(SharedConfig.keychainGroupSuffix)")
                } else if raw != "com.apple.token" {
                    candidates.append(raw)
                }
            }
        }

        var seen = Set<String>()
        for group in candidates where seen.insert(group).inserted {
            if probeKeychainGroup(group) {
                return group
            }
        }
        return nil
    }()

    static var isAppGroupAvailable: Bool {
        activeAppGroup != nil
    }

    static var isKeychainSharingAvailable: Bool {
        activeKeychainGroup != nil
    }

    static var syncStatusText: String {
        if activeKeychainGroup != nil { return "Keychain Active" }
        if activeAppGroup != nil { return "App Group Active" }
        return "Sync Missing"
    }

    static var isSyncAvailable: Bool {
        activeKeychainGroup != nil || activeAppGroup != nil
    }

    static var diagnosticSummary: String {
        let hasProfile = readEmbeddedProfileXML(from: Bundle.main.bundleURL) != nil
        let agCount = readEmbeddedPlistArray(from: Bundle.main.bundleURL, key: "com.apple.security.application-groups").count
        let kcCount = readEmbeddedPlistArray(from: Bundle.main.bundleURL, key: "keychain-access-groups").count
        let agState = activeAppGroup != nil ? "OK" : "nil"
        let kcState = activeKeychainGroup != nil ? "OK" : "nil"
        return "prof:\(hasProfile ? "Y" : "N") ag:\(agCount)/\(agState) kc:\(kcCount)/\(kcState)"
    }

    private static var defaults: UserDefaults {
        if let group = activeAppGroup, let shared = UserDefaults(suiteName: group) {
            return shared
        }
        return .standard
    }

    // MARK: - Profile Reading Helpers

    private static func readEmbeddedProfileXML(from bundleURL: URL) -> String? {
        let profileURL = bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: profileURL),
              let raw = String(data: data, encoding: .isoLatin1),
              let xmlStart = raw.range(of: "<?xml"),
              let xmlEnd = raw.range(of: "</plist>") else {
            return nil
        }
        return String(raw[xmlStart.lowerBound..<xmlEnd.upperBound])
    }

    private static func readEmbeddedPlistString(from bundleURL: URL, key: String) -> String? {
        guard let xml = readEmbeddedProfileXML(from: bundleURL),
              let keyRange = xml.range(of: "<key>\(key)</key>"),
              let strStart = xml.range(of: "<string>", range: keyRange.upperBound..<xml.endIndex),
              let strEnd = xml.range(of: "</string>", range: strStart.upperBound..<xml.endIndex) else {
            return nil
        }
        let val = String(xml[strStart.upperBound..<strEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return val.isEmpty ? nil : val
    }

    private static func readEmbeddedPlistArray(from bundleURL: URL, key: String) -> [String] {
        guard let xml = readEmbeddedProfileXML(from: bundleURL),
              let keyRange = xml.range(of: "<key>\(key)</key>"),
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

    // MARK: - Shared Keychain Helpers

    private static func probeKeychainGroup(_ group: String) -> Bool {
        let probeAccount = "__pcpower_probe__"
        let data = Data("ok".utf8)
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: SharedConfig.keychainService,
            kSecAttrAccount as String: probeAccount,
            kSecAttrAccessGroup as String: group
        ]
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecSuccess || status == errSecDuplicateItem {
            SecItemDelete([
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: SharedConfig.keychainService,
                kSecAttrAccount as String: probeAccount,
                kSecAttrAccessGroup as String: group
            ] as CFDictionary)
            return true
        }
        return false
    }

    private static func saveKeychainValue(_ value: String, account: String) {
        guard let group = activeKeychainGroup,
              let data = value.data(using: .utf8) else { return }
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: SharedConfig.keychainService,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group
        ]
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func loadKeychainValue(account: String) -> String? {
        guard let group = activeKeychainGroup else { return nil }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: SharedConfig.keychainService,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    private static func deleteKeychainValue(account: String) {
        guard let group = activeKeychainGroup else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: SharedConfig.keychainService,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group
        ]
        SecItemDelete(query as CFDictionary)
    }

    // MARK: - Public API (Keychain Sharing + App Group Dual-Write)

    static func saveCredentials(url: String, token: String) {
        saveKeychainValue(url, account: serverURLKey)
        saveKeychainValue(token, account: deviceTokenKey)
        let d = defaults
        d.set(url, forKey: serverURLKey)
        d.set(token, forKey: deviceTokenKey)
    }

    static func loadCredentials() -> (url: String, token: String) {
        let kcURL = loadKeychainValue(account: serverURLKey)
        let kcToken = loadKeychainValue(account: deviceTokenKey)
        let d = defaults
        let url = (kcURL?.isEmpty == false ? kcURL : nil)
            ?? d.string(forKey: serverURLKey)
            ?? SharedConfig.defaultServerURL
        let token = (kcToken?.isEmpty == false ? kcToken : nil)
            ?? d.string(forKey: deviceTokenKey)
            ?? ""
        return (url, token)
    }

    static func clearCredentials() {
        deleteKeychainValue(account: serverURLKey)
        deleteKeychainValue(account: deviceTokenKey)
        deleteKeychainValue(account: snapshotKey)
        let d = defaults
        d.removeObject(forKey: serverURLKey)
        d.removeObject(forKey: deviceTokenKey)
        d.removeObject(forKey: snapshotKey)
        clearArm()
    }

    static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot),
              let json = String(data: data, encoding: .utf8) else { return }
        saveKeychainValue(json, account: snapshotKey)
        defaults.set(data, forKey: snapshotKey)
    }

    static func loadSnapshot() -> WidgetSnapshot {
        if let json = loadKeychainValue(account: snapshotKey),
           let data = json.data(using: .utf8),
           let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            return snapshot
        }
        if let data = defaults.data(forKey: snapshotKey),
           let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            return snapshot
        }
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
