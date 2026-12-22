# Design — Caffeinated

## Principles
- **One click is the product.** Left-click toggles; everything else is
  in the right-click menu or Settings. The cup icon is the status:
  outline = off, filled = on, pause = guardrail-paused, warning =
  error. Countdown text beside the icon during timed sessions.
- **Honest state.** The menu's first line is the verified state
  (mode, time left, trigger, closed-lid, power source), never the
  intended state. Errors say what failed.
- **Settings are the user's.** Caffeinated never rewrites System
  Settings timers; assertions override idle behavior while on, and
  off means exactly what the user's settings say.
- **Dangerous power is opt-in and self-restoring.** Closed-lid mode
  explains its helper before installing it, grants the minimum
  privilege, warns about heat/battery, and always restores normal
  sleep — including after a crash.
- **Native and quiet.** SF Symbols, grouped Form settings, standard
  menus, no Dock icon, no windows at launch, notifications only for
  expiry and battery cutoff (expiry is toggleable).

## Surfaces
- Menu: status, power, on/off + durations, extend, mode picker,
  closed-lid toggle, active/suppressed triggers, last session,
  History, Settings, Quit.
- Settings tabs: General (defaults, startup, battery, hotkey),
  Triggers (apps, processes, conditions, schedule), Closed-Lid
  (helper install/remove, live sleep state, behavior).
- History window: today/week/all-time totals, session count, log.
