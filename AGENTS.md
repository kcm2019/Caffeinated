# AGENTS.md — Caffeinated

Context for AI agents (and humans) working on this repo. Keep this file
current: when a change alters architecture, invariants, or version state,
update it in the same commit. Deeper context lives in `context/`
(`architecture.md`, `design.md`) — maintain those alongside this file.
The design record is `SPEC.md`; the user guide is `README.md`.

## What this is

Caffeinated is a native Swift macOS 14+ menu-bar utility that keeps the
Mac and its display awake regardless of System Settings idle timers:
in-process IOKit power assertions, timed/indefinite sessions, two modes
(Display + System, System Only), closed-lid mode via a narrow sudoers
helper + watchdog, triggers (app/process/AC/display/schedule), CLI +
`caffeinated://` URL scheme + Shortcuts intents, and session history.

- Bundle ID `com.caffeinated.app`, menu-bar accessory app
  (`LSUIElement`), non-sandboxed, ad-hoc signed, no provisioning
  profile (no expiry).
- No permissions needed for core features. Closed-lid mode needs a
  one-time admin prompt to install `/etc/sudoers.d/caffeinated`.

## Build and verify

- `./build.sh` → `build/Caffeinated.app`, or open
  `Caffeinated.xcodeproj` in Xcode and Run. Fallbacks:
  `generate_project.py` regenerates the project (byte-idempotent —
  rerun it after adding/removing files, editing its file lists first),
  and `Package.swift` for SwiftPM compile checks / `swift test`.
- Unit tests live in `Tests/CaffeinatedTests/` (duration parsing,
  command/URL parsing, schedule triggers, formatting).
- No CI/workflows in this repo by design: builds are manual, on a Mac.
- **Authoring environment caveat:** code may be written in environments
  with no Swift/Xcode toolchain. Changes from such an environment are
  statically audited only, never compile-verified. State proven vs.
  untested plainly; never claim a build compiles when it has not been
  compiled. On-device verdicts come from a manual Mac build.

## Architecture

- `Caffeinated/App/` — `main.swift` (CLI-vs-app entry: the binary
  doubles as the `caffeinated` command), `AppDelegate` (lifecycle,
  URL scheme, Settings/History windows), `Command` (shared CLI/URL/
  intent command parsing + CLI implementation), `AppIntents`
  (Shortcuts).
- `Caffeinated/Core/` — `Models` (modes, sessions, history records,
  paths), `AppSettings` (UserDefaults, `@Published`), `HistoryStore`
  (JSON in Application Support, capped 500), `DurationParser`.
- `Caffeinated/Engine/` — `AwakeEngine` (state machine: manual session
  OR triggers, guardrails, assertions, persistence, status snapshot),
  `PowerSource` (IOPS), `Triggers`, `ClosedLid` (sudoers helper,
  watchdog), `HotkeyManager` (Carbon registered hotkey).
- `Caffeinated/UI/` — `MenuBarController` (NSStatusItem, left-click
  toggle / right-click menu), `SettingsView` (General/Triggers/
  Closed-Lid tabs), `HistoryView`.

## Invariants — do not regress

1. **Never show ON falsely.** UI state reflects verified assertion
   state; assertion failures set `AwakeEngine.lastError` and surface
   in the menu/icon.
2. **Assertions are in-process IOKit**, never a `caffeinate`
   subprocess, so quit/crash always releases them.
3. **Closed-lid safety.** `disablesleep 1` is only ever set with the
   watchdog running and heartbeating; every clean end path restores
   `disablesleep 0`, and the watchdog restores it if the app dies.
   The sudoers rule grants exactly the two `pmset disablesleep`
   commands — never widen it.
4. **Manual off means off.** Stopping while triggers are active
   suppresses triggers until they all go inactive.
5. **Settings/History windows are AppDelegate-owned.** Do not switch
   to SwiftUI's `Settings` scene / `showSettingsWindow:` — an
   accessory app with no app menu has nobody to receive it.
6. **Launch at Login state is read back** from `SMAppService`, never
   cached in UserDefaults; System Settings can override it.
7. **Indefinite sessions do not auto-resume** after relaunch unless
   Activate on Launch is on (crash-loop safety). Timed sessions resume
   only if unexpired.

## Known macOS walls (documented, not TODOs)

Power assertions block idle sleep only: manual Sleep/Lock, critical
battery, thermal emergency, logout/shutdown, and MDM policy still win.
Lid-close sleep needs `pmset disablesleep` (closed-lid mode). The app
prevents idle locking but cannot unlock an already-locked Mac, and
does not reset the HID idle timer (chat apps may still mark the user
away — that is a mouse-jiggler's job, deliberately out of scope).

## Versioning

- Bump `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in
  `Caffeinated.xcodeproj/project.pbxproj` and `generate_project.py`
  together; add a README/spec note in the same change.
- Current version: **v1.0.0** — Core + closed-lid + triggers +
  CLI/URL/Shortcuts + history.
