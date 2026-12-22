import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            TriggerSettingsView()
                .tabItem { Label("Triggers", systemImage: "bolt") }
            ClosedLidSettingsView()
                .tabItem { Label("Closed-Lid", systemImage: "laptopcomputer") }
        }
        .frame(width: 520, height: 480)
    }
}

// MARK: General

struct GeneralSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?
    @State private var recordingHotkey = false

    private let durationOptions: [(String, Int)] = [
        ("Indefinite", 0), ("15 minutes", 15), ("30 minutes", 30),
        ("1 hour", 60), ("2 hours", 120), ("4 hours", 240),
        ("8 hours", 480),
    ]

    var body: some View {
        Form {
            Section("Session defaults") {
                Picker("Default duration",
                       selection: $settings.defaultDurationMinutes) {
                    ForEach(durationOptions, id: \.1) { label, minutes in
                        Text(label).tag(minutes)
                    }
                }
                Picker("Default mode", selection: $settings.defaultMode) {
                    ForEach(AwakeMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Text("Display + System keeps the screen lit and stops the "
                     + "screen saver and idle lock. System Only lets the "
                     + "display sleep and lock while the Mac keeps working.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Show countdown in menu bar",
                       isOn: $settings.showCountdownInMenuBar)
                Toggle("Notify when a timed session expires",
                       isOn: $settings.notifyOnExpiry)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        setLaunchAtLogin(enabled)
                    }
                if let error = launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Toggle("Activate on launch",
                       isOn: $settings.activateOnLaunch)
                Text("With both on, the Mac stays awake after every "
                     + "reboot and login, with no clicking.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Battery guardrails") {
                Stepper(
                    settings.batteryCutoffPercent > 0
                        ? "Stop session at \(settings.batteryCutoffPercent)% battery"
                        : "Battery cutoff off",
                    value: $settings.batteryCutoffPercent,
                    in: 0...90, step: 5)
                Toggle("Only run on AC power (pause on battery)",
                       isOn: $settings.acPowerOnly)
            }

            Section("Hotkey") {
                HStack {
                    Text("Toggle hotkey")
                    Spacer()
                    if recordingHotkey {
                        Text("Press a key combination…")
                            .foregroundStyle(.secondary)
                    } else if settings.hotkeyKeyCode >= 0 {
                        Text(settings.hotkeyDisplay)
                            .font(.body.monospaced())
                    } else {
                        Text("Not set").foregroundStyle(.secondary)
                    }
                    Button(recordingHotkey ? "Cancel" : "Record") {
                        recordingHotkey.toggle()
                    }
                    if settings.hotkeyKeyCode >= 0, !recordingHotkey {
                        Button("Clear") {
                            settings.hotkeyKeyCode = -1
                            settings.hotkeyModifiers = 0
                            settings.hotkeyDisplay = ""
                            HotkeyManager.shared.applyFromSettings()
                        }
                    }
                }
                if recordingHotkey {
                    HotkeyRecorderView { keyCode, modifiers, display in
                        settings.hotkeyKeyCode = Int(keyCode)
                        settings.hotkeyModifiers = modifiers
                        settings.hotkeyDisplay = display
                        recordingHotkey = false
                        HotkeyManager.shared.applyFromSettings()
                    }
                    .frame(height: 1)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            // Read the real state back: Login Items in System Settings
            // can override what we last set.
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// Invisible key-capture view for hotkey recording.
struct HotkeyRecorderView: NSViewRepresentable {
    var onRecord: (UInt16, Int, String) -> Void

    func makeNSView(context: Context) -> RecorderNSView {
        let view = RecorderNSView()
        view.onRecord = onRecord
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ nsView: RecorderNSView, context: Context) {
        nsView.onRecord = onRecord
    }

    final class RecorderNSView: NSView {
        var onRecord: ((UInt16, Int, String) -> Void)?
        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            let modifiers = HotkeyManager.carbonModifiers(
                from: event.modifierFlags)
            guard modifiers != 0 else {
                NSSound.beep()
                return
            }
            let display = HotkeyManager.displayString(
                keyCode: event.keyCode,
                flags: event.modifierFlags,
                characters: event.charactersIgnoringModifiers)
            onRecord?(event.keyCode, modifiers, display)
        }
    }
}

// MARK: Triggers

struct TriggerSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var newProcessName = ""

    private let weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    var body: some View {
        Form {
            Section {
                Toggle("Enable triggers", isOn: $settings.triggersEnabled)
                Text("A session runs automatically while any trigger is "
                     + "active. Turning Caffeinated off manually "
                     + "suppresses triggers until they all clear.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("While an app is running") {
                ForEach(settings.triggerAppBundleIDs, id: \.self) { bundleID in
                    HStack {
                        Text(appName(for: bundleID))
                        Spacer()
                        Text(bundleID)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button {
                            settings.triggerAppBundleIDs.removeAll {
                                $0 == bundleID
                            }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Menu("Add running app…") {
                    ForEach(runningApps, id: \.bundleID) { app in
                        Button(app.name) {
                            if !settings.triggerAppBundleIDs.contains(app.bundleID) {
                                settings.triggerAppBundleIDs.append(app.bundleID)
                            }
                        }
                    }
                }
            }

            Section("While a process exists") {
                ForEach(settings.triggerProcessNames, id: \.self) { name in
                    HStack {
                        Text(name).font(.body.monospaced())
                        Spacer()
                        Button {
                            settings.triggerProcessNames.removeAll { $0 == name }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Process name (e.g. ffmpeg)",
                              text: $newProcessName)
                    Button("Add") {
                        let name = newProcessName
                            .trimmingCharacters(in: .whitespaces)
                        if !name.isEmpty,
                           !settings.triggerProcessNames.contains(name) {
                            settings.triggerProcessNames.append(name)
                        }
                        newProcessName = ""
                    }
                }
            }

            Section("Conditions") {
                Toggle("While on AC power",
                       isOn: $settings.triggerOnACPower)
                Toggle("While an external display is connected",
                       isOn: $settings.triggerOnExternalDisplay)
            }

            Section("Schedule") {
                Toggle("During scheduled hours",
                       isOn: $settings.triggerScheduleEnabled)
                if settings.triggerScheduleEnabled {
                    HStack {
                        Picker("From",
                               selection: $settings.triggerScheduleStartHour) {
                            ForEach(0...23, id: \.self) { hour in
                                Text("\(hour):00").tag(hour)
                            }
                        }
                        Picker("To",
                               selection: $settings.triggerScheduleEndHour) {
                            ForEach(0...23, id: \.self) { hour in
                                Text("\(hour):00").tag(hour)
                            }
                        }
                    }
                    HStack {
                        ForEach(1...7, id: \.self) { weekday in
                            Toggle(weekdayNames[weekday - 1], isOn: Binding(
                                get: {
                                    settings.triggerScheduleWeekdays
                                        .contains(weekday)
                                },
                                set: { enabled in
                                    if enabled {
                                        settings.triggerScheduleWeekdays
                                            .append(weekday)
                                    } else {
                                        settings.triggerScheduleWeekdays
                                            .removeAll { $0 == weekday }
                                    }
                                }))
                            .toggleStyle(.button)
                        }
                    }
                    Text("An end hour at or before the start hour means an "
                         + "overnight window (e.g. 22:00 to 6:00).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var runningApps: [(name: String, bundleID: String)] {
        NSWorkspace.shared.runningApplications
            .compactMap { app -> (String, String)? in
                guard let bundleID = app.bundleIdentifier,
                      app.activationPolicy == .regular,
                      let name = app.localizedName else { return nil }
                return (name, bundleID)
            }
            .sorted { $0.0 < $1.0 }
            .map { (name: $0.0, bundleID: $0.1) }
    }

    private func appName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared
            .urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path)
        }
        return bundleID
    }
}

// MARK: Closed-lid

struct ClosedLidSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var helperInstalled = ClosedLid.isHelperInstalled
    @State private var sleepDisabled = ClosedLid.isSleepDisabled
    @State private var message: String?

    var body: some View {
        Form {
            Section("Closed-lid mode") {
                Text("Power assertions cannot stop lid-close sleep. "
                     + "Closed-lid mode uses `pmset disablesleep`, which "
                     + "needs a one-time helper: a sudoers rule granting "
                     + "exactly two passwordless commands "
                     + "(`pmset -a disablesleep 1` and `… 0`), nothing else.")
                    .font(.callout)
                Text("A watchdog restores normal sleep if Caffeinated "
                     + "crashes or quits, so the Mac can never be left "
                     + "unable to sleep. The helper can be removed here "
                     + "at any time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Warning: a closed, awake MacBook in a bag can "
                     + "overheat and drain its battery. The battery "
                     + "cutoff still applies.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Section("Helper") {
                HStack {
                    Text(helperInstalled
                         ? "Helper installed"
                         : "Helper not installed")
                    Spacer()
                    if helperInstalled {
                        Button("Remove Helper…") { uninstall() }
                    } else {
                        Button("Install Helper…") { install() }
                    }
                }
                HStack {
                    Text("System sleep currently")
                    Spacer()
                    Text(sleepDisabled ? "Disabled" : "Normal")
                        .foregroundStyle(sleepDisabled ? .orange : .secondary)
                    Button("Refresh") { refresh() }
                }
                if let message = message {
                    Text(message).font(.caption)
                }
            }

            Section("Behavior") {
                Toggle("Enable closed-lid with every session",
                       isOn: $settings.closedLidWithSessions)
                Text("Or toggle it per session from the menu bar menu "
                     + "while a session is running.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { refresh() }
    }

    private func refresh() {
        helperInstalled = ClosedLid.isHelperInstalled
        sleepDisabled = ClosedLid.isSleepDisabled
    }

    private func install() {
        do {
            try ClosedLid.installHelper()
            message = "Helper installed."
        } catch {
            message = error.localizedDescription
        }
        refresh()
    }

    private func uninstall() {
        do {
            try ClosedLid.uninstallHelper()
            message = "Helper removed; normal sleep restored."
        } catch {
            message = error.localizedDescription
        }
        refresh()
    }
}
