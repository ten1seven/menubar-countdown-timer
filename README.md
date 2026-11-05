# Menubar Timer

A small macOS menu bar countdown timer inspired by [Gestimer](https://maddin.io/gestimer/).

## How it works

- **Drag the menu bar icon down** to set a timer. The farther you drag, the longer the timer. The bubble shows the duration and the time of day the timer will go off.
  Steps get coarser as you go: 1 min steps up to 15 min, 5 min steps to 1 h, 15 min steps to 3 h, then 30 min and 1 h steps up to 24 h.
- **Hold ⌥ while dragging** for fine steps (15 s steps up to 5 min).
- **Press Esc** while dragging, or **drag back above the menu bar** and release, to cancel.
- **Release** to start the timer. A popover opens so you can type a title.
- **Click the icon** to see running timers, rename them, or cancel.
- The **…** menu in the popover has Cancel All, Launch at Login, and Quit.
- The soonest timer's remaining time shows in the menu bar (with `+N` when more are running).
- When a timer ends you get a sound and a system notification with an "Add 5 Minutes" action.
  macOS shows notifications as self-dismissing banners by default. To make them stay until dismissed, open System Settings → Notifications → Menubar Timer and set the alert style to **Alerts** (the **…** menu in the popover has a shortcut to that pane).
- Running timers survive a relaunch.

## How the drag gesture works

On recent macOS the menu bar is owned by a system process. When you press a status item, the app only receives a synthesized `mouseDown`/`mouseUp` pair at press time and never gets drag, release, or right-click events. `DragCaptureView` therefore polls `NSEvent.mouseLocation` and `NSEvent.pressedMouseButtons` (global hardware state, no permission needed) at 60 Hz until the physical button is released, then decides between a click and a drag. Escape is detected the same way, via `CGEventSource.keyState`.

## Build and run

Requires Xcode 15+ (macOS 14+).

```bash
./build-app.sh --install
```

This builds the SwiftPM release binary, wraps it in `build/MenubarTimer.app`, signs it, copies it to `/Applications`, and launches it. Without `--install` it only builds `build/MenubarTimer.app`.

Signing uses the first "Developer ID Application" certificate in your keychain (hardened runtime, timestamped), or `$CODESIGN_IDENTITY` if set, and falls back to an ad-hoc signature otherwise. Any of these is fine for running the app on your own Mac. Sharing it with others needs notarization. It also appears to be what macOS 26 and later require before showing an app's icon in Notification Center and System Settings → Notifications: every unnotarized app on the development Mac gets a blank placeholder there, even though Finder and the permission prompt render the icon fine.

To notarize, store a credential once (it prompts for an app-specific password from appleid.apple.com):

```bash
xcrun notarytool store-credentials "MenubarTimer" --apple-id you@example.com --team-id 7G49Y875S8
```

then build with `./build-app.sh --notarize --install`. The profile name can be changed with `$NOTARY_PROFILE`.

The bundle is what makes notifications and Launch at Login work; `swift run` alone starts the app but falls back to an alert dialog when timers finish.

## Project layout

```
Sources/MenubarTimer/
  main.swift                 NSApplication entry point (accessory app, no Dock icon)
  AppDelegate.swift          Wires the store, notifications, and status item together
  StatusItemController.swift Menu bar item, drag gesture, popover, context menu
  DragCaptureView.swift      Mouse tracking over the status bar button
  DragOverlayPanel.swift     Full-screen click-through panel drawing the drag line + bubble
  DurationScale.swift        Drag distance → duration mapping
  TimerStore.swift           Timer list, 1 s tick, persistence
  CountdownTimer.swift       Timer model
  TimersPopoverView.swift    SwiftUI popover listing timers
  NotificationManager.swift  UNUserNotificationCenter + fallback alert
  LaunchAtLogin.swift        SMAppService wrapper
  Formatting.swift           Time formatting helpers
Resources/Info.plist         Bundle metadata (LSUIElement = true)
Resources/AppIcon.icns       App icon (regenerate with Resources/AppIcon/MakeIcon.swift)
build-app.sh                 Builds and signs build/MenubarTimer.app (--install copies to /Applications)
```
