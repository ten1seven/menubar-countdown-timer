# Menubar Timer

A small macOS menu bar countdown timer inspired by [Gestimer](https://maddin.io/gestimer/).

## How it works

- **Drag the menu bar icon down** to set a timer. The farther you drag, the longer the timer. The bubble shows the duration and the time of day the timer will go off.
  Steps get coarser as you go: 1 min steps up to 30 min, 5 min steps to 1 h, 15 min steps to 3 h, then 30 min and 1 h steps up to 24 h.
- **Hold ⌥ while dragging** for 1 min steps past 30 min (up to 3 h).
- **Press Esc** while dragging, or **drag back above the menu bar** and release, to cancel.
- **Release** to start the timer. A popover opens so you can type a title.
- **Click the icon** to see running timers, rename them, pause, or cancel. Clicking the big ring also pauses and resumes.
- The **…** menu in the popover has Cancel All, Show Time in Menu Bar, Snap to Next Meeting, Launch at Login, and Quit.
- While a timer runs, the menu bar icon is a ring that drains as time passes, followed by the soonest timer's remaining time (with `+N` when more are running). Both turn orange in the last minute. Turn off **Show Time in Menu Bar** for the ring alone.
- **Snap to Next Meeting** (off by default; macOS asks for calendar access when you turn it on) marks your next calendar event along the drag. Pull to the marker and the timer ends exactly when the event starts, titled with the event's name. All-day, declined, and canceled events are skipped, as is anything more than 24 h away.
- When a timer ends you get a sound and a card in the middle of the screen showing how long ago it ended, with **Done**, **Repeat**, and **+1 / +5 / +15 min** snoozes. It stays until you dismiss it and doesn't take keyboard focus when it appears. Timers that end together share one card.
- Running and paused timers survive a relaunch.

## How the drag gesture works

On recent macOS the menu bar is owned by a system process. When you press a status item, the app only receives a synthesized `mouseDown`/`mouseUp` pair at press time and never gets drag, release, or right-click events. `DragCaptureView` therefore polls `NSEvent.mouseLocation` and `NSEvent.pressedMouseButtons` (global hardware state, no permission needed) at 60 Hz until the physical button is released, then decides between a click and a drag. Escape is detected the same way, via `CGEventSource.keyState`.

## Build and run

Requires Xcode 15+ (macOS 14+).

```bash
./build-app.sh --install
```

This builds the SwiftPM release binary, wraps it in `build/MenubarTimer.app`, signs it, copies it to `/Applications`, and launches it. Without `--install` it only builds `build/MenubarTimer.app`.

Signing uses the first "Developer ID Application" certificate in your keychain (hardened runtime, timestamped), or `$CODESIGN_IDENTITY` if set, and falls back to an ad-hoc signature otherwise. Any of these is fine for running on your own Mac. Sharing the app with others would additionally need notarization (`xcrun notarytool`).

The bundle is what makes Launch at Login and calendar access work. The app is signed with `Resources/MenubarTimer.entitlements`, which the hardened runtime requires for reading the calendar.

## Project layout

```
Sources/MenubarTimer/
  main.swift                 NSApplication entry point (accessory app, no Dock icon)
  AppDelegate.swift          Wires the store, finish card, and status item together
  StatusItemController.swift Menu bar item, drag gesture, popover, context menu
  DragCaptureView.swift      Mouse tracking over the status bar button
  DragOverlayPanel.swift     Full-screen click-through panel drawing the drag line, bubble, and meeting marker
  DurationScale.swift        Drag distance ↔ duration mapping
  CalendarProvider.swift     Next calendar event for Snap to Next Meeting (EventKit)
  MenuBarIcon.swift          Draws the menu bar's countdown ring
  TimerStore.swift           Timer list, 1 s tick, pause/resume, persistence
  CountdownTimer.swift       Timer model
  TimersPopoverView.swift    SwiftUI popover listing timers
  FinishCenter.swift         Timers that have gone off; sound, Repeat, snooze
  FinishPanel.swift          Floating time's-up card
  LaunchAtLogin.swift        SMAppService wrapper
  Formatting.swift           Time formatting helpers
Resources/Info.plist         Bundle metadata (LSUIElement = true)
Resources/MenubarTimer.entitlements  Calendar access under the hardened runtime
Resources/AppIcon.icns       App icon (regenerate with Resources/AppIcon/MakeIcon.swift)
build-app.sh                 Builds and signs build/MenubarTimer.app (--install copies to /Applications)
```
