import ActivityKit
import Foundation

struct PowerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var action: String      // wake, lock, sleep, reboot, shutdown
        var title: String       // e.g. "Waking...", "Online", "Locked", "Asleep", "Shut Down"
        var detail: String      // e.g. "Waiting for PC", "PC is online"
        var phase: String       // "active" | "done" | "error"
        var startedAt: Date
        var completedAt: Date?

        var isActive: Bool { phase == "active" }
        var isDone: Bool { phase == "done" }
        var isError: Bool { phase == "error" }

        var symbolName: String {
            if isDone { return "checkmark" }
            if isError { return "exclamationmark.triangle.fill" }
            switch action {
            case "wake": return "bolt.fill"
            case "lock": return "lock.fill"
            case "sleep": return "moon.fill"
            case "reboot": return "arrow.clockwise"
            case "shutdown": return "power"
            default: return "desktopcomputer"
            }
        }
    }

    var hostName: String
}
