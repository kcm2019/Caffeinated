import Foundation
import Combine

/// UserDefaults-backed settings. One shared instance; SwiftUI observes it.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // MARK: Session defaults

    /// Default session length in minutes; 0 = indefinite.
    @Published var defaultDurationMinutes: Int {
        didSet { defaults.set(defaultDurationMinutes, forKey: Keys.defaultDuration) }
    }

    @Published var defaultMode: AwakeMode {
        didSet { defaults.set(defaultMode.rawValue, forKey: Keys.defaultMode) }
    }

    @Published var activateOnLaunch: Bool {
        didSet { defaults.set(activateOnLaunch, forKey: Keys.activateOnLaunch) }
    }

    @Published var showCountdownInMenuBar: Bool {
        didSet { defaults.set(showCountdownInMenuBar, forKey: Keys.showCountdown) }
    }

    @Published var notifyOnExpiry: Bool {
        didSet { defaults.set(notifyOnExpiry, forKey: Keys.notifyOnExpiry) }
    }

    // MARK: Battery guardrails

    /// Stop the session at or below this battery %. 0 = disabled.
    @Published var batteryCutoffPercent: Int {
        didSet { defaults.set(batteryCutoffPercent, forKey: Keys.batteryCutoff) }
    }

    /// Pause sessions while on battery power.
    @Published var acPowerOnly: Bool {
        didSet { defaults.set(acPowerOnly, forKey: Keys.acPowerOnly) }
    }

    // MARK: Closed-lid (extra A)

    /// Engage closed-lid mode automatically with every session.
    @Published var closedLidWithSessions: Bool {
        didSet { defaults.set(closedLidWithSessions, forKey: Keys.closedLidWithSessions) }
    }

    // MARK: Triggers (extra B)

    @Published var triggersEnabled: Bool {
        didSet { defaults.set(triggersEnabled, forKey: Keys.triggersEnabled) }
    }

    /// Bundle IDs; a running app from this list starts a session.
    @Published var triggerAppBundleIDs: [String] {
        didSet { defaults.set(triggerAppBundleIDs, forKey: Keys.triggerApps) }
    }

    /// Process names (exact, as in `ps -o comm=` basename).
    @Published var triggerProcessNames: [String] {
        didSet { defaults.set(triggerProcessNames, forKey: Keys.triggerProcesses) }
    }

    @Published var triggerOnACPower: Bool {
        didSet { defaults.set(triggerOnACPower, forKey: Keys.triggerOnAC) }
    }

    @Published var triggerOnExternalDisplay: Bool {
        didSet { defaults.set(triggerOnExternalDisplay, forKey: Keys.triggerOnDisplay) }
    }

    @Published var triggerScheduleEnabled: Bool {
        didSet { defaults.set(triggerScheduleEnabled, forKey: Keys.triggerSchedule) }
    }

    /// Schedule window, hours 0-23. End <= start means overnight window.
    @Published var triggerScheduleStartHour: Int {
        didSet { defaults.set(triggerScheduleStartHour, forKey: Keys.scheduleStart) }
    }

    @Published var triggerScheduleEndHour: Int {
        didSet { defaults.set(triggerScheduleEndHour, forKey: Keys.scheduleEnd) }
    }

    /// Weekdays the schedule applies to (1 = Sunday ... 7 = Saturday).
    @Published var triggerScheduleWeekdays: [Int] {
        didSet { defaults.set(triggerScheduleWeekdays, forKey: Keys.scheduleWeekdays) }
    }

    // MARK: Hotkey

    /// Carbon key code; -1 = unset.
    @Published var hotkeyKeyCode: Int {
        didSet { defaults.set(hotkeyKeyCode, forKey: Keys.hotkeyKeyCode) }
    }

    /// Carbon modifier mask (cmdKey/optionKey/controlKey/shiftKey bits).
    @Published var hotkeyModifiers: Int {
        didSet { defaults.set(hotkeyModifiers, forKey: Keys.hotkeyModifiers) }
    }

    @Published var hotkeyDisplay: String {
        didSet { defaults.set(hotkeyDisplay, forKey: Keys.hotkeyDisplay) }
    }

    private enum Keys {
        static let defaultDuration = "defaultDurationMinutes"
        static let defaultMode = "defaultMode"
        static let activateOnLaunch = "activateOnLaunch"
        static let showCountdown = "showCountdownInMenuBar"
        static let notifyOnExpiry = "notifyOnExpiry"
        static let batteryCutoff = "batteryCutoffPercent"
        static let acPowerOnly = "acPowerOnly"
        static let closedLidWithSessions = "closedLidWithSessions"
        static let triggersEnabled = "triggersEnabled"
        static let triggerApps = "triggerAppBundleIDs"
        static let triggerProcesses = "triggerProcessNames"
        static let triggerOnAC = "triggerOnACPower"
        static let triggerOnDisplay = "triggerOnExternalDisplay"
        static let triggerSchedule = "triggerScheduleEnabled"
        static let scheduleStart = "triggerScheduleStartHour"
        static let scheduleEnd = "triggerScheduleEndHour"
        static let scheduleWeekdays = "triggerScheduleWeekdays"
        static let hotkeyKeyCode = "hotkeyKeyCode"
        static let hotkeyModifiers = "hotkeyModifiers"
        static let hotkeyDisplay = "hotkeyDisplay"
    }

    private init() {
        defaults.register(defaults: [
            Keys.defaultDuration: 0,               // indefinite
            Keys.defaultMode: AwakeMode.displayAndSystem.rawValue,
            Keys.activateOnLaunch: false,
            Keys.showCountdown: true,
            Keys.notifyOnExpiry: true,
            Keys.batteryCutoff: 20,
            Keys.acPowerOnly: false,
            Keys.closedLidWithSessions: false,
            Keys.triggersEnabled: true,
            Keys.triggerOnAC: false,
            Keys.triggerOnDisplay: false,
            Keys.triggerSchedule: false,
            Keys.scheduleStart: 9,
            Keys.scheduleEnd: 17,
            Keys.scheduleWeekdays: [2, 3, 4, 5, 6],  // Mon-Fri
            Keys.hotkeyKeyCode: -1,
            Keys.hotkeyModifiers: 0,
            Keys.hotkeyDisplay: "",
        ])
        defaultDurationMinutes = defaults.integer(forKey: Keys.defaultDuration)
        defaultMode = AwakeMode(
            rawValue: defaults.string(forKey: Keys.defaultMode) ?? "")
            ?? .displayAndSystem
        activateOnLaunch = defaults.bool(forKey: Keys.activateOnLaunch)
        showCountdownInMenuBar = defaults.bool(forKey: Keys.showCountdown)
        notifyOnExpiry = defaults.bool(forKey: Keys.notifyOnExpiry)
        batteryCutoffPercent = defaults.integer(forKey: Keys.batteryCutoff)
        acPowerOnly = defaults.bool(forKey: Keys.acPowerOnly)
        closedLidWithSessions = defaults.bool(forKey: Keys.closedLidWithSessions)
        triggersEnabled = defaults.bool(forKey: Keys.triggersEnabled)
        triggerAppBundleIDs =
            defaults.stringArray(forKey: Keys.triggerApps) ?? []
        triggerProcessNames =
            defaults.stringArray(forKey: Keys.triggerProcesses) ?? []
        triggerOnACPower = defaults.bool(forKey: Keys.triggerOnAC)
        triggerOnExternalDisplay = defaults.bool(forKey: Keys.triggerOnDisplay)
        triggerScheduleEnabled = defaults.bool(forKey: Keys.triggerSchedule)
        triggerScheduleStartHour = defaults.integer(forKey: Keys.scheduleStart)
        triggerScheduleEndHour = defaults.integer(forKey: Keys.scheduleEnd)
        triggerScheduleWeekdays =
            (defaults.array(forKey: Keys.scheduleWeekdays) as? [Int])
            ?? [2, 3, 4, 5, 6]
        hotkeyKeyCode = defaults.integer(forKey: Keys.hotkeyKeyCode)
        hotkeyModifiers = defaults.integer(forKey: Keys.hotkeyModifiers)
        hotkeyDisplay = defaults.string(forKey: Keys.hotkeyDisplay) ?? ""
    }

    /// Default session length as seconds; nil = indefinite.
    var defaultDuration: TimeInterval? {
        defaultDurationMinutes > 0
            ? TimeInterval(defaultDurationMinutes * 60) : nil
    }
}
