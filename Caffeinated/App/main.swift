import Foundation
import AppKit

// The app binary doubles as the `caffeinated` CLI: invoked with a verb
// (on/off/toggle/status/history) it acts as the command and exits;
// otherwise it launches the menu-bar app. See README for installing
// the `caffeinated` symlink.
let arguments = Array(CommandLine.arguments.dropFirst())

if CLI.isCLIInvocation(arguments: arguments) {
    exit(CLI.run(arguments: arguments))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
