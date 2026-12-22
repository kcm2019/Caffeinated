import Foundation
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = MenuBarController()
        controller.onOpenSettings = { [weak self] in self?.openSettings() }
        controller.onOpenHistory = { [weak self] in self?.openHistory() }
        menuBarController = controller

        HotkeyManager.shared.onHotkey = {
            AwakeEngine.shared.toggle()
        }
        HotkeyManager.shared.applyFromSettings()

        AwakeEngine.shared.start()
        controller.refreshIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AwakeEngine.shared.shutdown()
        HotkeyManager.shared.unregister()
    }

    /// `caffeinated://start?duration=2h&mode=system&closedLid=1`,
    /// `caffeinated://stop`, `caffeinated://toggle`.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let command = Command.parse(url: url) {
                command.execute(source: .url)
            }
        }
        menuBarController?.refreshIcon()
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows flag: Bool
    ) -> Bool {
        openSettings()
        return true
    }

    // MARK: Windows (owned here; an accessory app has no app menu or
    // key window for SwiftUI's Settings scene to attach to)

    private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = makeWindow(
                title: "Caffeinated Settings",
                content: SettingsView())
        }
        show(settingsWindow)
    }

    private func openHistory() {
        if historyWindow == nil {
            historyWindow = makeWindow(
                title: "Caffeinated History",
                content: HistoryView())
        }
        show(historyWindow)
    }

    private func makeWindow<Content: View>(
        title: String, content: Content
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false)
        window.title = title
        window.contentViewController = NSHostingController(rootView: content)
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func show(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
