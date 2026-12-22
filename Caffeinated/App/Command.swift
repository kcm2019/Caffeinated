import Foundation
import AppKit

/// A parsed control command, shared by the CLI, the `caffeinated://`
/// URL scheme, and Shortcuts intents (extra D).
enum Command {
    case start(duration: TimeInterval?, mode: AwakeMode?, closedLid: Bool?)
    case stop
    case toggle
    case status
    case history

    /// Parse CLI arguments (excluding argv[0]).
    ///   on [duration] [--system-only] [--closed-lid]
    ///   off | toggle | status | history
    /// Durations: 90, 90s, 15m, 2h, 1h30m, indefinite.
    static func parse(arguments: [String]) -> Command? {
        guard let verb = arguments.first?.lowercased() else { return nil }
        let rest = Array(arguments.dropFirst())
        switch verb {
        case "on", "start":
            var duration: TimeInterval? = nil
            var durationSeen = false
            var mode: AwakeMode? = nil
            var closedLid: Bool? = nil
            for arg in rest {
                switch arg {
                case "--system-only":
                    mode = .systemOnly
                case "--display":
                    mode = .displayAndSystem
                case "--closed-lid":
                    closedLid = true
                case "--no-closed-lid":
                    closedLid = false
                default:
                    guard DurationParser.isValid(arg) else { return nil }
                    duration = DurationParser.parse(arg)
                    durationSeen = true
                }
            }
            _ = durationSeen
            return .start(duration: duration, mode: mode, closedLid: closedLid)
        case "off", "stop":
            return .stop
        case "toggle":
            return .toggle
        case "status":
            return .status
        case "history":
            return .history
        default:
            return nil
        }
    }

    /// Parse `caffeinated://start?duration=2h&mode=system&closedLid=1`,
    /// `caffeinated://stop`, `caffeinated://toggle`.
    static func parse(url: URL) -> Command? {
        guard url.scheme == "caffeinated" else { return nil }
        let action = (url.host ?? "").lowercased()
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems ?? []
        func value(_ name: String) -> String? {
            query.first { $0.name == name }?.value
        }
        switch action {
        case "start", "on":
            var duration: TimeInterval? = nil
            if let raw = value("duration") {
                guard DurationParser.isValid(raw) else { return nil }
                duration = DurationParser.parse(raw)
            }
            var mode: AwakeMode? = nil
            if let rawMode = value("mode") {
                mode = (rawMode == "system") ? .systemOnly : .displayAndSystem
            }
            var closedLid: Bool? = nil
            if let raw = value("closedLid") {
                closedLid = ["1", "true", "yes"].contains(raw.lowercased())
            }
            return .start(duration: duration, mode: mode, closedLid: closedLid)
        case "stop", "off":
            return .stop
        case "toggle":
            return .toggle
        default:
            return nil
        }
    }

    /// URL form, used by the CLI to reach the running app (launching it
    /// if needed).
    var url: URL? {
        var components = URLComponents()
        components.scheme = "caffeinated"
        switch self {
        case .start(let duration, let mode, let closedLid):
            components.host = "start"
            var items: [URLQueryItem] = []
            if let duration = duration {
                items.append(URLQueryItem(
                    name: "duration", value: "\(Int(duration))s"))
            }
            if let mode = mode {
                items.append(URLQueryItem(
                    name: "mode",
                    value: mode == .systemOnly ? "system" : "display"))
            }
            if let closedLid = closedLid {
                items.append(URLQueryItem(
                    name: "closedLid", value: closedLid ? "1" : "0"))
            }
            components.queryItems = items.isEmpty ? nil : items
        case .stop:
            components.host = "stop"
        case .toggle:
            components.host = "toggle"
        case .status, .history:
            return nil
        }
        return components.url
    }

    /// Execute against the engine (in-app path).
    func execute(source: SessionSource) {
        let engine = AwakeEngine.shared
        switch self {
        case .start(let duration, let mode, let closedLid):
            engine.startSession(
                duration: duration,
                mode: mode ?? AppSettings.shared.defaultMode,
                source: source,
                closedLid: closedLid)
        case .stop:
            engine.stopSession()
        case .toggle:
            engine.toggle()
        case .status, .history:
            break
        }
    }
}

/// CLI entry point. The app binary doubles as the `caffeinated` command
/// when invoked with a verb (see README for the symlink install).
enum CLI {
    static let verbs = ["on", "start", "off", "stop", "toggle",
                        "status", "history", "help", "--help", "-h"]

    static func isCLIInvocation(arguments: [String]) -> Bool {
        guard let first = arguments.first?.lowercased() else { return false }
        return verbs.contains(first)
    }

    static func run(arguments: [String]) -> Int32 {
        if let first = arguments.first,
           ["help", "--help", "-h"].contains(first.lowercased()) {
            print(usage)
            return 0
        }
        guard let command = Command.parse(arguments: arguments) else {
            FileHandle.standardError.write(
                Data("caffeinated: unrecognized command\n\n\(usage)\n".utf8))
            return 2
        }
        switch command {
        case .status:
            print(statusText())
            return 0
        case .history:
            print(historyText())
            return 0
        default:
            guard let url = command.url else { return 2 }
            NSWorkspace.shared.open(url)
            print("Caffeinated: \(describe(command))")
            return 0
        }
    }

    static let usage = """
    Usage: caffeinated <command> [options]

      on [duration] [--system-only] [--closed-lid]
          Start a keep-awake session. Duration: 90, 90s, 15m, 2h,
          1h30m, indefinite (default).
      off         End the session (suppresses triggers until they clear)
      toggle      Toggle with your default session settings
      status      Show current state
      history     Show recent sessions and totals
    """

    private static func describe(_ command: Command) -> String {
        switch command {
        case .start(let duration, _, _):
            if let duration = duration {
                return "on for \(formatDuration(duration))"
            }
            return "on (indefinite)"
        case .stop: return "off"
        case .toggle: return "toggled"
        case .status: return "status"
        case .history: return "history"
        }
    }

    private static func statusText() -> String {
        guard let data = try? Data(contentsOf: AppPaths.statusFile) else {
            return "Caffeinated is not running (no status file)."
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(StatusSnapshot.self, from: data)
        else {
            return "Caffeinated status unavailable."
        }
        // The app rewrites this on every change and tick; treat a stale
        // snapshot as "not running".
        if Date().timeIntervalSince(snapshot.updatedAt) > 120 {
            return "Caffeinated is not running (stale status)."
        }
        guard snapshot.isOn else { return "Off" }
        var parts = ["On"]
        if let mode = snapshot.mode,
           let parsed = AwakeMode(rawValue: mode) {
            parts.append(parsed.label)
        }
        if let expiresAt = snapshot.expiresAt {
            parts.append(
                "\(formatDuration(expiresAt.timeIntervalSinceNow)) left")
        } else {
            parts.append("indefinite")
        }
        if snapshot.closedLidActive { parts.append("closed-lid") }
        return parts.joined(separator: " · ")
    }

    private static func historyText() -> String {
        guard let data = try? Data(contentsOf: AppPaths.historyFile) else {
            return "No sessions recorded yet."
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let records = try? decoder.decode([SessionRecord].self, from: data),
              !records.isEmpty
        else {
            return "No sessions recorded yet."
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        var lines = records.suffix(10).map { record in
            "\(formatter.string(from: record.startedAt))  "
                + "\(formatDuration(record.duration))  "
                + "\(record.mode.label)  \(record.source.label)"
                + (record.closedLid ? "  closed-lid" : "")
        }
        let total = records.reduce(0) { $0 + $1.duration }
        lines.append("Total: \(formatDuration(total)) across \(records.count) sessions")
        return lines.joined(separator: "\n")
    }
}
