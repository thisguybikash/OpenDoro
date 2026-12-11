# Changelog

OpenDoro is in beta. Beta versions are numbered like `2.1.0-beta.1` and published as pre-releases.
`./release.sh <version>` uses the matching section below as the release notes.

## 2.1.0-beta.1 (11 December 2026)

The first beta of 2.1: sessions with titles and presets, and a new main window.

### Added

**Sessions, presets and recents**
- **Presets:** a preset is an optional title, an optional tag and its own durations, cycle and
  auto-start settings. Presets are no longer tied to tags; a tag is just a name and a colour.
- **Recents:** sessions started with a title or custom durations are remembered (the last 6,
  repeats merged). Pin any of them to keep it as a preset.
- **New Session (⌘N or +):** an optional title, a tag, durations and "Save as Preset", in a sheet
  over the main window.
- **Settings → Presets:** reorder presets, pin recents, and edit a preset's title, tag and durations,
  or delete it. Add Preset makes a new one.
- **Session menu** on the tag chip: Presets, Recents and Tags with their colours, then New Session…,
  Manage Presets… and Manage Tags….
- The line under the chip says what is running: the title, "Session", or the break's name.
- "New Session…" in the menu bar icon's menu.
- **Scripting:** AppleScript `startPreset "name"` and `getAllPresets`, and
  `opendoro://preset?name=…`.
- `--data-dir <folder>` runs the app on another data folder, to try a build on a copy of your data.

**New main window**
- One window with **Timer, Statistics and Settings tabs** in its toolbar, a "…" menu (Restart Cycle,
  Mini Window, How It Works, Quit) and a + button for New Session.
- **Timer face:** a ring that empties as time runs out, a large time you can click to change the
  duration, "Ends at …" or "Paused", and large Skip and Start/Stop buttons.
- **Presets and recents listed under the timer:** a row starts its preset when the timer is idle, or
  switches the session in progress to it and keeps its time. It shows which one is in use, and
  Manage opens Settings → Presets.
- **Shortcuts:** ⌘1–3 for the tabs and ⌘W to close. Esc goes back a page before it closes the window.
- The window remembers its size, has a minimum size, opens under the menu bar icon and can be
  minimised.

### Changed
- **"Flow" is now "Session"** everywhere: Settings, Statistics, notifications, the blocker messages and
  blocked-site page, How It Works, the script dictionary and the permission prompts.
  - Scripts now get "session" back from `getPhase` and `getTimerStatus`. "flow" is still accepted as
    input.
- **Tags:** the per-tag preset controls are gone; existing tag presets become presets (see Upgrading).
  Deleting a tag says how many presets use it.
- "Show title in menu bar icon" shows the title, or the tag when there's none.
- **Calendar events and the text export** show "Title · Tag", either one alone, or "Session". CSV
  leaves Title empty when there's no title.
- **Statistics and Settings** open as tabs in the main window. The "Open Statistics in Separate
  Window" setting has been removed.
- The Keyboard Shortcuts page, How It Works and the README describe the new window.

### Fixed
- Right after Start or resume, the timer showed one second too many (for example 25:01).
- At launch the window could open in the bottom-left corner instead of under the menu bar icon.
- A number still being typed in a duration field was lost on Back, on closing the window, or on Start.

### Upgrading
- Your data is upgraded the first time 2.1 runs, after a backup is saved in
  a `Backup-…` folder in `~/Library/Application Support/OpenDoro/`.
- Tags that had their own preset become pinned presets, and the one you were using stays selected.
- History, streaks, tags and a session in progress are kept. Placeholder "Flow" titles on past
  sessions are cleared, so they show their tag instead.

### Known gaps in this beta
- Not tested on macOS 14 or 15.

## 2.0

The first public release.
