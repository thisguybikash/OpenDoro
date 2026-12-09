# OpenDoro

A free, open-source menu-bar Pomodoro app for macOS 14+. It covers the feature set of
paid focus timers like Flow, with every feature unlocked, plus a few extras: a glow around
the screen edges when a session ends, a fixed-width pill timer in the menu bar, website
blocking across eight browsers, and AppleScript/URL automation.

It has no account, no subscription and no network calls. All data stays in
`~/Library/Application Support/OpenDoro/`.

| Timer | Settings | Statistics |
|---|---|---|
| ![Timer](docs/screenshots/timer.png) | ![Settings](docs/screenshots/settings.png) | ![Statistics](docs/screenshots/statistics.png) |

Menu-bar pill (running, stopped, break): ![Menu bar pill](docs/screenshots/menubar-pill.png)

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
  - Flow, short break and long break in a cycle (1–10 Flows), with cycle dots and previous/next.
  - Stop keeps the remaining time; skip, restart cycle, session titles.
  - Change the duration by clicking the time; custom durations from 1 to 90 minutes.
  - Auto-start breaks and Flows.
- **Commitment Mode:** you can't stop, skip or restart a running Flow.
- **Tags:** add, edit, reorder and delete tags with colours. A tag can carry a preset (durations, cycle and auto-start) that applies while the tag is selected.
- **App & Web Blocker:**
  - Apps are hidden while a Flow runs.
  - Websites are blocked in Safari, Chrome, Edge, Brave, Vivaldi, Opera, Sidekick and Arc.
  - Block or Allow list; keywords, with `*` for an exact URL.
  - macOS asks once per browser for Automation permission.
- **Statistics:**
  - Day, week, month and year, by count or time, with a tag filter.
  - Streaks and a streak calendar.
  - All sessions: details, interruptions, edit, delete, add, and show incomplete sessions.
  - Export as CSV or text; reset.
- **Screen edge glow:** the edges of every screen glow briefly when a Flow or break ends.
- **Notifications:** Flow and break sounds, volume, motivational quotes, and a ticking metronome.
- **Windows:**
  - Main card, mini window, fullscreen break, statistics inline or in a separate window.
  - Keep on top, and hide the window when the timer starts.
- **Menu bar:** a fixed-width pill showing just the time (filled while running, outlined when stopped), plus Default, Classic, Solid, Circular and Progress bar icons; coloured icon during breaks; session title in the menu bar.
- **Launch:** at login, show the window, reset the cycle, start the timer.
- **Calendar sync:** completed Flows are added to a calendar you choose.
- **Shortcuts:** Space, Esc and ⌘, locally, plus four recordable global hotkeys.
- **Automation:** an AppleScript dictionary (`start`, `stop`, `skip`, `getTimerStatus`, `setDuration 50 for "flow"`, …) and `opendoro://` URLs.

Not included, because these need Apple developer signing or other platforms: iCloud Timer Sync, Apple Health, Widgets and Live Activity.

## Requirements

macOS 14 or later and the Swift command line tools (`xcode-select --install`). Xcode isn't needed.
The build is ad-hoc signed, so on first launch you need to allow it in **System Settings → Privacy & Security**.

## License

MIT. See [LICENSE](LICENSE).

OpenDoro is an independent project. It isn't affiliated with or endorsed by Flow (Yugen GmbH) or Raycast,
and it contains none of their code or assets.
