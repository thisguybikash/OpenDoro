# OpenDoro

A free, open-source menu-bar Pomodoro app for macOS 14+. It covers the feature set of
paid focus timers like Flow, with every feature unlocked, plus a few extras: a glow around
the screen edges when a session ends, a fixed-width pill timer in the menu bar, website
blocking across eight browsers, and AppleScript/URL automation.

It has no account, no subscription and no network calls. All data stays in
`~/Library/Application Support/OpenDoro/`.

| Timer | Statistics | Settings |
|---|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/timer-dark.png"><img src="docs/screenshots/timer.png" alt="Timer"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/statistics-dark.png"><img src="docs/screenshots/statistics.png" alt="Statistics"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.png"><img src="docs/screenshots/settings.png" alt="Settings"></picture> |

Menu-bar pill (running, stopped, break):<br>
<img src="docs/screenshots/menubar-pill.png" width="220" alt="Menu-bar pill: running, stopped and on a break, on light and dark menu bars">

## Install

Download `OpenDoro-<version>.dmg` from the [latest release](https://github.com/thisguybikash/OpenDoro/releases/latest),
open it and drag OpenDoro to Applications.

The app isn't notarized, so macOS blocks the first launch. Open **System Settings → Privacy & Security**,
scroll down and click **Open Anyway** next to the OpenDoro message.

## Build and run

```bash
./build-app.sh          # builds build/OpenDoro.app (Swift command line tools are enough)
open build/OpenDoro.app
```

To package a DMG locally (`build/OpenDoro.dmg`):

```bash
./build-dmg.sh
```

Checks:

```bash
swift run OpenDoro --self-test               # timer math, cycle order, streak rules, URL matching
swift run OpenDoro --snapshot /tmp/od-snaps  # drives a real cycle and renders every screen
```

## Releasing

Publish from your Mac with one command. It checks that `main` is clean and pushed, runs the self-test,
builds `OpenDoro-<version>.dmg` and creates the GitHub release with the DMG attached:

```bash
./release.sh 2.1              # publishes v2.1
./release.sh 2.1 --dry-run    # every check and the DMG build, without publishing
```

Pushing a tag (`git tag v2.1 && git push origin v2.1`) also works: GitHub Actions builds the DMG on a Mac
runner and publishes the release. Mac runners can queue for a long time, so `release.sh` is the faster path.

## Features

- **Timer:**
  - Session, short break and long break in a cycle (1–10 sessions), with cycle dots and previous/next.
  - Stop keeps the remaining time; skip and restart cycle.
  - Change the duration by clicking the time; custom durations from 1 to 90 minutes.
  - Auto-start breaks and sessions.
- **Sessions and presets:**
  - The main window shows the session's tag, with its title underneath.
  - New Session (⌘N or +): a sheet with an optional title, a tag and its own durations, kept as a preset if you like.
  - Sessions started with a title or custom durations go into Recents (the last 6); pin any of them as a preset.
  - Presets and recents are listed under the timer and in the menu on the tag; start one, or switch the session in progress to it. Reorder and edit them in Settings → Presets.
- **Commitment Mode:** you can't stop, skip or restart a running session.
- **Tags:** add, edit, reorder and delete tags with colours.
- **App & Web Blocker:**
  - Apps are hidden while a session runs.
  - Websites are blocked in Safari, Chrome, Edge, Brave, Vivaldi, Opera, Sidekick and Arc.
  - Block or Allow list; keywords, with `*` for an exact URL.
  - macOS asks once per browser for Automation permission.
- **Statistics:**
  - Day, week, month and year, by count or time, with a tag filter.
  - Streaks and a streak calendar.
  - All sessions: details, interruptions, edit, delete, add, and show incomplete sessions.
  - Export as CSV or text; reset.
- **Screen edge glow:** the edges of every screen glow briefly when a session or break ends.
- **Notifications:** session and break sounds, volume, motivational quotes, and a ticking metronome.
- **Windows:**
  - One main window with Timer, Statistics and Settings tabs in its toolbar (⌘1–3), plus a mini window and a fullscreen break.
  - The timer is a ring that empties as time runs out, with the time it ends.
  - Keep on top, and hide the window when the timer starts.
- **Menu bar:** a fixed-width pill showing just the time (filled while running, outlined when stopped), plus Default, Classic, Solid, Circular and Progress bar icons; coloured icon during breaks; session title in the menu bar.
- **Launch:** at login, show the window, reset the cycle, start the timer.
- **Calendar sync:** completed sessions are added to a calendar you choose.
- **Shortcuts:** Space, Esc, ⌘N, ⌘1–3, ⌘, and ⌘W locally, plus four recordable global hotkeys.
- **Automation:** an AppleScript dictionary (`start`, `stop`, `skip`, `getTimerStatus`, `setDuration 50 for "session"`, `startPreset "Deep work"`, …) and `opendoro://` URLs.

Not included, because these need Apple developer signing or other platforms: iCloud Timer Sync, Apple Health, Widgets and Live Activity.

## Requirements

The app runs on macOS 14 or later. Building it needs the Swift command line tools (`xcode-select --install`) with the macOS 26 SDK or later, for Liquid Glass. Xcode isn't needed.
The build is ad-hoc signed, so on first launch you need to allow it in **System Settings → Privacy & Security**.

## License

MIT. See [LICENSE](LICENSE).

Icons are from [Hugeicons](https://hugeicons.com) (`@hugeicons/core-free-icons`, stroke-rounded), MIT licence, Copyright (c) 2025 Hugeicons.

OpenDoro is an independent project. It isn't affiliated with or endorsed by Flow (Yugen GmbH) or Raycast,
and it contains none of their code or assets.
