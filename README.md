# Menubar Timer

A small macOS menu bar countdown timer inspired by [Gestimer](https://maddin.io/gestimer/).

**[Download](https://github.com/ten1seven/menubar-countdown-timer/releases/latest/download/MenubarTimer.zip)** · [Website](https://ten1seven.github.io/menubar-countdown-timer/) · macOS 14 or later, Apple silicon and Intel. Signed and notarized, and it updates itself.

## How it works

- **Drag the menu bar icon down** to set a timer. The farther you drag, the longer the timer. The bubble shows the duration and the time of day the timer will go off.
  Steps get coarser as you go: 1 min steps up to 1 h, 5 min steps to 2 h, 15 min steps to 3 h, then 30 min and 1 h steps up to 24 h.
- **Hold ⌥ while dragging** for 1 min steps past 1 h (up to 3 h).
- **Press Esc** while dragging, or **drag back above the menu bar** and release, to cancel.
- **Release** to start the timer. A popover opens so you can type a title.
- **Click the icon** to see running timers, rename them, pause, or cancel. Clicking the big ring also pauses and resumes.
- The **…** menu in the popover has Cancel All, Show Time in Menu Bar, Launch at Login, Check for Updates, and Quit.
- While a timer runs, the menu bar icon is a ring that drains as time passes, followed by the soonest timer's remaining time (with `+N` when more are running). Both turn orange in the last minute. Turn off **Show Time in Menu Bar** for the ring alone.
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

The build is universal (arm64 and x86_64) and embeds Sparkle.framework. Signing uses the first "Developer ID Application" certificate in your keychain (hardened runtime, timestamped, Sparkle's helpers signed inside-out), or `$CODESIGN_IDENTITY` if set, and falls back to an ad-hoc signature otherwise.

The bundle is what makes Launch at Login work.

## Updates and releases

The app updates itself with [Sparkle](https://sparkle-project.org). It checks daily against `docs/appcast.xml`, served by GitHub Pages at <https://ten1seven.github.io/menubar-countdown-timer/appcast.xml>, and installs only zips signed with the EdDSA key whose public half is `SUPublicEDKey` in `Resources/Info.plist`. The private key lives in the login keychain under the account `menubar-timer` (back it up with `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account menubar-timer -x key.txt`). When a scheduled check finds an update, the popover shows a banner rather than a window that could open unseen.

To ship a version:

```bash
scripts/release.sh 1.0.1
```

This bumps the version and build number (and commits that), builds, signs with Developer ID, notarizes with the `notarytool-profile` keychain profile, staples, checks Gatekeeper, and Sparkle-signs `build/MenubarTimer.zip`. It prints the `edSignature` and `length` for the appcast and the remaining steps: add an `<item>` to `docs/appcast.xml`, commit, tag, `gh release create vX.Y.Z build/MenubarTimer.zip`, then push `main`. Every release uses the same zip name, so the website's `releases/latest/download/MenubarTimer.zip` link always gets the newest one.

`scripts/release.sh --dry-run` builds, signs and zips the current version without notarizing or touching git.

## Website

`docs/` is the GitHub Pages site (served from `main`/`docs`): `index.html` with a working drag demo, `appcast.xml`, and `img/`. The version shown on the page is read from the appcast.

## Project layout

```
Sources/MenubarTimer/
  main.swift                 NSApplication entry point (accessory app, no Dock icon)
  AppDelegate.swift          Wires the store, finish card, and status item together
  StatusItemController.swift Menu bar item, drag gesture, popover, context menu
  DragCaptureView.swift      Mouse tracking over the status bar button
  DragOverlayPanel.swift     Full-screen click-through panel drawing the drag line + bubble
  DurationScale.swift        Drag distance → duration mapping
  Theme.swift                Shared dark look: colors, panels, labels, buttons
  MenuBarIcon.swift          Draws the menu bar's countdown ring
  TimerStore.swift           Timer list, 1 s tick, pause/resume, persistence
  CountdownTimer.swift       Timer model
  TimersPopoverView.swift    SwiftUI popover listing timers
  FinishCenter.swift         Timers that have gone off; sound, Repeat, snooze
  FinishPanel.swift          Floating time's-up card
  LaunchAtLogin.swift        SMAppService wrapper
  Updater.swift              Sparkle auto-updates and the update banner state
  Formatting.swift           Time formatting helpers
  NotchbarBridge.swift       Publishes the featured timer to Notchbar, when Notchbar is installed
Resources/Info.plist         Bundle metadata (LSUIElement = true)
Resources/AppIcon.icns       App icon (regenerate with Resources/AppIcon/MakeIcon.swift)
build-app.sh                 Builds and signs build/MenubarTimer.app (--install copies to /Applications)
scripts/release.sh           Notarized, Sparkle-signed release build
docs/                        GitHub Pages site and Sparkle appcast
```
