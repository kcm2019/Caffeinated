import Foundation
import AppKit
import Combine
import IOKit.pwr_mgt
import UserNotifications

/// The keep-awake state machine.
///
/// Effective state = manual session OR active trigger (unless triggers
/// were manually suppressed). Assertions are held only while effective
/// and not paused by battery/AC guardrails. The UI always reflects the
/// verified assertion state: if creation fails, `lastError` is set and
/// the session does not pretend to be on.
final class AwakeEngine: ObservableObject {
    static let shared = AwakeEngine()

    struct ManualSession {
        var mode: AwakeMode
        var source: SessionSource
        var startedAt: Date
        var expiresAt: Date?   // nil = indefinite
        var closedLid: Bool
    }

    @Published private(set) var manualSession: ManualSession?
    @Published private(set) var activeTriggerNames: [String] = []
    @Published private(set) var triggersSuppressed = false
    @Published private(set) var isPaused = false
    @Published private(set) var pauseReason: String?
    @Published private(set) var assertionsHeld = false
    @Published private(set) var closedLidActive = false
    @Published private(set) var lastError: String?
    @Published private(set) var power = PowerSource.current()
    /// Ticks every second while on, for countdowns.
    @Published private(set) var now = Date()

    /// Called after any state change (menu icon refresh).
    var onStateChange: (() -> Void)?

    private var displayAssertionID: IOPMAssertionID = 0
    private var systemAssertionID: IOPMAssertionID = 0
    private var tickTimer: Timer?
    private var tickCount = 0
    private var effectiveStartedAt: Date?
    private var effectiveSource: SessionSource = .manual
    private var closedLidOverride: Bool?
    private var batterySuppression = false

    private let settings = AppSettings.shared
    private let defaults = UserDefaults.standard

    private enum PersistKeys {
        static let mode = "persistedSessionMode"
        static let source = "persistedSessionSource"
        static let startedAt = "persistedSessionStartedAt"
        static let expiresAt = "persistedSessionExpiresAt"
        static let closedLid = "persistedSessionClosedLid"
    }

    private init() {}

    // MARK: Derived state

    var triggerSessionActive: Bool {
        !activeTriggerNames.isEmpty && !triggersSuppressed
            && !batterySuppression
    }

    var isOn: Bool { manualSession != nil || triggerSessionActive }

    var effectiveMode: AwakeMode {
        manualSession?.mode ?? settings.defaultMode
    }

    var expiresAt: Date? { manualSession?.expiresAt }

    var timeRemaining: TimeInterval? {
        guard let expiresAt = expiresAt else { return nil }
        return max(0, expiresAt.timeIntervalSince(now))
    }

    var statusLine: String {
        if let lastError = lastError, !assertionsHeld {
            return "Error: \(lastError)"
        }
        if isPaused {
            return "Paused — \(pauseReason ?? "guardrail")"
        }
        guard isOn else { return "Off" }
        var parts = ["On — \(effectiveMode.label)"]
        if let remaining = timeRemaining {
            parts.append("\(formatDuration(remaining)) left")
        } else if manualSession != nil {
            parts.append("indefinite")
        }
        if manualSession == nil, !activeTriggerNames.isEmpty {
            parts.append("trigger: \(activeTriggerNames.joined(separator: ", "))")
        }
        if closedLidActive { parts.append("closed-lid") }
        return parts.joined(separator: " · ")
    }

    // MARK: Lifecycle

    func start() {
        restorePersistedSession()
        if manualSession == nil, settings.activateOnLaunch {
            startSession(duration: settings.defaultDuration,
                         mode: settings.defaultMode,
                         source: .launch, closedLid: nil)
        }
        power = PowerSource.current()
        evaluateTriggers()
        checkGuardrails()
        reconcile(reason: .manual)
        startTicking()
        observeWorkspace()
    }

    func shutdown() {
        endEffectivePeriod(reason: .quit)
        releaseAssertions()
        if closedLidActive {
            _ = try? ClosedLid.setSleepDisabled(false)
            ClosedLid.stopWatchdog()
            closedLidActive = false
        }
        writeStatusSnapshot()
    }

    // MARK: Session control

    func startSession(duration: TimeInterval?, mode: AwakeMode,
                      source: SessionSource, closedLid: Bool?) {
        let wasOn = isOn
        manualSession = ManualSession(
            mode: mode,
            source: source,
            startedAt: Date(),
            expiresAt: duration.map { Date().addingTimeInterval($0) },
            closedLid: closedLid ?? closedLidOverride ?? settings.closedLidWithSessions)
        triggersSuppressed = false
        batterySuppression = false
        lastError = nil
        if !wasOn {
            effectiveStartedAt = Date()
            effectiveSource = source
        }
        persistSession()
        reconcile(reason: .manual)
    }

    /// Turn everything off. If triggers are active they stay suppressed
    /// until they all go inactive, so "off" means off.
    func stopSession(reason: SessionEndReason = .manual) {
        let wasOn = isOn
        manualSession = nil
        closedLidOverride = nil
        if !activeTriggerNames.isEmpty {
            triggersSuppressed = true
        }
        clearPersistedSession()
        if wasOn {
            endEffectivePeriod(reason: reason)
        }
        reconcile(reason: reason)
    }

    func toggle() {
        if isOn {
            stopSession()
        } else {
            startSession(duration: settings.defaultDuration,
                         mode: settings.defaultMode,
                         source: .manual, closedLid: nil)
        }
    }

    func extendSession(byMinutes minutes: Int) {
        guard var session = manualSession else {
            startSession(duration: TimeInterval(minutes * 60),
                         mode: settings.defaultMode,
                         source: .manual, closedLid: nil)
            return
        }
        let base = max(session.expiresAt ?? Date(), Date())
        session.expiresAt = base.addingTimeInterval(TimeInterval(minutes * 60))
        manualSession = session
        persistSession()
        reconcile(reason: .manual)
    }

    func setMode(_ mode: AwakeMode) {
        if var session = manualSession {
            session.mode = mode
            manualSession = session
            persistSession()
        } else {
            settings.defaultMode = mode
        }
        reconcile(reason: .manual)
    }

    /// Closed-lid for the current effective session (manual or trigger).
    func setClosedLid(_ enabled: Bool) {
        if var session = manualSession {
            session.closedLid = enabled
            manualSession = session
            persistSession()
        } else {
            closedLidOverride = enabled
        }
        lastError = nil
        reconcile(reason: .manual)
    }

    var closedLidRequested: Bool {
        if let session = manualSession { return session.closedLid }
        if let override = closedLidOverride { return override }
        return settings.closedLidWithSessions
    }

    // MARK: Tick

    private func startTicking() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func tick() {
        now = Date()
        tickCount += 1

        // Expiry.
        if let session = manualSession, let expiresAt = session.expiresAt,
           now >= expiresAt {
            manualSession = nil
            clearPersistedSession()
            if !triggerSessionActive {
                endEffectivePeriod(reason: .expired)
            }
            if settings.notifyOnExpiry {
                notify(title: "Caffeinated session ended",
                       body: "Your keep-awake session expired.")
            }
            reconcile(reason: .expired)
            return
        }

        // Every 15s: power, triggers, guardrails, heartbeat.
        if tickCount % 15 == 0 {
            power = PowerSource.current()
            evaluateTriggers()
            checkGuardrails()
            if closedLidActive {
                ClosedLid.touchHeartbeat()
            }
            reconcile(reason: .manual)
        }
        onStateChange?()
    }

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                self?.evaluateTriggers()
                self?.reconcile(reason: .manual)
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.evaluateTriggers()
            self?.reconcile(reason: .manual)
        }
    }

    // MARK: Triggers & guardrails

    func evaluateTriggers() {
        let names = Triggers.activeTriggerNames(settings: settings)
        let wasTriggerActive = triggerSessionActive
        activeTriggerNames = names
        if names.isEmpty {
            // Suppression lifts once every trigger has gone inactive.
            triggersSuppressed = false
            closedLidOverride = nil
        }
        if !wasTriggerActive, triggerSessionActive, manualSession == nil {
            effectiveStartedAt = Date()
            effectiveSource = .trigger
        }
        if wasTriggerActive, !triggerSessionActive, manualSession == nil {
            endEffectivePeriod(reason: .triggerEnded)
        }
    }

    private func checkGuardrails() {
        // Battery cutoff: end manual session, suppress triggers until
        // charging or back above cutoff + 5.
        let cutoff = settings.batteryCutoffPercent
        if cutoff > 0, !power.isOnACPower,
           let pct = power.batteryPercent, pct <= cutoff {
            if manualSession != nil {
                manualSession = nil
                clearPersistedSession()
                if !triggerSessionActive {
                    endEffectivePeriod(reason: .batteryCutoff)
                }
                notify(title: "Caffeinated stopped",
                       body: "Battery at \(pct)% (cutoff \(cutoff)%).")
            }
            if !batterySuppression, triggerSessionActive {
                endEffectivePeriod(reason: .batteryCutoff)
            }
            batterySuppression = true
        } else if power.isOnACPower
            || (power.batteryPercent ?? 100) > cutoff + 5 {
            batterySuppression = false
        }

        // AC-only pause.
        if settings.acPowerOnly, !power.isOnACPower, isOn {
            isPaused = true
            pauseReason = "on battery (AC only)"
        } else {
            isPaused = false
            pauseReason = nil
        }
    }

    // MARK: Reconcile desired vs actual

    private func reconcile(reason: SessionEndReason) {
        let wantAssertions = isOn && !isPaused
        if wantAssertions {
            holdAssertions(mode: effectiveMode)
        } else {
            releaseAssertions()
        }

        let wantClosedLid = wantAssertions && closedLidRequested
        if wantClosedLid, !closedLidActive {
            do {
                try ClosedLid.setSleepDisabled(true)
                ClosedLid.startWatchdog()
                closedLidActive = true
            } catch {
                closedLidActive = false
                lastError = error.localizedDescription
            }
        } else if !wantClosedLid, closedLidActive {
            _ = try? ClosedLid.setSleepDisabled(false)
            ClosedLid.stopWatchdog()
            closedLidActive = false
        }

        writeStatusSnapshot()
        onStateChange?()
    }

    private func holdAssertions(mode: AwakeMode) {
        // Release first if the mode changed under us.
        let wantDisplay = (mode == .displayAndSystem)
        if assertionsHeld,
           (displayAssertionID != 0) == wantDisplay,
           systemAssertionID != 0 {
            return
        }
        releaseAssertions()

        var failures: [String] = []

        var systemID: IOPMAssertionID = 0
        let systemResult = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Caffeinated: keeping system awake" as CFString,
            &systemID)
        if systemResult == kIOReturnSuccess {
            systemAssertionID = systemID
        } else {
            failures.append("system assertion failed (\(systemResult))")
        }

        if wantDisplay {
            var displayID: IOPMAssertionID = 0
            let displayResult = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Caffeinated: keeping display and system awake" as CFString,
                &displayID)
            if displayResult == kIOReturnSuccess {
                displayAssertionID = displayID
            } else {
                failures.append("display assertion failed (\(displayResult))")
            }
        }

        assertionsHeld = systemAssertionID != 0
            && (!wantDisplay || displayAssertionID != 0)
        lastError = failures.isEmpty ? nil : failures.joined(separator: "; ")
    }

    private func releaseAssertions() {
        if displayAssertionID != 0 {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
        }
        if systemAssertionID != 0 {
            IOPMAssertionRelease(systemAssertionID)
            systemAssertionID = 0
        }
        assertionsHeld = false
    }

    // MARK: History

    private func endEffectivePeriod(reason: SessionEndReason) {
        guard let startedAt = effectiveStartedAt else { return }
        let record = SessionRecord(
            id: UUID(),
            startedAt: startedAt,
            endedAt: Date(),
            mode: effectiveMode,
            source: effectiveSource,
            endReason: reason,
            closedLid: closedLidActive)
        // Ignore sub-5-second blips (accidental toggles).
        if record.duration >= 5 {
            HistoryStore.shared.append(record)
        }
        effectiveStartedAt = nil
    }

    // MARK: Persistence

    private func persistSession() {
        guard let session = manualSession else {
            clearPersistedSession()
            return
        }
        defaults.set(session.mode.rawValue, forKey: PersistKeys.mode)
        defaults.set(session.source.rawValue, forKey: PersistKeys.source)
        defaults.set(session.startedAt, forKey: PersistKeys.startedAt)
        defaults.set(session.expiresAt, forKey: PersistKeys.expiresAt)
        defaults.set(session.closedLid, forKey: PersistKeys.closedLid)
    }

    private func clearPersistedSession() {
        for key in [PersistKeys.mode, PersistKeys.source,
                    PersistKeys.startedAt, PersistKeys.expiresAt,
                    PersistKeys.closedLid] {
            defaults.removeObject(forKey: key)
        }
    }

    private func restorePersistedSession() {
        guard let modeRaw = defaults.string(forKey: PersistKeys.mode),
              let mode = AwakeMode(rawValue: modeRaw),
              let startedAt = defaults.object(
                forKey: PersistKeys.startedAt) as? Date
        else { return }
        let expiresAt = defaults.object(forKey: PersistKeys.expiresAt) as? Date
        // Timed sessions resume only if unexpired. Indefinite sessions
        // resume only via activate-on-launch, so a crash loop cannot
        // leave the Mac awake forever.
        guard let expiresAt = expiresAt, expiresAt > Date() else {
            clearPersistedSession()
            return
        }
        manualSession = ManualSession(
            mode: mode,
            source: SessionSource(
                rawValue: defaults.string(forKey: PersistKeys.source) ?? "")
                ?? .manual,
            startedAt: startedAt,
            expiresAt: expiresAt,
            closedLid: defaults.bool(forKey: PersistKeys.closedLid))
        effectiveStartedAt = startedAt
        effectiveSource = manualSession?.source ?? .manual
    }

    // MARK: Status snapshot (for CLI)

    private func writeStatusSnapshot() {
        let snapshot = StatusSnapshot(
            isOn: isOn && assertionsHeld,
            mode: isOn ? effectiveMode.rawValue : nil,
            source: isOn ? effectiveSource.rawValue : nil,
            startedAt: effectiveStartedAt,
            expiresAt: expiresAt,
            closedLidActive: closedLidActive,
            updatedAt: Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: AppPaths.statusFile, options: .atomic)
        }
    }

    // MARK: Notifications

    private func notify(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            let request = UNNotificationRequest(
                identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request)
        }
    }
}
