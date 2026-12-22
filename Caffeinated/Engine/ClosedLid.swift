import Foundation

/// Closed-lid mode (extra A).
///
/// Power assertions cannot stop lid-close sleep — that is forced sleep,
/// not idle sleep. The supported-by-`pmset` way is
/// `pmset -a disablesleep 1`, which needs root. Caffeinated therefore:
///
/// 1. Installs (once, with an admin prompt) a narrow sudoers rule that
///    lets the current user run exactly two commands passwordlessly:
///    `pmset -a disablesleep 1` and `pmset -a disablesleep 0`.
///    Nothing else is granted.
/// 2. While closed-lid mode is active, runs a watchdog shell script
///    that restores `disablesleep 0` if this app dies or its heartbeat
///    goes stale — so a crash can never leave the Mac unable to sleep.
/// 3. Restores `disablesleep 0` itself on every clean session end.
///
/// The rule can be removed at any time from Settings, or manually:
/// `sudo rm /etc/sudoers.d/caffeinated`.
enum ClosedLid {
    static let sudoersPath = "/etc/sudoers.d/caffeinated"

    enum ClosedLidError: LocalizedError {
        case helperNotInstalled
        case commandFailed(String)
        case installFailed(String)

        var errorDescription: String? {
            switch self {
            case .helperNotInstalled:
                return "Closed-lid helper is not installed yet."
            case .commandFailed(let detail):
                return "pmset failed: \(detail)"
            case .installFailed(let detail):
                return "Helper install failed: \(detail)"
            }
        }
    }

    /// True when the sudoers rule is in place (passwordless pmset works).
    static var isHelperInstalled: Bool {
        // `sudo -n -l <cmd>` exits 0 only if the command is allowed
        // without a password. It does not run the command.
        run("/usr/bin/sudo",
            ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", "1"]).status == 0
    }

    /// Current system-wide SleepDisabled flag, read from `pmset -g`.
    static var isSleepDisabled: Bool {
        let result = run("/usr/bin/pmset", ["-g"])
        for line in result.output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("SleepDisabled") {
                return trimmed.hasSuffix("1")
            }
        }
        return false
    }

    /// Install the sudoers rule. Shows the standard macOS admin prompt.
    static func installHelper() throws {
        let user = NSUserName()
        // The username goes into a root-owned sudoers file; refuse
        // anything outside the conservative login-name charset.
        let allowed = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !user.isEmpty,
              user.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else {
            throw ClosedLidError.installFailed("unexpected username")
        }

        let rule = """
        # Installed by Caffeinated for closed-lid mode.
        # Grants exactly two passwordless commands; remove this file to revoke.
        \(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0
        """

        // Write via a temp file, validate with visudo, then install
        // atomically with root ownership and 0440 permissions.
        let tmp = NSTemporaryDirectory() + "caffeinated-sudoers-\(UUID().uuidString)"
        try rule.write(toFile: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        let script = """
        do shell script "/usr/sbin/visudo -cf '\(tmp)' && \
        /usr/bin/install -o root -g wheel -m 0440 '\(tmp)' '\(sudoersPath)'" \
        with administrator privileges
        """
        let result = run("/usr/bin/osascript", ["-e", script])
        guard result.status == 0 else {
            throw ClosedLidError.installFailed(
                result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Remove the sudoers rule (admin prompt). Also restores sleep.
    static func uninstallHelper() throws {
        _ = try? setSleepDisabled(false)
        let script = """
        do shell script "/bin/rm -f '\(sudoersPath)'" \
        with administrator privileges
        """
        let result = run("/usr/bin/osascript", ["-e", script])
        guard result.status == 0 else {
            throw ClosedLidError.installFailed(
                result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Flip the system-wide SleepDisabled flag via the sudoers rule.
    static func setSleepDisabled(_ disabled: Bool) throws {
        guard isHelperInstalled else {
            throw ClosedLidError.helperNotInstalled
        }
        let result = run("/usr/bin/sudo",
                         ["-n", "/usr/bin/pmset", "-a", "disablesleep",
                          disabled ? "1" : "0"])
        guard result.status == 0 else {
            throw ClosedLidError.commandFailed(
                result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    // MARK: Watchdog

    /// Start the watchdog: if this process dies or the heartbeat file
    /// is older than 45s, restore `disablesleep 0` and exit.
    static func startWatchdog() {
        stopWatchdog()
        touchHeartbeat()
        let pid = ProcessInfo.processInfo.processIdentifier
        let heartbeat = AppPaths.closedLidHeartbeatFile.path
        let pidFile = AppPaths.closedLidWatchdogPIDFile.path
        let script = """
        #!/bin/sh
        echo $$ > '\(pidFile)'
        while true; do
          sleep 10
          if ! kill -0 \(pid) 2>/dev/null; then break; fi
          now=$(date +%s)
          mtime=$(stat -f %m '\(heartbeat)' 2>/dev/null || echo 0)
          if [ $((now - mtime)) -gt 45 ]; then break; fi
        done
        /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0
        rm -f '\(pidFile)'
        """
        let scriptURL = AppPaths.supportDirectory
            .appendingPathComponent("closed-lid-watchdog.sh")
        try? script.write(to: scriptURL, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [scriptURL.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    static func stopWatchdog() {
        if let text = try? String(
            contentsOf: AppPaths.closedLidWatchdogPIDFile, encoding: .utf8),
           let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            kill(pid, SIGTERM)
        }
        try? FileManager.default.removeItem(
            at: AppPaths.closedLidWatchdogPIDFile)
    }

    static func touchHeartbeat() {
        let path = AppPaths.closedLidHeartbeatFile.path
        if FileManager.default.fileExists(atPath: path) {
            try? FileManager.default.setAttributes(
                [.modificationDate: Date()], ofItemAtPath: path)
        } else {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
    }

    // MARK: Process helper

    @discardableResult
    static func run(_ launchPath: String, _ arguments: [String])
        -> (status: Int32, output: String)
    {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus,
                String(data: data, encoding: .utf8) ?? "")
    }
}
