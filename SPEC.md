# Caffeinated — Spec

A macOS menu-bar utility that keeps the Mac and its display awake and
unlocked-by-idle, regardless of the idle timers set in System Settings
(Battery / Energy, Lock Screen, Screen Saver).

Status: **v1.0.0 implemented** — Core + A (closed-lid) + B (triggers) +
D (CLI/URL/Shortcuts) + G (history). Extras C/E/F/H remain unbuilt.
This file is the design record; the README is the user guide.

## The problem, precisely

macOS has three separate idle mechanisms, and fixing one does not fix
the others (this is what bit us on Dec 22: sleep and display-off were
set to Never, and the Mac still locked):

1. **System idle sleep** — the whole Mac sleeps after inactivity.
2. **Display idle sleep / dimming** — the screen turns off.
3. **Screen saver / lock idle timer** — the saver starts, then
   "require password after screen saver begins or display is turned
   off" locks the session over a perfectly awake Mac.

Caffeinated's job: while it is ON, none of the three fire due to
inactivity, no matter what timers are set in System Settings. It does
this by holding power assertions, not by rewriting the user's settings
— turning Caffeinated off restores exactly the behavior the settings
describe, with nothing to undo.

## Hard limits (stated up front, not discovered later)

Power assertions block *idle* sleep. They do not, and Caffeinated v1
will not, override:

- **Lid close** on a MacBook (forced sleep, not idle sleep). Keeping a
  closed laptop awake needs a privileged helper flipping
  `pmset disablesleep` — that is extra **A**, opt-in, with its own
  risks (heat in a bag, battery drain, must restore on crash/quit).
- **Manual actions**: Apple menu > Sleep / Lock Screen, hot corner,
  Ctrl+Cmd+Q, logout, shutdown, restart. Caffeinated never fights the
  user and never unlocks anything.
- **Critical battery / thermal emergency** sleep.
- **Already locked or asleep**: Caffeinated prevents; it does not wake
  or unlock a Mac that is already behind the login window.
- **MDM / managed policy** that forces lock or sleep.

## Core (v1)

### Form
- Menu-bar-only app. No Dock icon (`LSUIElement`), no main window.
- Swift + SwiftUI, macOS 14+, universal (arm64 + x86_64).
- `NSStatusItem` (not `MenuBarExtra`) so left-click and right-click
  can do different things: **left-click toggles** on/off with the
  default session; **right-click (or Option-click) opens the menu**.
- Icon: SF Symbol coffee cup — outline/dim when off, filled with
  accent when on. Optional countdown text beside the icon during a
  timed session.
- Ad-hoc signed, `./build.sh` (xcodebuild under the hood, no need to
  open Xcode).

### Engine
- In-process IOKit power assertions via
  `IOPMAssertionCreateWithName` / `IOPMAssertionRelease`. No
  `caffeinate` subprocess to orphan or lose track of; assertions die
  with the process, so quit/crash can never leave the Mac stuck awake.
- Two modes:
  - **Display + System (default):** holds
    `PreventUserIdleDisplaySleep` + `PreventUserIdleSystemSleep`.
    Screen stays lit, no dimming, screen saver and idle lock never
    trigger. This is the "no matter the settings" mode.
  - **System only:** holds `PreventUserIdleSystemSleep` only. Mac
    keeps working; display sleeps and locks on the normal timers.
    For overnight jobs where a lit, unlocked screen is wrong.
- Assertions are named descriptively
  (`Caffeinated: keeping display and system awake`) so
  `pmset -g assertions` shows exactly who is holding what.
- **Never show ON falsely.** If assertion creation returns an error,
  the icon shows an error state and the menu says what failed. The
  menu's status line reports the verified state, not the intended one.
- A periodic `IOPMAssertionDeclareUserActivity` heartbeat is *not*
  relied on: measured reports conflict on whether it resets the HID
  idle timer, and the display assertion already prevents the
  dim/saver/lock chain. If on-device testing shows a lock path the
  assertions miss, that becomes a measured fix, not a guess.

### Sessions
- Durations: indefinite (default), 15 min, 30 min, 1 h, 2 h, 4 h,
  8 h, until a chosen time, custom minutes.
- Menu shows: state, mode, time remaining / elapsed, power source
  (AC/battery + %).
- Expiry releases assertions cleanly; optional notification on expiry
  (off by default except expiry of a timed session — decide in picks).
- Session state (mode + expiry timestamp) persists across relaunch:
  if the app restarts mid-session and the expiry hasn't passed, it
  resumes holding assertions. An indefinite session resumes only if
  "activate on launch" is on (below) — no surprise always-awake after
  a crash loop.

### Settings (small window, Cmd+,)
- Default duration and default mode for left-click toggle.
- **Launch at login** via `SMAppService.mainApp`, reading the real
  status back (System Settings > Login Items can override it; the
  toggle must reflect that, not a cached Bool).
- **Activate on launch** (start ON immediately) — the setting that
  makes "my Mac is always reachable" true after a reboot.
- Battery guardrails: stop below X% (default 20%, can disable);
  optionally only run on AC power.
- Global hotkey to toggle (default unset; user records one).
- Show countdown in menu bar: on/off.

### Behavior rules
- Toggling off, quitting, expiry, and hitting the battery cutoff all
  release assertions immediately and completely.
- Unplugging AC mid-session: session continues unless "AC only" is
  set, in which case it pauses (icon shows paused) and resumes on
  reconnect if the session hasn't expired.
- Manual lock/sleep during a session: allowed, not fought. On wake,
  a still-valid session re-asserts.
- No network, no analytics, no accounts. Nothing leaves the Mac.

## Extras

- **A. Closed-lid mode.** Privileged helper (admin approval once)
  that sets `pmset -a disablesleep 1` during a session and restores
  it on end/quit, with a watchdog that restores it if the app dies.
  The only way to keep a shut MacBook running without an external
  display. Biggest risk surface in the app; separate opt-in.
- **B. Triggers.** Auto-start sessions when: a chosen app is running
  (e.g. VS Code), a process exists, AC is connected, an external
  display is connected, or on a schedule (weekdays 9–5).
- **C. Activity heartbeat / mouse jiggler.** Synthetic input so
  Slack/Teams never mark you away. Needs Accessibility permission;
  a different job from preventing sleep, kept separate and off by
  default.
- **D. CLI + URL scheme + Shortcuts.** `caffeinated on 2h`,
  `caffeinated off`, `caffeinated://start?duration=7200`, App Intents
  for Shortcuts. Lets scripts and other tools (including Muse)
  drive it.
- **E. Smart guardrails.** Auto-off on high thermal pressure,
  auto-dim-but-don't-lock after N minutes idle, warn before battery
  cutoff instead of silent stop.
- **F. Lock-after-idle.** System-only session that locks the screen
  after N minutes idle while keeping the Mac working (awake but
  locked overnight).
- **G. Session history.** Last session, total time kept awake,
  simple log view.
- **H. Distribution.** Homebrew cask, notarized DMG, Sparkle updates.
  (v1 core is ad-hoc signed, build-it-yourself.)

Implemented in v1: **A, B, D, G**. Not implemented: C (jiggler),
E (smart guardrails beyond battery/AC), F (lock-after-idle),
H (distribution beyond build-it-yourself).

## Acceptance tests (verify on a real Mac)

1. Set display-off to 1 min, screen saver to 1 min, require password
   immediately. Turn Caffeinated ON (Display + System). After 5+
   minutes untouched: screen lit, undimmed, no saver, no lock.
2. `pmset -g assertions` shows both assertions owned by Caffeinated
   with the descriptive name while ON, and neither while OFF.
3. Turn OFF: normal timers resume (display sleeps/locks per settings).
4. Timed session expires on schedule and releases assertions.
5. Quit while ON releases assertions; force-quit does too.
6. Launch at login + activate on launch: after reboot/login, icon is
   ON and assertions are held without touching anything.
7. System-only mode: Mac stays awake (job keeps running) while the
   display sleeps and locks on schedule.
8. Battery cutoff stops the session at the set %; AC-only pauses on
   unplug and resumes on replug.
9. Manual lock (Ctrl+Cmd+Q) and manual sleep still work while ON;
   Caffeinated does not unlock or wake the Mac afterward.
10. With closed-lid mode on, closing the lid keeps the Mac running;
    `disablesleep` is verifiably restored on session end, quit, and
    force-quit (watchdog). With it off, lid close sleeps as usual.

## Defaults chosen

- Left-click default: indefinite session, Display + System mode
  (both changeable in Settings).
- Runs on battery by default, with a 20% battery cutoff; AC-only is
  an opt-in setting.
- Expiry notification on; no other notifications except battery cutoff.
