import Foundation

/// What a session holds awake.
enum AwakeMode: String, Codable, CaseIterable {
    /// Display + system: screen stays lit, no dimming, screen saver and
    /// idle lock never trigger.
    case displayAndSystem
    /// System only: Mac keeps working; display sleeps and locks normally.
    case systemOnly

    var label: String {
        switch self {
        case .displayAndSystem: return "Display + System"
        case .systemOnly: return "System Only"
        }
    }
}

/// Who started a session. Recorded in history.
enum SessionSource: String, Codable {
    case manual
    case trigger
    case cli
    case url
    case shortcut
    case launch

    var label: String {
        switch self {
        case .manual: return "Manual"
        case .trigger: return "Trigger"
        case .cli: return "CLI"
        case .url: return "URL"
        case .shortcut: return "Shortcut"
        case .launch: return "Launch"
        }
    }
}

/// Why a session ended. Recorded in history.
enum SessionEndReason: String, Codable {
    case manual
    case expired
    case batteryCutoff
    case triggerEnded
    case quit
    case replaced

    var label: String {
        switch self {
        case .manual: return "Turned off"
        case .expired: return "Expired"
        case .batteryCutoff: return "Battery cutoff"
        case .triggerEnded: return "Trigger ended"
        case .quit: return "App quit"
        case .replaced: return "Replaced"
        }
    }
}

/// One completed (or in-progress) keep-awake session.
struct SessionRecord: Codable, Identifiable {
    var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var mode: AwakeMode
    var source: SessionSource
    var endReason: SessionEndReason?
    var closedLid: Bool

    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }
}

/// Snapshot the app writes for the CLI `status` command.
struct StatusSnapshot: Codable {
    var isOn: Bool
    var mode: String?
    var source: String?
    var startedAt: Date?
    var expiresAt: Date?
    var closedLidActive: Bool
    var updatedAt: Date
}

/// Shared on-disk locations (Application Support/Caffeinated).
enum AppPaths {
    static var supportDirectory: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Caffeinated", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var historyFile: URL {
        supportDirectory.appendingPathComponent("history.json")
    }

    static var statusFile: URL {
        supportDirectory.appendingPathComponent("status.json")
    }

    static var closedLidHeartbeatFile: URL {
        supportDirectory.appendingPathComponent("closed-lid-heartbeat")
    }

    static var closedLidWatchdogPIDFile: URL {
        supportDirectory.appendingPathComponent("closed-lid-watchdog.pid")
    }
}

/// Human-readable duration, e.g. "1h 05m", "12m", "45s".
func formatDuration(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded()))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 { return String(format: "%dh %02dm", h, m) }
    if m > 0 { return "\(m)m" }
    return "\(s)s"
}

/// Compact countdown for the menu bar, e.g. "1:05", "12m".
func formatCountdown(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded(.up)))
    let h = total / 3600
    let m = (total % 3600) / 60
    if h > 0 { return String(format: "%d:%02d", h, m) }
    if m > 0 { return "\(m)m" }
    return "\(total)s"
}
