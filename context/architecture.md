# Architecture — Caffeinated

Status: v1.0.0 implemented (Core + A/B/D/G from `../SPEC.md`).

## Shape
- Swift + SwiftUI/AppKit, macOS 14+, universal, menu-bar only
  (`LSUIElement`, no Dock icon), non-sandboxed, ad-hoc signed.
- `NSStatusItem` for distinct left-click toggle vs right-click menu.
- Single app target; the binary doubles as the `caffeinated` CLI when
  invoked with a verb (`main.swift` dispatches before `NSApplication`
  starts). CLI control commands open `caffeinated://` URLs (launching
  the app if needed); `status`/`history` read JSON the app writes to
  Application Support.

## Engine
- `AwakeEngine` is the state machine. Effective state = manual session
  OR active trigger (unless manually suppressed), paused by battery/AC
  guardrails. A 1s tick drives countdowns/expiry; power, triggers, and
  guardrails re-evaluate every 15s and on workspace/screen events.
- Assertions: in-process `IOPMAssertionCreateWithName` —
  `PreventUserIdleDisplaySleep` + `PreventUserIdleSystemSleep` in
  Display + System mode, system assertion only in System-only mode.
  Named descriptively for `pmset -g assertions`. Failures surface as
  `lastError`; the UI never shows ON without held assertions.
- Persistence: manual session (mode/source/start/expiry/closed-lid) in
  UserDefaults; timed sessions resume if unexpired, indefinite only
  via Activate on Launch. History is JSON in Application Support
  (cap 500, sub-5s sessions ignored). A status snapshot JSON feeds the
  CLI.

## Closed-lid (extra A)
- One-time sudoers rule (`/etc/sudoers.d/caffeinated`, validated with
  `visudo`, 0440 root:wheel) granting exactly
  `pmset -a disablesleep 1|0` passwordlessly to the installing user.
- Enabling runs `sudo -n pmset -a disablesleep 1` plus a watchdog
  shell script: if the app PID dies or the heartbeat file is >45s
  stale, the watchdog restores `disablesleep 0`. The engine touches
  the heartbeat every 15s and restores sleep itself on every clean
  end path (session end, quit, battery cutoff, pause).

## Triggers (extra B)
- Evaluated in `Triggers.activeTriggerNames`: running app bundle IDs
  (NSWorkspace), process basenames (`ps`), AC power (IOPS), external
  display (CGDisplayIsBuiltin), schedule window (weekdays + hours,
  overnight windows supported). Manual stop suppresses triggers until
  all go inactive.

## Other
- Launch at Login via `SMAppService.mainApp`, status read back.
- Global hotkey via Carbon `RegisterEventHotKey` (no Accessibility
  permission); recorder in Settings.
- Shortcuts via App Intents (start/stop/toggle).
- No network, no analytics, no accounts.
