# Changelog

OpenDoro is in beta. Beta versions are numbered like `2.1.0-beta.1` and published as pre-releases.
`./release.sh <version>` uses the matching section below as the release notes.

## 2.1.0-beta.3 (12 December 2026)

The third beta of 2.1: lighter and keyboard-first. Titles, presets, recents and New Session are gone:
a session is a tag and your durations. Start it with a shortcut and get back to work. In their place,
you can choose your own colours.

### Removed
- **New Session** (⌘N and the toolbar's +), **session titles**, **presets** and **recents**, with
  Settings → Presets and the list under the timer. A session is known by its tag on the timer, in the
  menu bar, in Statistics, in exports and in Calendar.
- AppleScript `setTitle`, `getTitle`, `startPreset` and `getAllPresets`, and the
  `opendoro://title` and `opendoro://preset` URLs. `setTag`, `getTag` and `opendoro://tag` stay.
- The Title column in the CSV export, and the Title field in a session's details and in Add Session.

### Added
- **Reset Cycle (↺)** in the toolbar, where + was, and **⌘R**: ends the session in progress (saved as
  incomplete) and goes back to the first session. It's off when there's nothing to reset and under
  Commitment Mode. The ‹ › arrows stay.
- **Choose Tag** global shortcut (⌃⌥T): the tag menu opens from the menu bar icon, ready for the arrow
  keys, typing a tag's name and Return, without opening the window.
- **Keys on the Timer tab:** T opens the tag menu, ← and → step through the cycle, Space starts and stops.
- **A shortcut reminder under Start/Stop**, built from your own shortcuts, or a link to turn them on.
- **Settings → Colours:**
  - Pick the colour of Session, Short Break and Long Break: ten swatches, the macOS accent colour
    (it follows System Settings), or any colour from the colour panel. Session's colour is also the
    app's accent: buttons, switches, the chart, the streak calendar and the blocked-site page.
  - Any colour is made lighter or darker where needed, keeping its hue, so it meets WCAG AA in light
    and dark mode: white labels on buttons at 4.5:1, text at 4.5:1, the ring at 3:1.
  - **Full-screen break:** Match Break, made from the colour of the break that's on, or one of five
    palettes (Midnight, Forest, Ocean, Ember, Graphite). White text reads on every one.
  - **Menu bar icon colour:** Off, During Breaks (as before) or Always, in the phase's colour.
  - Reset to Defaults. The defaults are the beta 2 look: violet sessions, orchid breaks.
- The menu bar icon's menu shows each item's global shortcut, a Tag submenu and Reset Cycle.

### Changed
- **Global shortcuts are on** for new installs, and so is Hide Window When Timer Starts. An upgrade
  keeps your settings.
- Changing a duration always changes the session in progress (there are no presets to keep it).
- Picking a tag while a session runs keeps its time; the session is recorded under the new tag.
- The line under the tag says what's on: Session, Short Break or Long Break.
- About and the Settings header say it plainly: no account, no subscription, no telemetry.

### Upgrading
- Your data is backed up first (`Backup-<date>-v3` in the data folder). The upgrade then removes
  `presets.json` and saves your history without titles. Every session, its tag and its times are kept.
- The timer goes back to your default durations; a session in progress keeps its length.

## 2.1.0-beta.2 (11 December 2026)

The second beta of 2.1: a new look. Liquid Glass on macOS 26, a violet palette, new icons and a new app icon.

### Added
- **App icon:** a faceted violet glass hourglass on a charcoal tile, in the Dock, Finder, Settings
  and About. It's cut like a crystal, lit from the upper left: a pale top face, a lavender facet glowing
  toward the waist, and deep violet in the lower bulb, with bright seams where the facets meet. It's
  drawn in code (`Resources/AppIcon/make-icon.swift`), so it can be redrawn at any size.

### Changed
- **New icons from Hugeicons** (stroke-rounded) replace the SF Symbols throughout the app and in the menu bar.
  - Settings icons no longer sit on coloured tiles: each is a plain grey icon, the same grey whether
    its setting is on or off. So are the streak flame, the tag filter and the preset banner's icon.
  - The menu bar hourglass draws a little heavier while the timer runs.
  - Only the icons the app uses are copied in, by `Resources/Icons/make-icons.py`.
- **Violet instead of green,** taken from the icon: the timer ring, buttons, switches, sliders,
  the cycle dots, the chart, the streak calendar, the menu bar pill during a break, the screen glow,
  the full-screen break and the blocked-site page.
  - Every colour meets WCAG 2.2 AA in light and dark mode: 4.5:1 for text and button labels, 3:1 for
    shapes like the ring. Buttons, switches and accent text are #7C3AED in light mode (5.7:1 with
    white). Dark mode uses #8B52F7 for fills and a lighter #B180FF for text (5.9:1 on the window).
  - Breaks use orchid, the violet's neighbour (#AE12E2 light, #B42DE1 dark).
  - The full-screen break fades from deep indigo to violet, and its buttons keep white labels in light mode.
  - The notice's success check stays green, and errors and warnings stay red and orange.
  - The icon's violet is the first colour offered for new tags; your tags keep their colours.
- **Liquid Glass on macOS 26 and later.** The app now opts into the macOS 26 design: until now
  macOS drew it in the old style, because the build recorded macOS 14 as the SDK it was built with.
  - The toolbar's tabs and its More and New Session buttons are glass capsules.
  - Every button is glass: Start/Stop and Skip, the session chip, previous and next, Back, Manage,
    Today, the tag filter, Cancel and Start in New Session, reorder, pin and remove in Settings,
    the shortcut recorder, the notice's buttons and the full-screen break's buttons. Only the main
    action on a screen is filled with the accent colour.
  - Sliders, switches, steppers, pop-up menus and segmented controls use the system's glass controls.
  - Page titles, Back and New Session's buttons float over the page, which scrolls under them with a
    soft edge instead of a divider. The notice is a glass panel.
  - Grouped settings and statistics cards are rounder and sit on a quiet grey fill, as in System Settings.
  - On macOS 14 and 15 the app looks as before.
- Building now needs the macOS 26 SDK (Xcode 26 or its command line tools, or later).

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
