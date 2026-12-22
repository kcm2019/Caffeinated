import Foundation
import AppIntents

/// Shortcuts / Siri support (extra D).
struct StartCaffeinatedIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Caffeinated"
    static var description = IntentDescription(
        "Keep the Mac and display awake, ignoring idle sleep timers.")

    @Parameter(title: "Duration (minutes, 0 = indefinite)", default: 0)
    var durationMinutes: Int

    @Parameter(title: "System only (let display sleep)", default: false)
    var systemOnly: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        let duration: TimeInterval? = durationMinutes > 0
            ? TimeInterval(durationMinutes * 60) : nil
        AwakeEngine.shared.startSession(
            duration: duration,
            mode: systemOnly ? .systemOnly : .displayAndSystem,
            source: .shortcut,
            closedLid: nil)
        return .result()
    }
}

struct StopCaffeinatedIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop Caffeinated"
    static var description = IntentDescription(
        "End the keep-awake session and restore normal sleep timers.")

    @MainActor
    func perform() async throws -> some IntentResult {
        AwakeEngine.shared.stopSession()
        return .result()
    }
}

struct ToggleCaffeinatedIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Caffeinated"
    static var description = IntentDescription(
        "Toggle the keep-awake session with your default settings.")

    @MainActor
    func perform() async throws -> some IntentResult {
        AwakeEngine.shared.toggle()
        return .result()
    }
}

struct CaffeinatedShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartCaffeinatedIntent(),
            phrases: ["Start \(.applicationName)",
                      "Keep my Mac awake with \(.applicationName)"],
            shortTitle: "Start Caffeinated",
            systemImageName: "cup.and.saucer.fill")
        AppShortcut(
            intent: StopCaffeinatedIntent(),
            phrases: ["Stop \(.applicationName)"],
            shortTitle: "Stop Caffeinated",
            systemImageName: "cup.and.saucer")
        AppShortcut(
            intent: ToggleCaffeinatedIntent(),
            phrases: ["Toggle \(.applicationName)"],
            shortTitle: "Toggle Caffeinated",
            systemImageName: "cup.and.saucer")
    }
}
