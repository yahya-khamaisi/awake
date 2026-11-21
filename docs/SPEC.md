# Lucid — behaviour spec

## 1. Behaviour

| Area | Behaviour |
|---|---|
| **On and off** | One switch (or ⌃⌘L). While on, the Mac and its display stay awake and chat apps see the user as active. |
| **Duration** | 30m, 1h, 2h, 4h or ∞. A tap turns Lucid on for that long, or restarts the countdown. The switch and shortcut use the last duration chosen. Only open-ended runs come back after a relaunch. |
| **Look active** | Part of being on, not an option. After 60 s without real input, posts one mouse-moved event at the cursor's current position (the pointer doesn't move), then again every 60 s. If that doesn't reset the idle timer, falls back to a 1 pt move and back posted together. Pauses while the screen is locked, the user is switched out, the Mac sleeps or the screensaver runs. |
| **Schedule** | One weekly window: days plus from–to (overnight belongs to the start day). In the window Lucid turns on until the window ends. Turning it off by hand (or by the safety net) in a window holds the schedule off until that window ends. A shorter run by hand that overlaps a window hands over to the schedule. |
| **Safety net** | On battery at ≤ 10%: turns off and notifies. |
| **Status** | Header: "1h 42m left · ends 12:00", "Until you turn it off", "On until 17:30 · by schedule", "Turns on Monday at 09:00", "Schedule paused until 17:30" or "Your Mac sleeps as usual". The menu bar shows a moon (filled when on) and H:MM for timed runs started by hand. |
| **Crash recovery** | Power assertions die with the process, so normal sleep returns on quit or crash. |

## 2. macOS APIs

| Need | API | Notes |
|---|---|---|
| Keep awake | `IOPMAssertionCreateWithName`: `PreventUserIdleSystemSleep` and `PreventUserIdleDisplaySleep` | Named "Lucid". |
| Battery | `IOPSCopyPowerSourcesInfo` | |
| Idle time | `CGEventSource.secondsSinceLastEventType(.combinedSessionState, ~0)` | Needs no permission. Input within 0.5 s of Lucid's own nudge is ignored. |
| Look active | `CGEvent(mouseEventSource:…).post(tap: .cghidEventTap)` at the current cursor position, plus `IOPMAssertionDeclareUserActivity` | Needs Accessibility. `IOPMAssertionDeclareUserActivity` alone does not reset the idle timer chat apps read (checked on macOS 27). |
| Shortcut | Carbon `RegisterEventHotKey` | |
| Open at login | `SMAppService.mainApp` | |
