import Foundation
import AppKit

/// Trigger evaluation (extra B). Pure-ish: given settings and a moment,
/// returns the names of the triggers currently active.
enum Triggers {
    static func activeTriggerNames(
        settings: AppSettings = .shared, now: Date = Date()
    ) -> [String] {
        guard settings.triggersEnabled else { return [] }
        var active: [String] = []

        // App running (by bundle ID).
        if !settings.triggerAppBundleIDs.isEmpty {
            let running = Set(
                NSWorkspace.shared.runningApplications.compactMap {
                    $0.bundleIdentifier
                })
            for bundleID in settings.triggerAppBundleIDs
            where running.contains(bundleID) {
                let name = NSWorkspace.shared.runningApplications
                    .first { $0.bundleIdentifier == bundleID }?
                    .localizedName ?? bundleID
                active.append("\(name) running")
            }
        }

        // Process exists (by exact executable basename).
        if !settings.triggerProcessNames.isEmpty {
            let processes = runningProcessNames()
            for name in settings.triggerProcessNames
            where processes.contains(name) {
                active.append("process \(name)")
            }
        }

        if settings.triggerOnACPower, PowerSource.current().isOnACPower {
            active.append("AC power")
        }

        if settings.triggerOnExternalDisplay, hasExternalDisplay() {
            active.append("external display")
        }

        if settings.triggerScheduleEnabled,
           scheduleIsActive(settings: settings, now: now) {
            active.append("schedule")
        }

        return active
    }

    /// Schedule window check. End hour <= start hour = overnight window
    /// (e.g. 22 -> 6). Weekday is checked against the window's start day
    /// for the after-midnight part.
    static func scheduleIsActive(
        startHour: Int, endHour: Int, weekdays: [Int], now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        let hour = calendar.component(.hour, from: now)
        let weekday = calendar.component(.weekday, from: now)
        if startHour == endHour {
            return weekdays.contains(weekday)
        }
        if startHour < endHour {
            return weekdays.contains(weekday)
                && hour >= startHour && hour < endHour
        }
        // Overnight: evening part belongs to today, morning part to
        // yesterday's window.
        if hour >= startHour {
            return weekdays.contains(weekday)
        }
        if hour < endHour {
            let yesterday = weekday == 1 ? 7 : weekday - 1
            return weekdays.contains(yesterday)
        }
        return false
    }

    static func scheduleIsActive(settings: AppSettings, now: Date) -> Bool {
        scheduleIsActive(
            startHour: settings.triggerScheduleStartHour,
            endHour: settings.triggerScheduleEndHour,
            weekdays: settings.triggerScheduleWeekdays,
            now: now)
    }

    static func hasExternalDisplay() -> Bool {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0
        else { return false }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success
        else { return false }
        return displays.prefix(Int(count)).contains {
            CGDisplayIsBuiltin($0) == 0
        }
    }

    /// Basenames of all running processes, via `ps`. Only called when
    /// process triggers are configured, on the engine's 15s tick.
    static func runningProcessNames() -> Set<String> {
        let result = ClosedLid.run("/bin/ps", ["-axo", "comm="])
        guard result.status == 0 else { return [] }
        var names = Set<String>()
        for line in result.output.split(separator: "\n") {
            let path = line.trimmingCharacters(in: .whitespaces)
            if !path.isEmpty {
                names.insert((path as NSString).lastPathComponent)
            }
        }
        return names
    }
}
