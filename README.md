# OpenDoro

A free, open-source, keyboard-first Pomodoro timer for the macOS menu bar (macOS 14+). Press a
shortcut to start a session and get back to work; you rarely need to open the window. A session is
just a tag and your durations: there's nothing else to set up.

It has no account, no subscription, no telemetry and no network calls. All data stays in
`~/Library/Application Support/OpenDoro/`.

| Timer | Break |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/timer-dark.png"><img src="docs/screenshots/timer.png" alt="The timer: the tag, the time, the cycle and a Play/Pause button"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/break-dark.png"><img src="docs/screenshots/break.png" alt="During a break the window turns the break's colour"></picture> |

| Statistics | Settings |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/statistics-dark.png"><img src="docs/screenshots/statistics.png" alt="Statistics: sessions by day, week, month and year, and the streak calendar"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.png"><img src="docs/screenshots/settings.png" alt="Settings"></picture> |

The menu bar icon, by default (running, before Start, on a break):<br>
<img src="docs/screenshots/menubar-pill.png" width="220" alt="The menu bar icon: the time on a soft capsule, dimmer before Start, and filled with the break's colour during a break, on light and dark menu bars">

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
swift run OpenDoro --data-dir /tmp/od-data --ui-check /tmp/od-ui   # opens the real window and clicks through it
swift run OpenDoro --data-dir /tmp/od-empty --readme-shots docs/screenshots   # the README's screenshots, with sample data
open -n -W --stdout /dev/stdout build/OpenDoro.app --args --data-dir /tmp/od-data --notify-check   # macOS notifications reach Notification Center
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
  - Session, short break and long break in a cycle (1–10 sessions), with cycle dots; ← and → step through it.
  - Pause keeps the remaining time; skip, and reset the cycle.
  - Change the duration by clicking the time; custom durations from 1 to 90 minutes.
  - Auto-start breaks and sessions.
- **Keyboard first:** global shortcuts (on by default) start and stop the timer, skip, reset the cycle,
  choose a tag from the menu bar icon and show the window, from any app. The buttons' tooltips name yours.
- **Sessions are tags:** the tag is how a session appears on the timer, in the menu bar, in Statistics,
  in exports and in Calendar. Change it any time; a running session keeps its time.
- **Reset Cycle (↺ or ⌘R)** goes back to the first session.
- **Commitment Mode:** you can't pause, skip or reset a running session.
- **Tags:** add, edit, reorder and delete tags with colours.
- **Colours:** choose the colour of sessions, short breaks and long breaks (swatches, the macOS accent
  colour, or any colour), and the full-screen break's palette (matching the break, or one of five) and
  background (waves, gradient or solid). Colours are adjusted where needed to stay readable (WCAG AA) in light and dark mode.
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
- **Screen edge glow:** the edges of every screen glow briefly when a session or break ends, in the colour of what comes next.
- **Notifications:** a macOS notification when a session or break ends, kept in Notification Center (what ended and a motivational quote, if on, with an Open action), session and break sounds, volume, and a ticking metronome.
- **Window:**
  - One small window that opens under the menu bar icon, like a menu, and fits its page. Drag it anywhere and it opens there next time.
  - The timer in large digits with a Play/Pause button, laid out like Flow's, with Skip, Reset Cycle, Statistics, Settings and More along the top. During a break the window turns the break's colour.
  - Keep on top (on by default: it stays over other apps until you close it), and hide the window when the timer starts (on by default).
  - A full-screen break with a waves, gradient or solid background.
- **Menu bar:** by default just the time on a soft capsule, filled with the break's colour during a break; or a progress ring with the time (Ring and Time), the ring alone (Circular), the time alone (Classic), the time in a rounded rectangle (Solid) or a progress bar; coloured in the phase's colour (off, during breaks or always); the tag's name in the menu bar.
- **Launch:** at login, show the window, reset the cycle, start the timer.
- **Calendar sync:** completed sessions are added to a calendar you choose.
- **Shortcuts:**
  - Global, recordable: start/stop ⌃⌥P, skip ⌃⌥S, reset cycle ⌃⌥R, choose tag ⌃⌥T, show/hide window ⌃⌥F.
  - In the window: Space, T, ← →, ⌘R, ⌘1 (timer), ⌘2 (Statistics), ⌘,, Esc and ⌘W.
- **Automation:** an AppleScript dictionary (`start`, `stop`, `skip`, `reset`, `getTimerStatus`, `setTag "Work"`, `setDuration 50 for "session"`, …) and `opendoro://` URLs (`start`, `toggle`, `tag?name=Work`, …).

Not included, because these need Apple developer signing or other platforms: iCloud Timer Sync, Apple Health, Widgets and Live Activity.

## Requirements

The app runs on macOS 14 or later. Building it needs the Swift command line tools (`xcode-select --install`) with the macOS 26 SDK or later, for Liquid Glass. Xcode isn't needed.
The build is ad-hoc signed, so on first launch you need to allow it in **System Settings → Privacy & Security**.

## License

MIT. See [LICENSE](LICENSE).

Icons are Apple's [SF Symbols](https://developer.apple.com/sf-symbols/), drawn by macOS.

OpenDoro is an independent project. It isn't affiliated with or endorsed by Flow (Yugen GmbH) or Raycast,
and it contains none of their code or assets.
