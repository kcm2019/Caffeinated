import Foundation

/// Parses human durations for the CLI and URL scheme:
/// "90" (seconds), "90s", "15m", "2h", "1h30m", "1.5h", "indefinite".
enum DurationParser {
    /// Returns seconds, or nil for indefinite/unparseable. Use
    /// `isIndefinite` to tell the two apart.
    static func parse(_ raw: String) -> TimeInterval? {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if text.isEmpty || isIndefinite(text) { return nil }
        if let plain = Double(text) {
            return plain > 0 ? plain : nil
        }
        var total: TimeInterval = 0
        var number = ""
        var sawUnit = false
        for ch in text {
            if ch.isNumber || ch == "." {
                number.append(ch)
            } else if ch == "h" || ch == "m" || ch == "s" {
                guard let value = Double(number) else { return nil }
                switch ch {
                case "h": total += value * 3600
                case "m": total += value * 60
                default: total += value
                }
                number = ""
                sawUnit = true
            } else if ch == " " {
                continue
            } else {
                return nil
            }
        }
        if !number.isEmpty { return nil }  // trailing bare number, e.g. "1h30"
        return (sawUnit && total > 0) ? total : nil
    }

    static func isIndefinite(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        return ["indefinite", "forever", "inf", "none"].contains(text)
    }

    /// True when the string is a valid duration or "indefinite".
    static func isValid(_ raw: String) -> Bool {
        isIndefinite(raw) || parse(raw) != nil
    }
}
