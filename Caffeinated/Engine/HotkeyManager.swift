import Foundation
import AppKit
import Carbon.HIToolbox

/// Global toggle hotkey via Carbon's RegisterEventHotKey — no
/// Accessibility permission needed for a registered hotkey.
final class HotkeyManager {
    static let shared = HotkeyManager()

    var onHotkey: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    private init() {}

    /// (Re)register from settings. Unregisters when no hotkey is set.
    func applyFromSettings() {
        unregister()
        let settings = AppSettings.shared
        guard settings.hotkeyKeyCode >= 0 else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData = userData else { return noErr }
                let manager = Unmanaged<HotkeyManager>
                    .fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { manager.onHotkey?() }
                return noErr
            },
            1, &eventType, selfPtr, &handlerRef)

        let hotKeyID = EventHotKeyID(
            signature: OSType(0x43414646),  // "CAFF"
            id: 1)
        RegisterEventHotKey(
            UInt32(settings.hotkeyKeyCode),
            UInt32(settings.hotkeyModifiers),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef)
    }

    func unregister() {
        if let hotKeyRef = hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef = handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    /// Convert NSEvent modifier flags to a Carbon modifier mask.
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> Int {
        var mask = 0
        if flags.contains(.command) { mask |= cmdKey }
        if flags.contains(.option) { mask |= optionKey }
        if flags.contains(.control) { mask |= controlKey }
        if flags.contains(.shift) { mask |= shiftKey }
        return mask
    }

    /// "⌃⌥⌘C"-style display for a recorded key event.
    static func displayString(keyCode: UInt16,
                              flags: NSEvent.ModifierFlags,
                              characters: String?) -> String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        if let characters = characters, !characters.isEmpty {
            text += characters.uppercased()
        } else {
            text += "Key \(keyCode)"
        }
        return text
    }
}
