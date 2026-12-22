import Foundation
import AppKit

/// Menu-bar presence: left-click toggles, right-click (or Option-click)
/// opens the menu. Icon reflects verified state.
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let engine = AwakeEngine.shared
    private let settings = AppSettings.shared

    var onOpenSettings: (() -> Void)?
    var onOpenHistory: (() -> Void)?

    override init() {
        statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength)
        super.init()
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        engine.onStateChange = { [weak self] in
            self?.refreshIcon()
        }
        refreshIcon()
    }

    // MARK: Icon

    func refreshIcon() {
        guard let button = statusItem.button else { return }
        let symbol: String
        if engine.lastError != nil && engine.isOn && !engine.assertionsHeld {
            symbol = "exclamationmark.triangle"
        } else if engine.isOn && !engine.isPaused {
            symbol = "cup.and.saucer.fill"
        } else if engine.isOn && engine.isPaused {
            symbol = "pause.circle"
        } else {
            symbol = "cup.and.saucer"
        }
        let image = NSImage(systemSymbolName: symbol,
                            accessibilityDescription: "Caffeinated")
        image?.isTemplate = true
        button.image = image

        if settings.showCountdownInMenuBar,
           engine.isOn, let remaining = engine.timeRemaining {
            button.title = " \(formatCountdown(remaining))"
        } else {
            button.title = ""
        }
        button.toolTip = "Caffeinated — \(engine.statusLine)"
    }

    // MARK: Click handling

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
        let optionHeld = event?.modifierFlags.contains(.option) ?? false
        if isRightClick || optionHeld {
            showMenu()
        } else {
            engine.toggle()
            refreshIcon()
        }
    }

    private func showMenu() {
        let menu = buildMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        // Detach so left-click goes back to toggling.
        statusItem.menu = nil
    }

    // MARK: Menu construction

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let status = NSMenuItem(title: engine.statusLine,
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        let power = NSMenuItem(title: engine.power.summary,
                               action: nil, keyEquivalent: "")
        power.isEnabled = false
        menu.addItem(power)
        menu.addItem(.separator())

        if engine.isOn {
            addItem(menu, "Turn Off", #selector(turnOff), key: "o")
            let extendMenu = NSMenu()
            for minutes in [15, 30, 60, 120] {
                let item = NSMenuItem(
                    title: "+\(minutes >= 60 ? "\(minutes / 60)h" : "\(minutes)m")",
                    action: #selector(extend(_:)), keyEquivalent: "")
                item.target = self
                item.tag = minutes
                extendMenu.addItem(item)
            }
            let extendItem = NSMenuItem(title: "Extend",
                                        action: nil, keyEquivalent: "")
            extendItem.submenu = extendMenu
            menu.addItem(extendItem)
        } else {
            addItem(menu, "Turn On (\(defaultDurationLabel))",
                    #selector(turnOn), key: "o")
            let durations: [(String, Int)] = [
                ("15 minutes", 15), ("30 minutes", 30),
                ("1 hour", 60), ("2 hours", 120),
                ("4 hours", 240), ("8 hours", 480),
                ("Indefinite", 0),
            ]
            let durationMenu = NSMenu()
            for (title, minutes) in durations {
                let item = NSMenuItem(title: title,
                                      action: #selector(turnOnFor(_:)),
                                      keyEquivalent: "")
                item.target = self
                item.tag = minutes
                durationMenu.addItem(item)
            }
            let durationItem = NSMenuItem(title: "Turn On For…",
                                          action: nil, keyEquivalent: "")
            durationItem.submenu = durationMenu
            menu.addItem(durationItem)
        }

        menu.addItem(.separator())

        // Mode picker.
        for mode in AwakeMode.allCases {
            let item = NSMenuItem(title: mode.label,
                                  action: #selector(setMode(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (engine.effectiveMode == mode) ? .on : .off
            menu.addItem(item)
        }

        // Closed-lid toggle (extra A).
        let closedLidItem = NSMenuItem(
            title: "Closed-Lid Mode",
            action: #selector(toggleClosedLid), keyEquivalent: "")
        closedLidItem.target = self
        closedLidItem.state = engine.closedLidRequested ? .on : .off
        closedLidItem.isEnabled = engine.isOn
        menu.addItem(closedLidItem)

        menu.addItem(.separator())

        if !engine.activeTriggerNames.isEmpty {
            let title = engine.triggersSuppressed
                ? "Triggers suppressed: \(engine.activeTriggerNames.joined(separator: ", "))"
                : "Trigger active: \(engine.activeTriggerNames.joined(separator: ", "))"
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            menu.addItem(.separator())
        }

        if let last = HistoryStore.shared.lastSession {
            let item = NSMenuItem(
                title: "Last session: \(formatDuration(last.duration)) "
                    + "(\(last.source.label))",
                action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        addItem(menu, "History…", #selector(openHistory), key: "h")
        addItem(menu, "Settings…", #selector(openSettings), key: ",")
        menu.addItem(.separator())
        addItem(menu, "Quit Caffeinated", #selector(quit), key: "q")

        return menu
    }

    private var defaultDurationLabel: String {
        settings.defaultDurationMinutes > 0
            ? formatDuration(TimeInterval(settings.defaultDurationMinutes * 60))
            : "indefinite"
    }

    private func addItem(_ menu: NSMenu, _ title: String,
                         _ action: Selector, key: String) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    // MARK: Actions

    @objc private func turnOn() {
        engine.startSession(duration: settings.defaultDuration,
                            mode: settings.defaultMode,
                            source: .manual, closedLid: nil)
        refreshIcon()
    }

    @objc private func turnOnFor(_ sender: NSMenuItem) {
        let duration: TimeInterval? = sender.tag > 0
            ? TimeInterval(sender.tag * 60) : nil
        engine.startSession(duration: duration,
                            mode: settings.defaultMode,
                            source: .manual, closedLid: nil)
        refreshIcon()
    }

    @objc private func turnOff() {
        engine.stopSession()
        refreshIcon()
    }

    @objc private func extend(_ sender: NSMenuItem) {
        engine.extendSession(byMinutes: sender.tag)
        refreshIcon()
    }

    @objc private func setMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = AwakeMode(rawValue: raw) else { return }
        engine.setMode(mode)
        refreshIcon()
    }

    @objc private func toggleClosedLid() {
        engine.setClosedLid(!engine.closedLidRequested)
        refreshIcon()
        if let error = engine.lastError {
            let alert = NSAlert()
            alert.messageText = "Closed-lid mode could not start"
            alert.informativeText = error
                + "\n\nInstall the helper in Settings → Closed-Lid first."
            alert.alertStyle = .warning
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func openHistory() { onOpenHistory?() }
    @objc private func openSettings() { onOpenSettings?() }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
