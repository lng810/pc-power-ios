import ActivityKit
import Foundation
import SwiftUI
import UIKit
import WidgetKit

@MainActor
final class PowerViewModel: ObservableObject {
    // Pairing & config
    @Published var isPaired: Bool = false
    @Published var showSettings: Bool = false
    @Published var serverURL: String = KeychainStore.defaultServerURL
    @Published var pairingError: String?
    @Published var isPairing: Bool = false

    // Live telemetry
    @Published var badgeState: BadgeState = .checking
    @Published var isOnline: Bool = false
    @Published var rdpReady: Bool = false
    @Published var powerState: String = "unknown"
    @Published var latency: Double?
    @Published var targetIP: String = "—"
    @Published var targetMAC: String = "—"
    @Published var lastAction: LastAction?

    static let armDuration: TimeInterval = 3.0

    // UI state
    @Published var armedAction: PowerAction?
    @Published var logText: String = ""
    @Published var logTone: LogTone = .info
    @Published var isBusy: Bool = false

    private var deviceToken: String = ""
    private var pollTimer: Timer?
    private var tickerTimer: Timer?
    private var armResetWorkItem: DispatchWorkItem?
    private var logClearWorkItem: DispatchWorkItem?
    private var transitionTask: Task<Void, Never>?
    private var isChecking: Bool = false
    private var consecutiveFailures: Int = 0
    private var activeTransition: String?
    private var lastWidgetFingerprint: String = ""
    private var currentActivity: Activity<PowerActivityAttributes>?

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8.0
        config.timeoutIntervalForResource = 10.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    init() {
        loadCredentials()
    }

    var controlsEnabled: Bool {
        isOnline && !isBusy && activeTransition == nil
    }

    var wakeEnabled: Bool {
        !isOnline && !isBusy && activeTransition == nil
    }

    var isTransitioning: Bool {
        if case .transitioning = badgeState { return true }
        return false
    }

    func loadCredentials() {
        let savedURL = KeychainStore.load(forKey: KeychainStore.serverURLKey) ?? KeychainStore.defaultServerURL
        let savedToken = KeychainStore.load(forKey: KeychainStore.deviceTokenKey) ?? ""
        serverURL = savedURL
        deviceToken = savedToken
        isPaired = !savedToken.isEmpty
        if isPaired {
            SharedStore.saveCredentials(url: savedURL, token: savedToken)
            startPolling()
            Task { await checkStatus(showCheckingIfInitial: true) }
        } else {
            SharedStore.clearCredentials()
        }
    }

    func pair(url rawURL: String, token rawToken: String) async {
        let cleanedURL = normalizeURL(rawURL)
        let cleanedToken = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanedURL.isEmpty, URL(string: cleanedURL) != nil else {
            pairingError = "Enter a valid server URL."
            Haptics.notify(.error)
            return
        }
        guard !cleanedToken.isEmpty else {
            pairingError = "Enter your device pairing token."
            Haptics.notify(.error)
            return
        }

        isPairing = true
        pairingError = nil
        defer { isPairing = false }

        do {
            let status = try await fetchStatus(baseURL: cleanedURL, token: cleanedToken)
            KeychainStore.save(cleanedURL, forKey: KeychainStore.serverURLKey)
            KeychainStore.save(cleanedToken, forKey: KeychainStore.deviceTokenKey)
            SharedStore.saveCredentials(url: cleanedURL, token: cleanedToken)
            serverURL = cleanedURL
            deviceToken = cleanedToken
            isPaired = true
            showSettings = false
            consecutiveFailures = 0
            applyStatus(status)
            Haptics.notify(.success)
            startPolling()
        } catch let error as APIError {
            pairingError = error.localizedDescription
            Haptics.notify(.error)
        } catch {
            pairingError = "Could not reach relay server."
            Haptics.notify(.error)
        }
    }

    func unpair() {
        stopPolling()
        cancelTransition()
        KeychainStore.clearAll()
        SharedStore.clearCredentials()
        WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        deviceToken = ""
        isPaired = false
        showSettings = false
        isOnline = false
        rdpReady = false
        latency = nil
        powerState = "unknown"
        lastAction = nil
        badgeState = .checking
        logText = ""
        Haptics.impact(.medium)
    }

    func handleScenePhase(_ phase: ScenePhase) {
        guard isPaired else { return }
        switch phase {
        case .active:
            startPolling()
            cleanupStaleLiveActivities()
            if activeTransition == nil {
                consecutiveFailures = 0
                Task { await checkStatus(showCheckingIfInitial: false) }
            }
        case .background:
            stopPolling()
        default:
            break
        }
    }

    func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.activeTransition == nil {
                    await self.checkStatus(showCheckingIfInitial: false)
                }
            }
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func manualRefresh() {
        guard activeTransition == nil else { return }
        Haptics.impact(.light)
        consecutiveFailures = 0
        badgeState = .checking
        Task { await checkStatus(showCheckingIfInitial: false) }
    }

    func checkStatus(showCheckingIfInitial: Bool) async {
        guard isPaired, !isChecking else { return }
        isChecking = true
        if showCheckingIfInitial {
            badgeState = .checking
        }
        defer { isChecking = false }

        do {
            let status = try await fetchStatus(baseURL: serverURL, token: deviceToken)
            consecutiveFailures = 0
            applyStatus(status)
        } catch {
            consecutiveFailures += 1
            if consecutiveFailures >= 2 || showCheckingIfInitial {
                badgeState = .unreachable
                isOnline = false
                rdpReady = false
                latency = nil
            }
        }
    }

    private func applyStatus(_ status: StatusResponse) {
        isOnline = status.online
        rdpReady = status.online && (status.rdpReady ?? false)
        powerState = status.online ? "online" : (status.powerState ?? "unknown")
        latency = status.online ? status.latency : nil
        if let ip = status.targetIP, !ip.isEmpty { targetIP = ip }
        if let mac = status.targetMAC, !mac.isEmpty { targetMAC = mac }
        if let action = status.lastAction { lastAction = action }

        let lastActionText = lastAction.map {
            SharedStore.formatRelativeAction(action: $0.action, timestamp: $0.timestamp)
        } ?? "—"
        SharedStore.saveSnapshot(
            WidgetSnapshot(
                isPaired: isPaired,
                online: isOnline,
                powerState: powerState,
                latency: latency,
                targetIP: targetIP,
                lastActionText: lastActionText,
                updatedAt: Date().timeIntervalSince1970
            )
        )
        let fingerprint = "\(isPaired)|\(isOnline)|\(powerState)|\(lastAction?.action ?? "")|\(lastAction?.timestamp ?? 0)"
        if fingerprint != lastWidgetFingerprint {
            lastWidgetFingerprint = fingerprint
            WidgetCenter.shared.reloadTimelines(ofKind: SharedConfig.widgetKind)
        }

        if activeTransition == nil {
            if status.online {
                badgeState = .online
            } else {
                badgeState = .offline(offlineLabel(for: powerState))
                if logText.lowercased().contains("online") {
                    clearLog()
                }
            }
        }
    }

    private func offlineLabel(for state: String) -> String {
        switch state {
        case "sleep": return "Asleep"
        case "shutdown": return "Shut Down"
        case "reboot": return "Rebooting"
        default: return "Offline"
        }
    }

    func wake() {
        guard wakeEnabled else { return }
        disarm()
        Haptics.impact(.medium)
        isBusy = true
        setLog("Sending magic packet...", tone: .pending)
        startLiveActivity(action: "wake", title: "Waking...", detail: "Sending magic packet")

        Task {
            do {
                let res = try await sendAction("wake")
                isBusy = false
                if res.success {
                    if let action = res.lastAction { lastAction = action }
                    Haptics.notify(.success)
                    beginTransition(kind: "wake", badgeText: "Waking...", initialLog: "Magic packet sent. Waiting for PC")
                } else {
                    Haptics.notify(.error)
                    let msg = res.error ?? "Failed to send magic packet"
                    setLog(msg, tone: .error, autoClearSeconds: 8)
                    completeLiveActivity(action: "wake", title: "Wake Failed", detail: msg, phase: "error")
                }
            } catch {
                isBusy = false
                Haptics.notify(.error)
                setLog(error.localizedDescription, tone: .error, autoClearSeconds: 8)
                completeLiveActivity(action: "wake", title: "Wake Failed", detail: error.localizedDescription, phase: "error")
            }
        }
    }

    func handleTileTap(_ action: PowerAction) {
        guard controlsEnabled else { return }

        if action.requiresArming && armedAction != action {
            armedAction = action
            Haptics.impact(.light)
            armResetWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.armedAction = nil
            }
            armResetWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.armDuration, execute: item)
            return
        }

        disarm()
        executePowerAction(action)
    }

    private func disarm() {
        armResetWorkItem?.cancel()
        armResetWorkItem = nil
        armedAction = nil
    }

    private func executePowerAction(_ action: PowerAction) {
        Haptics.impact(action.isDanger ? .heavy : .medium)
        isBusy = true
        setLog("Sending \(action.label.lowercased()) command...", tone: .pending)
        startLiveActivity(action: action.rawValue, title: "\(action.label)...", detail: "Sending command")

        Task {
            do {
                let res = try await sendAction(action.rawValue)
                isBusy = false
                if res.success {
                    if let last = res.lastAction { lastAction = last }
                    Haptics.notify(.success)
                    switch action {
                    case .lock:
                        let msg = res.message ?? "Workstation locked"
                        setLog(msg, tone: .success, autoClearSeconds: 6)
                        completeLiveActivity(action: "lock", title: "Locked", detail: msg, phase: "done")
                    case .sleep:
                        beginTransition(kind: "sleep", badgeText: "Sleeping...", initialLog: "PC entering sleep")
                    case .shutdown:
                        beginTransition(kind: "shutdown", badgeText: "Shutting Down...", initialLog: "PC shutting down")
                    case .reboot:
                        beginTransition(kind: "reboot", badgeText: "Rebooting...", initialLog: "PC rebooting")
                    }
                } else {
                    Haptics.notify(.error)
                    let msg = res.error ?? "Command failed"
                    setLog(msg, tone: .error, autoClearSeconds: 8)
                    completeLiveActivity(action: action.rawValue, title: "\(action.label) Failed", detail: msg, phase: "error")
                }
            } catch {
                isBusy = false
                Haptics.notify(.error)
                setLog(error.localizedDescription, tone: .error, autoClearSeconds: 8)
                completeLiveActivity(action: action.rawValue, title: "\(action.label) Failed", detail: error.localizedDescription, phase: "error")
            }
        }
    }

    private func beginTransition(kind: String, badgeText: String, initialLog: String) {
        cancelTransition()
        activeTransition = kind
        badgeState = .transitioning(badgeText)
        let startedAt = Date()
        setLog("\(initialLog) (0s)...", tone: .pending)
        updateLiveActivity(action: kind, title: badgeText, detail: initialLog)

        tickerTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                let elapsed = Int(Date().timeIntervalSince(startedAt))
                switch kind {
                case "wake":
                    self.setLog("Waiting for PC to come online (\(elapsed)s)...", tone: .pending)
                case "sleep":
                    self.setLog("PC entering sleep (\(elapsed)s)...", tone: .pending)
                case "shutdown":
                    self.setLog("PC shutting down (\(elapsed)s)...", tone: .pending)
                case "reboot":
                    self.setLog("PC rebooting, waiting to reconnect (\(elapsed)s)...", tone: .pending)
                default:
                    break
                }
            }
        }

        transitionTask = Task { [weak self] in
            guard let self else { return }
            var sawOfflineForReboot = false
            let maxWait: TimeInterval = (kind == "wake" || kind == "reboot") ? 120 : 60

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }

                let elapsed = Date().timeIntervalSince(startedAt)
                if elapsed > maxWait {
                    self.finishTransition()
                    self.setLog("Timed out waiting for PC state change.", tone: .error, autoClearSeconds: 8)
                    self.completeLiveActivity(action: kind, title: "Timed Out", detail: "No state change detected", phase: "error")
                    await self.checkStatus(showCheckingIfInitial: false)
                    return
                }

                guard let status = try? await self.fetchStatus(baseURL: self.serverURL, token: self.deviceToken) else {
                    continue
                }

                switch kind {
                case "wake":
                    if status.online {
                        self.finishTransition()
                        self.applyStatus(status)
                        Haptics.notify(.success)
                        self.setLog("PC is now online (\(Int(elapsed))s)", tone: .success, autoClearSeconds: 8)
                        self.completeLiveActivity(action: "wake", title: "Online", detail: "Ready in \(Int(elapsed))s", phase: "done")
                        return
                    }
                case "sleep":
                    if !status.online {
                        self.finishTransition()
                        self.applyStatus(status)
                        Haptics.notify(.success)
                        self.setLog("PC is now asleep (\(Int(elapsed))s)", tone: .success, autoClearSeconds: 8)
                        self.completeLiveActivity(action: "sleep", title: "Asleep", detail: "Done in \(Int(elapsed))s", phase: "done")
                        return
                    }
                case "shutdown":
                    if !status.online {
                        self.finishTransition()
                        self.applyStatus(status)
                        Haptics.notify(.success)
                        self.setLog("PC is now shut down (\(Int(elapsed))s)", tone: .success, autoClearSeconds: 8)
                        self.completeLiveActivity(action: "shutdown", title: "Shut Down", detail: "Done in \(Int(elapsed))s", phase: "done")
                        return
                    }
                case "reboot":
                    if !status.online {
                        sawOfflineForReboot = true
                    } else if sawOfflineForReboot && status.online {
                        self.finishTransition()
                        self.applyStatus(status)
                        Haptics.notify(.success)
                        self.setLog("PC reboot complete (\(Int(elapsed))s)", tone: .success, autoClearSeconds: 8)
                        self.completeLiveActivity(action: "reboot", title: "Online", detail: "Rebooted in \(Int(elapsed))s", phase: "done")
                        return
                    }
                default:
                    self.finishTransition()
                    return
                }
            }
        }
    }

    private func finishTransition() {
        tickerTimer?.invalidate()
        tickerTimer = nil
        transitionTask?.cancel()
        transitionTask = nil
        activeTransition = nil
    }

    private func cancelTransition() {
        finishTransition()
    }

    // MARK: - Live Activity / Dynamic Island

    private func startLiveActivity(action: String, title: String, detail: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // Dismiss any existing activity before starting a new one
        if let existing = currentActivity {
            Task {
                await existing.end(nil, dismissalPolicy: .immediate)
            }
            currentActivity = nil
        }

        let attributes = PowerActivityAttributes(hostName: SharedConfig.hostName)
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: title,
            detail: detail,
            phase: "active",
            startedAt: Date(),
            completedAt: nil
        )
        let content = ActivityContent(state: state, staleDate: nil)
        do {
            currentActivity = try Activity<PowerActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            currentActivity = nil
        }
    }

    private func updateLiveActivity(action: String, title: String, detail: String) {
        guard let activity = currentActivity else { return }
        let startedAt = activity.content.state.startedAt
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: title,
            detail: detail,
            phase: "active",
            startedAt: startedAt,
            completedAt: nil
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    private func cleanupStaleLiveActivities() {
        for activity in Activity<PowerActivityAttributes>.activities where activity.content.state.phase != "active" {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func completeLiveActivity(action: String, title: String, detail: String, phase: String) {
        guard let activity = currentActivity else { return }
        let startedAt = activity.content.state.startedAt
        let state = PowerActivityAttributes.ContentState(
            action: action,
            title: title,
            detail: detail,
            phase: phase,
            startedAt: startedAt,
            completedAt: Date()
        )
        currentActivity = nil
        Task {
            var bgTaskId: UIBackgroundTaskIdentifier = .invalid
            bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "PCPowerCompleteLiveActivity") {
                UIApplication.shared.endBackgroundTask(bgTaskId)
                bgTaskId = .invalid
            }
            defer {
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                }
            }
            let finalContent = ActivityContent(state: state, staleDate: nil)
            await activity.update(finalContent)
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            await activity.end(finalContent, dismissalPolicy: .immediate)
        }
    }

    private func setLog(_ text: String, tone: LogTone, autoClearSeconds: TimeInterval? = nil) {
        logClearWorkItem?.cancel()
        logClearWorkItem = nil
        logText = text
        logTone = tone

        if let delay = autoClearSeconds {
            let item = DispatchWorkItem { [weak self] in
                self?.clearLog()
            }
            logClearWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func clearLog() {
        logClearWorkItem?.cancel()
        logClearWorkItem = nil
        logText = ""
    }

    // MARK: - Networking

    private func normalizeURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !trimmed.contains("://") {
            trimmed = "https://\(trimmed)"
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    private func fetchStatus(baseURL: String, token: String) async throws -> StatusResponse {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(baseURL)/api/status?_t=\(ts)") else {
            throw APIError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(token, forHTTPHeaderField: "X-Device-Token")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.badResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
            throw APIError.unauthorized
        }
        if http.statusCode == 429 {
            throw APIError.rateLimited
        }
        guard (200...299).contains(http.statusCode) else {
            throw APIError.serverError(http.statusCode)
        }
        return try JSONDecoder().decode(StatusResponse.self, from: data)
    }

    private func sendAction(_ action: String) async throws -> ActionResponse {
        guard let url = URL(string: "\(serverURL)/api/action") else {
            throw APIError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(deviceToken, forHTTPHeaderField: "X-Device-Token")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["action": action])

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.badResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 404 {
            throw APIError.unauthorized
        }
        if http.statusCode == 429 {
            throw APIError.rateLimited
        }
        return try JSONDecoder().decode(ActionResponse.self, from: data)
    }

    func formattedLastAction() -> String {
        guard let last = lastAction else { return "—" }
        let date = Date(timeIntervalSince1970: last.timestamp)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let rel = formatter.localizedString(for: date, relativeTo: Date())
        return "\(last.action.uppercased()) · \(rel)"
    }
}

enum APIError: LocalizedError {
    case invalidURL
    case badResponse
    case unauthorized
    case rateLimited
    case serverError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server URL."
        case .badResponse: return "Invalid response from relay."
        case .unauthorized: return "Device token rejected by relay."
        case .rateLimited: return "Too many attempts. Locked out temporarily."
        case .serverError(let code): return "Relay error (HTTP \(code))."
        }
    }
}
