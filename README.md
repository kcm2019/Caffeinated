# Caffeinated

A macOS menu-bar utility that keeps your Mac **and its display** awake —
no dimming, no screen saver, no idle lock — regardless of the idle
timers set in System Settings.

macOS has three separate idle mechanisms (system sleep, display sleep,
and the screen saver / lock timer), and setting two of them to "Never"
still leaves the third free to lock your Mac. Caffeinated holds power
assertions instead of rewriting your settings, so while it's on, none
of the three fire — and turning it off restores exactly the behavior
your settings describe, with nothing to undo.

Requires macOS 14 or later.

## Features

- **One-click toggle.** Left-click the menu-bar cup to turn it on/off;
  right-click for the menu. Filled cup = on, outline = off, countdown
  shown during timed sessions.
- **Two modes.**
  - *Display + System* (default): screen stays lit, no saver, no idle lock.
  - *System Only*: Mac keeps working while the display sleeps and
    locks on your normal timers — for overnight jobs.
- **Sessions.** Indefinite, 15m–8h presets, extend from the menu.
  Unexpired timed sessions resume after a relaunch.
- **Always reachable.** Launch at Login + Activate on Launch keeps the
  Mac awake after every reboot, no clicking.
- **Battery guardrails.** Stop at a battery percentage (default 20%),
  or pause whenever you're on battery.
- **Global hotkey** to toggle, recorded in Settings.
- **Closed-lid mode.** Keep a MacBook running with the lid shut, via a
  one-time, narrowly-scoped helper (see below).
- **Triggers.** Auto-start while a chosen app or process is running,
  on AC power, with an external display connected, or on a schedule.
- **CLI, URL scheme, and Shortcuts.** `caffeinated on 2h`,
  `caffeinated://start?duration=2h`, and App Intents for Shortcuts/Siri.
- **History.** Last session, today/week/all-time totals, full session
  log with mode, source, and end reason.

## Install

Build it yourself (ad-hoc signed, no Apple Developer account needed):

```sh
git clone https://github.com/kcm2019/Caffeinated.git
cd Caffeinated
bash build.sh
open build/Caffeinated.app
```

Or open `Caffeinated.xcodeproj` in Xcode and Run. Moving the app to
`/Applications` is recommended if you use Launch at Login.

No permissions are required for the core features. Closed-lid mode
asks for an admin password once, to install its helper.

## CLI

The app binary doubles as the `caffeinated` command. Symlink it:

```sh
sudo ln -sf "$PWD/build/Caffeinated.app/Contents/MacOS/Caffeinated" \
    /usr/local/bin/caffeinated
```

```sh
caffeinated on              # indefinite, Display + System
caffeinated on 2h           # 90, 90s, 15m, 2h, 1h30m all work
caffeinated on 45m --system-only
caffeinated on 8h --closed-lid
caffeinated off
caffeinated toggle
caffeinated status
caffeinated history
```

## URL scheme

```
caffeinated://start?duration=2h&mode=display&closedLid=1
caffeinated://start?duration=45m&mode=system
caffeinated://stop
caffeinated://toggle
```

## Closed-lid mode

Power assertions cannot stop lid-close sleep — that's forced sleep,
not idle sleep. Closed-lid mode uses `pmset -a disablesleep 1`, which
needs root, so Caffeinated installs (once, with an admin prompt) a
sudoers rule at `/etc/sudoers.d/caffeinated` granting exactly two
passwordless commands:

```
<you> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0
```

Nothing else is granted. While closed-lid mode is active, a watchdog
restores normal sleep if Caffeinated crashes, quits, or stops
heartbeating — the Mac can never be left unable to sleep. Remove the
helper anytime in Settings → Closed-Lid, or manually:

```sh
sudo rm /etc/sudoers.d/caffeinated
sudo pmset -a disablesleep 0
```

> **Warning:** a closed, awake MacBook in a bag can overheat and drain
> its battery. The battery cutoff still applies, but use judgment.

## How it works

In-process IOKit power assertions
(`PreventUserIdleDisplaySleep` + `PreventUserIdleSystemSleep`, the
same assertions `caffeinate -d -i` creates) — no `caffeinate`
subprocess to orphan, so quitting or crashing always releases them.
Assertions are named descriptively; verify with:

```sh
pmset -g assertions | grep -i caffeinated
```

The menu always reflects verified state: if assertion creation fails,
the icon shows an error instead of pretending to be on.

### Hard limits

Assertions block *idle* sleep. Caffeinated does not override manual
Sleep/Lock, logout/shutdown, critical-battery or thermal sleep, or
managed (MDM) policy — and it prevents locking, but cannot unlock a
Mac that's already locked. Lid-close sleep is covered only by
closed-lid mode.

## Development

- `SPEC.md` — the full spec, acceptance tests, and what's not in v1.
- `context/` — architecture and design notes.
- `AGENTS.md` — conventions for contributors (human and AI).
- `generate_project.py` — regenerates the Xcode project
  deterministically after adding/removing files.
- `Package.swift` — SwiftPM fallback (`swift build`, `swift test`);
  produces a bare executable without bundle identity.
- Tests: `swift test`, or the CaffeinatedTests target in Xcode.

## License

MIT — see [LICENSE](LICENSE).
