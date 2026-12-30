import Foundation

struct LastAction: Codable, Equatable {
    let action: String
    let timestamp: Double
}

struct StatusResponse: Codable {
    let online: Bool
    let rdpReady: Bool?
    let powerState: String?
    let latency: Double?
    let targetIP: String?
    let targetMAC: String?
    let lastAction: LastAction?

    enum CodingKeys: String, CodingKey {
        case online
        case rdpReady = "rdp_ready"
        case powerState = "power_state"
        case latency
        case targetIP = "target_ip"
        case targetMAC = "target_mac"
        case lastAction = "last_action"
    }
}

struct ActionResponse: Codable {
    let success: Bool
    let message: String?
    let error: String?
    let lastAction: LastAction?

    enum CodingKeys: String, CodingKey {
        case success
        case message
        case error
        case lastAction = "last_action"
    }
}

enum PowerAction: String, CaseIterable, Identifiable {
    case lock
    case sleep
    case reboot
    case shutdown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lock: return "Lock"
        case .sleep: return "Sleep"
        case .reboot: return "Reboot"
        case .shutdown: return "Shutdown"
        }
    }

    var confirmLabel: String {
        switch self {
        case .lock: return "Lock"
        case .sleep: return "Confirm Sleep?"
        case .reboot: return "Confirm Reboot?"
        case .shutdown: return "Confirm Off?"
        }
    }

    var systemImage: String {
        switch self {
        case .lock: return "lock"
        case .sleep: return "moon"
        case .reboot: return "arrow.clockwise"
        case .shutdown: return "power"
        }
    }

    var requiresArming: Bool {
        switch self {
        case .lock: return false
        case .sleep, .reboot, .shutdown: return true
        }
    }

    var isDanger: Bool {
        self == .shutdown
    }

    var isWarning: Bool {
        self == .sleep || self == .reboot
    }
}

enum LogTone {
    case info
    case pending
    case success
    case error
}

enum BadgeState: Equatable {
    case checking
    case online
    case offline(String)
    case transitioning(String)
    case unreachable
}
