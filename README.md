# Lucid

A native macOS menu-bar app with one switch. While it's on:

- **Your Mac stays awake**, and so does the screen.
- **Chat apps see you as active.** Teams, Slack and the rest mark you away from the system's idle timer. After a minute without input, Lucid resets that timer with an input event posted where the cursor already is, so nothing on screen moves. It stops the moment you use the mouse or keyboard.

<p>
  <img src="docs/main-light.png" width="340" alt="Lucid panel in light mode">
  <img src="docs/main-dark.png" width="340" alt="Lucid panel in dark mode">
</p>

## Features

- **Duration:** tap 30m, 1h, 2h, 4h or ∞ to turn Lucid on for that long. Tapping another restarts the countdown. The menu bar shows the time left for a timed run.
- **Schedule:** pick days and hours (overnight works too), and Lucid turns itself on and off. If you turn it off during a scheduled window, it stays off until the next one. When the schedule is in charge, the panel says "On until 17:30 · by schedule".
- **Safety net:** Lucid turns off by itself at 10% battery and sends a notification. Normal sleep comes back whenever Lucid turns off, quits or crashes.
- **Shortcut:** ⌃⌘L turns Lucid on or off from anywhere.
- **Settings:** open at login, the shortcut, and the Accessibility permission.

<p>
  <img src="docs/settings-light.png" width="340" alt="Settings in light mode">
  <img src="docs/settings-dark.png" width="340" alt="Settings in dark mode">
</p>

## Why one switch

Keeping the Mac awake without looking active (or the other way round) isn't useful for chat status: if the Mac sleeps or the screen locks, every chat app shows you away whatever the idle timer says. So they're one thing.

Lucid doesn't keep the Mac running with the lid closed. Closing the lid locks the screen, which shows you away anyway.

## Design

- **Stock controls only:** standard SwiftUI/AppKit controls in a System Settings–style grouped form.
- **Follows the system:** Liquid Glass (macOS 26+), light and dark mode, accent colour, Reduce Transparency and Reduce Motion.
- **One panel:** everything you use daily is on one screen; Settings slides in for the rest.
- **Keyboard and VoiceOver:** ⌘, opens Settings, ⌘Q quits, Esc goes back, and the days and durations have spoken labels.

## Requirements

- macOS 14 Sonoma or later. Liquid Glass appears on macOS 26 and later.
- Xcode 16 or later.

## Build and run

1. Open `Lucid.xcodeproj`.
2. Choose your signing team.
3. Run.

On first launch a welcome panel asks for one permission, **Accessibility**, which macOS requires for posting input events. Without it Lucid still keeps the Mac awake, but chat apps can mark you away.
