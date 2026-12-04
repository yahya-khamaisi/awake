# Open Awake — behaviour spec

## 1. Behaviour

| Area | Behaviour |
|---|---|
| **On and off** | One switch (or ⌃⌘L). While on, the Mac and its display stay awake and chat apps see the user as active. On by hand stays on until turned off, and comes back after a relaunch. |
| **Look active** | Part of being on, not an option. After 60 s without real input, posts one mouse-moved event at the cursor's current position (the pointer doesn't move), then again every 60 s. If that doesn't reset the idle timer, falls back to a 1 pt move and back posted together. Pauses while the screen is locked, the user is switched out, the Mac sleeps or the screensaver runs. |
| **Schedule** | One weekly window: days plus from–to (overnight belongs to the start day). In the window Open Awake turns on until the window ends. Turning it off by hand (or by the safety net) in a window holds the schedule off until that window ends. On by hand is never turned off by the schedule. In the panel the schedule is one line ("Weekdays · 9:00 – 17:30") that opens to days and hours; turning it on opens it. |
| **Safety net** | On battery at ≤ 10%: turns off and notifies. |
| **Status** | Under the switch, only when there is something to say: "Until 17:30" (on by schedule) or "Paused until 17:30". The menu bar shows a coffee cup, filled when on. |
| **Crash recovery** | Power assertions die with the process, so normal sleep returns on quit or crash. |

## 2. macOS APIs

| Need | API | Notes |
|---|---|---|
| Keep awake | `IOPMAssertionCreateWithName`: `PreventUserIdleSystemSleep` and `PreventUserIdleDisplaySleep` | Named "Open Awake". |
| Battery | `IOPSCopyPowerSourcesInfo` | |
| Idle time | `CGEventSource.secondsSinceLastEventType(.combinedSessionState, ~0)` | Needs no permission. Input within 0.5 s of Open Awake's own nudge is ignored. |
| Look active | `CGEvent(mouseEventSource:…).post(tap: .cghidEventTap)` at the current cursor position, plus `IOPMAssertionDeclareUserActivity` | Needs Accessibility. `IOPMAssertionDeclareUserActivity` alone does not reset the idle timer chat apps read (checked on macOS 27). |
| Shortcut | Carbon `RegisterEventHotKey` | |
| Open at login | `SMAppService.mainApp` | |
